"""Extract measured resources and confirm synthesized synchronizer connectivity."""
import csv
from pathlib import Path
import re
import sys

run, out = map(Path, sys.argv[1:])


def read(file):
    return (run / file).read_text()


def table(file):
    for line in read(file).splitlines():
        if line.startswith("|") and line.endswith("|"):
            yield [field.strip() for field in line[1:-1].split("|")]


def write(name, columns, data):
    with (out / name).open("w", encoding="utf-8", newline="") as fd:
        writer = csv.writer(fd)
        writer.writerow(columns)
        writer.writerows(data)


names = {"Slice LUTs","LUT as Logic","LUT as Memory","Slice Registers","Register as Flip Flop",
         "Register as Latch","Block RAM Tile","DSPs","Bonded IOB","BUFGCTRL","CARRY4"}
data = []
for fields in table("utilization.rpt"):
    name = fields[0].rstrip("*")
    if name not in names:
        continue
    if len(fields)==6:
        data.append((name,fields[1],fields[4],fields[5],"Vivado utilization"))
    elif name=="CARRY4":
        logs = (run / "reports.log", run / "checkpoint-sites.log")
        count = next((match for log in logs if log.is_file()
                      if (match := re.search(r"^STAGE5_CARRY4_SITES=(\d+)$", log.read_text(), re.M))), None)
        if not count or not int(count[1]):
            raise ValueError("Missing CARRY4 site inventory")
        capacity = int(count[1])
        data.append((name,fields[1],capacity,f"{100*int(fields[1])/capacity:.2f}",
                     "Native primitive inventory and get_bels device count"))
if {r[0] for r in data}!=names:
    raise ValueError("Resource row missing from native reports")
write("resource_utilization.csv",("Resource","Used","Available","Percent","Evidence"),data)

hier = [row for row in table("hierarchical_utilization.rpt") if len(row)==10]
write("module_utilization.csv",hier[0],hier[1:])

with (run/"synthesized_cells.csv").open(newline="") as fd:
    cells = {r["Cell"]:r for r in csv.DictReader(fd)}
with (run/"synchronizer_connections.csv").open(newline="") as fd:
    pins = {r["Pin"]:r["Net"] for r in csv.DictReader(fd)}
pairs = (
    ("uart_rxd","u_urx","rx_m","rx_s"),
    ("spi_s_sclk","u_ss","sclk_s1","sclk_s2"),
    ("spi_s_cs_n","u_ss","cs_s1","cs_s2"),
    ("spi_s_mosi","u_ss","mosi_s1","mosi_s2"),
    ("i2c_m_sda_i","u_im","sda_m","sda_s"),
    ("i2c_s_scl_i","u_is","scl_m","scl_s"),
    ("i2c_s_sda_i","u_is","sda_m","sda_s"),
)
expected = set()
output = []
for signal, inst, first, second in pairs:
    a,b = (f"{inst}/{n}_reg" for n in (first,second))
    expected.update((a,b))
    if not all(cells[c]["AsyncReg"].upper() in {"TRUE","1"} for c in (a,b)):
        raise ValueError(f"ASYNC_REG missing for {signal}")
    if pins[a+"/Q"]!=pins[b+"/D"] or pins[a+"/C"]!=pins[b+"/C"] or signal+"_IBUF" not in pins[a+"/D"]:
        raise ValueError(f"Unexpected synthesized connectivity for {signal}")
    output.append((signal,a,b,cells[a]["Primitive"],cells[b]["Primitive"],pins[a+"/D"],pins[a+"/Q"],pins[b+"/Q"],"PASS"))
if expected!={p for p,c in cells.items() if c["AsyncReg"].upper() in {"TRUE","1"}}:
    raise ValueError("Unexpected ASYNC_REG inventory")
write("synchronizer_inventory.csv",("Input","Stage1","Stage2","Stage1Primitive","Stage2Primitive",
      "InputNet","DirectQtoDNet","SynchronizedNet","Status"),output)
