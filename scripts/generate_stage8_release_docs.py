"""Render Stage 8 static diagrams and requirements from checked release specifications."""
import csv
from html import escape
from pathlib import Path

docs = Path("docs")
report = Path("reports/stage8")
out = docs/"figures"

def diagram(name, title, nodes, edges):
    width, height = 970, max(y for _,y,_,_ in nodes)+106
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" role="img">',
           f'<title>{escape(title)}</title>',
           '<defs><marker id="arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M 0 0 L 10 5 L 0 10 z" fill="#476181"/></marker></defs>',
           '<rect width="100%" height="100%" fill="#f3f7fb"/>',
           f'<text x="36" y="47" fill="#102a43" font-family="Segoe UI,sans-serif" font-size="26" font-weight="700">{escape(title)}</text>']
    for points in edges:
        svg.append(f'<polyline points="{points}" fill="none" stroke="#476181" stroke-width="2.5" marker-end="url(#arrow)"/>')
    for x,y,w,label in nodes:
        svg.append(f'<rect x="{x}" y="{y}" width="{w}" height="58" rx="9" fill="#fff" stroke="#80a0bd"/>')
        for index,line in enumerate(label.split("|")):
            svg.append(f'<text x="{x+12}" y="{y+24+19*index}" fill="#102a43" font-family="Segoe UI,sans-serif" font-size="15">{escape(line)}</text>')
    (out/f"{name}.svg").write_text("\n".join(svg+["</svg>"])+"\n",encoding="utf-8")

diagram("bridge_architecture","bridge_top · one 100 MHz system clock",[
    (36,115,176,"Host write / readback"),(265,115,190,"u_cfg|config_register"),(588,115,170,"u_ctl|bridge_controller"),
    (36,244,176,"External reset"),(265,244,190,"u_reset|reset_synchronizer"),(588,244,170,"Internal reset|stateful modules"),
], ["212,144 265,144","455,137 588,137","588,159 455,159","212,273 265,273","455,273 588,273"])
diagram("protocol_dataflow","Protocol data flow · qualified single-byte routes",[
    (28,100,166,"UART RX · u_urx"),(28,177,166,"SPI slave · u_ss"),(28,254,166,"I2C slave · u_is"),
    (244,177,135,"Ingress|u_rt"),(425,177,145,"u_fifo|8 × 8 byte queue"),(615,177,135,"u_ctl|tx_data"),
    (794,100,148,"UART TX · u_utx"),(794,177,148,"SPI master · u_sm"),(794,254,148,"I2C master · u_im"),
    (594,328,171,"Sink selection|u_rt decodes sink_start"),
], ["194,129 220,129 220,199 244,199","194,205 244,205","194,283 220,283 220,215 244,215",
    "379,206 425,206","570,206 615,206","750,199 774,199 774,129 794,129","750,206 794,206",
    "750,213 774,213 774,283 794,283","681,235 681,328"])
diagram("reset_cdc_architecture","Reset and external protocol synchronization",[
    (28,107,190,"rst_n|asynchronous assertion"),(272,107,177,"u_reset|release_pipe[0]"),(507,107,164,"u_reset|release_pipe[1]"),(730,107,208,"internal_rst_n|downstream reset"),
    (28,260,361,"UART RX, SPI slave SCLK / CS / MOSI|I2C master SDA, I2C slave SCL / SDA"),(443,260,206,"Seven two-register pairs|ASYNC_REG"),(701,260,237,"Synchronized levels|protocol engines")
],["218,136 272,136","218,119 235,119 235,88 559,88 559,107",
   "449,136 507,136","671,136 730,136","389,289 443,289","649,289 701,289"])
diagram("verification_architecture","Independent stimulus and scoreboarding",[
    (28,100,210,"Test cases|expected payload and route"),(280,100,210,"External protocol drivers|UART, SPI, I2C"),(535,100,181,"bridge_top|RTL or netlist"),(760,100,178,"Pin decoders|frame and payload"),
    (280,245,211,"Bind checkers|invariants / deadlines"),(694,245,244,"Scoreboard|acceptance, order, timing")
],["238,129 280,129","490,129 535,129","716,129 760,129","849,158 849,245","133,158 133,222 694,222 694,260",
   "626,158 626,274 491,274"])
diagram("implementation_workflow","Vivado 2026.1 · virtual reference flow",[
    (28,106,178,"12 RTL modules|10 ns reference XDC"),(244,106,160,"Elaborate|synthesize"),(442,106,143,"Optimize|place"),(623,106,140,"Route|checkpoint"),(798,106,144,"STA / DRC|resource audit"),
    (244,253,201,"Synthesized netlist|XSim pin regression"),(513,253,193,"Routed netlist|XSim pin regression"),(743,253,199,"Min / max SDF|targeted XSim")
],["206,135 244,135","404,135 442,135","585,135 623,135","763,135 798,135","324,164 324,253",
   "693,164 693,214 609,214 609,253","693,164 693,214 843,214 843,253"])

requirements = [
("UART-01","8N1 TX and RX framing with programmable baud","uart_tx / uart_rx","unit, exhaustive and framing-error","rtl_gate.json","PASS","External timing open"),
("SPI-01","Master transmits and slave receives framed bytes","spi_master / spi_slave","unit, matrix and SPI partial-frame","rtl_gate.json","PASS","Slave MISO fixed zero"),
("SPI-02","Support all four CPOL/CPHA settings","spi_master / spi_slave","matrix and pin decoders","rtl_synth_routed_comparison.csv","PASS","Electrical timing open"),
("I2C-01","Match seven-bit write address and handle address/data ACK and NACK","i2c_master / i2c_slave","matrix, errors and capacity tests","rtl_gate.json","PASS","Write-byte path"),
("I2C-02","Drive low and release SDA/SCL through open-drain controls","bridge_top / I2C engines","resolved-bus protocol models","rtl_gate.json","PASS","Board interface external"),
("I2C-03","Physical pull-ups and electrical behavior","bridge_top","physical testing","../../docs/known_limitations.md","BLOCKED","Pin and electrical qualification pending"),
("BRG-01","Select all six conversion routes","protocol_router","integrated exhaustive and pin comparisons","rtl_synth_routed_comparison.csv","PASS","Virtual scope"),
("BRG-02","Deliver all 256 byte values on each route","bridge_top","exhaustive integration","integrated_functional_bins.csv","PASS","1,536 conversions"),
("FIFO-01","Maintain arrival order and eight-entry capacity","fifo","unit, burst and FIFO stress","rtl_gate.json","PASS","First-word-fall-through"),
("FIFO-02","Drop excess UART/SPI bytes or NACK I2C capacity","fifo / protocol_router","FIFO stress and ordering","integrated_functional_bins.csv","PASS","Ingress backpressure varies by protocol"),
("CFG-01","Expose documented defaults and programming semantics","config_register","unit, matrix and reset","rtl_gate.json","PASS","Host quiet-window contract"),
("CFG-02","Lock writes to addresses 0–5 during activity","bridge_top / config_register","arbitration, assertion and pin suites","rtl_gate.json","PASS","Synchronized ingress detection"),
("CFG-03","Reject routing in modes 6 and 7","protocol_router / bridge_controller","mode tests and assertions","integrated_functional_bins.csv","PASS","Virtual scope"),
("CFG-04","Preserve sticky bits and allow clear with event priority","bridge_controller","unit, directed and errors","rtl_gate.json","PASS","Event has precedence"),
("CFG-05","Flush queues on CTRL or accepted mode write","config_register / fifo","flush handoff, FIFO and directed","rtl_gate.json","PASS","Active sink can continue"),
("RST-01","Assert asynchronously and release through two clock stages","reset_synchronizer","reset unit and routed SDF recovery","reset_unit_results.csv","PASS","Physical pulse-width exposure remains"),
("RST-02","Recover after interrupted traffic","bridge_top","20 reset integration scenarios","reset_integration_results.csv","PASS","Virtual scope"),
("CLK-01","Operate with every supported divider including 65535","protocol engines","maximum-divider RTL and pin suite","rtl_synth_routed_comparison.csv","PASS","External maximum rates unqualified"),
("CLK-02","Meet applicable 10 ns internal reference timing","bridge_top","routed STA and reset timing","reference_timing_summary.rpt","PASS","External delays remain open"),
("CDC-01","Preserve seven protocol pairs plus reset pair","bridge_top","mapped structure, placement and connectivity","reference_synchronizers.csv","PASS","Structural evidence only"),
("CDC-02","Qualify external CDC and reset timing","bridge_top","physical interface qualification","../../docs/known_limitations.md","BLOCKED","Board testing pending"),
("FPGA-01","Implement resource footprint and complete route","bridge_top","Vivado utilization and routing","reference_utilization.rpt","PASS","Virtual part"),
("PERF-01","Characterize all six routes at 100 MHz","bridge_top","Stage 7 pin latency and throughput","../stage7/protocol_performance_summary.txt","PASS","Historical Stage 7 measurements"),
("PWR-01","Estimate power under defined activity and thermal assumptions","bridge_top","Stage 7 vectorless and SAIF","../stage7/activity_based_power_results.csv","PASS","Probabilistic annotation remainder"),
("COV-01","Observe all mandatory functional bins","bridge_top","fresh observation recomputation","integrated_functional_bins.csv","PASS","Functional observations only"),
("COV-02","Qualify structural statement/branch/condition/toggle coverage","bridge_top","historical XSim/XCRG audit","../../docs/stage4c_verification_signoff.md","BLOCKED","Historical tool-accounting anomaly"),
("BOARD-01","Qualify board I/O, resource electrical timing and physical Fmax","bridge_top","physical integration","../../docs/known_limitations.md","BLOCKED","Board DRCs and external I/O still open"),
]
integrated = "verification/vivado/integration/tb_bridge_integrated.sv"
benches = {
    "UART-01": integrated, "SPI-01": integrated, "SPI-02": integrated,
    "I2C-01": integrated, "I2C-02": integrated, "BRG-01": integrated,
    "BRG-02": integrated, "FIFO-01": integrated, "FIFO-02": integrated,
    "CFG-01": integrated, "CFG-02": integrated, "CFG-03": integrated,
    "CFG-04": integrated, "CFG-05": integrated,
    "RST-01": "verification/vivado/reset/tb_reset_synchronizer.sv",
    "RST-02": "verification/vivado/reset/bridge_reset_cases.svh",
    "CLK-01": integrated, "CLK-02": "scripts/stage6_implementation.tcl",
    "CDC-01": "scripts/stage6_implementation.tcl", "FPGA-01": "scripts/stage6_implementation.tcl",
    "PERF-01": integrated, "PWR-01": "verification/vivado/performance/stage7_activity.svh",
    "COV-01": "scripts/check_stage5_functional_bins.py",
}
for bench in benches.values():
    if not Path(bench).is_file():
        raise ValueError(f"Missing traceability bench {bench}")
with (report/"requirements_traceability.csv").open("w",newline="",encoding="utf-8") as stream:
    writer = csv.writer(stream)
    writer.writerow(("ID","Requirement","RTL","Verification method","Bench or checker","Evidence relative to reports/stage8","Verdict","Limitation"))
    writer.writerows((*r[:4],benches.get(r[0],""),*r[4:]) for r in requirements)
(docs/"requirements_specification.md").write_text("# Requirements specification\n\nThe verified scope is a virtual FPGA implementation with sampled serial inputs and a 100 MHz reference.\n\n" +
    "\n".join(f"- **{r[0]}** {r[1]}." for r in requirements) + "\n\n[Verification matrix](requirements_traceability_matrix.md)\n",encoding="utf-8")
(docs/"requirements_traceability_matrix.md").write_text("# Requirements traceability matrix\n\n| ID | Module | Verification | Result | Qualification |\n| --- | --- | --- | --- | --- |\n"+
    "\n".join(f"| {r[0]} | {r[2]} | [{r[3]}](../reports/stage8/{r[4]}) | {r[5]} | {r[6]} |" for r in requirements) +
    "\n\n[CSV source](../reports/stage8/requirements_traceability.csv)\n",encoding="utf-8")
(report/"requirements_verification_summary.txt").write_text(
    f"{len(requirements)} traced requirements. {sum(r[5]=='PASS' for r in requirements)} virtual/evidence requirements pass and "
    f"{sum(r[5]=='BLOCKED' for r in requirements)} physical or structural requirements remain blocked.\n",encoding="utf-8")

