#!/usr/bin/env python3
"""Run the Horizon regression suites on a disposable Godot project/profile.

No source saves, imported assets, or settings are modified. Retained logs include
the engine version, import result, every suite's stdout and stderr, and report.json.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, asdict


@dataclass(frozen=True)
class Suite:
    name: str
    script: str
    marker: str
    primitives: bool = True


SUITES = (
    Suite("smoke", "scripts/core/smoke.gd", r"Failures:\s*0\s*$"),
    Suite("menu_preferences", "tests/qa/menu_preferences.gd", r"Menu preferences failures:\s*0"),
    Suite("expanded_content", "tests/qa/expanded_content.gd", r"Expanded content:.*failures:\s*0"),
    Suite("tower_paths", "tests/qa/tower_paths.gd", r"Tower paths:.*\b0 failures"),
    Suite("campaign", "tests/qa/campaign.gd", r"Campaign failures:\s*0"),
    Suite("visual_assets", "tests/qa/visual_assets.gd", r"Illustrations:.*failures:\s*0", False),
    Suite("eye_ui", "tests/qa/eye_ui.gd", r"Eye UI failures:\s*0"),
    Suite("voice_legacy", "tests/voice/run.gd", r"Voice failures:\s*0"),
    Suite("voice_free_speech", "tests/voice/free_speech.gd", r"Free speech checks:.*failures:\s*0"),
    Suite("voice_entry", "tests/voice/entry_smoke.gd", r"Voice entry smoke failures:\s*0"),
    Suite("voice_conversational", "tests/voice/conversational.gd", r"Conversational voice failures:\s*0"),
    Suite("audio_campaign", "tests/qa/audio_campaign.gd", r"PASS campaign audio:"),
    Suite("radio", "tests/qa/radio_test.gd", r"PASS radio"),
    Suite("score_preview", "tests/qa/score_preview.gd", r"PASS transition"),
    Suite("maintenance", "tests/qa/maintenance.gd", r"Maintenance failures:\s*0"),
    Suite("difficulty", "tests/qa/difficulty.gd", r"Difficulty.*(?:failures:\s*0|\b0 failures)"),
    Suite("difficulty_ui", "tests/qa/difficulty_ui.gd", r"Difficulty UI failures:\s*0"),
    Suite("audio_polish", "tests/qa/audio_polish.gd", r"PASS audio polish:"),
    Suite("lighting_cycle", "tests/qa/lighting_cycle.gd", r"Lighting cycle failures:\s*0", False),
    Suite("ui_presentation", "tests/qa/ui_presentation.gd", r"UI presentation:.*\b0 failures"),
    Suite("horizon_integration", "tests/qa/horizon_integration.gd", r"Horizon integration:.*failures:\s*0"),
    Suite("practice_hybrid", "tests/qa/practice_hybrid.gd", r"Practice hybrid:.*failures:\s*0"),
    Suite("board_projection", "tests/qa/board_projection.gd", r"Board projection checks:.*failures:\s*0", False),
    Suite("map_previews", "tests/qa/map_previews.gd", r"Map previews:.*failures:\s*0"),
    Suite("radio_presentation", "tests/qa/radio_presentation.gd", r"Radio presentation:.*failures:\s*0"),
    Suite("radio_presentation_audio", "tests/qa/radio_presentation_audio.gd", r"PASS radio presentation audio:"),
    Suite("first_run_feedback", "tests/qa/first_run_feedback.gd", r"First run feedback:.*failures:\s*0"),
    Suite("menu_layout", "tests/qa/menu_layout.gd", r"Menu layout:.*failures:\s*0"),
    Suite("voice_backend_selection", "tests/voice/backend_selection.gd", r"Optional backend failures:\s*0"),
    Suite("multiroute_grid", "tests/qa/multiroute_grid.gd", r"Multiroute \+ grid:.*failures:\s*0"),
    Suite("grid_view", "tests/qa/grid_view.gd", r"Grid view checks:.*failures:\s*0", False),
    Suite("voice_coordinates", "tests/voice/coordinates.gd", r"Coordinate.*(?:failures?:\s*0|0 failures)"),
    Suite("duel_view", "tests/qa/duel_view.gd", r"Duel view:.*failures:\s*0", False),
    Suite("local_coop", "tests/qa/local_coop.gd", r"Local co-op:.*failures:\s*0"),
    Suite("soundtrack_choices", "tests/qa/soundtrack_choices.gd", r"Soundtrack and all-mode intro:.*failures:\s*0"),
    Suite("coop_network", "tests/qa/coop_network.gd", r"LAN two ENet peers:.*failures:\s*0"),
    Suite("coop_remote_panel", "tests/qa/coop_remote_panel.gd", r"LAN remote panel:.*failures:\s*0"),
    Suite("lan_coop_integration", "tests/qa/lan_coop_integration.gd", r"LAN co-op integration:.*failures:\s*0"),
    Suite("sprint16_input", "tests/qa/sprint16_input.gd", r"Sprint 16 input-grid checks:.*failures:\s*0"),
    Suite("voice_constrained", "tests/voice/speech_fusion.gd", r"Constrained voice checks:.*failures:\s*0"),
    Suite("phone_http", "tests/qa/phone_http.gd", r"Phone HTTP co-op:.*failures:\s*0"),
    Suite("command_reference", "tests/qa/command_reference.gd", r"Command reference checks:.*failures:\s*0"),
    Suite("command_sheet", "tests/qa/command_sheet.gd", r"Command sheet:.*failures:\s*0"),
    Suite("voice_runtime_recovery", "tests/voice/runtime_recovery.gd", r"Local runtime recovery:.*0 failures"),
    Suite("voice_named_actions", "tests/voice/named_actions.gd", r"Named voice actions:.*0 failures"),
    Suite("enemy_preview", "tests/qa/enemy_preview.gd", r"Enemy scale and previews:.*failures:\s*0", False),
    Suite("local_duel", "tests/qa/local_duel.gd", r"Local head-to-head duel:.*failures:\s*0"),
    Suite("phone_duel_http", "tests/qa/phone_duel_http.gd", r"Phone duel HTTP:.*failures:\s*0"),
    Suite("sprint19_modes", "tests/qa/sprint19_modes.gd", r"Sprint19 mode isolation:.*failures:\s*0"),
    Suite("voice_natural_variants", "tests/voice/natural_variants.gd", r"Natural variants:.*\b0 failures"),
)

# Godot can terminate with code zero despite a script error. Treat a printed
# error/failed assertion or a missing completion marker as a failing suite.
# ANSI formatting is removed first for compatibility with several Godot builds.
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
ERROR = re.compile(r"(?mi)^\s*(?:SCRIPT ERROR:|ERROR:|FATAL ERROR:|Assertion failed|Parse Error:)")
FAIL_COUNT = re.compile(r"(?i)(?:failures?|errors?)[ \t]*:[ \t]*[1-9]\d*\b|\b[1-9]\d*[ \t]+failures?\b")


def isolated_env(path: Path) -> dict[str, str]:
    env = os.environ.copy()
    for name in ("data", "cache", "config", "home", "tmp"):
        (path / name).mkdir(parents=True, exist_ok=True)
    env.update({
        "XDG_DATA_HOME": str(path / "data"),
        "XDG_CACHE_HOME": str(path / "cache"),
        "XDG_CONFIG_HOME": str(path / "config"),
        "APPDATA": str(path / "data"),
        "LOCALAPPDATA": str(path / "cache"),
        "HOME": str(path / "home"),
        "USERPROFILE": str(path / "home"),
        "TMPDIR": str(path / "tmp"),
        "TMP": str(path / "tmp"),
        "TEMP": str(path / "tmp"),
    })
    return env


def run_job(cmd: list[str], cwd: Path, env: dict[str, str], timeout: float, log: Path,
            marker: str | None = None) -> dict:
    start = time.monotonic()
    code: int | None = None
    failure = ""
    with log.open("wb") as stream:
        try:
            proc = subprocess.run(cmd, cwd=cwd, env=env, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=timeout, check=False)
            code = proc.returncode
        except subprocess.TimeoutExpired:
            failure = f"timeout ({timeout:g}s)"
        except OSError as exc:
            failure = str(exc)
    output = ANSI.sub("", log.read_text(encoding="utf-8", errors="replace"))
    if not failure:
        if code != 0:
            failure = f"exit code {code}"
        elif ERROR.search(output):
            failure = "Godot error in log"
        elif FAIL_COUNT.search(output):
            failure = "nonzero failure count"
        elif marker is not None and not re.search(marker, output, re.MULTILINE):
            failure = "missing completion marker"
    return {"ok": not failure, "exit_code": code, "elapsed_s": round(time.monotonic()-start, 3),
            "reason": failure, "log": str(log)}


def copy_project(source: Path, destination: Path) -> None:
    def ignore(_dir: str, names: list[str]) -> list[str]:
        return [n for n in names if n in {".git", ".godot", "__pycache__", "transition.wav",
                                          ".DS_Store"} or n.endswith(".import") or n.startswith("data_")]
    shutil.copytree(source, destination, ignore=ignore)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"),
                        help="Godot executable or path (default: godot / GODOT)")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--out", type=Path, help="new/empty log directory outside the project")
    parser.add_argument("--suite", action="append", choices=[s.name for s in SUITES],
                        help="run a named suite; repeatable; default: all")
    parser.add_argument("--timeout", type=float, default=120.0, help="seconds per suite")
    parser.add_argument("--import-timeout", type=float, default=240.0)
    args = parser.parse_args()
    if args.timeout <= 0 or args.import_timeout <= 0:
        parser.error("timeouts must be positive")
    source = args.project.expanduser().resolve()
    if not (source / "project.godot").is_file():
        parser.error(f"not a Godot project: {source}")
    executable = shutil.which(os.path.expanduser(args.godot))
    if executable is None:
        parser.error(f"Godot executable not found: {args.godot}")
    executable = str(Path(executable).resolve())
    out = args.out.expanduser().resolve() if args.out else Path(tempfile.mkdtemp(prefix="horizon-qa-"))
    if out == source or source in out.parents:
        parser.error("--out must be outside the source project")
    if args.out and out.exists() and (not out.is_dir() or any(out.iterdir())):
        parser.error("--out must be an empty directory")
    out.mkdir(parents=True, exist_ok=True)
    selected = [s for s in SUITES if not args.suite or s.name in args.suite]
    print(f"QA logs: {out}", flush=True)

    report: dict = {"source": str(source), "godot": executable, "suites": {}}
    scratch = out / "project-copy"
    try:
        # Use a copy so reimport and the existing audio-preview test (which
        # records res://transition.wav) cannot modify the real checkout.
        copy_project(source, scratch)
        env = isolated_env(out / "profiles" / "import")
        version = run_job([executable, "--version"], scratch, env, 30, out / "godot-version.log")
        report["version"] = version
        import_result = run_job([executable, "--headless", "--path", str(scratch), "--editor",
                                 "--import", "--quit"], scratch, env, args.import_timeout, out / "import.log")
        report["import"] = import_result
        print(f"import: {'PASS' if import_result['ok'] else 'FAIL'} ({import_result['elapsed_s']:.1f}s)",
              flush=True)
        for suite in selected:
            if not import_result["ok"]:
                result = {"ok": False, "reason": "import failed", "elapsed_s": 0.0}
            elif not (scratch / suite.script).is_file():
                result = {"ok": False, "reason": "missing suite script", "elapsed_s": 0.0}
            else:
                cmd = [executable, "--headless", "--path", str(scratch), "--script",
                       "res://" + suite.script]
                if suite.primitives:
                    cmd += ["--", "--primitives"]
                env = isolated_env(out / "profiles" / suite.name)
                result = run_job(cmd, scratch, env, args.timeout, out / f"{suite.name}.log", suite.marker)
            report["suites"][suite.name] = {**asdict(suite), **result}
            suffix = "" if result["ok"] else f": {result['reason']}"
            print(f"{suite.name}: {'PASS' if result['ok'] else 'FAIL'} ({result['elapsed_s']:.1f}s){suffix}",
                  flush=True)
    except OSError as exc:
        report["runner_error"] = str(exc)
        print(f"runner: FAIL: {exc}", file=sys.stderr, flush=True)
    finally:
        # Retain logs and per-suite profiles, not another full copy of assets.
        if scratch.exists():
            try:
                shutil.rmtree(scratch)
            except OSError as exc:
                # Preserve the report even if the OS still has an imported
                # resource open; the copy is separate from the real project.
                report["cleanup_warning"] = str(exc)
        report["passed"] = sum(bool(x["ok"]) for x in report["suites"].values())
        report["total"] = len(selected)
        report["ok"] = (report.get("version", {}).get("ok", False) and
                        report.get("import", {}).get("ok", False) and
                        report["passed"] == report["total"] and "runner_error" not in report)
        (out / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
    print(f"QA: {report['passed']}/{report['total']} suites passed; report: {out / 'report.json'}", flush=True)
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
