"""Verify Stage 5A outcomes and produce its synthesis gate from actual runs."""
from collections import Counter
import csv
import json
from pathlib import Path
import re
import subprocess
import sys

root = Path.cwd()
build = root / "build/stage5"
reports = root / "reports/stage5"


def read(path):
    data = path.read_bytes()
    return data.decode("utf-16" if data.startswith(b"\xff\xfe") else "utf-8-sig")


def run_from(log):
    return Path(json.loads(read(build / log).splitlines()[-1])["run"])


runs = {suite: run_from(f"retry-{suite}.log") for suite in ("unit","legacy","original","enhanced")}
replay = run_from("functional-bin-replay-final.log")
subprocess.run([sys.executable, "-B", "scripts/check_stage5_functional_bins.py", runs["original"], replay,
                reports / "integrated_functional_bins.csv"], check=True)
injected = run_from("retry-injected.log")
assert json.loads(read(injected / "verdict.json"))["status"] == "FAIL"
assert "payload expected=01 observed=00" in read(injected / "smoke-1.log")
suites = {suite: json.loads(read(path / "verdict.json")) for suite,path in runs.items()}
assert all(case["status"]=="PASS" for suite in suites.values() for case in suite["tests"].values())
assert all(suite["status"]=="PASS" for suite in suites.values())
unit, legacy, original, enhanced = (suites[k]["tests"] for k in ("unit","legacy","original","enhanced"))
assert len(unit)==9 and sum(r["checks"] for r in unit.values())==3537
assert len(legacy)==3 and "negative-control failures=134 (sink_start events=134)" in read(runs["legacy"]/"legacy/negative-control.log")
assert len(original)==16 and sum(r["checks"] for r in original.values())==36518
assert sum(r["account"]["delivered"] for r in original.values())==3472
assert len(enhanced)==49 and not suites["enhanced"]["coverageRequested"]
rules, obligations = Counter(), Counter()
for name, case in enhanced.items():
    if name.split("/")[0] not in {"integrated","legacy","config_lock"} or name.endswith("negative-control"):
        continue
    log = read(runs["enhanced"] / f"{name}.log")
    for rule, hits, fails in re.findall(r"^RULE_REPORT,(R_[A-Z0-9_]+),\d+,(\d+),(\d+)\r?$",log,re.M):
        assert int(fails)==0
        rules[rule]+=int(hits)
    for key in ("created","completed","cancelled","expired","outstanding","failures"):
        obligations[key]+=case["assertion"][key]
assert len(rules)==28 and min(rules.values())>0
assert obligations["created"]==obligations["completed"]+obligations["cancelled"]
assert not any(obligations[k] for k in ("expired","outstanding","failures"))

def write(name, heading, rows):
    with (reports / name).open("w",newline="",encoding="utf-8") as f:
        writer=csv.writer(f)
        writer.writerow(heading)
        writer.writerows(rows)

write("pre_synthesis_assertion_activation.csv", ("Rule","Hits"), sorted(rules.items()))
write("pre_synthesis_regression_results.csv", ("Suite","Case","Status","Checks","Deliveries","Run"),
      ((suite,name,case["status"],case.get("checks",(case.get("functional") or {}).get("checks")),
        case.get("account",{}).get("delivered"),runs[suite].relative_to(root))
       for suite,result in suites.items() for name,case in result["tests"].items()))
gate=dict(status="PASS",unitChecks=3537,integratedChecks=36518,deliveries=3472,bins=1731,
          enhancedCases=49,completion=dict(obligations),runs={k:str(v.relative_to(root)) for k,v in runs.items()})
(reports/"pre_synthesis_gate.json").write_text(json.dumps(gate,indent=2)+"\n",encoding="utf-8")
print(json.dumps(gate))
