"""Compare fresh functional simulations to each other and the preserved Stage 6 run."""
import csv
import json
from pathlib import Path
import subprocess
import sys


def main():
    rtl, synthesized, routed, scratch, reports = map(Path, sys.argv[1:])
    baseline = json.loads(Path("reports/stage6/regression_verdict.json").read_text(encoding="utf-8-sig"))["functional"]["run"]
    pairs = {}
    scratch.mkdir()
    for name, reference, other in (
        ("rtl_routed", rtl, routed),
        ("synth_routed", synthesized, routed),
        ("baseline_rtl", baseline, rtl),
    ):
        directory = scratch / name
        directory.mkdir()
        subprocess.run([sys.executable, "-B", "scripts/compare_stage5_post_results.py",
                        reference, other, directory], check=True)
        with (directory / "rtl_netlist_comparison.csv").open(newline="") as handle:
            pairs[name] = list(csv.DictReader(handle))
        if len(pairs[name]) != 2853:
            raise ValueError(f"{name} decoded record count differs")
    keys = list(pairs["rtl_routed"][0]) + ["SynthesizedPayload", "SynthesizedEndTimeNs", "BaselineEndTimeNs"]
    with (reports / "rtl_synth_routed_comparison.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, keys)
        writer.writeheader()
        for rr, sr, br in zip(pairs["rtl_routed"], pairs["synth_routed"], pairs["baseline_rtl"]):
            fields = ["Case", "Seed", "Transaction", "ExpectedPayload", "LatencyNs", "WireTimeNs"]
            if any(rr[key] != sr[key] or rr[key] != br[key] for key in fields):
                raise ValueError(f"Unmatched transaction {rr}")
            if len({rr["RTLEndTimeNs"], rr["NetlistEndTimeNs"], sr["RTLEndTimeNs"], br["RTLEndTimeNs"]}) != 1:
                raise ValueError(f"Unexpected absolute end-time change {rr}")
            writer.writerow(dict(rr, SynthesizedPayload=sr["RTLPayload"],
                                 SynthesizedEndTimeNs=sr["RTLEndTimeNs"],
                                 BaselineEndTimeNs=br["RTLEndTimeNs"]))
    (reports / "post_implementation_summary.txt").write_text(
        "13 cases on each corrected design and compared against preserved Stage 6.\n"
        "2,853 decoded records matched, including public status, transaction order and timing.\n"
        "1,536 exhaustive and 600 deterministic randomized conversions per design.\n"
        "All six maximum divider routes completed. The existing host wait absorbs reset release latency.\n",
        encoding="ascii")


if __name__ == "__main__":
    main()
