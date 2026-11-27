"""Compare the independently decoded Stage 5 RTL and functional netlist results."""
import csv
import json
from pathlib import Path
import sys

from check_stage5_post_log import tagged, validate

rtl, netlist, reports = map(Path, sys.argv[1:])
summary, transactions, status_rows, random_inputs = [], [], [], []
random_modes = set()
for case in ("smoke","exhaustive","matrix","burst","fifo","modes","arbitration","errors","reset","maximum","random"):
    for seed in ((1,7,42) if case=="random" else (1,)):
        name = f"{case}-{seed}.log"
        reference, actual = ((p / name).read_text() for p in (rtl,netlist))
        a,b = validate(reference,case,seed),validate(actual,case,seed)
        if a!=b:
            raise ValueError(f"Functional verdict differs for {name}")
        stimulus_a, stimulus_b = (tagged(log,"RANDOM_STIMULUS") for log in (reference,actual))
        if stimulus_a != stimulus_b:
            raise ValueError(f"Randomized stimulus differs for {name}")
        random_inputs.extend(stimulus_a)
        vin,vout = (tagged(log,"TRANSACTION") for log in (reference,actual))
        if len(vin)!=len(vout):
            raise ValueError(f"Decoded transaction count changed for {name}")
        status_a, status_b = (tagged(log,"PIN_STATUS") for log in (reference,actual))
        if status_a != status_b:
            raise ValueError(f"Status observations differ for {name}")
        status_rows.extend((case,seed,i,mask,expected,a_value,b_value)
                           for i,((mask,expected,a_value),(_,_,b_value)) in enumerate(zip(status_a,status_b),1))
        for source, destination in zip(vin,vout):
            if source[:10]+source[11:] != destination[:10]+destination[11:]:
                raise ValueError(f"External transaction differs for {name} ID {source[2]}")
            if case=="random":
                random_modes.add(int(source[3]))
            src,sink = (("UART","SPI"),("SPI","UART"),("UART","I2C"),("I2C","UART"),("SPI","I2C"),("I2C","SPI"))[int(source[3])]
            transactions.append(tuple(source)+(src,sink,destination[5],destination[10],"PASS"))
        summary.append(dict(a, Status="PASS"))
if random_modes!=set(range(6)):
    raise ValueError("Randomized suite did not exercise all six modes")


def write_csv(name, header, items):
    with (reports/name).open("w", newline="", encoding="utf-8") as f:
        w=csv.writer(f)
        w.writerow(header)
        w.writerows(items)


header=("Case","Seed","Transaction","Route","ExpectedPayload","RTLPayload","ExpectedOutcome","ActualOutcome",
        "LatencyNs","WireTimeNs","RTLEndTimeNs","UARTDivider","SPIDivider","I2CDivider","I2CAddress",
        "Source","Destination","NetlistPayload","NetlistEndTimeNs","Status")
write_csv("rtl_netlist_comparison.csv",header,transactions)
write_csv("post_synthesis_status_observations.csv",
          ("Case","Seed","Observation","Mask","Expected","RTL","Netlist"),status_rows)
write_csv("post_synthesis_random_stimulus.csv",
          ("Seed","Transaction","Route","Payload","UARTDivider","SPIDivider","I2CDivider","Format",
           "Address","PhaseNs","PeriodNs","StartTimeNs"),random_inputs)
write_csv("post_synthesis_test_results.csv",summary[0].keys(),(r.values() for r in summary))
write_csv("post_synthesis_boundary_results.csv",summary[0].keys(),
          (r.values() for r in summary if r["case"] not in {"random","exhaustive"}))
for case in ("exhaustive","random"):
    write_csv(f"post_synthesis_{case}_results.csv",header,(r for r in transactions if r[0]==case))
print(json.dumps({"cases":len(summary),"transactions":len(transactions),
                  "exhaustive":sum(r[0]=="exhaustive" for r in transactions),
                  "random":sum(r[0]=="random" for r in transactions)}))
