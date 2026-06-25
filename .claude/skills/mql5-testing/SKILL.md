---
name: mql5-testing
description: >
  Unit testing and test-driven development for MetaTrader 5 / MQL5. Use whenever
  writing or running tests for MQL5 code — Expert Advisors, indicators, scripts, or
  .mqh classes — or when the user mentions "test my EA", "unit test", "TDD",
  "test-driven", "test this class/function", "how do I test MQL5", "red-green",
  "assert", "is my logic correct", or wants confidence that a trading-logic change
  didn't break anything. Provides a dependency-free, license-clean assertion library
  (bundled Asserts.mqh) run from a plain Script — no external framework, no GPL, no
  Windows tooling, no Strategy Tester needed for unit tests. Covers where test files
  must live in the MT5 data folder, the one-suite-per-class pattern, the critical
  never-compare-doubles-with-== rule, designing pure units that don't need ticks, the
  red-green-refactor loop, and headless compile/run for CI. MetaTrader 5 / MQL5 only.
  Complements the mql5-developer skill (which covers writing the code under test).
---

# MQL5 Testing

How to unit-test MQL5 code well. MetaEditor ships no test runner, so people either
skip testing or bolt on a heavy framework. Neither is necessary: a small assertion
file you own plus a one-shot Script is a complete, fast, license-clean test setup.

## Why no framework

A unit test needs only three things, all native to MQL5: call your logic with known
inputs, compare actual vs expected, report pass/fail. A `Script` (`OnStart`) is the
runner; `Print` is the report; an `if` is the comparison. The bundled `Asserts.mqh`
is just shared helpers so the comparison and output are consistent across many suites
— it is reuse (DRY), not a dependency. You can delete it and inline the checks any day.

External libraries (MTUnit, MQLUnit) are deliberately **not** used here:
- **License.** MTUnit is GPL-3.0; `#include` compiles its source into your `.ex5`,
  making a closed-source EA a derivative — a problem if you ever distribute. CodeBase
  libs carry redistribution limits that make vendoring their source awkward.
- **Speed.** Tester-bound runners (MQLUnit) drag every test through the Strategy
  Tester. Your logic units need no ticks; a Script runs them in under a second.
- **Portability.** External `.exe` tooling (MTUnit) is Windows-only — friction on a
  Linux/Wine box and on CI.

## Install the bundled assets

This skill ships ready-to-use files in `assets/`. Copy them into the MT5 data folder,
choosing a project namespace (a subfolder under `Include/`, e.g. `BreakoutEA`):

| Bundled asset | Copy to | Then |
|---|---|---|
| `assets/Asserts.mqh` | `MQL5/Include/<Project>/Testing/Asserts.mqh` | use as-is |
| `assets/RunUnitTests.mq5` | `MQL5/Scripts/<Project>/RunUnitTests.mq5` | replace `YourProject` → `<Project>` |
| `assets/Suites/ExampleTests.mqh` | `MQL5/Include/<Project>/Testing/Suites/` | template for real suites |

Every `YourProject` placeholder in the runner and sample becomes your real namespace
(one find-and-replace). Read the assets before copying — they are short and commented.

## Where test files must live (and why)

MT5's compiler dictates the layout — there is no free choice here:
- Only `.mq5` in `Experts/`, `Scripts/`, or `Indicators/` compiles to a runnable
  `.ex5`. A test must *run*, so the **runner** is a `.mq5` in `Scripts/`.
- `.mqh` never compiles alone; it is `#include`d. So the class under test, the assert
  helpers, and the per-class test suites are all `.mqh` under `Include/`.
- Includes resolve root-relative from `Include/` with angle brackets, namespaced by a
  project subfolder: `#include <BreakoutEA/Testing/Asserts.mqh>`.

```
MQL5/
├── Include/
│   └── <Project>/
│       ├── RangeCalculator.mqh                 ← class under test (production)
│       ├── RiskManager.mqh
│       └── Testing/
│           ├── Asserts.mqh                      ← assertion helpers
│           └── Suites/
│               ├── RangeCalculatorTests.mqh     ← void RunRangeCalculatorTests()
│               └── RiskManagerTests.mqh         ← void RunRiskManagerTests()
└── Scripts/
    └── <Project>/
        └── RunUnitTests.mq5                      ← the only runnable file
```

There is no top-level `Tests/` root — MT5 doesn't know one. Tests live in `Include/`
(includable suites) plus `Scripts/` (the runner). Co-locating a suite next to its class
(`Include/<Project>/RangeCalculatorTests.mqh`) also works, but mixing test code into the
production namespace ships it when you distribute `Include/`. A dedicated `Testing/`
subtree keeps production includes clean and excludable — prefer it.

## Write a suite

One suite file per class, named after it (`RangeCalculator.mqh` ↔
`RangeCalculatorTests.mqh`), exposing a single `Run<Class>Tests()` function:

```mql5
// Include/<Project>/Testing/Suites/RangeCalculatorTests.mqh
#ifndef PROJECT_RANGECALCULATOR_TESTS_MQH
#define PROJECT_RANGECALCULATOR_TESTS_MQH
#include <BreakoutEA/Testing/Asserts.mqh>
#include <BreakoutEA/RangeCalculator.mqh>     // the class under test

void RunRangeCalculatorTests()
{
   BeginSuite("RangeCalculator");
   CRangeCalculator calc;
   calc.Feed(1.2300, 1.2350);                  // arrange known inputs
   ASSERT_NEAR(1.2350, calc.High(), 1e-8, "high tracks the max fed price");
   ASSERT_NEAR(1.2300, calc.Low(),  1e-8, "low tracks the min fed price");
}
#endif
```

Then register it in the runner — one `#include` and one call inside `OnStart()`:

```mql5
#include <BreakoutEA/Testing/Asserts.mqh>
#include <BreakoutEA/Testing/Suites/RangeCalculatorTests.mqh>
void OnStart() { ResetTestCounters(); RunRangeCalculatorTests(); TestSummary(); }
```

## The assertion API

From `Asserts.mqh` — macros inject `__FILE__`/`__LINE__`, so a failure prints
`FAIL [Suite] msg @ RangeCalculatorTests.mqh:42` (double-click to jump):

| Macro | Use |
|---|---|
| `ASSERT_TRUE(cond, msg)` / `ASSERT_FALSE(cond, msg)` | boolean conditions |
| `ASSERT_EQ_INT(exp, act, msg)` / `ASSERT_EQ_LONG(...)` | integer equality |
| `ASSERT_NEAR(exp, act, tol, msg)` | **doubles — always this, never `==`** |
| `ASSERT_EQ_STR(exp, act, msg)` | string equality |

**The double rule is the whole reason a shared helper pays off.** Floating-point
prices, lots, and indicator values are never equal under `==` in MQL5 (rounding).
`ASSERT_NEAR` forces a tolerance every time so no author reintroduces the classic bug.

## Design for testability

Tests are easy only if the unit is pure. Keep decision logic free of terminal calls
(`SymbolInfoDouble`, `OrderSend`, `iMA`, `TimeCurrent`): pass prices/time/symbol data
**in** as parameters or through a small interface, and have the EA wire the real
terminal at the edges. Then a suite constructs the class with fixture values and
asserts outputs — no ticks, no Strategy Tester, no broker. Where a unit must read the
terminal, inject a fake implementation in tests (see the mql5-developer skill's
architecture-patterns reference for the interface + fake pattern).

## The TDD loop

1. **Red** — write a failing assertion for the next behavior; run; see it fail.
2. **Green** — write the least code to pass; run; see green.
3. **Refactor** — clean up with the test as a safety net; run again.

Run = compile `RunUnitTests.mq5` (F7) and drop it on any chart; read the Experts
journal. A clean run ends with `SUMMARY: N run, 0 failed` / `>>> ALL TESTS PASSED`.

## Headless / CI

Compile and run without the GUI; the runner prints to the journal/log:

```bash
metaeditor64.exe /compile:"MQL5\Scripts\<Project>\RunUnitTests.mq5" /log
# run it (terminal /script or attach), then check the log:
grep -E "FAIL|SUMMARY|ALL TESTS PASSED" <journal-or-log-file>
```

Treat any `FAIL` line, or `SUMMARY: … N failed` with N>0, as a non-zero CI result.

## Two layers — know the boundary

- **Unit tests (this skill):** pure logic, Script runner, sub-second, no market data.
- **Acceptance/integration:** the assembled EA in the **Strategy Tester** over real
  data. Different tool, different file (an Expert run via the tester). For that layer
  see the mql5-developer skill's `backtesting` reference. Don't force tick-dependent
  end-to-end behavior into the unit runner — keep the fast loop fast.
