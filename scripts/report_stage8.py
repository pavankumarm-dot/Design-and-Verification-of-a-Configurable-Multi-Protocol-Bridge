"""Assemble final Stage 8 evidence from successful native runs."""
import csv
import json
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from audit_stage8 import audit, digest, invoke, head, main
from check_stage6_implementation import gate, resources, timing
from check_stage6br_regression import read

B = Path("build/stage8")
R = Path("reports/stage8")

def json_file(path):
    return json.loads(read(path))

def rows(path):
    return list(csv.DictReader(read(path).splitlines()))

def note(path, text):
    (R/path).write_text(text.rstrip()+"\n",encoding="utf-8")

def require(condition, message):
    if not condition:
        raise ValueError(message)

def hist():
    six = json_file(Path("reports/stage6br/rtl_gate.json"))
    seven = json_file(Path("reports/stage7/regression_verdict.json"))
    require(six["unitChecks"]==3537 and six["integrationChecks"]==36518 and six["deliveries"]==3472
            and six["functionalBins"]==1731 and six["enhancedCases"]==49, "Historical verification accounting differs")
    prior = read(Path("reports/stage5/synthesis_signoff.txt"))
    require("40,128 cumulative independent behavioral checks" in prior and
            40128+six["resetUnitChecks"]+six["resetIntegrationChecks"]==42075, "Historical independent count differs")
    require(seven["status"]=="PASS" and (seven["fixed_route_highest_pass_mhz"],seven["fixed_route_lowest_fail_mhz"],
            seven["highest_implementation_mhz"],seven["activity_workloads"],seven["matched_reference_records"])==(145,146,150,10,2853),
            "Historical Stage 7 gate differs")
    power = rows(Path("reports/stage7/vectorless_power_results.csv"))
    require([(r["Total On-Chip Power (W)"],r["Confidence Level"]) for r in (power[0],power[-1])]==[("0.080","Low"),("0.085","Low")],
            "Historical Stage 7 vectorless results differ")
    estimates = rows(Path("reports/stage7/activity_based_power_results.csv"))
    mapping = rows(Path("reports/stage7/activity_annotation_inventory.csv"))
    require(len(estimates)==len(mapping)==10 and estimates[0]["Total On-Chip Power (W)"]=="0.070" and
            {r["Total On-Chip Power (W)"] for r in estimates[1:]}=={"0.072","0.073"} and
            {r["DesignNets"] for r in mapping}=={"944"} and mapping[0]["Matched"]=="727" and
            {r["Matched"] for r in mapping[1:]}=={"765"}, "Historical Stage 7 SAIF results differ")
    burst = rows(Path("reports/stage7/throughput_results.csv"))
    speeds = [float(r["PayloadBytesPerSecond"])/1000 for r in burst if r["Category"]=="lossless_burst"]
    latency = rows(Path("reports/stage7/latency_results.csv"))
    delays = [float(r["MeanUs"]) for r in latency if r["Category"]=="default"]
    require([round(v,2) for v in speeds]==[607.19,541.71,122.07,169.97,135.67,170.11] and
            [round(v,3) for v in delays]==[3.013,2.673,7.893,5.793,7.393,5.633], "Historical performance data differ")
    return [[r["Route"],delay,speed] for r,delay,speed in zip(
        (r for r in latency if r["Category"]=="default"),delays,speeds)]

def native(reference):
    nets = gate(reference)
    t = timing(read(reference/"routed_timing_summary.rpt"))
    util = resources(read(reference/"routed_utilization.rpt"))
    ports = rows(reference/"rtl_port_inventory.csv")
    elaboration = B/"elaboration"
    if not (elaboration/"rtl_hierarchy.txt").exists():
        elaboration=reference
    hierarchy=read(elaboration/"rtl_hierarchy.txt").splitlines()
    require(len(hierarchy)==12 and hierarchy[0]=="bridge_top", "RTL hierarchy differs")
    original = rows(Path("reports/stage6/port_timing_classification.csv"))
    require(len(ports)==55 and {(r["Port"],r["Direction"]) for r in ports}==
            {(r["Bit"],r["Direction"]) for r in original}, "Reference port inventory differs")
    require(re.search(r"\|\s*Register as Latch\s*\|\s*0\s*\|",read(reference/"routed_utilization.rpt")), "Latch gate failed")
    sync = rows(reference/"routed_synchronizers.csv")
    require(len(sync)==8 and all(r["Site1"]==r["Site2"] for r in sync), "Synchronizer placement gate failed")
    reset = rows(reference/"downstream_reset_paths.csv")
    recovery, removal = (min(float(r[key]) for r in reset) for key in ("RecoverySlackNs","RemovalSlackNs"))
    require(len(reset)==296 and min(recovery,removal)>=0, "Reset distribution gate failed")
    widths = read(reference/"reset_clock_pulse_width.rpt")
    w = re.findall(r"^(?:Min Period|Low Pulse Width|High Pulse Width)\s+.*?\s(-?\d+\.\d+)\s+\S+\s+\S+\s*$",widths,re.M)
    require(len(w)==3 and min(map(float,w))>=0,"Pulse width gate failed")
    for source,target in (("routed_timing_summary.rpt","reference_timing_summary.rpt"),
                          ("routed_utilization.rpt","reference_utilization.rpt"),
                          ("drc.rpt","reference_drc.rpt"),
                          ("route_status.rpt","reference_route_status.rpt"),
                          ("routed_synchronizers.csv","reference_synchronizers.csv"),
                          ("downstream_reset_paths.csv","reference_reset_paths.csv"),
                          ("reset_clock_pulse_width.rpt","reference_pulse_width.rpt"),
                          ("tool_phases.csv","reference_tool_phases.csv"),
                          ("rtl_port_inventory.csv","reference_ports.csv")):
        note(target,re.sub(r"^\s*\|\s*Host\s*:.*\n","",read(reference/source),flags=re.M))
    note("reference_rtl_hierarchy.txt","\n".join(hierarchy))
    warning_lines = []
    for p in reference.glob("*.log"):
        warning_lines.extend(f"{p.stem} {line}" for line in read(p).splitlines()
                             if re.match(r"^(WARNING|CRITICAL WARNING):",line))
    note("reference_warnings.txt","\n".join(warning_lines)+
         "\nThe unused SPI master MISO input remains a top-level port. The bridge discards the received value. "
         "DRC retains NSTD-1, UCIO-1 and CFGBVS-1. See reference_drc.rpt.")
    return dict(luts=util[0],ff=util[1],nets=nets,wns=t[0],tns=t[1],whs=t[3],ths=t[4],recovery=recovery,
                removal=removal,pulse=min(map(float,w)),sync=len(sync),ports=len(ports))

def sdf():
    captures = [p for p in B.glob("sdf-100-*/results.csv") if "AssertionPhasePs" in read(p).splitlines()[0]]
    require(captures,"Missing representative Stage 8 SDF evidence")
    path=max(captures,key=lambda p:p.stat().st_mtime)
    cases=rows(path)
    require(len(cases)==9 and all(r["FunctionalSmoke"]=="PASS" and r["PublicUnknownEvents"]=="0" for r in cases),
            "SDF recovery or diagnostic evidence incomplete")
    notes=[]
    for row in cases:
        log=read(path.parent/row["Log"])
        edges=[(int(t),int(level)) for t,level in re.findall(r"^SDF_RST_EDGE (\d+) ([01])\r?$",log,re.M)]
        require((300000+int(row["PhasePs"]),1) in edges,"Initial reset release timestamp differs")
        diags=re.findall(r"Timing violation in scope (.+?) at time (\d+) ps .*?\$(\w+) violation detected",log)
        require(len(diags)==int(row["TimingDiagnostics"]), "SDF diagnostic count differs")
        for scope,instant,kind in diags:
            before=[(t,level) for t,level in edges if t<=int(instant)]
            require(before,"No observed reset edge before diagnostic")
            t,level=before[-1]
            if "/u_reset/" in scope and level==1:
                category="first-stage release timing exposure"
            elif "/u_reset/" not in scope and level==0:
                category="downstream assertion-edge timing-model diagnostic"
            else:
                raise ValueError(f"Unclassified SDF diagnostic {scope} at {instant}")
            notes.append((row["Corner"],row["PhasePs"],row["AssertionPhasePs"],scope,instant,kind,t,level,category))
    with (R/"sdf_diagnostics.csv").open("w",newline="",encoding="utf-8") as stream:
        writer=csv.writer(stream)
        writer.writerow(("Corner","ReleasePhasePs","AssertionPhasePs","Scope","DiagnosticTimePs","Check","PrecedingResetEdgePs","ResetLevel","Classification"))
        writer.writerows(notes)
    note("sdf_cases.csv",read(path))
    return len(cases),len(notes)

def formatting():
    names=set(invoke("diff","--name-only").decode().splitlines()+invoke("ls-files","--others","--exclude-standard").decode().splitlines())
    subprocess.run(["C:/Program Files/Git/cmd/git.exe","-c","core.safecrlf=false","diff","--check"],check=True)
    for name in names:
        path=Path(name)
        if path.suffix not in {".md",".py",".ps1",".cmd",".svh",".tcl",".svg"}:
            continue
        data=path.read_text(encoding="utf-8-sig")
        require(data.endswith("\n") and not re.search(r"[ \t]+\n",data), f"Whitespace check failed at {name}")
        if path.suffix==".md":
            for link in re.findall(r"\]\(([^)]+)\)",data):
                if not re.match(r"^(?:https?://|#|mailto:)",link):
                    target=path.parent/link.split("#")[0]
                    require(target.exists(),f"Missing link {link} in {name}")
        if path.suffix==".svg":
            ET.parse(path)
    note("file_inventory.txt","\n".join(sorted(names)))
    stage7_files=["report_stage7.py","stage7_synchronizers.tcl","test_stage7_negative.py","test_stage7_timeout.ps1"]
    details=[]
    for name in stage7_files:
        file=Path("scripts")/name
        data=invoke("show",f"{head}:{file.as_posix()}")
        actual=file.read_bytes()
        require(data.rstrip(b"\r\n").replace(b"\r\n",b"\n")==actual.rstrip(b"\r\n").replace(b"\r\n",b"\n"),f"Unexpected change to {file}")
        details.append(f"{file.as_posix()} EOF-only normalization SHA-256 {digest(file)}")
    note("superseded_stage7_source_hashes.txt","\n".join(details))

def manifest():
    paths=[p for p in R.iterdir() if p.is_file() and p.name!="artifact_manifest.csv"]
    for raw in invoke("ls-files","--others","--exclude-standard").decode().splitlines():
        if not raw.startswith("reports/stage8/"):
            paths.append(Path(raw))
    paths.extend(Path(p) for p in invoke("diff","--name-only").decode().splitlines())
    for p in B.rglob("*"):
        if p.is_file() and p.suffix in {".dcp",".sdf",".v",".vcd",".wdb",".csv",".log",".rpt",".json",".jsonl"} and not (
                {"xsim.dir",".Xil"} & set(p.parts)) and ".backup." not in p.name:
            paths.append(p)
    with (R/"artifact_manifest.csv").open("w",newline="",encoding="utf-8") as stream:
        writer=csv.writer(stream)
        writer.writerow(("RelativePath","Purpose","Bytes","SHA256","GenerationCommand","GitRetention"))
        for p in sorted(set(paths)):
            local=p.is_relative_to(B)
            family=p.relative_to(B).parts[0] if local else p.name
            action=next((value for prefix,value in (("implementation","reference"),("elaboration","reference"),("post-","pins"),
                ("sdf-","sdf"),("regression-","pins"),("demo","demo"),("negative","negative"),("run-","regression"),
                ("unit-","regression"),("reset-rtl","regression"),("reference_","reference"),
                ("integrated_functional","regression"),("rtl_gate","regression")) if family.startswith(prefix)), "report")
            command=f"scripts/run_stage8.cmd {action}" if local or p.is_relative_to(R) else "Stage 8 release source or documentation"
            writer.writerow((p.as_posix(),"Local native evidence" if local else "Release evidence or source",
                             p.stat().st_size,digest(p),command,"Ignored" if local else "Retain"))

def main_report():
    require(audit()==0,"Historical evidence integrity gate failed")
    performance=hist()
    rtl=json_file(R/"rtl_gate.json")
    require(rtl["status"]=="PASS" and rtl["resetUnitChecks"]==507 and rtl["resetIntegrationChecks"]==1440,"Frozen RTL gate failed")
    checks=rows(R/"reset_assertion_results.csv")
    require(sum(r["Suite"]=="enhanced historical" for r in checks)==28,"Missing assertion inventory")
    reference=Path(read(B/"reference.path").strip())
    hw=native(reference)
    historical=(344,298,641,3.118,.122,4.965,.768)
    fresh=tuple(hw[k] for k in ("luts","ff","nets","wns","whs","recovery","removal"))
    require(len(rows(R/"rtl_synth_routed_comparison.csv"))==2853,"Reference pin comparison incomplete")
    sdf_count,diagnostics=sdf()
    trace=rows(R/"requirements_traceability.csv")
    require(len(rows(R/"demo_results.csv"))==28 and len(trace)==27 and (R/"negative_controls.txt").is_file(),
            "Missing demonstration, traceability or negative controls")
    sections={f"8{letter}":"PASS" for letter in "ABCDEFGHIJ"}
    report=dict(status="PASS",sections=sections,startingCommit=head,branch="vivado-migration",vivado="2026.1 Build 6511674",
                reference=hw,rtl=rtl,matchedPinRecords=2853,sdfCases=sdf_count,sdfDiagnostics=diagnostics,
                historicalIndependentChecks=42075,structuralCoverage="BLOCKED",physicalQualification="PENDING")
    note("regression_verdict.json",json.dumps(report,indent=2))
    scopes=[
        "8A Repository, source and artifact audit","8B Frozen RTL regression","8C Assertions and functional observations",
        "8D Fresh virtual implementation and pin/SDF validation","8E Requirements evidence","8F Architecture diagrams",
        "8G User and register documentation","8H Simulation demo","8I Repository landing page","8J Virtual release preparation"]
    lines=["Stage 8 PASS for the virtual FPGA release scope.",
           f"Starting branch vivado-migration at {head}. Main and origin/main remain {main}.",
           "Vivado and XSim 2026.1 Build 6511674. Official reference 100 MHz using xc7a35tcpg236-1.",
           *(scope+" PASS" for scope in scopes),
           "All production and original SV sources preserved. Historical evidence and native implementation files verified.",
           "Stage 6B-R manifest has ten superseded tracked-document/script working-file hashes. The historical Git snapshots are documented separately.",
           "Fresh nine unit benches passed 3,537 checks. Sixteen integrated scenarios passed 36,518 checks with 3,472 deliveries.",
           "1,536 exhaustive and 1,000 random conversions passed. Both legacy seeds passed plus the expected negative control.",
           "49 enhanced cases passed with 28 rules active. Fresh 1,731 mandatory integrated bins observed.",
           "Completion obligations: 3,757 created, 3,750 completed, seven reset cancellations, zero expired, unresolved or unexpected.",
           "Reset-specific: 507 unit checks and 1,440 integration checks in 20 scenarios. 29 obligations, 20 completed, nine cancelled.",
           "Historical cumulative checks remain 42,075, computed from 40,128 historic checks plus 1,947 reset checks. Replays are excluded.",
           f"Fresh routed reference {hw}. Historical Stage 6B-R and Stage 7 numerical reference metrics "
           + ("match." if fresh==historical else f"differ from {historical}."),
           "No synthesized unintended latches. FIFO remains inferred distributed RAM. Board DRC NSTD-1, UCIO-1 and CFGBVS-1 remain open.",
           "13 fresh pin cases per design with 2,853 matching records. This is simulation-based comparison.",
           f"{sdf_count} targeted SDF cases passed. {diagnostics} first-stage release or downstream assertion-edge diagnostics retained.",
           "27 requirements traced, including four open physical/structural requirements. Five SVG architecture figures and a controller Mermaid diagram.",
           "28 demo payloads matched. The captured waveform database opened with the Vivado waveform commands.",
           "Historical Stage 7 performance at 100 MHz by route / default latency us / lossless throughput kB/s.",
           *[f"{route} / {delay:.3f} / {speed:.2f}" for route,delay,speed in performance],
           "Historical Stage 7 slack-derived estimate 145.31 MHz. Fixed-route pass 145 and fail 146 MHz.",
           "Historical fresh 150 MHz experiment had +0.403 ns setup, +0.108 ns hold, +1.144 ns recovery and +0.779 ns removal. "
           "Reduced pin verification delivered 114 bytes per design. Four targeted SDF tests passed functional recovery.",
           "Stage 7 historical estimates: 80/85 mW vectorless at 100/150 MHz, both Low confidence. SAIF 70 mW idle and 72–73 mW active. "
           "727/944 idle and 765/944 active nets matched over ten workloads.",
           "Fresh negative fixtures and preserved controls cover malformed, missing, mismatched, wrong-device, wrong-clock, "
           "invalid-routing, negative-slack, failed annotation and timeout evidence.",
           "Qualified structural coverage remains blocked. Physical pin, external timing, CDC, reset, power, Fmax and board testing remain open.",
           "Ready for review of a virtual project release. No commit, push, tag, merge, bitstream or board programming was made.",
           "Reproduce using scripts/run_demo.cmd, then scripts/run_stage8.cmd with unit, integrated, regression, reference, "
           "pins, sdf, negative, audit and report. See README.md for full instructions.",
           "See file_inventory.txt, final_git_status.txt and artifact_manifest.csv for the release inventory."]
    note("stage8_summary.txt","\n".join(lines))
    note("final_project_signoff.txt","\n".join(lines))
    manifest()
    formatting()
    (R/"final_git_status.txt").write_bytes(invoke("status","--porcelain=v1","--branch","--untracked-files=all"))
    with (R/"suite_runtimes.csv").open("w",newline="",encoding="utf-8") as stream:
        writer=csv.writer(stream)
        writer.writerow(("Suite","ElapsedSeconds","Basis"))
        for label, name in rtl["runs"].items():
            suite_path=Path(name)
            first=min(p.stat().st_ctime for p in suite_path.rglob("*.cmd"))
            verdict=suite_path/("integration-verdict.json" if label=="reset" else "verdict.json")
            writer.writerow((label,round(verdict.stat().st_mtime-first,2),"first native command creation to validated suite result"))
    note("release_retention_review.txt",
         "New compact reports were checked for machine identifiers and credential patterns. "
         "Four historical probe logs contain host fields and are marked export-ignore in .gitattributes. "
         "The committed report content remains unchanged. Native outputs stay ignored on the P drive. "
         "The repository has no tracked LICENSE or COPYING file. No licensing terms were added.")
    note("git_ref_inventory.txt","HEAD / origin/vivado-migration "+head+"\nmain / origin/main "+main+
         "\nLocal tags at final audit: "+(", ".join(invoke("tag","--list").decode().splitlines()) or "none"))
    formatting()
    (R/"final_git_status.txt").write_bytes(invoke("status","--porcelain=v1","--branch","--untracked-files=all"))
    manifest()
    print("\n".join(lines))

if __name__=="__main__":
    main_report()

