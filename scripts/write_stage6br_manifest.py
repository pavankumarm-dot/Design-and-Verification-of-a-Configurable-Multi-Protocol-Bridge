"""Hash retained reports and the backing stage tool artifacts."""
import csv
import hashlib
import os
from pathlib import Path
import subprocess

ROOT = Path.cwd()
BUILD = ROOT / "build/stage6br"
REPORTS = ROOT / "reports/stage6br"
TOOL = "Vivado/XSim 2026.1 Build 6511674"
GIT = os.environ.get("BRIDGE_GIT") or "C:/Program Files/Git/cmd/git.exe"


def main():
    tracked = subprocess.run([GIT, "ls-files", "-m", "-o", "--exclude-standard"],
                             check=True, capture_output=True, text=True).stdout.splitlines()
    files = []
    for name in tracked:
        path = ROOT / name
        if path.is_file() and path.name != "artifact_manifest.csv":
            files.append((path, "Stage 6B-R source, workflow or report", "Retain"))
    supported = {".dcp", ".sdf", ".v", ".wdb", ".cmd", ".log", ".csv", ".rpt", ".json", ".jsonl"}
    for directory, folders, names in os.walk(BUILD):
        folders[:] = [folder for folder in folders if folder not in {"xsim.dir", ".Xil", "xsim.codeCov", "xsim.covdb"}]
        for name in names:
            path = Path(directory) / name
            if path.suffix.lower() in supported and name.startswith(("bridge_top", "phase-", "smoke-", "active-reset",
                    "annotate", "synth", "route", "place", "optimized", "downstream", "external_reset", "reset_",
                    "validate", "tool_phases", "unit-", "integrated", "verdict", "drc", "cdc", "methodology",
                    "reports", "max-", "min-", "aggregation", "netlist", "bench", "compile", "elaborate",
                    "mapped-", "external_", "unconstrained", "routed_", "comparison", "random-", "maximum-",
                    "invalid-", "sdf-", "tool-timeout", "valid-annotation")):
                files.append((path, "Stage 6B-R generated evidence", "Ignored"))
    fields = ("RelativePath", "Purpose", "Bytes", "SHA256", "ToolVersion", "GenerationCommand", "GitRetention")
    with (REPORTS / "artifact_manifest.csv").open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(fields)
        for path, purpose, retention in sorted(set(files)):
            command = path.with_suffix(".cmd") if path.suffix == ".log" else None
            if command and command.exists():
                generation = command.relative_to(ROOT).as_posix()
            elif path.suffix in {".dcp", ".v", ".sdf", ".rpt"}:
                generation = "scripts/run_stage6br.cmd implementation"
            elif path.suffix == ".wdb":
                generation = "scripts/run_stage6br_original_smoke.ps1 or scripts/run_stage6br_pin_tests.ps1"
            else:
                generation = "docs/reset_hardening_workflow.md"
            data = path.read_bytes()
            writer.writerow((path.relative_to(ROOT).as_posix(), purpose, len(data), hashlib.sha256(data).hexdigest(),
                             TOOL, generation, retention))


if __name__ == "__main__":
    main()
