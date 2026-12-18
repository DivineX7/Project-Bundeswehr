"""Package only runtime assets, with a byte-for-byte readback."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json

base = Path(__file__).resolve().parents[1]
manifest = json.loads((base/"mod.json").read_text(encoding="utf-8"))
names = ["mod.json", manifest["entry"], "balance.gd", "display.gd", "Marder-Icon.png", "Marder.glb", "README.md"]
prefix = "mods/bundeswehr_marder_test/"
assert manifest["id"] == "bundeswehr_marder_test" and manifest["entry"] == "main.gd"
out = base/"Marder-Test.zip"
with ZipFile(out,"w",compression=ZIP_DEFLATED) as z:
    for name in names:
        z.write(base/name, prefix+name)
with ZipFile(out) as z:
    assert z.testzip() is None
    assert z.namelist() == [prefix+name for name in names]
    for name in names:
        assert z.read(prefix+name) == (base/name).read_bytes()
print(out.name,out.stat().st_size,"bytes, ZIP OK")
