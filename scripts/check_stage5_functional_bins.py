"""Measure mandatory Stage 3 functional bins from validated Stage 5 logs."""
import csv
import json
from pathlib import Path
import sys

run, replay, out = map(Path, sys.argv[1:])


def verdict(path):
    raw = path.read_bytes()
    result = json.loads(raw.decode("utf-16" if raw.startswith(b"\xff\xfe") else "utf-8-sig"))
    if result["status"] != "PASS":
        raise ValueError(f"Failed verdict: {path}")
    return result["tests"]


def rows(case, tag, directory=run):
    return [line.split(",")[1:] for line in (directory / f"{case}-1.log").read_text().splitlines()
            if line.startswith(tag + ",")]


current = verdict(run / "verdict.json")
if current != verdict(Path("reports/stage3/regression_verdict.json")):
    raise ValueError("Integrated accounting or checks differ from committed historical case records")
observation_cases = verdict(replay / "verdict.json")
if set(observation_cases) != {f"{case}-1" for case in ("fifo","arbitration","errors","reset")}:
    raise ValueError("Incorrect observation replay inventory")
for case, result in observation_cases.items():
    if result != current[case]:
        raise ValueError(f"Observation replay changed case {case}")

reports = []


def measure(group, expected, observed, evidence):
    hits = set(observed)
    reports.extend((group, ":".join(map(str, key)), "HIT" if key in hits else "MISS", evidence)
                   for key in sorted(expected))


modes = range(6)
exhaustive = rows("exhaustive", "MODE_RESULT")
measure("valid route", {(m,) for m in modes}, {(int(r[0]),) for r in exhaustive if int(r[1])==256}, "exhaustive MODE_RESULT")
measure("route x byte", {(m,b) for m in modes for b in range(256)},
        {(int(r[0]),b) for r in exhaustive for b in range(256) if int(r[6],16) & (1<<b)}, "exhaustive MODE_RESULT")
matrix = [(int(m),int(f),int(b),int(s),int(i),int(a,16)) for m,f,b,s,i,a,_ in rows("matrix","MATRIX")]
measure("SPI mode x route", {(m,f) for m in (0,1,4,5) for f in range(4)},
        {(m,f) for m,f,*_ in matrix}, "matrix MATRIX")
measure("I2C address x route", {(m,a) for m in (2,3,4,5) for a in (8,33,66,85,119)},
        {(m,a) for m,_,_,_,_,a in matrix}, "matrix MATRIX")
divider = {(4,4,4):"min", (16,8,8):"default", (31,13,19):"intermediate"}
maximum = rows("maximum","TRANSACTION")
measure("divider class x route", {(m,d) for m in modes for d in (*divider.values(),"max")},
        {(m,divider[b,s,i]) for m,_,b,s,i,_ in matrix} |
        {(int(r[3]),"max") for r in maximum if "65535" in r[11:14]}, "matrix MATRIX; maximum TRANSACTION")
trans = rows("modes","TRANSITION")
for kind, keys in (("valid",{(m,n) for m in modes for n in modes if m!=n}),
                   ("invalid",{(m,n) for m in range(8) for n in range(8) if m!=n and max(m,n)>=6})):
    measure(kind+" ordered transitions", keys, {(int(m),int(n)) for m,n,k in trans if k==kind}, "modes TRANSITION")
measure("burst length x route", {(m,n) for m in modes for n in (1,2,4,8,9,16,32)},
        {(int(r[0]),int(r[1])) for r in rows("burst","BURST")}, "burst BURST")
occ = int(rows("fifo","OCCUPANCY")[0][0],16)
measure("FIFO occupancy", {(i,) for i in range(9)}, {(i,) for i in range(9) if occ & (1<<i)}, "fifo OCCUPANCY")
measure("FIFO simultaneous read/write", {("full",),("partial",)},
        {(k,) for k,n in zip(("full","partial"),rows("fifo","FIFO_BOUNDARY")[0]) if int(n)}, "fifo FIFO_BOUNDARY")
overload = {int(r[0]) for r in rows("fifo","OVERLOAD") if r[2:5]==["12","9","3"]}
account = current["fifo-1"]["account"]
marks = {case:{(name,) for scenario,name in rows(case,"FUNCTIONAL_BIN",replay) if scenario==case}
         for case in ("fifo","arbitration","errors","reset")}
measure("FIFO protocol overload and flush", {(k,) for k in ("uart","spi","i2c","flush")},
        {(k,) for k,routes,counter in (("uart",{0,2},"dropped"),("spi",{1,4},"dropped"),("i2c",{3,5},"capacityNack"))
         if overload & routes and account[counter]} | (marks["fifo"] if account["flushed"]==4 else set()),
        "fifo OVERLOAD ACCOUNT FUNCTIONAL_BIN")
measure("configuration accept/reject", {("accept",),("reject",)}, marks["arbitration"], "arbitration FUNCTIONAL_BIN")
measure("protocol errors", {("uart_framing",),("address_nack",),("data_nack",)},
        {(k,) for k,n in (("address_nack","1"),("data_nack","2")) if (f"i2c_nack_{n}",) in marks["errors"]} |
        marks["errors"], "errors FUNCTIONAL_BIN")
measure("SPI partial source length", {(f"spi_partial_{n}",) for n in range(1,8)}, marks["errors"], "errors FUNCTIONAL_BIN")
measure("reset phases", {(k,) for k in ("ingress","buffering","egress")}, marks["reset"], "reset FUNCTIONAL_BIN")
measure("recovery", {("recovery",)}, marks["errors"], "errors FUNCTIONAL_BIN")

with out.open("w", newline="", encoding="utf-8") as stream:
    writer = csv.writer(stream)
    writer.writerow(("Group","Bin","Status","Evidence"))
    writer.writerows(reports)
hits = sum(row[2]=="HIT" for row in reports)
print(f"Mandatory integrated functional bins: {hits}/{len(reports)}")
if hits != len(reports) or len(reports)!=1731:
    sys.exit(1)
