"""Build the single DefiladeSE mod and verify the archived files."""
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile
from icon_tests import run as check_icons

base = Path(__file__).resolve().parents[1]
manifest = json.loads((base / "mod.json").read_text(encoding="utf-8"))
prefix = "mods/bundeswehr/"
if manifest["id"] != "bundeswehr":
    raise ValueError("Unexpected mod ID")
files = [base / name for name in ("mod.json", manifest["entry"], "README.md")]
parts = sorted(p.parent for p in base.glob("*/quelle.json"))
if len(parts) != 14:
    raise ValueError(f"Expected 14 components, found {len(parts)}")
for part in parts:
    if not (part / "main.gd").is_file():
        raise FileNotFoundError(part / "main.gd")
    for path in sorted(part.rglob("*")):
        if path.is_file() and path.suffix.lower() in {
            ".gd", ".gdshader", ".glb", ".dxt1", ".png", ".wav", ".md", ".txt", ".json"
        }:
            if path.name == "mod.json":
                raise ValueError(f"Duplicate mod manifest in {part}")
            files.append(path)

check_icons()
out = base / f"Bundeswehr-{manifest['version']}.zip"
entries = {prefix + p.relative_to(base).as_posix(): p for p in files}
with ZipFile(out, "w", compression=ZIP_DEFLATED) as archive:
    for name, path in entries.items():
        archive.write(path, name)
with ZipFile(out) as archive:
    if archive.namelist() != list(entries):
        raise ValueError("Unexpected ZIP contents")
    for name, path in entries.items():
        if archive.read(name) != path.read_bytes():
            raise ValueError(name)
print(out.name, len(entries), "files, ZIP OK")
