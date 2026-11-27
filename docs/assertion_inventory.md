# Original assertion inventory

The twelve properties in the root assertions.sv retain their original names, source and class-based regression. The CSV inventory links each property to its original sampling/guard, requirement, meaningful antecedent, failure mechanism and enhanced counterpart.

A6 is the only fixed multi-cycle timeout in the original set. A10's one sampled-clock start-bit latency corresponds to the TX NBA update and is divider-independent. A1's two reset observations establish settled asynchronous outputs. A9 checks SCLK at CS edges, allowing the Stage 2 alignment clock while CS remains high.

The enhanced integrated checker uses explicit stable IDs and separate counters. The original production properties continue to run on nominal legacy tests, including when the enhanced checker is also bound. The original standalone NEG_CTRL is deliberately false on sink_start and remains a separate experiment.
