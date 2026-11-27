"""Compare functional netlist ports with Vivado's elaborated RTL bit inventory."""
import csv
from pathlib import Path
import re
import sys

run = Path(sys.argv[1])
with (run / "rtl_port_inventory.csv").open(newline="") as file:
    rtl = {row["Port"]:{"IN":"input","OUT":"output","INOUT":"inout"}[row["Direction"]] for row in csv.DictReader(file)}
text = (run / "bridge_top_funcsim.v").read_text()
top = re.search(r"(?ms)^module\s+bridge_top\b(.*?)^endmodule\b", text)
if top is None:
    raise ValueError("Missing bridge_top netlist module")
ports = {}
for kind, high, low, name in re.findall(
        r"(?m)^\s*(input|output|inout)\s+(?:\[(\d+)\s*:\s*(\d+)\]\s*)?(\w+)\s*;", top[1]):
    if high:
        ports.update((f"{name}[{bit}]",kind) for bit in range(min(int(high),int(low)),max(int(high),int(low))+1))
    else:
        ports[name]=kind
if ports != rtl:
    raise ValueError(f"Functional netlist port mismatch: {sorted(ports.items() ^ rtl.items())}")
print(f"Matched {len(ports)} elaborated port bits")
