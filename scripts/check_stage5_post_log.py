"""Validate external pin-level records for the Stage 5 paired simulations."""
import json
from pathlib import Path
import re
import sys

DELIVERIES = dict(smoke=12, exhaustive=1536, matrix=48, burst=432, fifo=134,
                  modes=73, arbitration=2, errors=5, reset=3, maximum=6, random=200)
ACCOUNT = ("attempted","valid_ingress","accepted","dropped","rejected","egress",
           "delivered","nacked","flushed","aborted","unexpected","missing",
           "capacity_nack","ingress_aborted","handoff_aborted")


def tagged(log, kind):
    return [line.split(",")[1:] for line in log.splitlines() if line.startswith(kind + ",")]


def validate(log, case, seed):
    if (re.search(r"^(?:ERROR:|FATAL:|INTEGRATION_FAIL|ASSERT_FAIL|EXIT_CODE=(?!0$))", log, re.M)
            or len(re.findall(r"^EXIT_CODE=0$", log, re.M)) != 1):
        raise ValueError("Unexpected simulator, checker or scoreboard failure")
    results = re.findall(r"^INTEGRATION_RESULT (\w+) seed=(\d+) checks=(\d+) failures=(\d+) delivered=(\d+)$",log,re.M)
    if len(results)!=1 or not re.search(r"^\$finish called at time", log,re.M):
        raise ValueError("Missing clean completion/result record")
    actual_case, actual_seed, checks, failures, delivered = results[0]
    if (actual_case, int(actual_seed), int(failures), int(delivered)) != (case,seed,0,DELIVERIES[case]) or int(checks)<1:
        raise ValueError("Case, seed or terminal counts differ")
    accounts = tagged(log,"ACCOUNT")
    if len(accounts)!=1 or len(accounts[0])!=len(ACCOUNT):
        raise ValueError("Missing or incorrect transaction accounting")
    a = dict(zip(ACCOUNT,map(int,accounts[0])))
    if (a["unexpected"] or a["missing"] or a["delivered"]!=int(delivered)
        or a["egress"]!=a["delivered"]+a["nacked"]
        or a["accepted"]!=a["egress"]+a["flushed"]+a["aborted"]
        or a["attempted"]!=sum(a[k] for k in ("accepted","dropped","rejected","capacity_nack","ingress_aborted","handoff_aborted"))):
        raise ValueError("Transaction accounting failure")
    tx = tagged(log,"TRANSACTION")
    if len(tx)!=a["egress"]:
        raise ValueError("Missing decoded transaction records")
    previous = 0
    payloads = set()
    for row in tx:
        if len(row)!=15:
            raise ValueError("Malformed transaction record")
        scenario, trial, identifier, route, expected, actual, expected_outcome, outcome, *other = row
        if (scenario, int(trial)) != (case,seed) or not previous<int(identifier)<=a["attempted"] or not 0<=int(route)<6:
            raise ValueError("Incorrect case, seed, route, duplicate or out-of-order ID")
        previous = int(identifier)
        if expected_outcome != outcome or (outcome!="1" and expected!=actual):
            raise ValueError("Payload or outcome mismatch")
        if outcome=="0":
            payloads.add((int(route),int(actual,16)))
    if case=="exhaustive" and payloads!={(route,byte) for route in range(6) for byte in range(256)}:
        raise ValueError("Incomplete exhaustive payloads")
    if case=="maximum":
        if len(tx)!=6 or {int(r[3]) for r in tx}!=set(range(6)) or any("65535" not in r[11:14] for r in tx):
            raise ValueError("Missing maximum-divider coverage")
    status = tagged(log,"PIN_STATUS")
    if any(len(s)!=3 or s[1]!=s[2] for s in status):
        raise ValueError("Malformed or failed status readback")
    stimulus = tagged(log,"RANDOM_STIMULUS")
    if case=="random" and len(stimulus)!=DELIVERIES[case]:
        raise ValueError("Missing randomized stimulus identity")
    return dict(case=case,seed=seed,checks=int(checks),**a)


if __name__=="__main__":
    path, case, seed = sys.argv[1:]
    try:
        print(json.dumps(validate(Path(path).read_text(),case,int(seed))))
    except (OSError, ValueError) as error:
        print(f"POST_VERIFY_FAIL {error}")
        sys.exit(1)
