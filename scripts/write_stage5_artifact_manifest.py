"""Inventory public summaries and ignored Stage 5 evidence without reading log contents."""
import csv
import hashlib
from pathlib import Path

base = Path("build/stage5")
public = Path("reports/stage5")

def hash_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024**2), b""):
            digest.update(block)
    return digest.hexdigest()

types = {".dcp":"synthesized checkpoint", ".v":"functional netlist", ".wdb":"simulation waveform database",
         ".rpt":"native design report", ".cmd":"exact invocation", ".log":"tool or wrapper log",
         ".json":"machine-readable run verdict", ".jsonl":"validated scenario results",
         ".csv":"measured inventory", ".txt":"diagnostic evidence", ".tcl":"reproduction script"}
paths = [p for p in public.iterdir() if p.is_file() and p.name not in {"artifact_manifest.csv","final_git_status.txt"}]
paths.extend(p for p in base.rglob("*") if p.is_file() and p.suffix in types
             and all(not part.startswith(".") and part!="xsim.dir" for part in p.relative_to(base).parts)
             and not "backup" in p.name and not "license" in p.name.lower())
with (public/"artifact_manifest.csv").open("w",newline="",encoding="utf-8") as file:
    w=csv.writer(file)
    w.writerow(("Path","Purpose","Bytes","SHA256","Generation","ToolVersion","GitDisposition"))
    for p in sorted(paths):
        compact = p.parent == public
        if compact:
            command = "docs/synthesis_workflow.md"
        elif p.relative_to(base).parts[0].startswith("synthesis-"):
            launchers = {".dcp":"synth.cmd",".v":"reports-retry.cmd"}
            command = (p.parent/launchers.get(p.suffix,"reports-retry.cmd")).as_posix()
        elif p.relative_to(base).parts[0].startswith(("post-RTL-","post-Netlist-","negative-")):
            command = "scripts/run_stage5_post_simulation.ps1 or scripts/test_stage5_post_runner.ps1"
        else:
            command = "scripts/run_stage5_pre_synthesis.cmd; individual tool .cmd beside log"
        w.writerow((p.as_posix(),types.get(p.suffix,"stage report"),p.stat().st_size,hash_file(p),
                    command,"Vivado/XSim 2026.1 SW Build 6511674","Git review" if compact else "Ignored"))
