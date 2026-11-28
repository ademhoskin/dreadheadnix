---
name: write-tests-that-catch-bugs
description: 'Use when writing tests or a bug escaped: boundary, property, death, regression; toolchain-wide.'
version: 2
created: '2026-10-26'
updated: '2026-10-26'
---
## When to Use
Use when asked to write, extend, or review tests, when starting a red→green cycle from an agreed spec, when a bug escaped a suite that was supposed to catch it, or when a test suite exists but nobody trusts it.

Applies across the toolchain — C/C++, Rust, Go, Zig, JVM/.NET, Python, JS/TS, OCaml, Nix, shell, SQL. The procedure is language-neutral; the per-language notes carry the specifics.

Do not use for exploratory scripts, one-off REPL checks, or benchmarks; those belong to the benchmark plan with thresholds, not to a correctness suite.

## Procedure
1. Derive the case list from the contract or spec, before reading the implementation: what must always hold (invariants), where it changes behaviour (boundaries), what it must refuse (error arms), and what it must never do (limits). Write the list down.
2. Choose the cheapest mechanism per property. Compile-time (static_assert, typing assertions) for anything constexpr or type-level; exhaustive loops for small domains (every u8, every enum value, every 2-3 element sequence); table-driven cases for boundary values; a property plus an independent reference for algebraic behaviour; a death test for abort/trap paths; golden bytes for wire formats and encodings; differential comparison between fast and safe implementations.
3. Write the cases first and run them against the missing or unfixed code. Confirm the failure is the intended one (missing symbol, wrong value), not a scaffolding error: a test that fails for the wrong reason proves nothing.
4. Cover the ladder explicitly: zero, one, max, max-1, empty, absent, single element, duplicate, already-at-boundary, one-past-boundary, wrong arm, overflow, and unaligned or misaligned input. Name each case after the property it pins.
5. Make failures diagnostic: print input and expected versus actual with the type widths, so a red test names the bug instead of the line number.
6. Mutate the implementation on purpose once the suite is green: flip a mask, move an off-by-one, drop an overflow guard, swap an error variant. At least one test must fail for each mutation; a mutation that survives means the suite is decorative. Revert the mutation.
7. Check determinism: fixed seeds, injected or fake clocks, no sleeps, no network, no port or filesystem ordering assumptions, sets sorted before comparison. Run the suite three times and confirm identical results.
8. Pin known gaps with an assertion that fails when the gap closes, so the limitation cannot be forgotten, and reference the task id in the comment.
9. Wire the suite into the project gate in the same change, and name the exact command that runs it. If a test is slow, give it a separate target rather than leaving it out of CI.

## Pitfalls
- A test written after the implementation only describes what was built. Derive cases from the spec and the contract, and write them while the code is still missing or wrong.
- Asserting "it returns", "it does not throw", or "no crash" tests nothing specific. Assert the value, the invariant, the error variant, and the boundary that distinguishes correct from almost-correct.
- A reference implementation that shares code with the implementation under test produces correlated bugs. Write it in a different shape (division versus masks, symbolic versus byte-wise) and say so in a comment.
- Random tests without a fixed seed, sleeps, wall-clock reads, ports, network, and cwd assumptions are flake generators. Inject a clock or use fake timers, and sort before comparing sets or dict keys.
- Death tests that rely on assert() get silently compiled out under -DNDEBUG or -O3; use an explicit trap and check the signal, and build the test at the optimization level that ships.
- A compile-fail expectation with no harness is a wish. Without one, express the property as a requires-expression or a static_assert on the concept.
- Coverage percentage is not a goal. 100% line coverage with no boundary, empty, overflow, or error-arm case is a decorative suite.
- One giant test case hides which property broke. Split by property so a failure names itself.
- Tests that assert on log strings or message wording break on every rewording and catch nothing; assert on the value or the exception type instead.
- A test that is not run by the project gate does not exist. Wire it in the same commit.

## Verification
1. The suite fails before the fix and passes after it, with the failing assertion naming the property rather than a line number.
2. Every deliberate mutation of the implementation (mask flip, off-by-one, dropped guard, swapped error) is caught by at least one test.
3. The gate command that runs the suite names it explicitly, and the suite passes three consecutive runs with no order dependence.
4. No sleeps, unseeded randomness, network, clock reads, or cwd assumptions remain in the new tests.
5. Each asserted property traces back to a line in the spec or contract, not to the implementation's current behaviour.

## Language notes
**C++ — constexpr first, trap paths, per-width tables**

- One suite per header: `tests/test_<header>.cpp`, registered in the build's explicit source list (never a glob).
- Make the surface `static_assert`-able. If it can be `constexpr`, assert at compile time so losing constexpr-ness is a compile error rather than a silent runtime cost. Highest-yield habit in a header-only library.
- Exhaustive over narrow widths. Every `u8` value costs nothing: loop it inside a `constexpr bool` helper and `static_assert` the result. Lift to wider types only at boundaries.
- Reference implementations with a different shape: masks tested against division, byte-wise against a shift-accumulate loop. Correlated bugs are exactly what a reference exists to prevent.
- Death tests need a signal, not an exception: `fork()`, take the trapping path in the child, `waitpid`, assert `WIFSIGNALED` and the signal. Never `assert(false)` in-process, and never rely on `NDEBUG`-dependent asserts.
- Build the suite at the optimization level that ships. At `-O0` a check the optimizer deletes and a working check behave identically, so the trap test is vacuous.
- Concept negatives without a compile-fail harness: `template<class T> concept Accepts = requires(T a, T b) { f(a, b); };` then `static_assert(!Accepts<Bad>)`. Keep the requires-expression dependent, or a missing constraint is diagnosed immediately instead of yielding `false`.
- Do not test a freestanding replacement against the standard library it removes (there is none), do not add `<type_traits>` to a header to make a test easier, and do not assert on error text.

**Python — parametrise, inject, isolate**

- `@pytest.mark.parametrize` for boundary tables, one row per case so the failure names the input.
- `pytest.raises(ValueError, match="...")` for the error contract; assert the constraint the message names, not its wording.
- `tmp_path` for filesystem work, never the repo or cwd. Inject the clock and the RNG rather than monkeypatching `datetime` or `random` globally.
- Compare structures with `==`, not reprs. Sort sets and dict items when order is not part of the contract; when order is the contract, assert the sequence.
- Run `mypy`/`pyright` and `ruff` in the gate, and annotate test helpers like production code: an untyped fixture hides the bug the test was written for.
- Determinism: seed every generator explicitly, and keep a test asserting the same seed gives the same output.

**TypeScript and JavaScript — boundaries, timers, types**

- `toEqual` for structure, `toStrictEqual` when `undefined` keys matter, `expectTypeOf` for compile-time contracts.
- Fake timers (`vi.useFakeTimers`, `jest.useFakeTimers`) instead of sleeps; assert virtual elapsed time, never wall-clock duration.
- No live network: stub at the seam the module already has, and keep one contract test against a recorded response.
- Snapshots only for stable, serialisable output, never for error messages or markup that changes for unrelated reasons.
- Test the public boundary of the module; reaching into internals couples the suite to refactors the contract permits.

**Rust, Go, Zig, JVM/.NET, OCaml, Nix/shell**

Rust `#[test]` + proptest/cargo-fuzz/Miri; Go table tests + `t.Fuzz`/`-race`;
Zig `std.testing`; JVM JUnit + jqwik/kotest; .NET xUnit/NUnit + FsCheck; OCaml
Alcotest/QCheck; Nix/shell `nix eval`/checks + bats. Assert exit codes, stdout,
and files, and inject clocks or network seams rather than sleeping.

**Cross-language**

- Golden bytes for wire formats and encodings: the expected array written literally, not computed by the code under test.
- Differential tests where two implementations exist (fast versus safe, scalar versus SIMD); the slow one is the reference.
- One test per bug ever found, named after the bug, so a regression is a named failure.