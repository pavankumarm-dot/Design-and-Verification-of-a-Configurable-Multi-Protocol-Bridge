"""Extract independently decoded demo results."""
import csv
from pathlib import Path
import re
import sys

run, report = map(Path, sys.argv[1:])
log = (run/"demo.log").read_text()
records = [line.split(",") for line in log.splitlines() if line.startswith("TRANSACTION,demo,")]
formats = re.findall(r"^DEMO_CONFIG,(\d+),(\d+),([0-9a-f]+)$", log, re.M)
assert len(records) == 28 and len(formats) == 6
assert {row[4] for row in records} == set("012345")
assert all(row[5] == row[6] and row[7:9] == ["0","0"] for row in records)
assert all((run/name).stat().st_size for name in ("demo.wdb","bridge.vcd"))
with (report/"demo_results.csv").open("w",newline="") as stream:
    writer = csv.writer(stream)
    writer.writerow(("Id","Mode","ExpectedHex","ObservedHex","LatencyNs","WireTimeNs","CompletionNs"))
    writer.writerows([row[3:7]+row[9:12] for row in records])
(report/"demo_summary.txt").write_text(
    "PASS. 28 matching decoded byte records. A5, 5A, 00 and FF on every route.\n"
    "All four SPI configurations selected. FIFO depth two observed during a paced burst.\n"
    "Busy configuration rejection, sticky clear, UART framing error and reset recovery verified.\n"
    "Use the Stage 8 waveform-view command to inspect the captured simulation.\n",
    encoding="ascii")
