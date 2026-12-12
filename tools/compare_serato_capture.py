#!/usr/bin/env python3
"""Compare two disposable capture folders from a Serato SQLite library."""

import argparse
from contextlib import closing
from hashlib import sha256
import json
from pathlib import Path
import sqlite3
from stat import S_ISREG


DATABASES = ("root.sqlite", "master.sqlite")
TABLES = ("asset", "asset_auxiliary", "container", "container_asset", "dj_asset_metadata", "space", "space_asset")


class SeratoCaptureError(ValueError):
    """The captures cannot support a reliable comparison."""


def capture_state(database):
    state = database.stat()
    if not S_ISREG(state.st_mode):
        raise SeratoCaptureError(f"Use a regular file for {database.name}.")
    for suffix in ("-wal", "-journal"):
        sidecar = database.with_name(database.name + suffix)
        if sidecar.exists() and sidecar.stat().st_size:
            raise SeratoCaptureError(f"{database.name} has a non-empty SQLite sidecar. Use a complete backup.")
    return state.st_dev, state.st_ino, state.st_size, state.st_mtime_ns, state.st_ctime_ns


def file_digest(path):
    digest = sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def open_snapshot(path):
    connection = sqlite3.connect(path.as_uri() + "?mode=ro&immutable=1", uri=True)
    connection.execute("PRAGMA trusted_schema = OFF")
    return connection


def schema_digest(connection):
    schema = list(connection.execute(
        "SELECT type, name, tbl_name, sql FROM sqlite_schema ORDER BY type, name COLLATE BINARY"
    ))
    return sha256(json.dumps(schema).encode()).hexdigest()


def quote_identifier(name):
    return '"' + name.replace('"', '""') + '"'


def keyed_rows(rows):
    for row in rows:
        if type(row[0]) is not int:
            raise SeratoCaptureError("An integer primary key contains a non-integer value.")
        yield row


def compare_rows(before, after, columns):
    result = {"added": [], "removed": [], "changed": [], "unchanged": 0}
    old, new = next(before, None), next(after, None)
    while old is not None or new is not None:
        if new is None or (old is not None and old[0] < new[0]):
            result["removed"].append(old[0])
            old = next(before, None)
        elif old is None or new[0] < old[0]:
            result["added"].append(new[0])
            new = next(after, None)
        else:
            changed = [name for name, first, second in zip(columns, old[1:], new[1:])
                       if type(first) is not type(second) or first != second]
            if changed:
                result["changed"].append({"id": old[0], "columns": changed})
            else:
                result["unchanged"] += 1
            old, new = next(before, None), next(after, None)
    return result


def compare_tables(before, after):
    ordinary = {row[1] for row in before.execute("PRAGMA main.table_list")
                if row[0] == "main" and row[2] == "table"}
    results, unavailable = {}, {}
    for table in TABLES:
        if table not in ordinary:
            unavailable[table] = "No ordinary table with this name."
            continue
        identifier = quote_identifier(table)
        layout = list(before.execute(f"PRAGMA main.table_xinfo({identifier})"))
        key = [row for row in layout if row[5]]
        if len(key) != 1 or key[0][2].strip().upper() != "INTEGER":
            unavailable[table] = "No single integer primary key."
            continue
        primary_key = key[0][1]
        columns = [row[1] for row in layout if row[1] != primary_key and not row[6]]
        selected = ", ".join(map(quote_identifier, [primary_key, *columns]))
        order = quote_identifier(primary_key)
        query = f"SELECT {selected} FROM main.{identifier} NOT INDEXED ORDER BY {order} COLLATE BINARY"
        results[table] = compare_rows(keyed_rows(before.execute(query)), keyed_rows(after.execute(query)), columns)
    return results, unavailable


def compare_database(original, edited, role):
    original_digest, edited_digest = file_digest(original), file_digest(edited)
    try:
        with closing(open_snapshot(original)) as before, closing(open_snapshot(edited)) as after:
            before_version, = before.execute("PRAGMA main.user_version").fetchone()
            after_version, = after.execute("PRAGMA main.user_version").fetchone()
            if before_version != after_version:
                raise SeratoCaptureError(f"The {role} schema versions differ.")
            signature = schema_digest(before)
            if signature != schema_digest(after):
                raise SeratoCaptureError(f"The {role} schemas differ.")
            tables, unavailable = compare_tables(before, after)
    except sqlite3.Error as error:
        raise SeratoCaptureError(f"Could not compare {role}. SQLite reported {error}.") from error
    return {
        "user_version": before_version, "schema_sha256": signature,
        "before_sha256": original_digest, "after_sha256": edited_digest,
        "tables": tables, "unavailable_tables": unavailable,
    }


def compare_captures(original: Path, edited: Path) -> dict:
    if sqlite3.sqlite_version_info < (3, 37, 0):
        raise SeratoCaptureError("Use SQLite 3.37 or later to identify ordinary tables.")
    paths = {}
    for name in DATABASES:
        pair = ((original / name).resolve(), (edited / name).resolve())
        if not all(path.is_file() for path in pair):
            raise SeratoCaptureError(f"Both capture folders must contain {name}.")
        paths[name] = pair
    states = {path: capture_state(path) for pair in paths.values() for path in pair}
    result = {name: compare_database(before, after, name) for name, (before, after) in paths.items()}
    if any(capture_state(path) != state for path, state in states.items()):
        raise SeratoCaptureError("A capture changed during the comparison.")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="Folder with closed copies from before the edit.")
    parser.add_argument("after", type=Path, help="Folder with closed copies from after the edit and restart.")
    args = parser.parse_args()
    try:
        result = compare_captures(args.before, args.after)
    except (OSError, SeratoCaptureError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
