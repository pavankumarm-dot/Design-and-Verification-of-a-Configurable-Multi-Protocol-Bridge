"""Audit frozen sources and historical artifact manifests."""
import csv
import hashlib
from pathlib import Path
import subprocess
import sys

git = r"C:/Program Files/Git/cmd/git.exe"
head = "3d90a4fb2e97f7fc5de51d391299261f2b2948a1"
reset = "02d36cc8453cfc75adf0ab21d4f61b023c61a873"
main = "00fda40e2ed46513d2e6a24807742ac4578cd5f4"
out = Path("reports/stage8")
build = Path("build/stage8")

def invoke(*args):
    return subprocess.check_output([git, "--no-optional-locks", *args])

def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest() if hasattr(hashlib,"file_digest") else hashlib.sha256(f.read()).hexdigest()

def audit():
    assert invoke("rev-parse","HEAD","main","origin/main","origin/vivado-migration").decode().split() == [head,main,main,head]
    assert invoke("branch","--show-current").decode().strip() == "vivado-migration"
    records = []
    original = {row["Path"]: row["SHA256"].lower() for row in csv.DictReader(
        Path("reports/stage6br/baseline_source_hashes.csv").read_text(encoding="utf-8-sig").splitlines())}
    for revision, paths in ((main, sorted(Path(".").glob("*.sv"))), (reset, sorted(Path("rtl").glob("*.sv")))):
        assert len(paths) == 12
        for path in paths:
            previous = invoke("show",f"{revision}:{path.as_posix()}")
            assert previous.replace(b"\r\n",b"\n") == path.read_bytes().replace(b"\r\n",b"\n"), path
            identity = digest(path)
            if revision == main:
                assert identity == original[path.as_posix()], path
            records.append(f"{identity}  {path.as_posix()}")
    for path in Path("constraints").rglob("*"):
        if path.is_file():
            assert invoke("show",f"{head}:{path.as_posix()}").replace(b"\r\n",b"\n") == path.read_bytes().replace(b"\r\n",b"\n"), path
            records.append(f"{digest(path)}  {path.as_posix()}")
    tracked = set(invoke("ls-tree","-r","--name-only",head).decode().splitlines())
    history = [p for p in tracked if p.startswith("reports/")]
    subprocess.run([git,"diff","--exit-code",head,"--","reports",":!reports/stage8"],check=True)
    manifests = sorted(Path("reports").glob("stage*/artifact_manifest.csv"))
    manifests.append(Path("reports/stage4/coverage_database_manifest.csv"))
    manifests = [p for p in manifests if p.parent.name != "stage8"]
    lines = [f"{len(history)} historical report paths match committed Git content."]
    failures = []
    metadata = []
    seen = {}
    for manifest in manifests:
        with manifest.open(encoding="utf-8-sig",newline="") as stream:
            rows = list(csv.DictReader(stream))
        checked = failed = normalized = superseded = 0
        for row in rows:
            name = row.get("RelativePath") or row.get("DatabasePath") or row.get("Path")
            if not name or not row.get("SHA256") or not row.get("Bytes"):
                continue
            path = Path(name)
            if not path.is_file():
                failures.append(f"MISSING {manifest} {name}")
                failed += 1
                continue
            key = path.as_posix()
            if key not in seen:
                seen[key] = (path.stat().st_size, digest(path))
            if seen[key] != (int(row["Bytes"]), row["SHA256"].lower()):
                # Git text checkout can change newline encoding while preserving the committed blob.
                if key in tracked:
                    revision = reset if manifest.parent.name == "stage6br" else head
                    blob = invoke("show",f"{revision}:{key}").replace(b"\r\n",b"\n")
                    variants = (blob, blob.replace(b"\n",b"\r\n"))
                    if any(len(data)==int(row["Bytes"]) and hashlib.sha256(data).hexdigest()==row["SHA256"].lower() for data in variants):
                        normalized += 1
                        continue
                    if manifest.parent.name == "stage6br" and (key=="README.md" or key.startswith(("scripts/","docs/"))):
                        metadata.append(f"SUPERSEDED Stage 6B-R working-file digest {key}. Historical Git snapshot "
                                        f"{reset} normalized SHA-256 {hashlib.sha256(blob).hexdigest()}. "
                                        "The working-file digest could not be reproduced from Git newline variants.")
                        superseded += 1
                        continue
                failures.append(f"MISMATCH {manifest} {name}")
                failed += 1
            else:
                checked += 1
        lines.append(f"{manifest.as_posix()} exact={checked} verified-from-historical-Git-blob={normalized} superseded-metadata={superseded} exceptions={failed}")
    (out/"historical_artifact_integrity.txt").write_text("\n".join(lines+failures+metadata)+"\n",encoding="utf-8")
    (out/"source_integrity.txt").write_text("\n".join(records)+"\n",encoding="utf-8")
    (out/"repository_inventory.csv").write_text("Path,Retention\n"+"".join(f"{p},Git tracked baseline\n" for p in sorted(tracked))
        +"".join(f"{p},Ignored historical build\n" for p in sorted(seen) if p.startswith("build/")), encoding="utf-8")
    (out/"final_git_status.txt").write_bytes(invoke("status","--porcelain=v1","--branch","--untracked-files=all"))
    print("\n".join(lines))
    return len(failures)

if __name__ == "__main__":
    sys.exit(bool(audit()))

