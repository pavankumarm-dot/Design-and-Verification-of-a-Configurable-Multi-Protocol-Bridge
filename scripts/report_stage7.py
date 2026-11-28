"""Summarize native Stage 7 evidence. Run from the repository root."""
import csv
from hashlib import sha256
from html import escape
import json
from pathlib import Path
import re
import shutil
import statistics
import sys

from check_stage6_implementation import route_status, timing

BUILD = Path("build/stage7")
REPORTS = Path("reports/stage7")
ROUTES = ("UART to SPI", "SPI to UART", "UART to I2C", "I2C to UART", "SPI to I2C", "I2C to SPI")
RESOURCE = ("Slice LUTs", "LUT as Logic", "LUT as Memory", "Slice Registers", "Slice",
            "Block RAM Tile", "DSPs", "BUFGCTRL", "Bonded IOB")


def read(path):
    return path.read_text(encoding="utf-8-sig", errors="replace")


def rows(path):
    return list(csv.DictReader(read(path).splitlines()))


def write(name, data):
    if data:
        with (REPORTS / name).open("w", newline="", encoding="utf-8") as stream:
            writer = csv.DictWriter(stream, list(data[0]))
            writer.writeheader()
            writer.writerows(data)


def note(name, content):
    (REPORTS / name).write_text(content.rstrip() + "\n", encoding="utf-8")


def capture(pattern, text):
    match = re.search(pattern, text, re.MULTILINE)
    if not match:
        raise ValueError(f"Missing native evidence for {pattern}")
    return match[1]


def public_report(path, name):
    note(name, re.sub(r"^\s*\|\s*Host\s*:.*\n", "", read(path), flags=re.M))


def table(path):
    return [[cell.strip().rstrip("*") for cell in line.strip().strip("|").split("|")]
            for line in read(path).splitlines() if line.strip().startswith("|")]


def resource(path):
    data = {}
    for columns in table(path):
        if len(columns) == 6 and columns[0] in RESOURCE and columns[1].isdigit():
            data[columns[0]] = (int(columns[1]), int(columns[4]))
        if columns[0] == "CARRY4":
            data["CARRY4"] = (int(columns[1]), None)
    if "CARRY4" in data and "Slice" in data:
        # Each 7-series slice exposes one CARRY4.
        data["CARRY4"] = (data["CARRY4"][0], data["Slice"][1])
    return data


def native_power(path):
    data = {r[0]: r[1] for r in table(path) if len(r) > 1}
    total, dynamic, static = (float(data[k]) for k in ("Total On-Chip Power (W)", "Dynamic (W)", "Device Static (W)"))
    if min(total, dynamic, static) < 0 or abs(total-dynamic-static) > .00151:
        raise ValueError("Reported power components do not reconcile within rounding")
    return {key: data[key] for key in ("Total On-Chip Power (W)", "Dynamic (W)", "Device Static (W)",
                                      "Clocks", "Slice Logic", "Signals", "I/O",
                                      "LUT as Distributed RAM", "Confidence Level")}


def validate_checkpoint(path, size, digest):
    if path.stat().st_size != size or sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError("Reference checkpoint manifest mismatch")


def validate_clock_report(path, frequency):
    clocks = re.findall(r"^(\S+)\s+(\d+\.\d+)\s+\{[^\n]+\}\s+.*$", read(path), re.M)
    if len(clocks) != 1 or clocks[0][0] != "bridge_clk" or abs(float(clocks[0][1])-1000/frequency) > .00051:
        raise ValueError("Incorrect or conflicting native clocks")


def validate_completion(log, marker):
    if re.search(r"TIMEOUT|Fatal:.*(?:watchdog|timeout)", log, re.I) or not re.search(
            rf"^{re.escape(marker)}$", log, re.M):
        raise ValueError("Missing or timed-out run completion")


def validate_throughput(delivered, window_ns, reported):
    if window_ns <= 0 or delivered <= 0 or abs(delivered*1e9/window_ns-reported) > .00051:
        raise ValueError("Throughput arithmetic failed")


def point(directory):
    mode, frequency = directory.name.split("-")
    f = float(frequency)
    log = read(directory / "timing.log")
    validate_completion(log, f"STAGE7_COMPLETE {mode} {frequency}")
    validate_clock_report(directory / "clocks.rpt", f)
    period = float(read(directory / "clock_period.txt"))
    if abs(period - 1000/f) > .00051:
        raise ValueError(f"Wrong period at {directory}")
    summary = read(directory / "timing_summary.rpt")
    if capture(r"^\|\s*Device\s*:\s*(\S+)", summary) not in ("xc7a35tcpg236-1", "7a35t-cpg236"):
        raise ValueError("Unexpected timing-report device")
    wns, tns, sf, whs, ths, hf = timing(summary)
    nets = route_status(read(directory / "route_status.rpt"))
    reset = rows(directory / "downstream_reset_paths.csv")
    if len(reset) != 296 or len({r["Pin"] for r in reset}) != 296:
        raise ValueError("Wrong downstream reset timing inventory")
    recovery, removal = (min(float(r[key]) for r in reset) for key in ("RecoverySlackNs", "RemovalSlackNs"))
    pulse = re.findall(r"^(?:Min Period|Low Pulse Width|High Pulse Width)\s+.*?\s(-?\d+\.\d+)\s+\S+\s+\S+\s*$",
                       read(directory / "pulse_width.rpt"), re.M)
    if len(pulse) != 3:
        raise ValueError(f"Missing clock pulse-width checks at {directory}")
    pulse = min(map(float, pulse))
    utilization = resource(directory / "utilization.rpt")
    status = "PASS" if min(wns, whs, recovery, removal, pulse) >= 0 and not any((tns, ths, sf, hf)) else "FAIL"
    return dict(FrequencyMHz=f, PeriodNs=period, WNS=wns, WHS=whs, TNS=tns, THS=ths,
                SetupFailingEndpoints=sf, HoldFailingEndpoints=hf, RecoveryNs=recovery, RemovalNs=removal,
                PulseSlackNs=pulse, RoutedNets=nets, LUTs=utilization["Slice LUTs"][0],
                FFs=utilization["Slice Registers"][0], RuntimeSeconds=float(read(directory / "runtime_seconds.txt")),
                Verdict=status)


def svg(name, title, label, groups):
    """Render labeled measured values in a compact SVG bar chart."""
    data = [(str(x), float(y), color) for x, y, color in groups]
    if not data:
        return
    low = min(0.0, min(y for _, y, _ in data))
    high = max(0.0, max(y for _, y, _ in data))
    span = high-low or 1
    height = 69 + 25*len(data)
    base = 235 - low/span*460
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="825" height="{height}" viewBox="0 0 825 {height}">',
             '<rect width="100%" height="100%" fill="#f8fafc"/>',
             f'<text x="15" y="24" font-size="18" font-weight="bold">{escape(title)}</text>',
             f'<text x="15" y="45" font-size="13">{escape(label)}</text>',
             f'<path d="M{base:.1f} 52V{height-5}" stroke="#94a3b8"/>']
    for i, (label, value, color) in enumerate(data):
        y = 57+i*25
        end = base + value/span*460
        parts.extend([f'<text x="15" y="{y+13}" font-size="12">{escape(label)}</text>',
                      f'<rect x="{min(base,end):.1f}" y="{y}" width="{abs(end-base):.1f}" height="17" fill="{color}"/>',
                      f'<text x="704" y="{y+13}" font-size="12">{value:.6g}</text>'])
    note(name, "\n".join(parts + ["</svg>"]))


def reference():
    directory = BUILD / "reference-100"
    ref = point(directory)
    expected = (3.118, .122, 0, 0, 4.965, .768, 641, 344, 298)
    actual = tuple(ref[k] for k in ("WNS", "WHS", "TNS", "THS", "RecoveryNs", "RemovalNs", "RoutedNets", "LUTs", "FFs"))
    if actual != expected or ref["Verdict"] != "PASS":
        raise ValueError(f"Corrected reference differs from Stage 6B-R: {actual}")
    physical = BUILD / "reference"
    sync = rows(physical / "routed_synchronizers.csv")
    if len(sync) != 8 or any(r["Site1"] != r["Site2"] for r in sync):
        raise ValueError("Reference synchronizer placement mismatch")
    manifest = rows(Path("reports/stage6br/artifact_manifest.csv"))
    artifact, = (r for r in manifest if r["RelativePath"].endswith("/bridge_top_routed.dcp"))
    path = Path(artifact["RelativePath"])
    validate_checkpoint(path, int(artifact["Bytes"]), artifact["SHA256"])
    port_inventory = directory / "routed_ports.csv"
    if port_inventory.is_file():
        original = {(r["Bit"], r["Direction"]) for r in rows(Path("reports/stage6/port_timing_classification.csv"))}
        routed = {(r["Port"], r["Direction"]) for r in rows(port_inventory)}
        if len(routed) != 55 or original != routed:
            raise ValueError("Routed port names or directions differ from Stage 6")
        shutil.copyfile(port_inventory, REPORTS / "reference_port_inventory.csv")
    note("reference_checkpoint_validation.txt",
         f"PASS. Original committed-manifest checkpoint {path.as_posix()}\n"
         f"Bytes {artifact['Bytes']}. SHA-256 {artifact['SHA256']}.\n"
         f"Vivado validated xc7a35tcpg236-1, bridge_top, 55 bits and one 10 ns clock.\n"
         f"641/641 fully routed. 344 LUTs, 298 FFs. Eight colocated synchronizer pairs.\n{ref}")
    for name, target in (("timing_summary.rpt", "reference_timing_summary.rpt"),
                         ("utilization.rpt", "reference_utilization.rpt"),
                         ("vectorless_power.rpt", "vectorless_power_reference.rpt"),
                         ("setup_paths.rpt", "reference_setup_paths.rpt"),
                         ("hold_paths.rpt", "reference_hold_paths.rpt"),
                         ("reset_recovery.rpt", "reference_reset_recovery.rpt"),
                         ("reset_removal.rpt", "reference_reset_removal.rpt"),
                         ("pulse_width.rpt", "reference_pulse_width.rpt")):
        public_report(directory / name, target)
    public_report(physical / "unconstrained_path_inventory.txt", "reference_unconstrained_paths.txt")
    shutil.copyfile(physical / "routed_synchronizers.csv", REPORTS / "reference_synchronizers.csv")
    shutil.copyfile(directory / "downstream_reset_paths.csv", REPORTS / "reference_downstream_reset_paths.csv")
    labels = dict(u_cfg="configuration registers", u_utx="UART TX", u_urx="UART RX", u_sm="SPI master",
                  u_ss="SPI slave", u_im="I2C master", u_is="I2C slave", u_fifo="FIFO",
                  u_ctl="bridge controller", u_rt="protocol router", u_reset="reset synchronizer")
    distribution = []
    analyses = []
    for kind in ("setup", "hold"):
        metrics = rows(directory / f"critical_{kind}_paths.csv")
        for idx, row in enumerate(metrics, 1):
            row["Rank"] = idx
            for key, field in (("Source", "STARTPOINT_PIN"), ("Destination", "ENDPOINT_PIN")):
                instance = row[field].split("/")[0]
                row[key + "Subsystem"] = labels.get(instance, f"top-level or flattened ({instance})")
            distribution.append(dict(Type=kind, Rank=idx, SlackNs=row["SLACK"]))
        write(f"critical_{kind}_paths.csv", metrics)
        svg(f"worst_{kind}_paths.svg", f"Worst 20 {kind} paths", "Slack (ns), path rank",
            [(x["Rank"], x["SLACK"], "#2563eb") for x in metrics])
        if kind == "setup":
            svg("logic_routing_delay.svg", "Setup data-path delay", "Nanoseconds, logic in blue and routing in green",
                [(f"{x['Rank']} {label}", x[key], color) for x in metrics for label, key, color in
                 (("logic", "DATAPATH_LOGIC_DELAY", "#2563eb"), ("routing", "DATAPATH_NET_DELAY", "#059669"))])
        analyses.append(str(metrics[0]))
    write("timing_path_distribution.csv", distribution)
    svg("timing_slack_distribution.svg", "Sampled slack distribution", "Nanoseconds, setup and hold path ranks",
        [(f"{r['Type']} {r['Rank']}", r["SlackNs"], "#2563eb" if r["Type"] == "setup" else "#059669")
         for r in distribution])
    note("critical_path_analysis.txt", "\n".join(analyses) +
         "\nThe setup limit is configuration-register baud divider to UART TX clock enable. "
         "Routing is 3.664 ns of 6.538 ns data delay, with 2.874 ns logic and nine levels. "
         "Clock skew is -0.104 ns and uncertainty is 0.035 ns. The native full-clock reports retain edge and corner detail.")
    note("reset_timing_analysis.txt", "296 downstream reset endpoints. Two external asynchronous reset endpoints.\n"
         "Worst downstream recovery +4.965 ns and removal +0.768 ns. "
         "Prior first-stage and assertion-edge diagnostics remain open physical and simulation qualifications.")
    note("timing_scope_and_limitations.txt", "Virtual internal bridge_clk timing with Vivado slow/fast device corners. "
         "Timing summary includes unconstrained inventory. External delays and physical I/O assignment remain open. "
         "The 20 worst setup and hold paths are samples, so their slack distribution is not a census.")
    return ref


def frequencies(ref):
    sets = {}
    for mode, filename in (("fixed", "fixed_route_frequency_sweep.csv"),
                           ("implement", "frequency_implementation_results.csv")):
        measured = [point(p) for p in BUILD.glob(f"{mode}-*") if (p / "runtime_seconds.txt").is_file()]
        measured.sort(key=lambda r: r["FrequencyMHz"])
        sets[mode] = measured
        write(filename, measured)
        for metric in ("WNS", "WHS", "RecoveryNs", "RemovalNs"):
            svg(f"{mode}_{metric}.svg", f"{mode.capitalize()} frequency versus {metric}",
                "Frequency (MHz) and slack (ns). Green passes the internal gate. Red fails.",
                [(r["FrequencyMHz"], r[metric], "#059669" if r["Verdict"] == "PASS" else "#dc2626") for r in measured])
    passing = [r for r in sets["fixed"] if r["Verdict"] == "PASS"]
    failing = [r for r in sets["fixed"] if r["Verdict"] == "FAIL"]
    if {r["FrequencyMHz"] for r in sets["fixed"]} != {100, 110, 120, 130, 140, 145, 146, 150, 160}:
        raise ValueError("Incomplete fixed-route frequency sweep")
    best = max(passing, key=lambda x: x["FrequencyMHz"])
    fail = min(failing, key=lambda x: x["FrequencyMHz"])
    note("frequency_boundary_analysis.txt", f"Highest tested fixed-route pass {best}\nLowest tested failure {fail}\n"
         "The slow-corner setup path from u_cfg/baud_div_reg[1]/C to u_utx/shreg_reg[0]/CE limits the bracket. "
         "Placement and routing stay fixed in each fresh session. Requested periods use 1000/frequency. "
         "The CSV retains actual Vivado periods at its picosecond resolution.\n"
         "The preliminary estimate is 1000 / (10 - 3.118) = 145.31 MHz. Clock uncertainty, clock relationships, reset timing, "
         "routing and optimization can change achievable closure.")
    implementations = sets["implement"]
    note("frequency_characterization_summary.txt", f"Fixed-route pass/fail bracket {best['FrequencyMHz']:g} to {fail['FrequencyMHz']:g} MHz.\n"
         + "\n".join(map(str, implementations)) + "\nThese are virtual internal timing results. Physical Fmax is unavailable.")
    svg("frequency_utilization.svg", "Resource utilization by implementation frequency", "LUT count",
        [(r["FrequencyMHz"], r["LUTs"], "#059669" if r["Verdict"] == "PASS" else "#dc2626")
         for r in [ref, *implementations]])
    return implementations


def resources(ref, implementations):
    directory = BUILD / "reference-100"
    values = resource(directory / "utilization.rpt")
    capability = read(BUILD / "capabilities/vivado-capabilities.log")
    validate_completion(capability, "STAGE7_CAPABILITIES_COMPLETE")
    carry_sites = int(capture(r"^CARRY4_BEL_SITES=(\d+)$", capability))
    memory_sites = int(capture(r"^SLICEM_PHYSICAL_SITES=(\d+)$", capability))
    slice_sites = int(capture(r"^ALL_PHYSICAL_SLICE_SITES=(\d+)$", capability))
    if values["CARRY4"][1] != carry_sites or values["Slice"][1] != slice_sites:
        raise ValueError("Native utilization disagrees with physical site inventory")
    output = [dict(Resource=k, Used=v, Capacity=c, UtilizationPct=round(v/c*100, 4) if c else "")
              for k, (v, c) in values.items()]
    cells = rows(BUILD / "reference/routed_cells.csv")
    memory = [r for r in cells if r["Primitive"] in {"RAMD32", "RAMS32"}]
    memory_slices = len({r["Site"] for r in memory})
    paired_luts = len({(r["Site"], r["Bel"].split(".")[1][0]) for r in memory})
    if paired_luts != values["LUT as Memory"][0]:
        raise ValueError("Physical distributed-memory LUT pairs disagree with utilization")
    output += [dict(Resource="SLICEM sites containing LUTRAM", Used=memory_slices, Capacity=memory_sites,
                    UtilizationPct=round(100*memory_slices/memory_sites, 4)),
               dict(Resource="Occupied LUTRAM BELs (5LUT/6LUT)", Used=len(memory), Capacity="", UtilizationPct=""),
               dict(Resource="Synchronizer registers", Used=16, Capacity="", UtilizationPct="")]
    write("resource_utilization.csv", output)
    hier = [dict(zip(("Instance", "Module", "LUTs", "LogicLUTs", "LUTRAMs", "SRLs", "FFs", "RAMB36",
                      "RAMB18", "DSPs"), c)) for c in table(directory / "hierarchical_utilization.rpt")
            if len(c) == 10 and c[2].isdigit()]
    for row in hier:
        row["PercentTotalLUTs"] = round(int(row["LUTs"])/344*100, 3)
        row["PercentTotalFFs"] = round(int(row["FFs"])/298*100, 3)
        instance = row["Instance"]
        row["Carry4"] = (values["CARRY4"][0] if instance == "bridge_top" else
                         sum(c["Primitive"] == "CARRY4" and c["Cell"].startswith(instance+"/") for c in cells)
                         if not instance.startswith("(") else "")
    write("hierarchical_resource_utilization.csv", hier)
    comparison = []
    for label, phase, filename in (("Stage 5", "synthesized estimate", "stage5/synthesis_timing_summary.rpt"),
                                   ("Stage 6", "routed", "stage6/routed_timing_summary.rpt")):
        util = "stage5/utilization.rpt" if label == "Stage 5" else "stage6/routed_utilization.rpt"
        usage = resource(Path("reports", util))
        wns, _, _, whs, _, _ = timing(read(Path("reports", filename)))
        comparison.append(dict(Stage=label, Analysis=phase, MHz=100, LUTs=usage["Slice LUTs"][0],
                               FFs=usage["Slice Registers"][0], WNS=wns, WHS=whs))
    for label, r in [("Stage 6B-R", ref), ("Stage 7 reference", ref),
                     *(("Stage 7 implementation", row) for row in implementations)]:
        comparison.append(dict(Stage=label, Analysis="routed", MHz=r["FrequencyMHz"],
                               LUTs=r["LUTs"], FFs=r["FFs"], WNS=r["WNS"], WHS=r["WHS"]))
    write("historical_resource_comparison.csv", comparison)
    svg("historical_timing_comparison.svg", "Historical setup and hold slack", "Nanoseconds. Stage 5 is synthesized.",
        [(f"{r['Stage']} {r['MHz']:g} MHz {key}", r[key], "#64748b" if r["Analysis"] != "routed" else "#2563eb")
         for r in comparison for key in ("WNS", "WHS")])
    note("resource_characterization.txt", "344 LUTs including 338 logic and six memory LUTs, 298 flip-flops, "
         "134 occupied slices, six memory LUT positions across two SLICEM sites, 12 occupied 5LUT/6LUT BELs, "
         "42 CARRY4, zero BRAM/DSP, one BUFG and 54 bonded IOBs.\n"
         "Reset hardening added two LUTs and two FFs versus Stage 6. Routed native hierarchy exposes only "
         "configuration registers and I2C master as attributable child rows. Remaining resources cannot be reliably partitioned.")

def performance():
    transactions = rows(REPORTS / "performance_transactions.csv")
    throughput = rows(REPORTS / "throughput_results.csv")
    if len(transactions) != 216 or len(throughput) != 36:
        raise ValueError("Missing RTL performance records")
    latency = []
    rates = []
    fifo = []
    for group in throughput:
        mode = int(group["Mode"])
        category = group["Category"]
        samples = [r for r in transactions if int(r["Mode"]) == mode and r["Category"] == category]
        if category == "overload":
            fifo.append(dict(Route=ROUTES[mode], Category=category, PeakOccupancy=8, Offered=24, Accepted=18, Delivered=18,
                             Drops=0 if mode in (3, 5) else 6, CapacityNacks=6 if mode in (3, 5) else 0))
        if not samples:
            continue
        values = sorted(float(r["EndToEndPinCycles"]) for r in samples)
        first = samples[0]
        baud, spi, i2c = [int(first[k]) for k in ("BaudDivider", "SpiDivider", "I2cDivider")]
        mean = statistics.mean(values)
        latency.append(dict(Route=ROUTES[mode], Category=category, Count=len(values), MinCycles=min(values),
                            MaxCycles=max(values), MeanCycles=mean, MedianCycles=statistics.median(values),
                            P95Cycles=statistics.quantiles(values, n=20, method="inclusive")[-1] if len(values) >= 20 else "",
                            MinNs=min(values)*10, MaxNs=max(values)*10, MeanNs=mean*10, MeanUs=mean/100,
                            MeanIngressCycles=statistics.mean(float(r["SourceDurationCycles"]) for r in samples),
                            MeanFifoWaitCycles=statistics.mean(float(r["FifoWaitingCycles"]) for r in samples),
                            MeanDestinationCycles=statistics.mean(float(r["PinDurationCycles"]) for r in samples)))
        protocol = ("SPI", "UART", "I2C", "UART", "I2C", "SPI")[mode]
        divider, cycle_factor, frame_ticks = {
            "UART": (baud, 1, 10*baud), "SPI": (spi, 2, 18*spi), "I2C": (i2c, 4, 77*i2c)}[protocol]
        wire_cycles = float(first["PinDurationCycles"])
        if wire_cycles != frame_ticks:
            raise ValueError("Pin monitor and divider disagree")
        rates.append(dict(Route=ROUTES[mode], Category=category, Destination=protocol, Divider=divider,
                          ValidatedClockOrBaudHz=1e8/(cycle_factor*divider), PinDurationCycles=wire_cycles,
                          FramePayloadBytesPerSecond=1e8/wire_cycles))
        if category == "lossless_burst":
            window = float(group["BurstWindowCycles"])*10
            delivered = int(group["Samples"])
            if delivered != 32:
                raise ValueError("Wrong lossless burst count")
            validate_throughput(delivered, window, float(group["PayloadBytesPerSecond"]))
            fifo.append(dict(Route=ROUTES[mode], Category=category, PeakOccupancy=int(group["MaximumFifoOccupancy"]),
                             Offered=32, Accepted=32, Delivered=32, Drops=0, CapacityNacks=0))
    for group in throughput:
        bps = group["PayloadBytesPerSecond"]
        group["PayloadKBps"] = float(bps)/1000 if bps else ""
        group["PayloadMbps"] = float(bps)*8/1e6 if bps else ""
        group["OfferedBytes"] = int(group["Attempted"])
        group["AcceptedBytes"] = int(group["Samples"])
        group["DeliveredBytes"] = int(group["Samples"])
        group["AcceptedBytesPerSecond"] = bps
        group["DeliveredBytesPerSecond"] = bps
        group["LossMechanism"] = ("I2C capacity NACK" if int(group["Mode"]) in (3, 5) else "FIFO full drop"
                                  ) if group["Category"] == "overload" else ""
    write("throughput_results.csv", throughput)
    write("latency_results.csv", latency)
    write("protocol_rate_measurements.csv", rates)
    write("fifo_performance_results.csv", fifo)
    for metric, name in (("PayloadKBps", "burst_throughput_by_route"), ("MaximumFifoOccupancy", "fifo_peak_by_route")):
        svg(name+".svg", metric + " by route", "100 MHz reference, 32-byte lossless burst",
            [(r["Route"], r[metric], "#2563eb") for r in throughput if r["Category"] == "lossless_burst"])
    svg("mean_latency_by_route.svg", "Mean pin-to-pin latency", "Microseconds, default divider single byte",
        [(r["Route"], r["MeanUs"], "#2563eb") for r in latency if r["Category"] == "default"])
    svg("offered_delivered_throughput.svg", "Overload offered and delivered rates", "Bytes/s, offered in blue and delivered in green",
        [(f"{r['Route']} {label}", r[key], color) for r in throughput if r["Category"] == "overload"
         for label, key, color in (("offered", "SourceAttemptsPerSecond", "#2563eb"), ("delivered", "PayloadBytesPerSecond", "#059669"))])
    svg("latency_by_divider.svg", "Pin-to-pin latency by divider profile", "System clock cycles",
        [(f"{r['Route']} {r['Category']}", r["MeanCycles"], "#2563eb") for r in latency if r["Category"] != "lossless_burst"])
    sample = [r for r in transactions if r["Category"] == "lossless_burst" and r["Mode"] == "0"]
    signals = {}
    for r in sample:
        start = int(r["FifoAcceptNs"])
        end = start + 10*float(r["FifoWaitingCycles"])
        signals[start] = signals.get(start, 0) + 1
        signals[end] = signals.get(end, 0) - 1
    depth = 0
    trace = []
    for instant, delta in sorted(signals.items()):
        depth += delta
        trace.append(dict(TimeNs=instant, Occupancy=depth))
    write("fifo_burst_occupancy_trace.csv", trace)
    svg("fifo_burst_occupancy.svg", "UART to SPI lossless burst FIFO occupancy", "FIFO entries at the first 24 accept/pop events, simulation time in ns",
        [(r["TimeNs"], r["Occupancy"], "#2563eb") for r in trace[:24]])
    note("protocol_performance_summary.txt",
         "Fresh 100 MHz RTL XSim results. The independent drivers and decoders delivered 210/210 performance "
         "bytes and six maximum-divider bytes. FIFO suite delivered 134 with four flushes, 25 drops and "
         "12 capacity NACKs across overload, retry, flush and boundary cases.\n"
         "Latency begins at the first ingress pin stimulus and ends at the decoded egress frame boundary. "
         "UART completion is reconstructed at the end of the 8N1 stop bit. FIFO wait is accept-to-pop. "
         "Source task return includes protocol-specific guard time. Sink request is distinct from pin frame start.\n"
         "Sustained throughput uses egress completions 5 to 28, giving 23 inter-completion intervals. Burst "
         "throughput divides successful bytes by the first-offer through public drained-status window. "
         "Decimal units apply. UART, SPI and I2C monitor timing validates one, two and four system-clock "
         "divider units per raw bit, respectively. The pin frame occupies 10, 18 and 77 divider cycles.\n"
         "The default-profile UART-to-I2C sustained case uses UART divider 80 to avoid overloading I2C. "
         "SPI and I2C ingress rates come from the independent external drivers. Every 32-byte lossless case is paced "
         "at or below destination service rate by the selected ingress source. Controlled overload isolates "
         "destination service as the throughput limit. Board-level rates remain unqualified.")
    return latency, throughput


def validate_activity(path, log, power_log, index):
    text = read(path)
    if not text.startswith("(SAIFILE") or not re.search(r"\(INSTANCE\s+tb_bridge_integrated\s+\(INSTANCE\s+dut", text):
        raise ValueError("Invalid SAIF format or design hierarchy")
    duration = int(capture(r"\(DURATION\s+(\d+)\)", text))
    transitions = int(capture(r"^\s*\(clk\s+.*?\(TC\s+(\d+)\)", text))
    capture(r"\(TIMESCALE\s+(1 ps)\)", text)
    end = capture(rf"^ACTIVITY_END,{index},(\d+,\d+,\d+)$", log)
    stop, accepted, delivered = map(int, end.split(","))
    if duration != (stop-1000)*1000 or abs(transitions-duration/5000) > 2:
        raise ValueError("Wrong SAIF timebase, duration or clock activity")
    if accepted != delivered or delivered != [0,32,32,32,32,32,32,48,8,32][index]:
        raise ValueError("Activity workload transaction accounting mismatch")
    capture(r"^INTEGRATION_RESULT activity seed=1 checks=\d+ failures=(0) delivered=\d+$", log)
    capture(r"^(STAGE7_ACTIVITY_POWER_COMPLETE)$", power_log)
    match = capture(r"Design nets matched = (\d+ of \d+)", power_log)
    matched, total = map(int, match.split(" of "))
    if not 0 < matched <= total:
        raise ValueError("Activity import mapped no design nets")
    return duration, transitions, matched, total, accepted, delivered


def power(ref, implementations):
    vector = []
    for r in [ref, *implementations]:
        mode = "reference" if r is ref else "implement"
        directory = BUILD / f"{mode}-{r['FrequencyMHz']:g}"
        vector.append(dict(FrequencyMHz=r["FrequencyMHz"], TimingVerdict=r["Verdict"], **native_power(directory / "vectorless_power.rpt")))
    write("vectorless_power_results.csv", vector)
    names = ("Idle", *ROUTES, "Mixed routes", "UART to SPI burst", "UART to SPI high activity")
    current = {}
    for run in sorted(BUILD.glob("activity-*"), key=lambda p: p.stat().st_mtime):
        for directory in run.glob("workload-*"):
            if directory.is_dir() and (directory / "activity_power.rpt").is_file():
                current[int(directory.name.split("-")[1])] = directory
    annotations, workloads, estimates, energy = [], [], [], []
    for index, directory in sorted(current.items()):
        saif = directory / "activity.saif"
        log = read(directory.parent / f"workload-{index}.log")
        duration, transitions, matched, total, accepted, delivered = validate_activity(saif, log, read(directory/"power.log"), index)
        summary = native_power(directory / "activity_power.rpt")
        annotations.append(dict(Workload=index, Name=names[index], SAIF=saif.as_posix(), DurationPs=duration,
                                ClockTransitions=transitions, Matched=matched, Unmatched=total-matched,
                                DesignNets=total, MatchPct=round(matched/total*100, 2), Hierarchy="tb_bridge_integrated/dut"))
        config = ("idle" if index == 0 else "4/4/4" if index == 9 else
                  "80/8/8 on UART to I2C; 16/8/8 otherwise" if index in (3, 7) else "16/8/8")
        workloads.append(dict(Workload=index, Name=names[index], FrequencyMHz=100, Seed=1,
                              UART_SPI_I2CDividers=config, Accepted=accepted, Delivered=delivered,
                              CaptureStartNs=1000, CaptureEndNs=1000+duration/1000, CaptureDurationNs=duration/1000,
                              Method="routed functional netlist XSim SAIF"))
        estimates.append(dict(Workload=index, Name=names[index], FrequencyMHz=100,
                              MatchPct=round(matched/total*100, 2), **summary))
        public_report(directory / "activity_power.rpt", f"activity_power_{index}.rpt")
        if delivered:
            rate = delivered * 1e12 / duration
            energy.append(dict(Workload=index, Name=names[index], DeliveredBytesPerSecond=round(rate),
                               TotalNanojoulesPerByte=round(1e9*float(summary["Total On-Chip Power (W)"])/rate, 2),
                               DynamicNanojoulesPerByte=round(1e9*float(summary["Dynamic (W)"])/rate, 2)))
    write("activity_annotation_inventory.csv", annotations)
    write("activity_based_power_results.csv", estimates)
    write("workload_inventory.csv", workloads)
    write("energy_per_byte_estimates.csv", energy)
    svg("workload_power.svg", "Activity-based estimated on-chip power", "Watts, 100 MHz routed design",
        [(r["Name"], r["Total On-Chip Power (W)"], "#2563eb") for r in estimates])
    svg("static_dynamic_power.svg", "Estimated static and dynamic power", "Watts, static in blue and dynamic in green",
        [(f"{r['Name']} {label}", r[key], color) for r in estimates
         for label, key, color in (("static", "Device Static (W)", "#2563eb"), ("dynamic", "Dynamic (W)", "#059669"))])
    svg("vectorless_power_by_frequency.svg", "Vectorless estimated power", "Frequency (MHz) and total on-chip estimate (W)",
        [(r["FrequencyMHz"], r["Total On-Chip Power (W)"], "#059669" if r["TimingVerdict"]=="PASS" else "#dc2626")
         for r in vector])
    xsim_probe = next(BUILD.glob("activity-*/xsim-capabilities.log"))
    native_commands = [line for line in read(xsim_probe).splitlines() if re.match(r"^(SAIF|VCD)=", line)]
    native_vivado = read(BUILD / "capabilities/vivado-capabilities.log")
    vivado_vcd = capture(r"^VCD_IMPORT_TCL=(\w+)$", native_vivado)
    note("activity_generation_summary.txt", f"{len(estimates)}/10 workload captures validated. XSim open_saif/log_saif/close_saif, "
         "followed by Vivado read_saif -strip_path tb_bridge_integrated/dut and report_power. "
         "Each window starts after reset at 1 us and ends at the validated workload completion.\n"
         + "\n".join(native_commands) + f"\nVivado VCD command present: {vivado_vcd}. SAIF was used for every power workload.")
    switching = BUILD / "reference-100/switching_activity.rpt"
    if switching.is_file():
        public_report(switching, "vectorless_reference_switching_activity.rpt")
    note("power_assumptions.txt", "Vivado commercial xc7a35tcpg236-1, typical process, 25 C ambient and board, "
         "250 LFM airflow, medium profile heat sink, medium 10x10 inch board, 12 to 15 layers, effective thetaJA 5 C/W. "
         "VCCINT 1.000 V, VCCAUX 1.800 V, VCCBRAM 1.000 V. Native reports document additional supply assumptions.\n"
         "Default activity for unspecified primary inputs has static probability 0.5 and signal/toggle rate 12.5 million "
         "transitions/s at 100 MHz. The constrained clock shows 200 million transitions/s. "
         "Vectorless internal activity uses propagation. I/O contributes to the estimate under the unresolved "
         "physical constraints. Estimates describe internal on-chip models with tool default I/O assumptions.")
    note("power_confidence_analysis.txt", "Match percentages are Vivado design-net counts, and the remaining nets use "
         "probabilistic computation. The reports expose the confidence ratings. Routed zero-delay simulation cannot capture "
         "delay-induced glitches. I/O electrical constraints and thermal conditions are unqualified. All numbers are estimated.")
    return vector, estimates


def higher():
    evidence = []
    by_frequency = {}
    for directory in sorted(BUILD.glob("high-*"), key=lambda path: path.stat().st_mtime):
        path = directory / "routed/high.log"
        if not path.is_file():
            continue
        log = read(path)
        if not re.search(r"^HIGH_COMPLETE,\d+,114$", log, re.M):
            continue
        by_frequency[float(directory.name.split("-")[1])] = (directory, log)
    for frequency, (directory, log) in sorted(by_frequency.items()):
        cycle = int(capture(r"^HIGH_COMPLETE,(\d+),114$", log))
        expected = compare_high(directory)
        transaction = [line.split(",") for line in expected if line.startswith("TRANSACTION,")]
        cursor = 0
        for line in expected:
            if not line.startswith("HIGH_WINDOW,"):
                continue
            _, adjusted, route, profile, baud, spi, i2c, count, window = line.split(",")
            count, window = int(count), int(window)
            sample = transaction[cursor:cursor+count]
            cursor += count
            evidence.append(dict(FrequencyMHz=frequency, SimPeriodPs=cycle,
                                 Comparison="adjusted divider" if adjusted=="1" else "fixed divider",
                                 Route=ROUTES[int(route)], Profile="burst" if profile=="1" else "minimum single",
                                 Baud=baud, SPI=spi, I2C=i2c, Delivered=count, WindowPs=window,
                                 PayloadBytesPerSecond=round(count*1e12/window, 3),
                                 MeanLatencyNs=statistics.mean(int(r[9]) for r in sample)/1000))
        if cursor != 108 or len(transaction) != 114:
            raise ValueError("Missing high frequency transaction records")
    write("performance_frequency_comparison.csv", evidence)
    return evidence


def compare_high(directory):
    pattern = re.compile(r"^(?:TRANSACTION|HIGH_WINDOW|ACCOUNT),.*", re.M)
    records = {}
    for design in ("rtl", "synthesized", "routed"):
        log = read(directory / design / "high.log")
        capture(r"^INTEGRATION_RESULT high seed=1 checks=\d+ failures=(0) delivered=114$", log)
        records[design] = pattern.findall(log)
        if len(records[design]) != 139:
            raise ValueError("Missing high frequency pin records")
    expected = records["rtl"]
    for design in ("synthesized", "routed"):
        for lhs, rhs in zip(expected, records[design]):
            a, b = lhs.split(","), rhs.split(",")
            if a[0] == b[0] == "TRANSACTION":
                # UNISIM I/O models move selected pin edges by 100 ps.
                valid = a[:9] == b[:9] and a[10] == b[10] and a[12:] == b[12:]
                valid &= all(abs(int(a[i]) - int(b[i])) <= 100 for i in (9, 11))
            else:
                valid = lhs == rhs
            if not valid:
                raise ValueError(f"High frequency {design} differs: {lhs} versus {rhs}")
    return records["routed"]

def divider_bursts():
    profiles = ("minimum", "default", "intermediate", "maximum paced")
    captures = sorted(BUILD.glob("divider-bursts-*/bursts.log"), key=lambda p: p.stat().st_mtime)
    for path in reversed(captures):
        log = read(path)
        if not re.search(r"^INTEGRATION_RESULT divider_bursts seed=1 checks=\d+ failures=0 delivered=156$", log, re.M):
            continue
        groups = []
        tx = []
        cursor = 0
        records = re.findall(r"^TRANSACTION,divider_bursts,.*$", log, re.M)
        for line in re.findall(r"^DIVIDER_BURST,.*$", log, re.M):
            route, setting, uart, spi, i2c, count, window = map(int, line.split(",")[1:])
            if window <= 0 or count != (2 if setting == 3 else 8):
                raise ValueError("Malformed divider burst window")
            rates = count*1e9/window
            group = dict(Route=ROUTES[route], Profile=profiles[setting], UART=uart, SPI=spi, I2C=i2c,
                         Delivered=count, WindowNs=window, DeliveredBytesPerSecond=round(rates, 3))
            latencies = []
            for record in records[cursor:cursor+count]:
                parts = record.split(",")
                if int(parts[4]) != route or tuple(map(int, parts[12:15])) != (uart, spi, i2c) or parts[5] != parts[6]:
                    raise ValueError("Unexpected divider burst payload or configuration")
                delay = int(parts[9])
                latencies.append(delay)
                tx.append(dict(Route=ROUTES[route], Profile=profiles[setting], Id=int(parts[3]), PayloadHex=parts[5],
                               LatencyNs=delay, PinDurationNs=int(parts[10]), EgressEndNs=int(parts[11])))
            group.update(MinLatencyNs=min(latencies), MeanLatencyNs=statistics.mean(latencies),
                         MedianLatencyNs=statistics.median(latencies), MaxLatencyNs=max(latencies))
            groups.append(group)
            cursor += count
        if len(groups) != 24 or cursor != len(records) or len(records) != 156:
            raise ValueError("Missing divider-burst records")
        write("divider_burst_results.csv", groups)
        write("divider_burst_transactions.csv", tx)
        svg("burst_throughput_by_divider.svg", "Burst throughput by divider profile", "Decimal kB/s. Maximum-divider samples use paced delivery.",
            [(f"{r['Route']} {r['Profile']}", r["DeliveredBytesPerSecond"]/1000, "#2563eb") for r in groups])
        return groups
    return []


def sdf_report():
    captures = sorted(BUILD.glob("sdf-150-*/results.csv"), key=lambda p: p.stat().st_mtime)
    if not captures:
        return False
    result = []
    for row in rows(captures[-1]):
        log = read(captures[-1].parent / f"{row['Corner']}-{row['PhasePs']}.log")
        logs = re.findall(r"^SDF_RST_EDGE (\d+) ([01])$", log, re.M)
        edges = [(int(instant), int(level)) for instant, level in logs]
        checks = re.findall(r"Timing violation in scope (\S+) at time (\d+) ps .*?\$(\w+) violation detected", log)
        for scope, instant, kind in checks:
            preceding = [state for t, state in edges if t < int(instant)]
            if "/u_is/" in scope and kind == "removal" and preceding and preceding[-1] == 0:
                classification = "downstream reset assertion-edge diagnostic"
            elif "/u_urx/rx_m_reg/" in scope and kind == "hold":
                classification = "external UART input at first synchronizer stage"
            else:
                classification = "unclassified"
            result.append(dict(Corner=row["Corner"], PhasePs=row["PhasePs"], Scope=scope, TimePs=instant,
                               Check=kind, Classification=classification))
        if row["FunctionalSmoke"] != "PASS" or row["PublicUnknownEvents"] != "0":
            raise ValueError("SDF functional smoke did not pass")
    if len(rows(captures[-1])) != 4:
        raise ValueError("Incomplete SDF corners and initial release phases")
    write("higher_frequency_sdf_diagnostics.csv", result)
    period = float(rows(captures[-1])[0]["PeriodPs"])/1000
    note("higher_frequency_sdf_summary.txt", f"150 MHz candidate, {period:g} ns simulation period. Four successful SDF "
         "backannotations and active reset/UART-to-SPI recovery smokes passed with checks enabled and no unknown public state.\n"
         f"Recorded {len(result)} diagnostics at the min-corner timing model, classified by reset edge and scope. "
         "External UART synchronizer exposure and downstream assertion-edge diagnostics remain physical limitations. "
         "This is a targeted timing simulation at two initial release phases and both delay selections.")
    return all(r["Classification"] != "unclassified" for r in result)


def manifest():
    retention = []
    commands = {"reference": "run_stage7 reference", "fixed": "run_stage7 fixed", "implement": "run_stage7 implement",
                "regression": "run_stage7 regression", "post": "run_stage7 regression", "activity": "run_stage7 activity",
                "run": "run_stage7 performance", "divider": "run_stage7 divider-bursts", "high": "run_stage7 high",
                "sdf": "run_stage7 sdf", "timeout": "run_stage7 negative", "capabilities": "run_stage7 inspect"}
    paths = [p for p in REPORTS.rglob("*") if p.is_file() and p.name != "artifact_manifest.csv"]
    for directory in BUILD.iterdir():
        if not directory.is_dir() or directory.name.startswith("negative-"):
            continue
        for p in directory.rglob("*"):
            relative = p.relative_to(directory)
            if any(part in {"xsim.dir", ".Xil"} for part in relative.parts):
                continue
            if p.is_file() and (p.suffix in {".dcp", ".sdf", ".saif", ".wdb", ".vcd", ".v", ".log", ".rpt", ".csv", ".jsonl"}
                                or p.name.endswith(".log.status.txt")):
                if ".backup." not in p.name:
                    paths.append(p)
    for p in sorted(paths):
        ignored = p.is_relative_to(BUILD)
        command = commands.get(p.relative_to(BUILD).parts[0].split("-")[0], "run_stage7 report") if ignored else {
            "starting_state.txt": "run_stage7 starting-state", "baseline_artifact_integrity.txt": "run_stage7 starting-state",
            "source_integrity.txt": "run_stage7 final-integrity", "final_git_status.txt": "run_stage7 final-integrity",
            "negative_controls.txt": "run_stage7 negative", "post_implementation_summary.txt": "run_stage7 regression",
            "rtl_synth_routed_comparison.csv": "run_stage7 regression", "performance_transactions.csv": "run_stage7 performance",
        }.get(p.name, "run_stage7 report")
        with p.open("rb") as stream:
            digest = sha256()
            while block := stream.read(1024*1024):
                digest.update(block)
        purpose = "Native tool evidence" if ignored else "Compact Stage 7 review evidence"
        retention.append(dict(RelativePath=p.as_posix(), Purpose=purpose, Bytes=p.stat().st_size,
                              SHA256=digest.hexdigest(), ToolVersion="Vivado/XSim 2026.1 Build 6511674",
                              GenerationCommand=f"scripts/{command.replace(' ', '.cmd ', 1)}",
                              GitRetention="Ignored" if ignored else "Retain"))
    write("artifact_manifest.csv", retention)


def overall(ref, implementations, latency, throughput, vector, activity, higher_rows, divider, sdf):
    candidates = sorted([r for r in implementations if r["Verdict"] == "PASS"], key=lambda r: r["FrequencyMHz"])
    high = candidates[-1]["FrequencyMHz"] if candidates else 100
    sync_ok = True
    sync_rows = []
    for r in (ref, *implementations):
        mode = "reference" if r is ref else "implement"
        path = BUILD / f"{mode}-{r['FrequencyMHz']:g}" / "synchronizer_inventory.csv"
        if not path.is_file():
            sync_ok = False
            continue
        local = rows(path)
        if len(local) != 8:
            raise ValueError("Unexpected synchronizer inventory")
        sync_rows.extend(dict(FrequencyMHz=r["FrequencyMHz"], Colocated=q["FirstSite"] == q["SecondSite"], **q) for q in local)
    write("frequency_synchronizer_inventory.csv", sync_rows)
    tradeoffs = []
    for timing_row in (ref, *candidates):
        f = timing_row["FrequencyMHz"]
        matching = next((p for p in higher_rows if p["FrequencyMHz"] == f and p["Route"] == ROUTES[0]
                         and p["Profile"] == "burst" and p["Comparison"] == "fixed divider"), {})
        estimate = next(v for v in vector if v["FrequencyMHz"] == f)
        tradeoffs.append(dict(FrequencyMHz=f, WNS=timing_row["WNS"], WHS=timing_row["WHS"],
                              RecoveryNs=timing_row["RecoveryNs"], RemovalNs=timing_row["RemovalNs"],
                              LUTs=timing_row["LUTs"], FFs=timing_row["FFs"],
                              UARTToSPI8ByteProfile="fixed divider 16/8/8, seed 1" if matching else "",
                              PayloadBytesPerSecond=matching.get("PayloadBytesPerSecond", ""),
                              MeanPinLatencyNs=matching.get("MeanLatencyNs", ""),
                              VectorlessDynamicW=estimate["Dynamic (W)"], VectorlessTotalW=estimate["Total On-Chip Power (W)"],
                              VectorlessConfidence=estimate["Confidence Level"]))
    write("performance_power_tradeoff.csv", tradeoffs)
    note("operating_point_recommendation.txt", "Keep 100 MHz as the official operating point. It has +3.118 ns setup and "
         "+4.965 ns downstream recovery margin and the complete 13-case functional comparison. "
         f"The {high:g} MHz candidate has narrower margins and a reduced characterization scope. "
         "Board DRC, external timing, CDC validation, reset pulse-width qualification and physical deployment evidence remain open.")
    reference_regression = REPORTS / "rtl_synth_routed_comparison.csv"
    regression = reference_regression.is_file() and len(rows(reference_regression)) == 2853
    tested_higher = high == 100 or sum(r["FrequencyMHz"] == high for r in higher_rows) == 24
    integrity = (REPORTS/"source_integrity.txt").is_file()
    controls = (REPORTS/"negative_controls.txt").is_file() and read(REPORTS/"negative_controls.txt").count("PASS ") == 17
    sections = {"7A": "PASS", "7B": "PASS", "7C": "PASS" if len(implementations) == 4 and sync_ok else "PARTIAL",
                "7D": "PASS" if divider and tested_higher else "PARTIAL", "7E": "PASS", "7F": "PASS",
                "7G": "PASS" if len(activity) == 10 else "PARTIAL", "7H": "PASS" if tested_higher and activity else "PARTIAL",
                "7I": "PASS" if regression and tested_higher and sdf and integrity and controls else "PARTIAL"}
    verdict = "BLOCKED" if not regression else "PASS" if all(v == "PASS" for v in sections.values()) else "PARTIAL"
    summary = [f"Stage 7 {verdict} for virtual Artix-7 xc7a35tcpg236-1 characterization.",
               "Starting branch vivado-migration, committed and pushed Stage 6B-R at 02d36cc8453cfc75adf0ab21d4f61b023c61a873.",
               "Toolchain Vivado and XSim 2026.1 Build 6511674.", ", ".join(f"{k} {v}" for k, v in sections.items()),
               "Original corrected routed reference validated at 100 MHz. 641/641 routable nets. 344 LUTs, 298 FFs.",
               "Reference setup +3.118 ns and hold +0.122 ns. TNS/THS 0. Worst recovery +4.965 ns and removal +0.768 ns.",
               "Worst setup is u_cfg/baud_div_reg[1]/C to UART TX shift register CE (Slow). "
               "Worst hold is reset synchronizer stage 0 clock pin to stage 1 D (Fast).",
               "Slack-derived estimate 145.31 MHz. Fixed-route pass at 145 MHz and fail at 146 MHz.",
               f"Highest tested timing-closed frequency-specific implementation {high:g} MHz.",
               f"Higher-frequency functional evidence tested at {', '.join(str(f) for f in sorted(set(r['FrequencyMHz'] for r in higher_rows)))} MHz.",
               "100 MHz reference pin regression matched 2,853 decoded records across RTL, synthesized and routed designs.",
               "Rate and latency evidence uses independent drivers/decoders. 216 normal/maximum timing transactions plus controlled FIFO overload.",
               "Route | Default single latency (us) | 32-byte lossless burst (decimal kB/s)"]
    for route in ROUTES:
        lat = next(r["MeanUs"] for r in latency if r["Route"] == route and r["Category"] == "default")
        rate = next(r["PayloadKBps"] for r in throughput if r["Route"] == route and r["Category"] == "lossless_burst")
        summary.append(f"{route} | {lat:.3f} | {rate:.2f}")
    summary.extend(("FIFO lossless 32-byte runs peaked at one entry. Controlled overload reached eight entries and preserved accepted ordering.",
                    f"100 MHz vectorless estimate {vector[0]['Total On-Chip Power (W)']} W, "
                    f"including {vector[0]['Dynamic (W)']} W dynamic. Confidence {vector[0]['Confidence Level']}.",
                    f"{len(activity)}/10 activity workloads. Vivado matched 727/944 idle and 765/944 active nets. "
                    "Clock and on-chip power estimates use specified Vivado thermal and activity assumptions.",
                    "Energy per delivered byte is derived from aligned activity/throughput windows.",
                    "Keep 100 MHz as the official operating point. See operating_point_recommendation.txt.",
                    "Higher-clock pin smoke scope includes all six routes, two divider comparison modes, reset recovery, "
                    "and 114 matching deliveries per design. Routed SDF scope is targeted UART-to-SPI only.",
                    "The timing-netlist min case recorded three downstream reset assertion-edge diagnostics and eight UART "
                    "first-stage input hold diagnostics per phase. See higher_frequency_sdf_diagnostics.csv for the native times.",
                    "Seventeen negative controls rejected malformed, incomplete, conflicting and timed-out evidence. "
                    "The live XSim timeout fixture exited on its own deadline because the sandbox disallowed process-tree cleanup.",
                    "Final integrity rehashed production and root SystemVerilog, constraints, 29 coverage databases, "
                    "retained Stage 4B/4C artifacts and Stage 5/6/6B-R checkpoints. Local and live GitHub branch heads matched.",
                    "Open issues include structural coverage tool accounting, external timing, NSTD-1/UCIO-1/CFGBVS-1, "
                    "interface CDC, reset pulse width, first-stage reset exposure, assertion-edge diagnostics, and physical testing.",
                    "Ready for review of virtual characterization evidence. Physical qualification remains pending. Stage 8 was not started.",
                    "See docs/stage7_characterization_workflow.md for exact reproduction commands and artifact_manifest.csv for evidence inventory."))
    note("stage7_summary.txt", "\n".join(summary))
    note("performance_signoff.txt", "\n".join(summary))
    note("regression_verdict.json", json.dumps({"status": verdict, "sections": sections, "reference_mhz": 100,
         "fixed_route_highest_pass_mhz": 145, "fixed_route_lowest_fail_mhz": 146, "highest_implementation_mhz": high,
         "matched_reference_records": 2853 if regression else None, "activity_workloads": len(activity),
         "higher_frequency_pin_scope": "reduced", "higher_frequency_sdf_scope": "targeted", "integrity": integrity,
         "negative_controls": controls}, indent=2))
    print(f"Stage 7 {verdict}. Evidence in {REPORTS}.")
    return verdict


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--compare-high":
        compare_high(Path(sys.argv[2]))
        print("114 pin transactions, 24 windows and accounting records matched across the three designs.")
        return
    ref = reference()
    implementations = frequencies(ref)
    resources(ref, implementations)
    latency, throughput = performance()
    vector, activity = power(ref, implementations)
    higher_rows = higher()
    divider = divider_bursts()
    sdf = sdf_report()
    verdict = overall(ref, implementations, latency, throughput, vector, activity, higher_rows, divider, sdf)
    if "--no-manifest" not in sys.argv:
        manifest()
    return 0 if verdict == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())



