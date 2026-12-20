"""Run the offline UI regression suite before packaging the mod."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

TOOLS = Path(__file__).resolve().parent
CASES = {
    "icon_test.gd": "ICON_TEST_DONE failures=0",
    "rts_cards_test.gd": "PASS 6 scripts",
    "infanterietest.gd": "INFANTERIE_OK",
    "tornado_test.gd": "TORNADO SHOP OK",
}


def run():
    godot = os.getenv("GODOT") or shutil.which("godot4") or shutil.which("godot")
    if not godot:
        raise SystemExit("Set GODOT to a Godot 4 console executable to check unit icons.")
    failed = []
    env = os.environ.copy()
    fixtures = TOOLS.parent.parent / "Bundeswehr-Sandbox-Test"
    if (fixtures / "RIFLEMAN.png").is_file():
        env.setdefault("BW_CARD_FIXTURES", str(fixtures))
    with tempfile.TemporaryDirectory() as tmp:
        for script, marker in CASES.items():
            result = subprocess.run(
                [godot, "--headless", "--log-file", str(Path(tmp) / (script + ".log")),
                 "--path", str(TOOLS), "--script", "res://" + script, "--", str(TOOLS.parent)],
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90, env=env,
                encoding="utf-8", errors="replace", check=False,
            )
            print(script, result.stdout, flush=True)
            if result.returncode or marker not in result.stdout.splitlines() or "ERROR:" in result.stdout:
                failed.append(script)
    if failed:
        raise SystemExit("Icon checks failed: " + ", ".join(failed))


if __name__ == "__main__":
    run()
