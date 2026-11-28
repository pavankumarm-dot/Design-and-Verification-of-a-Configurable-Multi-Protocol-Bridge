from pathlib import Path
import sys

from check_stage5_post_log import validate
from compare_stage6br_reset_phases import classify

scratch, smoke = map(Path, sys.argv[1:])
valid = smoke.read_text()
validate(valid, "smoke", 1)
line = next(line for line in valid.splitlines() if line.startswith("TRANSACTION,"))
fields = line.split(",")
fields[6] = f"{int(fields[6], 16) ^ 1:02x}"
fixtures = {
    "injected payload mismatch": valid.replace(line, ",".join(fields), 1),
    "malformed transaction": valid.replace(line, "TRANSACTION,malformed", 1),
}
for index, (label, fixture) in enumerate(fixtures.items()):
    (scratch / f"transaction-{index}.log").write_text(fixture)
    try:
        validate(fixture, "smoke", 1)
    except (ValueError, IndexError):
        print(f"PASS rejected {label}")
    else:
        raise ValueError(f"Accepted {label}")

row = dict(PhasePs="0", AssertionPhasePs="-1", Instances="u_is/scl_m_reg",
           Violations="1", Recovery="0", Removal="1",
           ResetRecoveryAndConfigurationSmokePass="True")
(scratch / "downstream-violation.txt").write_text(repr(row))
try:
    classify(row)
except ValueError as error:
    if "downstream timing violation" not in str(error):
        raise
    print("PASS rejected downstream timing violation")
else:
    raise ValueError("Accepted downstream timing violation")
