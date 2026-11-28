"""Validate and compare measured reset phase results."""
import csv
from pathlib import Path
import re
import sys


def read(path):
    with path.open(newline="") as handle:
        return list(csv.DictReader(handle))


def key(row):
    return row["PhasePs"], row["AssertionPhasePs"]


def classify(row):
    local = [cell for cell in row["Instances"].split(";") if cell.startswith("u_reset/")]
    downstream = [cell for cell in row["Instances"].split(";") if cell and not cell.startswith("u_reset/")]
    violations = int(row["Violations"])
    if row["ResetRecoveryAndConfigurationSmokePass"] != "True":
        raise ValueError(f"Incomplete timing smoke {key(row)}")
    if violations != int(row["Removal"]) + int(row["Recovery"]):
        raise ValueError(f"Unclassified timing check {key(row)}")
    if downstream or (violations and not local):
        raise ValueError(f"Unexpected downstream timing violation {key(row)} {downstream}")
    return violations


DIAGNOSTIC = re.compile(
    r"Timing violation in scope /tb_stage6br_timing/dut/(?P<cell>.+?)/TChk\S+ "
    r"at time (?P<time>\d+) ps \$recrem \((?P<edge>negedge|posedge) (?P<pin>CLR|PRE),posedge C,.*?"
    r"\$(?P<kind>recovery|removal) violation detected.*?Limit: (?P<limit>\d+) ps"
)
SDF_CELL = re.compile(
    r'(?ms)^\(CELL\s+\(CELLTYPE "(?:FDCE|FDPE)"\)\s+\(INSTANCE (\S+)\)(.*?)^\)'
)


def run_logs(aggregate, corner):
    locations = []
    for index in sorted(aggregate.glob(f"{corner}-*.log")):
        first_line = index.read_text(encoding="utf-16").splitlines()[0]
        locations.append(Path(first_line))
    return {log.name: log for location in locations for log in location.glob("phase-*.log")}


def corrected_diagnostics(row, log, sdf_cells):
    local = []
    assertion = []
    for line in log.read_text().splitlines():
        if "Timing violation in scope" not in line:
            continue
        violation = DIAGNOSTIC.search(line)
        if not violation:
            raise ValueError(f"Unexpected timing-check format in {log}")
        cell = violation["cell"].replace("\\", "").strip()
        if cell.startswith("u_reset/") and violation["edge"] == "negedge":
            local.append(cell)
            continue

        # Only accept an assertion-edge diagnostic when the stimulus includes
        # an assertion at this time and the SDF enumerates the opposite edge.
        assertion_phase = int(row["AssertionPhasePs"])
        time_since_assertion = int(violation["time"]) - (510000 + assertion_phase)
        pin = violation["pin"]
        sdf_cell = sdf_cells.get(cell, "")
        annotations = re.search(
            rf"\(RECREM \(negedge {pin}\) \(posedge C\) \(([\d.:]+)\)", sdf_cell
        )
        triplet = 0 if row["Corner"] == "min" else 2
        if (not cell.startswith("u_reset/") and violation["edge"] == "posedge" and
                assertion_phase >= 0 and 0 < time_since_assertion < 30000 and
                annotations and not re.search(rf"\(RECREM \(posedge {pin}\)", sdf_cell) and
                int(violation["limit"]) == round(float(annotations[1].split(":")[triplet]))):
            assertion.append(cell)
            continue
        raise ValueError(f"Unexpected downstream timing violation in {log}: {line}")
    if len(local) + len(assertion) != int(row["Violations"]):
        raise ValueError(f"Log diagnostic count disagrees with sweep result: {log}")
    local_only = dict(row, Instances=";".join(sorted(set(local))),
                      Violations=str(len(local)),
                      Removal=str(int(row["Removal"]) - len(assertion)))
    classify(local_only)
    return len(local), assertion

def figure(path, rows):
    dots = []
    for row in rows:
        if row["AssertionPhasePs"] != "-1":
            continue
        phase = int(row["PhasePs"])
        for count, color, origin in (
            (int(row["OriginalViolations"]), "#ad362b", 138),
            (int(row["CorrectedSynchronizerViolations"]), "#25559e", 290),
        ):
            if count:
                dots.append(f'<circle cx="{65 + .068 * phase:.2f}" cy="{origin - 10 * count}" r="3" fill="{color}"/>')
    ticks = "".join(f'<text x="{65 + 68 * n}" y="318" text-anchor="middle">{n}</text>' for n in range(11))
    path.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="800" height="365" viewBox="0 0 800 365">'
        '<rect width="800" height="365" fill="white"/>'
        '<g font-family="Arial,sans-serif" font-size="14" fill="#20252d">'
        '<text x="65" y="29" font-size="19">Reset release diagnostics at the SDF max triplet</text>'
        '<text x="65" y="59">Stage 6 production endpoints</text>'
        '<text x="65" y="211">Stage 6B-R synchronizer endpoints</text>'
        '<path d="M65 68V138H745 M65 220V290H745" stroke="#737981" fill="none"/>'
        '<text x="43" y="142">0</text><text x="43" y="82">6</text>'
        '<text x="43" y="294">0</text><text x="43" y="234">6</text>'
        + "".join(dots) + ticks +
        '<text x="405" y="347" text-anchor="middle">External reset release offset from 300 ns (ns)</text>'
        '</g></svg>\n',
        encoding="utf-8",
    )


def main():
    reports, aggregate, sdf = map(Path, sys.argv[1:])
    sdf_cells = {cell.replace("\\", ""): body for cell, body in SDF_CELL.findall(sdf.read_text())}
    logs = {corner: run_logs(aggregate, corner) for corner in ("min", "max")}
    base_rows = read(reports / "baseline_reset_phase_sweep.csv")
    corrected = read(reports / "corrected_reset_phase_sweep.csv")
    baseline = {key(row): row for row in base_rows}
    if len(baseline) != len(base_rows) or len(corrected) != 2 * len(baseline):
        raise ValueError("Incorrect sweep inventory")
    seen = set()
    comparison = []
    for new in corrected:
        phase, assertion = key(new)
        corner = new["Corner"]
        identity = (phase, assertion, corner)
        if identity in seen or corner not in {"min", "max"}:
            raise ValueError(f"Unexpected duplicate or corner {identity}")
        seen.add(identity)
        log_name = f"phase-{phase}-assert-{assertion}.log"
        local, assertion_cells = corrected_diagnostics(new, logs[corner][log_name], sdf_cells)
        new["SynchronizerReleaseDiagnostics"] = local
        new["DownstreamAssertionModelDiagnostics"] = len(assertion_cells)
        new["DownstreamReleaseDiagnostics"] = 0
        new["DownstreamAssertionModelInstances"] = ";".join(assertion_cells)
        if corner == "max":
            prior = baseline[(phase, assertion)]
            comparison.append(dict(
                PhasePs=phase,
                AssertionPhasePs=assertion,
                Corner=corner,
                OriginalViolations=prior["Violations"],
                OriginalDownstreamViolations=prior["Violations"],
                OriginalInstances=prior["Instances"],
                CorrectedViolations=new["Violations"],
                CorrectedDownstreamViolations=0,
                CorrectedDownstreamAssertionModelDiagnostics=len(assertion_cells),
                CorrectedSynchronizerViolations=local,
                CorrectedInstances=new["Instances"],
                OriginalPublicUnknownEvents=prior["PublicUnknownEvents"],
                CorrectedPublicUnknownEvents=new["PublicUnknownEvents"],
                OriginalSmokePass=prior["ResetRecoveryAndConfigurationSmokePass"],
                CorrectedSmokePass=new["ResetRecoveryAndConfigurationSmokePass"],
            ))
    if len(comparison) != len(baseline):
        raise ValueError("Incomplete matched-corner comparison")
    with (reports / "reset_phase_comparison.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, comparison[0].keys())
        writer.writeheader()
        writer.writerows(comparison)
    with (reports / "corrected_reset_phase_sweep.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, corrected[0].keys())
        writer.writeheader()
        writer.writerows(corrected)
    figure(reports / "reset_phase_comparison.svg", comparison)


if __name__ == "__main__":
    main()
