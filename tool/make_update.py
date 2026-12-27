"""Writes update.json, which the app reads to learn about a new version.

Usage: make_update.py VERSION BUILD name=file.apk ...
where name is a processor type (arm64-v8a, ...) or "universal".
"""
import hashlib
import json
import pathlib
import sys

version, build, *files = sys.argv[1:]
result = {"version": version, "build": int(build), "files": {}}
result["notes"] = json.loads(
    pathlib.Path(__file__).with_name("update_notes.json").read_text("utf-8"))
for item in files:
    name, path = item.split("=")
    data = pathlib.Path(path).read_bytes()
    result["files"][name] = {
        "url": pathlib.Path(path).name,
        "size": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
    }
pathlib.Path("update.json").write_text(
    json.dumps(result, ensure_ascii=False, indent=2), "utf-8")
pathlib.Path("notes.txt").write_text(
    f"""{result["notes"]["ru"]}

{result["notes"]["en"]}

open-walk.apk works on every phone. The other files are for updates inside the app.
""", "utf-8")
