"""Revalidate both preserved Stage 5 designs against the newly routed run."""
import csv
import json
from pathlib import Path
import subprocess
import sys

routed, scratch, out = map(Path, sys.argv[1:])
stage5 = json.loads(Path("reports/stage5/regression_verdict.json").read_text(encoding="utf-8-sig"))
results = stage5["postSynthesis"]
scratch.mkdir(parents=True, exist_ok=False)
pairs = {}
for key in ("rtl","netlist"):
    pair = scratch/key
    pair.mkdir()
    subprocess.run([sys.executable, "-B","scripts/compare_stage5_post_results.py",
                    results[key],routed,pair],check=True)
    with (pair/"rtl_netlist_comparison.csv").open(newline="") as f:
        pairs[key] = list(csv.DictReader(f))
a,b = pairs["rtl"],pairs["netlist"]
if len(a)!=2853 or len(b)!=2853:
    raise ValueError("Unexpected comparison count")
columns = list(a[0])+["SynthesizedPayload","SynthesizedEndTimeNs"]
with (out/"rtl_synth_routed_comparison.csv").open("w",newline="") as f:
    w=csv.DictWriter(f,columns)
    w.writeheader()
    for rtl,synth in zip(a,b):
        for key in columns[:-2]:
            if key not in {"RTLEndTimeNs","RTLPayload"} and rtl[key]!=synth[key]:
                raise ValueError(f"Paired record mismatch on {key}")
        w.writerow(dict(rtl,SynthesizedPayload=synth["RTLPayload"],SynthesizedEndTimeNs=synth["RTLEndTimeNs"]))
for label in ("test","exhaustive","random","boundary"):
    data=(scratch/"rtl"/f"post_synthesis_{label}_results.csv").read_bytes()
    (out/f"post_implementation_{label}_results.csv").write_bytes(data)
print("THREE_WAY_PASS 2853")
