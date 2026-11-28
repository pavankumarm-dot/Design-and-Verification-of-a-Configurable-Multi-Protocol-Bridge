"""Hash Stage 6 retained artifacts without exporting native log data."""
import csv
import hashlib
from pathlib import Path

build = Path("build/stage6")
reports = Path("reports/stage6")
extensions = {".log",".rpt",".dcp",".v",".sdf",".wdb",".csv",".json",".jsonl",".cmd",".txt"}
paths = [p for p in reports.iterdir() if p.is_file() and p.name not in {"artifact_manifest.csv","final_git_status.txt"}]
paths += [p for p in build.rglob("*") if p.is_file() and p.suffix in extensions
          and all(not s.startswith(".") and s!="xsim.dir" for s in p.relative_to(build).parts)
          and "backup" not in p.name and "license" not in p.name.lower()]
with (reports/"artifact_manifest.csv").open("w",newline="") as stream:
    w=csv.writer(stream);w.writerow(("Path","Purpose","Bytes","SHA256","Tool","Generation","Retention"))
    for p in sorted(paths):
        public=p.parent==reports
        command="docs/implementation_workflow.md"
        if p.parent.name=="implementation":
            phase={"bridge_top_optimized.dcp":"place","bridge_top_placed.dcp":"place",
                   "bridge_top_routed.dcp":"route"}.get(p.name,"reports")
            command=f"scripts/run_stage6_implementation.ps1 {phase}"
        w.writerow((p.as_posix(),p.name,p.stat().st_size,hashlib.sha256(p.read_bytes()).hexdigest(),
                    "Vivado/XSim 2026.1 Build 6511674",command,"Git review" if public else "Ignored"))
