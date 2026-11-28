# Reset synchronizer architecture

Stage 6B-R adds one shared reset synchronizer to the modular bridge. The existing 100 MHz clock feeds two directly connected stages with asynchronous active-low assertion. The first stage shifts in a constant one and the second stage drives every production reset consumer. The ASYNC_REG and SHREG_EXTRACT attributes request preservation and physical grouping of the two flops. Routed connectivity and recovery and removal results determine whether this implementation meets the target.

When the clock stops, an external assertion still clears both stages. External deassertion leaves the bridge in reset until clock edges resume. In RTL, internal release follows the second qualifying rising edge and production registers first operate on the following edge. Near-edge physical behavior can delay release because the first stage can become metastable. Both asynchronous reset pins see the external release, so the routed and SDF checks distinguish these pins from production endpoints.

The FIFO resets its pointers and occupancy. RAM retains its bits and the controller cancels any delivery in progress. Reset clears configuration and sticky status and returns the protocol outputs to idle. See the [host reset contract](reset_and_external_timing_contract.md).
