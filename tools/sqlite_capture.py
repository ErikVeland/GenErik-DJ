"""Read and compare closed SQLite capture files without changing them."""

from hashlib import sha256
import json
import sqlite3
from stat import S_ISREG


class SQLiteCaptureError(ValueError):
    """The captures cannot support a reliable comparison."""


def capture_state(database):
    state = database.stat()
    if not S_ISREG(state.st_mode):
        raise SQLiteCaptureError(f"Use a regular file for {database.name}.")
    for suffix in ("-wal", "-journal"):
        sidecar = database.with_name(database.name + suffix)
        if sidecar.exists() and sidecar.stat().st_size:
            raise SQLiteCaptureError(f"{database.name} has a non-empty SQLite sidecar. Use a complete backup.")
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
