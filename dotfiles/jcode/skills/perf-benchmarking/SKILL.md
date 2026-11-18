---
name: perf-benchmarking
description: 'Use when proving a perf change: benchmark, profile, flame graph, p99, xruns; toolchain-wide.'
version: 1
created: '2026-11-01'
updated: '2026-11-01'
---
## When to Use
Use before claiming any performance change is real, when asked to benchmark, profile, or optimize, when writing a benchmark that will gate CI, and whenever a latency or deadline number must be defended. Covers single-machine Linux measurement with perf, bpftrace, and the valgrind family, plus real-time audio threads where the metric is deadline compliance. Not a substitute for reading the code, and not for GPU/shader profiling beyond submit and timestamp accounting.

## Toolchain entry points

Same method, different measurement: C/C++ hyperfine/Google Benchmark + perf;
Rust criterion/`cargo flamegraph`; Go `go test -bench` + pprof; Zig perf; JVM
JMH/async-profiler; .NET BenchmarkDotNet/`dotnet-trace`; Python
pytest-benchmark/py-spy; JS/TS vitest bench/`--cpu-prof`; OCaml bechamel;
Nix/shell hyperfine; SQL/Terraform/Docker time the real query, plan, or build.

## Procedure
1. Convert the request into a falsifiable claim and name the decision it changes: "p99 block time at 128 frames / 32 tracks on the reference machine drops >10%", not "make it faster". If no user-visible property can be named, there is nothing worth measuring.
2. Characterize the workload before opening a profiler: single- vs multi-threaded, steady vs bursty, on-CPU vs off-CPU bound, throughput vs latency, cold vs warm data, and the real input shape and size. Wrong benchmarks are wrong about the workload, almost never about the tool.
3. Measure the noise floor first: run the null variant (empty graph, no-op body) N>=10 times and record min, median, max, and spread. Any delta inside that spread is not a result — report "no measurable change" instead of a number.
4. Freeze machine state: `cpupower frequency-set -g performance`, pin with `taskset -c`, no competing load, identical build type and flags on both sides, turbo state recorded. Cross-machine and cross-flag comparisons are anecdotes.
5. Find the bottleneck class with whole-program counters before sampling: `perf stat -d -r 5 -- <cmd>` (IPC, cycles, cache-misses, branch-misses), `perf stat -M TopdownL1` (Retiring / Bad Speculation / Frontend Bound / Backend Bound), or the USE method (utilization, saturation, errors per resource). The class picks the next tool; sampling first burns time on the wrong layer.
6. Sample on-CPU cost: `perf record -F 999 -g --call-graph dwarf -- <cmd>` then `perf report --hierarchy`. Use `--call-graph fp` when the build has `-fno-omit-frame-pointer`; dwarf works without it at higher overhead.
7. Flame-graph the same data: `perf script | stackcollapse-perf.pl | flamegraph.pl > out.svg` (Brendan Gregg's FlameGraph). Width is cost, not box count — read the widest tower, and the left-to-right time axis is not program order.
8. Chase off-CPU time where the wall clock actually went: `perf record -e sched:sched_switch -g --call-graph dwarf`, `perf sched latency`, `perf sched timehist`, or a `bpftrace` offcputime script. A program that is 30% busy and 300 ms slow is blocked, and no CPU flame graph will show it.
9. Attribute memory and contention specifically: `perf mem record/report` for data-source misses, `perf c2c record/report` for false sharing (HITM), `perf lock contention` for lock cost, `perf trace` for syscall overhead, heaptrack or massif for allocation churn.
10. Go instruction-level only on a hot loop that survived the previous steps: `perf annotate`, `objdump -d`, and `llvm-mca -mcpu=native` for port pressure and throughput. Chasing IPC on a cold path is waste.
11. Make the microbenchmark unable to lie: `benchmark::DoNotOptimize` / `ClobberMemory` (Google Benchmark) or `ankerl::nanobench::doNotOptimizeAway`, warmup before timing, at least 10 repetitions, report median plus p99 plus spread, and exercise real data sizes so caches sit in their real state.
12. Benchmark A/B inside one process, interleaved (A/B/A/B), when comparing two implementations: it cancels the frequency drift and thermal creep that destroy sequential runs.
13. Benchmark at the operating point, not the toy point: real session size, block size, sample rate, and plugin count. A microbench win that does not move the macrobench number is not a win.
14. Judge the difference statistically instead of eyeballing one run: N>=5 interleaved samples per side, compare distributions (permutation test, Mann-Whitney, or confidence-interval overlap), and report effect size with uncertainty. "Faster" without a stated spread is unverified.
15. Real-time audio: the target is deadline compliance, not throughput. Record per-block wall time on the audio thread into a preallocated histogram (raw `CLOCK_MONOTONIC_RAW` or TSC) published through the telemetry triple buffer and read from a non-RT thread; count deadline misses and xruns, and watch denormals (FTZ/DAZ), first-touch page faults, priority inversion, and CPU frequency transitions. Profile both with and without the profiler attached — attaching perturbs the very tail being measured.
16. Land the harness, not the anecdote: check the benchmark in, run it in CI, and fail the build on a regression threshold set above the measured noise floor. A perf claim without its command lines, machine, and N does not belong in a design doc or a commit message.

## Pitfalls
- Averages hide the tail: mean and p50 both lie about the worst block, the missed deadline, and the one-in-ten-thousand stall. Report percentiles and max.
- Dead-code elimination silently deletes the code under test; the "optimized" version that got dramatically faster usually got removed.
- Comparing Release against Debug, or two builds differing in `-march`, `-flto`, or PGO, invalidates every number downstream of it.
- `perf` without debug info or frame pointers produces a flame graph of `<unknown>` plus two libc frames.
- Optimizing the only frame that happened to have symbols is the classic self-inflicted regression.
- Microbenchmarks win by shrinking working sets into L1 while the real workload streams large buffers through a large graph.
- Thread migration across cores and SMT siblings changes cache behaviour between runs; pin or accept the noise.
- Thermal throttling makes the second run of any sequential A/B look slower than the first.
- Sampling overhead perturbs sub-millisecond hot paths: a 1 kHz sampler on a 2.7 ms block deadline is a measurable load, not a free observation.
- `perf_event_paranoid` and `kptr_restrict` silently degrade a profile to counts; check them before trusting the output.
- A benchmark whose only consumer is the commit that added it is decoration — if nothing gates on it, it will rot.

## Verification
1. The benchmark reproduces its own numbers within the recorded spread on the same machine.
2. Before and after were measured interleaved, with identical build type and flags, and with N and spread reported.
3. The metric maps to a user-visible property (xrun count, p99 block time, round-trip latency), not to a proxy.
4. A second person following the recorded command lines reproduces the direction of the effect.
5. The regression gate fails when the change is reverted, or when an artificial slowdown is injected.
6. The claim fits in one sentence including machine, workload, metric, N, and effect size.