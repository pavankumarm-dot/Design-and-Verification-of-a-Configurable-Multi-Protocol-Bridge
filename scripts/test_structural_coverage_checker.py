"""Exercise strict report rejection with isolated copies of a valid probe."""

import csv
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


def main(index):
    with index.open(encoding="utf-8-sig", newline="") as stream:
        probe = next(row for row in csv.DictReader(stream) if row["Id"] == "closure-closure")
    checker = Path(__file__).with_name("check_structural_coverage.py")
    with tempfile.TemporaryDirectory(prefix="parser-", dir="build/stage4b") as work:
        work = Path(work)
        for name, expected in (
            ("positive", "PASS"), ("missing-db", "FileNotFoundError"),
            ("missing-text", "FileNotFoundError"), ("empty-html", "Empty HTML dashboard"),
            ("bad-dashboard", "Missing dashboard metric"), ("license", "did not complete"),
            ("incomplete", "did not complete"), ("timeout", "did not complete"),
            ("missing-modules", "Unexpected RTL inventory"), ("invalid-count", "Inconsistent statement counts"),
            ("invalid-percent", "Inconsistent statement counts"),
        ):
            root = work / name
            shutil.copytree(probe["Path"], root)
            entry = {**probe, "Path": str(root)}
            db = root / "merge/xsim.codeCov/recovered/xsim.CCInfo"
            report = root / "report/codeCoverageReport"
            dashboard = report / "dashboard.txt"
            if name == "missing-db":
                db.unlink()
            elif name == "missing-text":
                dashboard.unlink()
            elif name == "empty-html":
                (report / "dashboard.html").write_text("")
            elif name == "bad-dashboard":
                dashboard.write_text("malformed")
            elif name in {"license", "incomplete", "timeout"}:
                log = root / "console.log"
                if name == "license":
                    with log.open("a") as stream:
                        stream.write("\nERROR: synthetic license rejection\n")
                else:
                    log.write_text("EXIT_CODE=TIMEOUT" if name == "timeout" else "incomplete")
            elif name == "missing-modules":
                entry["Id"] = "integrated-incomplete"
            elif name in {"invalid-count", "invalid-percent"}:
                for path in report.glob("file*.txt"):
                    content = path.read_text()
                    if "/rtl/uart_rx.sv" not in content:
                        continue
                    bad = "| 41 | 42 | 0 | 100 |" if name == "invalid-count" else "| 41 | 41 | 0 | 101 |"
                    content, count = re.subn(r"\|\s*41\s*\|\s*41\s*\|\s*0\s*\|\s*100\s*\|", bad, content, count=1)
                    assert count == 1
                    path.write_text(content)
                    break
            fixture = root / "index.csv"
            with fixture.open("w", newline="") as stream:
                writer = csv.DictWriter(stream, entry)
                writer.writeheader()
                writer.writerow(entry)
            result = subprocess.run([sys.executable, str(checker), str(fixture), "--output", str(root / "counts.csv")],
                                    capture_output=True, text=True, timeout=20)
            if expected == "PASS":
                assert result.returncode == 0, result.stderr
            else:
                assert result.returncode != 0 and expected in result.stderr, result.stderr
            print(f"{name}: expected {expected}; exit {result.returncode}")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
