# Verification architecture

![Verification architecture](figures/verification_architecture.svg)

XSim runs independent protocol source tasks and destination decoders in the integrated bench. The scoreboard tracks offered and accepted payloads, route, ACK outcome, ordering and completion windows. Incoming and decoded transactions compare byte-for-byte. Unit benches check protocols, controller, FIFO and configuration in isolation. Enhanced bind checkers track rule activation, state/handshake invariants and completion obligations. Functional coverage is recomputed from mandatory records.

Pin-only tests drive identical external stimulus against three builds, while RTL-focused tests also observe internal events. Routed SDF tests backannotate min and max delays with timing checks enabled. Coverage scope and diagnostics are retained in the [engineering sign-off](final_engineering_signoff.md).

![Implementation workflow](figures/implementation_workflow.svg)
