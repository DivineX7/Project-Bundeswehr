"""Run the current checkout, never the installed Bundeswehr mod."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent
RESULTS = ROOT / "Spieltest" / "results"
LOGS = RESULTS / datetime.now().strftime("%Y%m%d-%H%M%S-%f")
quiet = False
# A process exit of zero alone is not proof: several probes return early.
LOCAL = {
    "pruefen": ("GODOT_CHECK=true", "marder_test/Marder.glb"),
    "modtest": ("MARDER_MOD_TEST_OK", "marder_test"),
    "marder_lod_test": ("MARDER_LOD_WRECK_OK", "."),
    "gepard_test": ("GEPARD OK", "marder_test"),
    "koax_test": ("MARDER_COAX_TEST_OK", "marder_test"),
    "uitest": ("MARDER_UI_BALANCE_OK", "marder_test"),
    "fuchstest": ("FUCHS_OK", "fuchs"),
    "tigertest": ("TIGER TEST OK", "tiger"),
    "infanterietest": ("INFANTERIE_OK", ""),
    "reservetest": ("RESERVEN_OK", ""),
    "nh90test": ("NH90_OK", ""),
    "patriatest": ("PATRIA_MOD_OK", ""),
    "pzh2000_test": ("PZH_OK", ""),
    "rts_cards_test": ("PASS 6 scripts", ""),
    "tornado_test": ("TORNADO SHOP OK", ""),
    "registry_test": ("REGISTRY_OK", ""),
    "wiesel_network_test": ("WIESEL_NETWORK_OK", ""),
    "wiesel_hud_test": ("WIESEL_HUD_OK", ""),
    "icon_test": ("ICON_TEST_DONE failures=0", ""),
}

LEGACY = {
    "sandbox_save": ("--bw-save-test", "SAVE_ROUNDTRIP_OK"),
    "dingotest": ("--bw-dingo-test", "DINGO_OK"),
    "wiesel_sandbox_test": ("--bw-sandbox-test", "SANDBOX true"),
    "wiesel_native_test": ("--bw-wiesel-test", "WIESEL_NATIVE_OK"),
    "wiesel_card_test": ("--bw-check", "WIESEL_CARD_OK"),
    "zetrostest": ("--zetros-test", "TEST_DONE"),
}
FACTION = {
    "fraktion_jaeger_test": ("--bw-check", "JAEGER_OK"),
    "fraktion_jaeger_mp_test": ("--bw-check", "TEST"),
    "fraktion_panzergrenadiere_test": ("--bw-check", "PG_OK"),
    "fraktion_panzergrenadiere_mp_test": ("--bw-check", "PG MP"),
    "fraktion_sicherung_test": ("--bw-check", "GUARD_OK"),
    "fraktion_infanterie_test": ("--bw-check", "BW_INFANTRY_OK"),
    "fraktion_leopard_test": ("--bw-check", "LEOPARD_MG3_OK"),
    "fraktion_direct_fire_mp_test": ("--bw-check", "FIRE"),
    "fraktion_marder_test": ("--bw-check", "MARDER checks complete, failures 0"),
    "fraktion_patria_test": ("--bw-check", "PAT checks complete, failures 0"),
    "fraktion_mars_test": ("--bw-check", "MARS checks complete, failures 0"),
    "fraktion_wiesel_queue_test": ("--bw-check", "WIESEL QUEUE PASS"),
    "fraktion_wiesel_hud_test": ("--bw-check", "WIESEL_FACTION_HUD_OK"),
    "fraktion_wiesel_mp_test": ("--bw-check", "TEST"),
    "fraktion_kaserne_test": ("--bw-check", "BARRACKS_OK"),
    "fraktion_sandbox_test": ("--bw-check", "SANDBOX true"),
    "fraktion_kaserne_mp_test": ("--bw-check", "TEST"),
    "fraktion_sandbox_mp_test": ("--bw-check", "TEST"),
    "fraktion_pzh_test": ("--bw-check", "PZH FACTION PASS"),
    "fraktion_pzh_mp_test": ("--bw-check", "PZH_MP"),
}
GAME = {**LEGACY, **FACTION}
# Each module with definition() must declare coverage in all four modes.
VEHICLES = {
    "bw_wiesel_mk20": dict(native="wiesel_native_test", rts="wiesel_card_test",
                           sandbox="wiesel_sandbox_test", save="sandbox_save"),
    "bw_wiesel_tow": dict(native="wiesel_native_test", rts="wiesel_card_test",
                          sandbox="wiesel_sandbox_test", save="sandbox_save")
}
results = {}


def coverage():
    infantry = ROOT / "bw_fraktion" / "components" / "infanterie"
    registry = (infantry / "gruppen.gd").read_text(encoding="utf8")
    for path in infantry.glob("*.gd"):
        source = path.read_text(encoding="utf8")
        if re.search(r"^const ROSTER\s*=", source, re.M) and f'"{path.name}"' not in registry:
            report(path.name, "FAIL", "unregistered infantry squad")
    found = set()
    for path in (ROOT / "units").rglob("*.gd"):
        source = path.read_text(encoding="utf8")
        if not re.search(r"^func definition\(", source, re.M):
            continue
        match = re.search(r'"id"\s*:\s*"([^"]+)"', source)
        if not match or match[1] in found:
            report(path.name, "FAIL", "missing or duplicate vehicle id")
            continue
        found.add(match[1])
    for key in sorted(found | VEHICLES.keys()):
        cases = VEHICLES.get(key, {})
        missing = [mode for mode in ("native", "rts", "sandbox", "save")
                   if cases.get(mode) not in GAME]
        if key not in found or missing:
            report(key, "FAIL", "missing tests: " + ", ".join(missing) if missing else "missing definition")
        else:
            report(key, "PASS", "test mapping")


def report(name, status, reason=""):
    results[name] = dict(status=status, reason=reason)
    if not quiet or status != "PASS":
        print(status, name, reason, flush=True)


def execute(name, command, folder, marker, timeout, profile):
    log = LOGS / (name + ".log")
    log.write_text("", encoding="utf8")
    env = dict(os.environ, APPDATA=str(profile / "roaming"), LOCALAPPDATA=str(profile / "local"))
    for key in ("APPDATA", "LOCALAPPDATA"):
        Path(env[key]).mkdir(parents=True, exist_ok=True)
    if not quiet:
        print("RUN", name, flush=True)
    try:
        with (LOGS / (name + ".console.log")).open("wb") as out:
            run = subprocess.run([command[0], "--headless", "--log-file", log, *command[1:]],
                cwd=folder, env=env, stdout=out, stderr=subprocess.STDOUT, timeout=timeout,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except subprocess.TimeoutExpired:
        evaluate(name, marker, log.read_text(encoding="utf8", errors="replace"), -1)
        results[name]["timeout_seconds"] = timeout
        if results[name]["reason"] == "exit -1":
            results[name]["reason"] = f"timeout after {timeout}s"
        return
    except OSError as exc:
        report(name, "FAIL", str(exc))
        return
    evaluate(name, marker, log.read_text(encoding="utf8", errors="replace"), run.returncode)


def run_pair_once(name, stage, command, profile_root):
    # Keep both processes on the same staged code until both have exited.
    # Each role gets its own profile, engine log and pass criterion.
    ready = stage / "bw-host-ready"
    ready.unlink(missing_ok=True)
    shutil.copyfile(TOOLS / "mp_pair.gd", stage / "mods/bw_probe/mp_pair.gd")
    with ThreadPoolExecutor(max_workers=2) as pair:
        jobs = []
        for role in ("host", "client"):
            key = name + "." + role
            if role == "client":
                while not ready.exists() and not jobs[0].done():
                    time.sleep(0.25)
                if not ready.exists():
                    report(key, "FAIL", "host exited before accepting a connection")
                    break
            marker = f"{GAME[name][1]} {role.upper()} PASS"
            jobs.append(pair.submit(execute, key, [*command, "--bw-" + role], stage,
                                    marker, 840, profile_root / key))
        for job in jobs:
            job.result()


def role_keys(name):
    if name.endswith("_mp_test"):
        return [name + ".host", name + ".client"]
    return [name]


def passed(row):
    return row.get("status") == "PASS" and row.get("exit_code") == 0


class PushChecks:
    """Only the Git hook supplies a checkpoint for a specific outgoing commit."""

    def __init__(self, path, cases=None):
        self.path = path
        self.rows = {}
        if path and path.exists():
            data = json.loads(path.read_text(encoding="utf-8"))
            if data["commit"] != path.stem or not isinstance(data["rows"], dict):
                raise ValueError(f"Invalid push checkpoint: {path}")
            known = {key for name in (*LOCAL, *GAME) for key in role_keys(name)}
            if not data["rows"].keys() <= known:
                raise ValueError(f"Unknown tests in push checkpoint: {path}")
            self.rows = data["rows"]
            # Keep release progress on disk, but only report the requested suite.
            results.update({key: row for key, row in self.rows.items()
                            if cases is None or key.partition(".")[0] in cases})

    def save(self):
        tmp = self.path.with_suffix(".tmp")
        data = {"commit": self.path.stem, "rows": self.rows}
        tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
        tmp.replace(self.path)

    def pending(self, name):
        rows = [self.rows.get(key, {}) for key in role_keys(name)]
        if all(map(passed, rows)):
            return False
        if any(row.get("attempts", 0) >= 2 for row in rows):
            print("BLOCKED", name, "retry already used for this commit", flush=True)
            return False
        return True

    def run(self, name, stage, command, folder, marker, timeout):
        keys = role_keys(name)
        previous = max(self.rows.get(key, {}).get("attempts", 0) for key in keys)
        limit = 2 if self.path else 1
        for attempt in range(previous + 1, limit + 1):
            profile = stage
            if attempt == 2:
                print("RETRY", name, flush=True)
                profile = stage / "retry"
                for key in keys:
                    for suffix in (".log", ".console.log"):
                        log = LOGS / (key + suffix)
                        if log.exists():
                            first = LOGS / "first-attempt"
                            first.mkdir(exist_ok=True)
                            log.rename(first / log.name)
            for key in keys:
                results.pop(key, None)
                self.rows[key] = dict(status="FAIL", reason="interrupted", attempts=attempt)
            if self.path:
                # Reserve the attempt before starting, even if Git is interrupted.
                self.save()
            if len(keys) == 2:
                run_pair_once(name, stage, command, profile)
            else:
                execute(name, command, folder, marker, timeout, profile / name)
            for key in keys:
                row = results.setdefault(key, dict(status="FAIL", reason="missing result"))
                row.update(attempts=attempt, log_dir=str(LOGS))
                self.rows[key] = row
            if self.path:
                self.save()
            if all(passed(results[key]) for key in keys):
                break


DUMMY_INIT = ('ERROR: Parameter "t" is null.\n'
              '   at: texture_2d_initialize (./servers/rendering/dummy/storage/texture_storage.h:85)\n')
ERROR = re.compile(r"(?m)^(?:SCRIPT ERROR:|ERROR:|.*\[ERROR\]|\[saves\] the load refused).*")


def evaluate(name, marker, text, exit_code):
    # Defilade's headless menu sometimes frees a dummy texture before SE starts.
    boot, sep, body = text.partition("[boot] tester menu up")
    if sep and name.partition(".")[0] in GAME:
        boot = boot.replace(DUMMY_INIT, '')
        boot = boot.replace('ERROR: Parameter "texture" is null.\n'
                            '   at: texture_free (./servers/rendering/dummy/storage/texture_storage.h:78)\n', '')
        text = boot + sep + body
    error = ERROR.search(text)
    reason = error[0] if error else (f"exit {exit_code}" if exit_code else "")
    if name == "sandbox_save" and "[saves] the load refused" in text:
        reason = next(line for line in text.splitlines() if "[saves] the load refused" in line)
    if not reason and marker not in text:
        reason = "missing " + marker
    if name == "wiesel_native_test" and not reason:
        ids = re.search(r"(?m)^BW_REGISTRY (.+)$", text)
        try:
            actual = set(json.loads(ids[1])) if ids else set()
        except (ValueError, TypeError):
            actual = set()
        if actual != set(VEHICLES):
            reason = "runtime registry differs from test mapping"
    report(name, "FAIL" if reason else "PASS", reason)
    results[name]["exit_code"] = exit_code
    version = re.search(r"(?m)^\[version\] (.+)$", text)
    if version:
        results[name]["game"] = version[1]


def prepare(game, stage):
    needed = sum((game / name).stat().st_size for name in ("Defilade.pck", "Defilade.exe"))
    needed += sum(p.stat().st_size for part in ROOT.glob("*/quelle.json")
                  for p in part.parent.rglob("*") if p.is_file())
    if shutil.disk_usage(stage).free < needed + 10 * 1024**3:
        raise OSError("Insufficient space for isolated game plus 10 GiB reserve. Use --scratch on another drive.")
    for name in ("Defilade.exe", "Defilade.pck", "crashpad_wer.dll", "steam_api64.dll",
                 "libgodotsteam.windows.template_release.x86_64.dll", "libsentry.windows.release.x86_64.dll"):
        shutil.copyfile(game / name, stage / name)
    mods = stage / "mods"
    shutil.copytree(game / "mods/DefiladeSE", mods / "DefiladeSE", ignore=shutil.ignore_patterns("*.log"))
    probe = mods / "bw_probe"
    probe.mkdir()
    (probe / "mod.json").write_text(json.dumps(dict(id="bw_probe", name="BW Probe",
        version="0.1.0", entry="main.gd", priority=900)), encoding="utf8")
    return probe


def install_legacy(mods):
    dest = mods / "bundeswehr"
    dest.mkdir()
    for name in ("main.gd", "mod.json"):
        shutil.copyfile(ROOT / name, dest / name)
    for part in ROOT.glob("*/quelle.json"):
        shutil.copytree(part.parent, dest / part.parent.name)


def suite_status(release):
    # A multiplayer pair counts as one case and must pass on both sides.
    cases = [*LOCAL, *GAME] if release else list(LOCAL)
    total_passed = 0
    for name in cases:
        keys = role_keys(name)
        for key in keys:
            if key not in results:
                report(key, "FAIL", "missing result")
        if all(passed(results[key]) for key in keys):
            total_passed += 1
    minimum = 45 if release else 19
    if len(cases) < minimum:
        report("suite", "FAIL", f"expected at least {minimum} tests")
    # Include discovery and registry errors, without counting them as tests.
    failed = total_passed != len(cases) or any(row["status"] != "PASS" for row in results.values())
    print(f"{total_passed}/{len(cases)} tests passed" + (f" | FAILED | {LOGS}" if failed else ""))
    return int(failed)


def main():
    global LOGS, quiet
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--game", type=Path, default=ROOT.parent)
    parser.add_argument("--scratch", type=Path, default=RESULTS)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--quick", action="store_true", help="run only local Godot tests (default)")
    mode.add_argument("--release", action="store_true", help="include Defilade and multiplayer tests")
    parser.add_argument("--pre-push", type=Path, metavar="RESULTS",
                        help="require every test in the selected suite and print failures and totals")
    parser.add_argument("--checkpoint", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--only", nargs="+", choices=[*LOCAL, *GAME])
    args = parser.parse_args()
    if bool(args.checkpoint) != bool(args.pre_push):
        parser.error("--checkpoint and --pre-push must be used together")
    if args.pre_push:
        if args.only:
            parser.error("--pre-push requires all tests in the selected suite")
        quiet = True
        LOGS = args.pre_push.resolve()
    if not args.release and args.only and GAME.keys() & set(args.only):
        parser.error("Defilade tests require --release")
    LOGS.mkdir(parents=True)
    if not quiet:
        print("Logs:", LOGS, flush=True)
    coverage()
    for path in TOOLS.glob("*test*.gd"):
        if path.stem not in LOCAL and path.stem not in GAME and path.stem != "test_gunfire":
            report(path.stem, "FAIL", "unregistered test")
    if not args.scratch.is_dir():
        parser.error("--scratch must point to an existing directory")
    cases = args.only or ([*LOCAL, *GAME] if args.release else list(LOCAL))
    checks = PushChecks(args.checkpoint, cases)
    pending = {name for name in cases if checks.pending(name)}
    if checks.rows:
        reused = sum(all(passed(checks.rows.get(key, {})) for key in role_keys(name))
                     for name in cases)
        print(f"Reusing {reused} passed tests for this commit", flush=True)
    with tempfile.TemporaryDirectory(prefix="bw-test-", dir=args.scratch.resolve()) as tmp:
        stage = Path(tmp)
        for name, (marker, arg) in LOCAL.items():
            if name not in pending:
                continue
            command = [args.godot, "--path", TOOLS, "--script", name+".gd", "--", ROOT / arg]
            checks.run(name, stage, command, TOOLS, marker, 75)
        if GAME.keys() & pending:
            try:
                probe = prepare(args.game.resolve(), stage)
                for suite in (LEGACY, FACTION):
                    if not suite.keys() & pending:
                        continue
                    if suite is LEGACY:
                        install_legacy(probe.parent)
                    else:
                        shutil.copytree(ROOT / "bw_fraktion", probe.parent / "bw_fraktion")
                    for name, (flag, marker) in suite.items():
                        if name not in pending:
                            continue
                        script = "wiesel_sandbox_test" if name == "sandbox_save" else name
                        shutil.copyfile(TOOLS / (script + ".gd"), probe / "main.gd")
                        # The separate render thread can free a dummy texture
                        # before initialization while the match is loading.
                        command = [stage / "Defilade.exe", "--render-thread", "safe", "--audio-driver", "Dummy",
                                   "--max-fps", "40", "--", flag]
                        checks.run(name, stage, command, stage, marker, 480)
                    if suite is LEGACY:
                        (probe.parent / "bundeswehr").rename(stage / "bundeswehr")
            except OSError as exc:
                report("Defilade", "FAIL", str(exc))
                for name in (GAME.keys() & pending) - results.keys():
                    report(name, "SKIP", "setup failed")
    status = suite_status(args.release) if not args.only else None
    (LOGS / "summary.json").write_text(json.dumps(results, indent=2), encoding="utf8")
    if status is not None:
        return status
    print(" ".join(f"{key}={sum(v['status']==key for v in results.values())}" for key in ("PASS","FAIL","SKIP")), LOGS)
    return int(any(v["status"] == "FAIL" for v in results.values()))

if __name__ == "__main__":
    raise SystemExit(main())
