"""Run isolated report and netlist parser negative controls."""
from pathlib import Path
import subprocess
import sys

sys.path.insert(0,"scripts")
from check_stage6_implementation import gate, route_status, timing
from check_stage5_post_log import validate

run, smoke, scratch = map(Path,sys.argv[1:])
scratch.mkdir(exist_ok=False)
gate(run)
(scratch/"route_status.rpt").write_bytes((run/"route_status.rpt").read_bytes())
log=smoke.read_text()
validate(log,"smoke",1)
controls=(
 ("failed route status", lambda: route_status((run/"route_status.rpt").read_text().replace("fully routed nets","disconnected nets"))),
 ("malformed timing report", lambda: timing("Timing report without bridge clock row")),
 ("missing timing report", lambda: gate(scratch)),
 ("missing transaction", lambda: validate("\n".join(line for line in log.splitlines() if not line.startswith("TRANSACTION,")),"smoke",1)),
 ("malformed result", lambda: validate(log.replace("INTEGRATION_RESULT smoke","INTEGRATION_RESULT broken"),"smoke",1)),
 ("missing completion", lambda: validate(log.replace("$finish called","Removed marker"),"smoke",1)),
 ("timeout", lambda: validate(log.replace("EXIT_CODE=0","EXIT_CODE=TIMEOUT"),"smoke",1)),
)
for label, control in controls:
    try:
        control()
    except (ValueError,OSError):
        print("PASS rejected "+label)
    else:
        raise ValueError("Accepted invalid fixture "+label)
(scratch/"rtl_port_inventory.csv").write_bytes((run/"rtl_port_inventory.csv").read_bytes())
port_checker = [sys.executable,"-B","scripts/check_stage5_netlist_ports.py",str(scratch)]
for label in ("missing netlist","wrong top port inventory"):
    if label.startswith("wrong"):
        text=(run/"bridge_top_funcsim.v").read_text()
        start=text.index("\nmodule bridge_top\n")
        (scratch/"bridge_top_funcsim.v").write_text(text[:start]+text[start:].replace("input clk;","input wrong_clk;",1))
    result=subprocess.run(port_checker,capture_output=True,text=True)
    error = "FileNotFoundError" if label.startswith("missing") else "Functional netlist port mismatch"
    if result.returncode==0 or error not in result.stderr:
        raise ValueError("Wrong validator result for "+label)
    print("PASS rejected "+label)
