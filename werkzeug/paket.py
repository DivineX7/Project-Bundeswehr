"""Package only runtime assets, with a byte-for-byte readback."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import json

base = Path(__file__).resolve().parents[1]
manifest = json.loads((base/"mod.json").read_text(encoding="utf-8"))
names = ["mod.json", manifest["entry"], "balance.gd", "display.gd", "Marder-Icon.png", "Marder-Mark.png", "Leopard-Icon.png", "Marder.glb", "Leerlauf.wav", "Motor.wav", "Ketten.wav", "sounds/MILAN-C.wav", "sounds/Rampe-B-Oeffnen.wav", "sounds/Rampe-B-Schliessen.wav", "README.md"]
names += [f"sounds/{weapon}-B-{i}.wav" for weapon,count in [("20mm",5),("MG3",8)] for i in range(1,count+1)]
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
