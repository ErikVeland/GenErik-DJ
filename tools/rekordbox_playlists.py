"""Compare the identity, folders and members of ordinary rekordbox playlists."""

from collections import Counter, defaultdict
from dataclasses import dataclass
from hashlib import sha256
import json


KINDS = {0: "playlist", 1: "folder"}
ROOT = "root"


def columns(connection, table):
    return {row[1] for row in connection.execute(f"PRAGMA main.table_info({table})")}


def active_rows(connection, table, fields, layout):
    query = f"SELECT {fields} FROM main.{table} NOT INDEXED"
    if "rb_local_deleted" in layout:
        query += " WHERE rb_local_deleted IS NULL OR rb_local_deleted = 0"
    return connection.execute(query)


def unique_uuids(rows):
    valid = {key: uuid for key, uuid in rows if isinstance(uuid, str) and uuid.strip()}
    counts = Counter(valid.values())
    return {key: uuid for key, uuid in valid.items() if counts[uuid] == 1}


@dataclass(frozen=True)
class Playlist:
    uuid: object
    parent: object
    name: object
    attribute: object


@dataclass
class PlaylistCapture:
    playlists: dict[str, Playlist]
    playlist_uuids: dict[str, str]
    content_uuids: dict[str, str]
    memberships: dict[str, list[tuple[object, object]]]

    def trail(self, playlist_id):
        """Return the native IDs from the root's child to the selected node."""
        trail = []
        seen = set()
        current = playlist_id
        while current != ROOT:
            row = self.playlists.get(current)
            if (row is None or current in seen or not isinstance(row.name, str) or not row.name
                    or not isinstance(row.parent, str) or (trail and row.attribute != 1)):
                return None
            trail.append(current)
            seen.add(current)
            current = row.parent
        return tuple(reversed(trail)) if trail else None

    def folder_identity(self, trail):
        if trail is None or any(key not in self.playlist_uuids for key in trail[:-1]):
            return None
        return tuple((key, self.playlist_uuids[key]) for key in trail[:-1])

    def path(self, trail):
        return tuple(self.playlists[key].name for key in trail)

    def ordered_members(self, playlist_id):
        rows = self.memberships.get(playlist_id, ())
        positions = set()
        for position, content_id in rows:
            if (type(position) is not int or position < 1 or position in positions
                    or content_id not in self.content_uuids):
                return None
            positions.add(position)
        return tuple((key, self.content_uuids[key]) for _, key in sorted(rows))


def read_playlists(connection):
    playlists = columns(connection, "djmdPlaylist")
    members = columns(connection, "djmdSongPlaylist")
    content = columns(connection, "djmdContent")
    if (not {"ID", "UUID", "ParentID", "Name", "Attribute"} <= playlists
            or not {"PlaylistID", "ContentID", "TrackNo"} <= members):
        return None
    nodes = {key: Playlist(uuid, parent, name, kind) for key, uuid, parent, name, kind in active_rows(
        connection, "djmdPlaylist", "ID, UUID, ParentID, Name, Attribute", playlists)}
    memberships = defaultdict(list)
    for playlist_id, position, content_id in active_rows(
        connection, "djmdSongPlaylist", "PlaylistID, TrackNo, ContentID", members,
    ):
        if isinstance(playlist_id, str):
            memberships[playlist_id].append((position, content_id))
    return PlaylistCapture(
        nodes, unique_uuids((key, row.uuid) for key, row in nodes.items()),
        unique_uuids(active_rows(connection, "djmdContent", "ID, UUID", content)), memberships,
    )


def compare_identities(before, after):
    if before is None or after is None:
        return "unverified"
    left, right = dict(before), dict(after)
    if any(left[key] != right[key] for key in left.keys() & right.keys()):
        return "unverified"
    left_by_uuid = {uuid: key for key, uuid in left.items()}
    right_by_uuid = {uuid: key for key, uuid in right.items()}
    if any(left_by_uuid[uuid] != right_by_uuid[uuid] for uuid in left_by_uuid.keys() & right_by_uuid.keys()):
        return "unverified"
    return "unchanged" if before == after else "changed"


def compare_playlists(before, after):
    if before is None or after is None:
        return {"status": "unavailable", "issue": "Required native playlist identity or order fields are missing."}
    left = {key for key, row in before.playlists.items() if row.attribute in KINDS}
    right = {key for key, row in after.playlists.items() if row.attribute in KINDS}
    entries = []
    for key in sorted(left & right):
        row = before.playlists[key]
        old_uuid = before.playlist_uuids.get(key)
        same = old_uuid is not None and old_uuid == after.playlist_uuids.get(key)
        same = same and row.attribute == after.playlists[key].attribute
        entry = {"id": key, "kind": KINDS[row.attribute], "identity": "same" if same else "unverified"}
        left_trail, right_trail = before.trail(key), after.trail(key)
        placement = (
            compare_identities(before.folder_identity(left_trail), after.folder_identity(right_trail))
            if same else "unverified"
        )
        entry["folder_placement"] = placement
        entry["name_path"] = "unverified" if placement == "unverified" else (
            "unchanged" if before.path(left_trail) == after.path(right_trail) else "changed"
        )
        if row.attribute == 0:
            order = "unverified"
            if same:
                order = compare_identities(before.ordered_members(key), after.ordered_members(key))
            entry["member_order"] = {
                "status": order,
                "before_count": len(before.memberships.get(key, ())),
                "after_count": len(after.memberships.get(key, ())),
            }
        entries.append(entry)
    return {"status": "compared", "entries": entries, "added": sorted(right - left), "removed": sorted(left - right)}


def fingerprint(parts):
    digest = sha256()
    for part in parts:
        value = part.encode("utf-8")
        digest.update(str(len(value)).encode("ascii") + b":" + value)
    return digest.hexdigest()


def pair_export_playlists(capture, playlists, folders, tracks_by_location, xml_digest):
    if capture is None:
        return {"status": "unavailable"}, None
    paths = defaultdict(list)
    for key in capture.playlists:
        trail = capture.trail(key)
        if trail:
            paths[capture.path(trail)].append(trail)

    def record(trail):
        key = trail[-1]
        return {"native_id": key, "record_fingerprint": fingerprint((key, capture.playlist_uuids[key])),
                "path_fingerprint": fingerprint(capture.path(trail))}

    matches = []
    identities = {"schema_version": 1, "xml_sha256": xml_digest, "playlists": [], "folders": []}
    ambiguous = unverified = unpaired = 0
    for export_path, locations in sorted(playlists.items()):
        path = export_path[1:]
        candidates = paths.get(path, ())
        if not candidates:
            unpaired += 1
            continue
        if len(candidates) != 1:
            ambiguous += 1
            continue
        trail, = candidates
        key = trail[-1]
        row = capture.playlists[key]
        order = capture.ordered_members(key)
        linked = [tracks_by_location.get(location) for location in locations]
        if (row.attribute != 0 or key not in capture.playlist_uuids or capture.folder_identity(trail) is None
                or order is None or tuple(linked) != tuple(content_id for content_id, _ in order)):
            unverified += 1
            continue
        path_digest = sha256(json.dumps(path, separators=(",", ":")).encode()).hexdigest()
        matches.append({"native_playlist_id": key, "member_count": len(order), "path_sha256": path_digest})
        identities["playlists"].append(dict(record(trail), member_count=len(order)))

    for export_path in sorted(folders):
        path = export_path[1:]
        candidates = paths.get(path, ())
        if len(candidates) != 1:
            continue
        trail, = candidates
        key = trail[-1]
        if (capture.playlists[key].attribute == 1 and key in capture.playlist_uuids
                and capture.folder_identity(trail) is not None):
            identities["folders"].append(record(trail))

    return ({"status": "compared", "matches": matches, "unpaired": unpaired,
             "ambiguous": ambiguous, "unverified": unverified}, identities)
