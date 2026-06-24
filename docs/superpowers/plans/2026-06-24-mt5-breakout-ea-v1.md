# MT5 Single-Timeframe Breakout EA (V1) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an MQL5 Expert Advisor for MetaTrader 5 that trades single-timeframe range breakouts via an OCO pair of pending stop orders, with togglable filters, two sizing modes, and a unit-tested pure-logic core.

**Architecture:** Dependency-inverted modular design. Pure-logic domain modules (`Domain/`) depend only on four interfaces (`IMarketData`, `IClock`, `IAccount`, `IOrderGateway`). Production wraps the live terminal (`Terminal/`); unit tests wrap deterministic fakes (`Testing/Fakes/`). A thin `.mq5` orchestrator wires events to the modules. Pure logic is verified test-first via a self-contained `RunUnitTests.mq5` script; the order/event layer is verified by Strategy Tester acceptance scenarios.

**Tech Stack:** MQL5, MetaTrader 5, Standard Library `CTrade` (`<Trade/Trade.mqh>`), MetaEditor (compile), MT5 Strategy Tester (acceptance). No external libraries.

## Global Constraints

These apply to **every** task. Copied verbatim from the design spec (`docs/superpowers/specs/2026-06-23-mt5-breakout-ea-v1-design.md`) and project `CLAUDE.md`.

- **SOLID + Clean Code is a standing rule.** Single Responsibility per module; new filters added by new classes (Open/Closed); modules depend on interfaces, never on terminal globals (Dependency Inversion).
- **Modules never call terminal functions directly.** All `SymbolInfo*`, `iHigh/iLow/iHighest`, `iMA/iATR/iADX`, `TimeCurrent`, `AccountInfoDouble`, and order calls go through `IMarketData` / `IClock` / `IAccount` / `IOrderGateway`.
- **Never compare doubles with `==`.** Use a tolerance (`MathAbs(a-b) < tol`) or `NormalizeDouble`.
- **Normalize prices** with `NormalizeDouble(price, _Digits)` before sending to the broker.
- **Never hardcode point math.** Distance inputs are in **points**; convert with `points × _Point`. Detect 5-digit vs 4-digit (1 pip = 10 points on 5-digit).
- **Detect filling mode** via `SYMBOL_FILLING_MODE` (use `CTrade::SetTypeFillingBySymbol`); never hardcode FOK.
- **Always check return values** of trade operations and `*Select()`; tolerate transient failures (retry next bar).
- **Naming:** `m_` prefix for class members, `g_` prefix for globals. User parameters use `input`, never `extern`.
- **Use `CTrade`** rather than raw `OrderSend` for order/position management.
- **Determinism:** all range and indicator reads use shift `1` (last closed bar); bar 0 (forming) is never used.
- **Touch only orders/positions matching `MagicNumber` AND `InpSymbol`.**
- **Data source rule:** all reads use `InpSymbol` + `InpTimeframe` regardless of the attached chart; `InpSymbol == ""` means the chart symbol.

### A note on the TDD run-loop in MQL5

There is no Linux compiler/test runner. Each "run the test" step means: **in MetaEditor, open `Scripts/BreakoutEA/RunUnitTests.mq5`, press F7 to compile, then drag the compiled script onto any chart and read the Experts journal (Toolbox → Experts tab).** The journal prints one `FAIL [...]` line per failed assertion and a final `SUMMARY: X run, Y failed`. "Expected: FAIL" / "Expected: PASS" below refers to those journal lines. The agent writes the code; the **user performs the compile+run and reports the journal output back**. Treat the user's journal paste as the test result.

### File layout produced by this plan

```
Experts/BreakoutEA/BreakoutEA.mq5
Scripts/BreakoutEA/RunUnitTests.mq5
Include/BreakoutEA/
├── Config.mqh
├── Contracts/{IMarketData,IClock,IAccount,IOrderGateway}.mqh
├── Terminal/{TerminalMarketData,TerminalClock,TerminalAccount,CTradeOrderGateway}.mqh
├── Domain/
│   ├── RangeCalculator.mqh
│   ├── LevelBuilder.mqh
│   ├── DirectionPolicy.mqh
│   ├── RiskManager.mqh
│   ├── SessionManager.mqh
│   └── Filters/{IGateFilter,SpreadFilter,VolatilityFilter,TrendStrengthFilter,SessionGateFilter,FilterChain}.mqh
├── OrderManager.mqh
└── Testing/
    ├── TestFramework.mqh
    ├── Fakes/{FakeMarketData,FakeClock,FakeAccount,FakeOrderGateway}.mqh
    └── Suites/{RangeCalculator,LevelBuilder,RiskManager,DirectionPolicy,Filter,SessionManager,OrderManager}Tests.mqh
```

---

## Task 1: Test framework + RunUnitTests scaffold

**Files:**
- Create: `Include/BreakoutEA/Testing/TestFramework.mqh`
- Create: `Scripts/BreakoutEA/RunUnitTests.mq5`
- Create: `.gitignore`

**Interfaces:**
- Consumes: nothing.
- Produces (global functions, available to all suites):
  - `void BeginSuite(const string name)`
  - `void AssertTrue(const bool cond, const string msg)`
  - `void AssertFalse(const bool cond, const string msg)`
  - `void AssertEqualsInt(const long expected, const long actual, const string msg)`
  - `void AssertEqualsLong(const long expected, const long actual, const string msg)` (alias of int form for readability)
  - `void AssertNear(const double expected, const double actual, const double tol, const string msg)`
  - `void AssertEqualsString(const string expected, const string actual, const string msg)`
  - `int  TestSummary()` — prints `SUMMARY: <run> run, <failed> failed`, returns failure count.
  - `void ResetTestCounters()`

- [ ] **Step 1: Write `.gitignore`**

```gitignore
# MetaEditor / MT5 build artifacts
*.ex5
*.ex4
*.log
# OS noise
.DS_Store
Thumbs.db
```

- [ ] **Step 2: Write `TestFramework.mqh`**

```mql5
//+------------------------------------------------------------------+
//| TestFramework.mqh - dependency-free unit-test assertions         |
//+------------------------------------------------------------------+
#ifndef BREAKOUTEA_TESTFRAMEWORK_MQH
#define BREAKOUTEA_TESTFRAMEWORK_MQH

int    g_testsRun    = 0;
int    g_testsFailed = 0;
string g_suiteName   = "";

void ResetTestCounters()
{
   g_testsRun    = 0;
   g_testsFailed = 0;
   g_suiteName   = "";
}

void BeginSuite(const string name)
{
   g_suiteName = name;
   PrintFormat("=== Suite: %s ===", name);
}

void RecordPass() { g_testsRun++; }

void RecordFail(const string msg)
{
   g_testsRun++;
   g_testsFailed++;
   PrintFormat("FAIL [%s] %s", g_suiteName, msg);
}

void AssertTrue(const bool cond, const string msg)
{
   if(cond) RecordPass();
   else     RecordFail(msg + " (expected true, got false)");
}

void AssertFalse(const bool cond, const string msg)
{
   if(!cond) RecordPass();
   else      RecordFail(msg + " (expected false, got true)");
}

void AssertEqualsInt(const long expected, const long actual, const string msg)
{
   if(expected == actual) RecordPass();
   else RecordFail(StringFormat("%s (expected %d, got %d)", msg, expected, actual));
}

void AssertEqualsLong(const long expected, const long actual, const string msg)
{
   AssertEqualsInt(expected, actual, msg);
}

void AssertNear(const double expected, const double actual, const double tol, const string msg)
{
   if(MathAbs(expected - actual) <= tol) RecordPass();
   else RecordFail(StringFormat("%s (expected %.10f, got %.10f, tol %.10f)", msg, expected, actual, tol));
}

void AssertEqualsString(const string expected, const string actual, const string msg)
{
   if(expected == actual) RecordPass();
   else RecordFail(StringFormat("%s (expected '%s', got '%s')", msg, expected, actual));
}

int TestSummary()
{
   PrintFormat("SUMMARY: %d run, %d failed", g_testsRun, g_testsFailed);
   return g_testsFailed;
}

#endif // BREAKOUTEA_TESTFRAMEWORK_MQH
```

- [ ] **Step 3: Write `RunUnitTests.mq5` (skeleton with a framework self-test)**

```mql5
//+------------------------------------------------------------------+
//| RunUnitTests.mq5 - runs all BreakoutEA unit-test suites          |
//+------------------------------------------------------------------+
#property script_show_inputs
#property strict

#include <BreakoutEA/Testing/TestFramework.mqh>

// Suite includes are added by later tasks, e.g.:
// #include <BreakoutEA/Testing/Suites/RangeCalculatorTests.mqh>

void SelfTest()
{
   BeginSuite("Framework self-test");
   AssertTrue(true, "AssertTrue(true) should pass");
   AssertFalse(false, "AssertFalse(false) should pass");
   AssertEqualsInt(7, 7, "AssertEqualsInt equal");
   AssertNear(1.0, 1.0 + 1e-12, 1e-9, "AssertNear within tolerance");
   AssertEqualsString("ok", "ok", "AssertEqualsString equal");
}

void OnStart()
{
   ResetTestCounters();

   SelfTest();
   // RunRangeCalculatorTests();   // added in later tasks
   // RunLevelBuilderTests();
   // RunDirectionPolicyTests();
   // RunRiskManagerTests();
   // RunSessionManagerTests();
   // RunFilterTests();
   // RunOrderManagerTests();

   int failed = TestSummary();
   if(failed == 0) Print(">>> ALL TESTS PASSED");
   else            PrintFormat(">>> %d TEST(S) FAILED", failed);
}
```

> **Include-path note:** `#include <BreakoutEA/...>` resolves against the MT5 `Include/` root. When the repo is copied into the MT5 data folder, `Include/BreakoutEA/...` lines up exactly. Use angle-bracket includes throughout so paths are root-relative and stable.

- [ ] **Step 4: Compile & run the self-test in MetaEditor**

Compile `RunUnitTests.mq5` (F7), run it on any chart.
Expected (Experts journal):
```
=== Suite: Framework self-test ===
SUMMARY: 5 run, 0 failed
>>> ALL TESTS PASSED
```

- [ ] **Step 5: Commit**

```bash
git add .gitignore Include/BreakoutEA/Testing/TestFramework.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: test framework + RunUnitTests scaffold"
```

---

## Task 2: Contracts (interfaces) + Fakes

**Files:**
- Create: `Include/BreakoutEA/Contracts/IMarketData.mqh`
- Create: `Include/BreakoutEA/Contracts/IClock.mqh`
- Create: `Include/BreakoutEA/Contracts/IAccount.mqh`
- Create: `Include/BreakoutEA/Contracts/IOrderGateway.mqh`
- Create: `Include/BreakoutEA/Testing/Fakes/FakeMarketData.mqh`
- Create: `Include/BreakoutEA/Testing/Fakes/FakeClock.mqh`
- Create: `Include/BreakoutEA/Testing/Fakes/FakeAccount.mqh`
- Create: `Include/BreakoutEA/Testing/Fakes/FakeOrderGateway.mqh`

**Interfaces:**
- Consumes: nothing.
- Produces — the four abstractions every later module depends on, plus their test doubles:
  - `IMarketData`: `double High(int shift)`, `double Low(int shift)`, `double Close(int shift)`, `double Ema(int period,int shift)`, `double Atr(int period,int shift)`, `double Adx(int period,int shift)`, `double Ask()`, `double Bid()`, `double Point()`, `int Digits()`, `long StopsLevelPoints()`, `long FreezeLevelPoints()`, `double TickValue()`, `double TickSize()`, `double VolumeMin()`, `double VolumeMax()`, `double VolumeStep()`.
  - `IClock`: `datetime Now()`.
  - `IAccount`: `double Balance()`.
  - `IOrderGateway`: order side enum + place/delete/close + EA-state reads (signatures below).
  - `CFakeMarketData`, `CFakeClock`, `CFakeAccount`, `CFakeOrderGateway` implement them with scripted state.

- [ ] **Step 1: Write `IMarketData.mqh`**

```mql5
#ifndef BREAKOUTEA_IMARKETDATA_MQH
#define BREAKOUTEA_IMARKETDATA_MQH

// Abstraction over all price/series/indicator/symbol reads for one symbol+timeframe.
// shift 1 = last CLOSED bar (the only shift the strategy logic ever uses).
interface IMarketData
{
   // Series (series orientation: shift 0 = forming bar, 1 = last closed bar)
   double High(int shift);
   double Low(int shift);
   double Close(int shift);

   // Indicator values at a shift, for a given period
   double Ema(int period, int shift);
   double Atr(int period, int shift);
   double Adx(int period, int shift);

   // Current market
   double Ask();
   double Bid();
   double Point();
   int    Digits();

   // Symbol trade constants
   long   StopsLevelPoints();
   long   FreezeLevelPoints();
   double TickValue();
   double TickSize();
   double VolumeMin();
   double VolumeMax();
   double VolumeStep();
};

#endif
```

- [ ] **Step 2: Write `IClock.mqh`, `IAccount.mqh`**

```mql5
// IClock.mqh
#ifndef BREAKOUTEA_ICLOCK_MQH
#define BREAKOUTEA_ICLOCK_MQH
interface IClock
{
   datetime Now();   // server time
};
#endif
```

```mql5
// IAccount.mqh
#ifndef BREAKOUTEA_IACCOUNT_MQH
#define BREAKOUTEA_IACCOUNT_MQH
interface IAccount
{
   double Balance();   // ACCOUNT_BALANCE
};
#endif
```

- [ ] **Step 3: Write `IOrderGateway.mqh`**

```mql5
#ifndef BREAKOUTEA_IORDERGATEWAY_MQH
#define BREAKOUTEA_IORDERGATEWAY_MQH

// Sides of a pending stop order the EA can place.
enum ENUM_BREAKOUT_SIDE { SIDE_BUY = 0, SIDE_SELL = 1 };

// Abstraction over CTrade order ops + reads of the EA's own (magic+symbol) state.
// All prices are already final (caller normalizes). Returns reflect broker acceptance.
interface IOrderGateway
{
   // Returns true if the broker accepted the request.
   bool PlaceBuyStop (double price, double sl, double tp, double volume, const string comment);
   bool PlaceSellStop(double price, double sl, double tp, double volume, const string comment);
   bool DeleteOrder  (ulong ticket);
   bool ClosePosition(ulong ticket);

   // Reads of the EA's own state, already filtered to magic + symbol.
   int  PendingTickets(ENUM_BREAKOUT_SIDE side, ulong &tickets[]); // count; fills tickets[]
   bool PendingPrice(ulong ticket, double &priceOut);              // entry price of a pending
   bool HasOpenPosition();
   int  OpenPositionTickets(ulong &tickets[]);                     // count; fills tickets[]
};

#endif
```

- [ ] **Step 4: Write `FakeMarketData.mqh`**

```mql5
#ifndef BREAKOUTEA_FAKEMARKETDATA_MQH
#define BREAKOUTEA_FAKEMARKETDATA_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>

// Scripted IMarketData for unit tests. Indicator values are keyed by "type_period_shift".
class CFakeMarketData : public IMarketData
{
private:
   double m_high[];   // indexed by shift
   double m_low[];
   double m_close[];

   string m_indKeys[];
   double m_indVals[];

   double m_ask, m_bid, m_point;
   int    m_digits;
   long   m_stopsLevel, m_freezeLevel;
   double m_tickValue, m_tickSize, m_volMin, m_volMax, m_volStep;

   double SeriesAt(const double &arr[], int shift)
   {
      if(shift < 0 || shift >= ArraySize(arr)) return 0.0;
      return arr[shift];
   }
   void EnsureSize(double &arr[], int shift)
   {
      if(shift >= ArraySize(arr)) ArrayResize(arr, shift + 1);
   }
   double GetInd(const string key)
   {
      for(int i = 0; i < ArraySize(m_indKeys); i++)
         if(m_indKeys[i] == key) return m_indVals[i];
      return 0.0;
   }

public:
   CFakeMarketData()
   {
      m_ask = m_bid = 0.0; m_point = 0.01; m_digits = 2;
      m_stopsLevel = 0; m_freezeLevel = 0;
      m_tickValue = 1.0; m_tickSize = 0.01;
      m_volMin = 0.01; m_volMax = 100.0; m_volStep = 0.01;
   }

   // --- scripting setters ---
   void SetBar(int shift, double high, double low, double close)
   {
      EnsureSize(m_high, shift); EnsureSize(m_low, shift); EnsureSize(m_close, shift);
      m_high[shift] = high; m_low[shift] = low; m_close[shift] = close;
   }
   void SetInd(const string type, int period, int shift, double value)
   {
      string key = StringFormat("%s_%d_%d", type, period, shift);
      for(int i = 0; i < ArraySize(m_indKeys); i++)
         if(m_indKeys[i] == key) { m_indVals[i] = value; return; }
      int n = ArraySize(m_indKeys);
      ArrayResize(m_indKeys, n + 1); ArrayResize(m_indVals, n + 1);
      m_indKeys[n] = key; m_indVals[n] = value;
   }
   void SetEma(int period, int shift, double v) { SetInd("EMA", period, shift, v); }
   void SetAtr(int period, int shift, double v) { SetInd("ATR", period, shift, v); }
   void SetAdx(int period, int shift, double v) { SetInd("ADX", period, shift, v); }

   void SetMarket(double ask, double bid, double point, int digits)
   { m_ask = ask; m_bid = bid; m_point = point; m_digits = digits; }
   void SetStopsLevel(long pts)  { m_stopsLevel  = pts; }
   void SetFreezeLevel(long pts) { m_freezeLevel = pts; }
   void SetTick(double tickValue, double tickSize) { m_tickValue = tickValue; m_tickSize = tickSize; }
   void SetVolume(double mn, double mx, double step) { m_volMin = mn; m_volMax = mx; m_volStep = step; }

   // --- IMarketData ---
   double High(int shift)  override { return SeriesAt(m_high, shift); }
   double Low(int shift)   override { return SeriesAt(m_low, shift); }
   double Close(int shift) override { return SeriesAt(m_close, shift); }
   double Ema(int period, int shift) override { return GetInd(StringFormat("EMA_%d_%d", period, shift)); }
   double Atr(int period, int shift) override { return GetInd(StringFormat("ATR_%d_%d", period, shift)); }
   double Adx(int period, int shift) override { return GetInd(StringFormat("ADX_%d_%d", period, shift)); }
   double Ask()    override { return m_ask; }
   double Bid()    override { return m_bid; }
   double Point()  override { return m_point; }
   int    Digits() override { return m_digits; }
   long   StopsLevelPoints()  override { return m_stopsLevel; }
   long   FreezeLevelPoints() override { return m_freezeLevel; }
   double TickValue()  override { return m_tickValue; }
   double TickSize()   override { return m_tickSize; }
   double VolumeMin()  override { return m_volMin; }
   double VolumeMax()  override { return m_volMax; }
   double VolumeStep() override { return m_volStep; }
};
#endif
```

- [ ] **Step 5: Write `FakeClock.mqh`, `FakeAccount.mqh`**

```mql5
// FakeClock.mqh
#ifndef BREAKOUTEA_FAKECLOCK_MQH
#define BREAKOUTEA_FAKECLOCK_MQH
#include <BreakoutEA/Contracts/IClock.mqh>
class CFakeClock : public IClock
{
private:
   datetime m_now;
public:
   CFakeClock() { m_now = 0; }
   void SetNow(datetime t) { m_now = t; }
   datetime Now() override { return m_now; }
};
#endif
```

```mql5
// FakeAccount.mqh
#ifndef BREAKOUTEA_FAKEACCOUNT_MQH
#define BREAKOUTEA_FAKEACCOUNT_MQH
#include <BreakoutEA/Contracts/IAccount.mqh>
class CFakeAccount : public IAccount
{
private:
   double m_balance;
public:
   CFakeAccount() { m_balance = 0.0; }
   void SetBalance(double b) { m_balance = b; }
   double Balance() override { return m_balance; }
};
#endif
```

- [ ] **Step 6: Write `FakeOrderGateway.mqh`**

```mql5
#ifndef BREAKOUTEA_FAKEORDERGATEWAY_MQH
#define BREAKOUTEA_FAKEORDERGATEWAY_MQH
#include <BreakoutEA/Contracts/IOrderGateway.mqh>

// Records placed/deleted/closed orders so tests can assert on them.
struct SFakePending { ulong ticket; ENUM_BREAKOUT_SIDE side; double price; double sl; double tp; double vol; bool alive; };

class CFakeOrderGateway : public IOrderGateway
{
private:
   SFakePending m_pendings[];
   ulong        m_positions[];
   ulong        m_nextTicket;

public:
   // observable counters for assertions
   int m_placedBuy, m_placedSell, m_deleted, m_closed;

   CFakeOrderGateway() { m_nextTicket = 1000; m_placedBuy = m_placedSell = m_deleted = m_closed = 0; }

   // --- scripting helpers ---
   ulong AddExistingPending(ENUM_BREAKOUT_SIDE side, double price)
   {
      int n = ArraySize(m_pendings); ArrayResize(m_pendings, n + 1);
      m_pendings[n].ticket = m_nextTicket++; m_pendings[n].side = side;
      m_pendings[n].price = price; m_pendings[n].sl = 0; m_pendings[n].tp = 0;
      m_pendings[n].vol = 0; m_pendings[n].alive = true;
      return m_pendings[n].ticket;
   }
   void AddOpenPosition()
   {
      int n = ArraySize(m_positions); ArrayResize(m_positions, n + 1);
      m_positions[n] = m_nextTicket++;
   }
   int AlivePendingCount()
   {
      int c = 0;
      for(int i = 0; i < ArraySize(m_pendings); i++) if(m_pendings[i].alive) c++;
      return c;
   }

   // --- IOrderGateway ---
   bool PlaceBuyStop(double price, double sl, double tp, double volume, const string comment) override
   {
      int n = ArraySize(m_pendings); ArrayResize(m_pendings, n + 1);
      m_pendings[n].ticket = m_nextTicket++; m_pendings[n].side = SIDE_BUY;
      m_pendings[n].price = price; m_pendings[n].sl = sl; m_pendings[n].tp = tp;
      m_pendings[n].vol = volume; m_pendings[n].alive = true;
      m_placedBuy++; return true;
   }
   bool PlaceSellStop(double price, double sl, double tp, double volume, const string comment) override
   {
      int n = ArraySize(m_pendings); ArrayResize(m_pendings, n + 1);
      m_pendings[n].ticket = m_nextTicket++; m_pendings[n].side = SIDE_SELL;
      m_pendings[n].price = price; m_pendings[n].sl = sl; m_pendings[n].tp = tp;
      m_pendings[n].vol = volume; m_pendings[n].alive = true;
      m_placedSell++; return true;
   }
   bool DeleteOrder(ulong ticket) override
   {
      for(int i = 0; i < ArraySize(m_pendings); i++)
         if(m_pendings[i].ticket == ticket && m_pendings[i].alive)
         { m_pendings[i].alive = false; m_deleted++; return true; }
      return false;
   }
   bool ClosePosition(ulong ticket) override { m_closed++; return true; }

   int PendingTickets(ENUM_BREAKOUT_SIDE side, ulong &tickets[]) override
   {
      ArrayResize(tickets, 0); int c = 0;
      for(int i = 0; i < ArraySize(m_pendings); i++)
         if(m_pendings[i].alive && m_pendings[i].side == side)
         { ArrayResize(tickets, c + 1); tickets[c] = m_pendings[i].ticket; c++; }
      return c;
   }
   bool PendingPrice(ulong ticket, double &priceOut) override
   {
      for(int i = 0; i < ArraySize(m_pendings); i++)
         if(m_pendings[i].ticket == ticket && m_pendings[i].alive)
         { priceOut = m_pendings[i].price; return true; }
      return false;
   }
   bool HasOpenPosition() override { return ArraySize(m_positions) > 0; }
   int  OpenPositionTickets(ulong &tickets[]) override
   {
      int n = ArraySize(m_positions); ArrayResize(tickets, n);
      for(int i = 0; i < n; i++) tickets[i] = m_positions[i];
      return n;
   }
};
#endif
```

- [ ] **Step 7: Verify it compiles (no behavioral test yet)**

Add nothing to `RunUnitTests.mq5` yet, but add a temporary include line at the top to force compilation, then compile (F7):
```mql5
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Testing/Fakes/FakeClock.mqh>
#include <BreakoutEA/Testing/Fakes/FakeAccount.mqh>
#include <BreakoutEA/Testing/Fakes/FakeOrderGateway.mqh>
```
Expected: compiles with **0 errors, 0 warnings**. Then remove these temporary lines (the suites in later tasks include what they need). Re-run RunUnitTests → still `SUMMARY: 5 run, 0 failed`.

- [ ] **Step 8: Commit**

```bash
git add Include/BreakoutEA/Contracts Include/BreakoutEA/Testing/Fakes
git commit -m "feat: contracts (IMarketData/IClock/IAccount/IOrderGateway) + test fakes"
```

---

## Task 3: Config struct + ValidateConfig (TDD)

**Files:**
- Create: `Include/BreakoutEA/Config.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/ConfigTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5` (register suite)

**Interfaces:**
- Consumes: nothing.
- Produces:
  - Enums `ENUM_BUFFER_TYPE { BUFFER_FIXED, BUFFER_ATR }`, `ENUM_SLTP_MODE { SLTP_FIXED, SLTP_ATR }`, `ENUM_LOT_MODE { LOT_FIXED, LOT_RISK_PERCENT }`.
  - `struct SBreakoutConfig` with one field per spec §4 parameter (exact names listed in code below).
  - `bool ValidateConfig(const SBreakoutConfig &cfg, string &errorOut)` — returns false + message on invalid config.
  - `void RunConfigTests()`.

- [ ] **Step 1: Write the failing test `ConfigTests.mqh`**

```mql5
#ifndef BREAKOUTEA_CONFIGTESTS_MQH
#define BREAKOUTEA_CONFIGTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Config.mqh>

SBreakoutConfig MakeValidConfig()
{
   SBreakoutConfig c;            // struct default-inits; we set the fields validation checks
   c.LookbackBars = 20;
   c.BufferType = BUFFER_FIXED;  c.FixedBufferPoints = 100; c.ATR_Buffer_Multiplier = 0.5; c.Buffer_ATR_Period = 14;
   c.SLTPMode = SLTP_FIXED;      c.StopLossPoints = 300; c.TakeProfitPoints = 600;
   c.SL_ATR_Multiplier = 1.5;    c.TP_ATR_Multiplier = 3.0; c.SLTP_ATR_Period = 14;
   c.UseEMAFilter = true;        c.EMA_Period = 200;
   c.LotMode = LOT_FIXED;        c.FixedLot = 0.01; c.RiskPercent = 1.0; c.MaxOpenPositions = 1;
   c.UseATRFilter = false;       c.ATRFilter_Period = 14; c.MinATR = 0.0;
   c.UseADXFilter = false;       c.ADX_Period = 14; c.MinADX = 20.0;
   c.UseSpreadFilter = true;     c.MaxSpreadPoints = 50;
   c.UseTradingHours = false;    c.StartHour = 0; c.EndHour = 23;
   c.TradeMonday = true; c.TradeTuesday = true; c.TradeWednesday = true; c.TradeThursday = true; c.TradeFriday = true;
   c.UseFridayClose = false;     c.FridayCloseHour = 21; c.FridayCloseMinute = 30;
   c.MagicNumber = 20250101;     c.OrderComment = "BreakoutEA";
   return c;
}

void RunConfigTests()
{
   BeginSuite("Config");
   string err;

   AssertTrue(ValidateConfig(MakeValidConfig(), err), "valid config passes");

   SBreakoutConfig c1 = MakeValidConfig(); c1.LookbackBars = 0;
   AssertFalse(ValidateConfig(c1, err), "LookbackBars=0 rejected");

   SBreakoutConfig c2 = MakeValidConfig(); c2.EMA_Period = 0;
   AssertFalse(ValidateConfig(c2, err), "EMA_Period=0 rejected");

   SBreakoutConfig c3 = MakeValidConfig(); c3.StartHour = 5; c3.EndHour = 3;
   AssertFalse(ValidateConfig(c3, err), "EndHour < StartHour rejected");

   SBreakoutConfig c4 = MakeValidConfig(); c4.EndHour = 24;
   AssertFalse(ValidateConfig(c4, err), "EndHour=24 rejected (0..23)");

   SBreakoutConfig c5 = MakeValidConfig(); c5.LotMode = LOT_RISK_PERCENT; c5.RiskPercent = 0.0;
   AssertFalse(ValidateConfig(c5, err), "RiskPercent=0 rejected when LOT_RISK_PERCENT");

   SBreakoutConfig c6 = MakeValidConfig(); c6.LotMode = LOT_FIXED; c6.FixedLot = 0.0;
   AssertFalse(ValidateConfig(c6, err), "FixedLot=0 rejected when LOT_FIXED");

   SBreakoutConfig c7 = MakeValidConfig(); c7.FridayCloseMinute = 60;
   AssertFalse(ValidateConfig(c7, err), "FridayCloseMinute=60 rejected (0..59)");

   SBreakoutConfig c8 = MakeValidConfig(); c8.MaxOpenPositions = 2;
   AssertFalse(ValidateConfig(c8, err), "MaxOpenPositions!=1 rejected (V1)");
}
#endif
```

- [ ] **Step 2: Register the suite and run to verify failure**

In `RunUnitTests.mq5` add `#include <BreakoutEA/Testing/Suites/ConfigTests.mqh>` and call `RunConfigTests();` in `OnStart()`.
Compile — Expected: **compile error** (`Config.mqh` cannot be opened / `SBreakoutConfig` undefined). That is the red state.

- [ ] **Step 3: Write `Config.mqh`**

```mql5
#ifndef BREAKOUTEA_CONFIG_MQH
#define BREAKOUTEA_CONFIG_MQH

enum ENUM_BUFFER_TYPE { BUFFER_FIXED = 0, BUFFER_ATR = 1 };
enum ENUM_SLTP_MODE   { SLTP_FIXED   = 0, SLTP_ATR   = 1 };
enum ENUM_LOT_MODE    { LOT_FIXED    = 0, LOT_RISK_PERCENT = 1 };

struct SBreakoutConfig
{
   // Instrument & timeframe (symbol/timeframe themselves live on the terminal adapter)
   int             LookbackBars;

   ENUM_BUFFER_TYPE BufferType;
   int             FixedBufferPoints;
   double          ATR_Buffer_Multiplier;
   int             Buffer_ATR_Period;

   ENUM_SLTP_MODE  SLTPMode;
   int             StopLossPoints;
   int             TakeProfitPoints;
   double          SL_ATR_Multiplier;
   double          TP_ATR_Multiplier;
   int             SLTP_ATR_Period;

   bool            UseEMAFilter;
   int             EMA_Period;

   ENUM_LOT_MODE   LotMode;
   double          FixedLot;
   double          RiskPercent;
   int             MaxOpenPositions;

   bool            UseATRFilter;
   int             ATRFilter_Period;
   double          MinATR;
   bool            UseADXFilter;
   int             ADX_Period;
   double          MinADX;
   bool            UseSpreadFilter;
   int             MaxSpreadPoints;
   bool            UseTradingHours;
   int             StartHour;
   int             EndHour;
   bool            TradeMonday, TradeTuesday, TradeWednesday, TradeThursday, TradeFriday;
   bool            UseFridayClose;
   int             FridayCloseHour;
   int             FridayCloseMinute;

   long            MagicNumber;
   string          OrderComment;
};

bool ValidateConfig(const SBreakoutConfig &cfg, string &errorOut)
{
   errorOut = "";
   if(cfg.LookbackBars < 1)            { errorOut = "LookbackBars must be >= 1"; return false; }
   if(cfg.EMA_Period < 1)              { errorOut = "EMA_Period must be >= 1"; return false; }
   if(cfg.Buffer_ATR_Period < 1)       { errorOut = "Buffer_ATR_Period must be >= 1"; return false; }
   if(cfg.SLTP_ATR_Period < 1)         { errorOut = "SLTP_ATR_Period must be >= 1"; return false; }
   if(cfg.ATRFilter_Period < 1)        { errorOut = "ATRFilter_Period must be >= 1"; return false; }
   if(cfg.ADX_Period < 1)              { errorOut = "ADX_Period must be >= 1"; return false; }
   if(cfg.StartHour < 0 || cfg.StartHour > 23) { errorOut = "StartHour must be 0..23"; return false; }
   if(cfg.EndHour   < 0 || cfg.EndHour   > 23) { errorOut = "EndHour must be 0..23"; return false; }
   if(cfg.EndHour < cfg.StartHour)     { errorOut = "EndHour must be >= StartHour (no midnight wrap in V1)"; return false; }
   if(cfg.FridayCloseHour < 0 || cfg.FridayCloseHour > 23)     { errorOut = "FridayCloseHour must be 0..23"; return false; }
   if(cfg.FridayCloseMinute < 0 || cfg.FridayCloseMinute > 59) { errorOut = "FridayCloseMinute must be 0..59"; return false; }
   if(cfg.MaxOpenPositions != 1)       { errorOut = "MaxOpenPositions must be 1 in V1"; return false; }
   if(cfg.LotMode == LOT_FIXED && cfg.FixedLot <= 0.0)            { errorOut = "FixedLot must be > 0"; return false; }
   if(cfg.LotMode == LOT_RISK_PERCENT && cfg.RiskPercent <= 0.0)  { errorOut = "RiskPercent must be > 0"; return false; }
   return true;
}
#endif
```

- [ ] **Step 4: Compile & run — verify PASS**

Run `RunUnitTests.mq5`.
Expected: `=== Suite: Config ===` then no `FAIL [Config]` lines; summary failure count unchanged from green.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Config.mqh Include/BreakoutEA/Testing/Suites/ConfigTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: SBreakoutConfig + ValidateConfig with tests"
```

---

## Task 4: RangeCalculator (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/RangeCalculator.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/RangeCalculatorTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IMarketData` (`High(shift)`, `Low(shift)`), `CFakeMarketData`.
- Produces:
  - `class CRangeCalculator { CRangeCalculator(IMarketData *md); bool Compute(int lookbackBars, int startShift, double &highestHigh, double &lowestLow); }`
  - Computes HH/LL over shifts `startShift .. startShift+lookbackBars-1` (strategy passes `startShift = 1`, so closed bars `1..LookbackBars`; bar 0 excluded). Returns false if `lookbackBars < 1`.
  - `void RunRangeCalculatorTests()`.

> **Spec reconciliation:** §5.1 mentions `iHighest`/`iHigh`. We compute the max/min in pure MQL over `IMarketData::High/Low` so the logic is unit-testable with a fake. `iHigh`/`iLow` remain the primitives behind the production adapter's `High()`/`Low()`.

- [ ] **Step 1: Write the failing test `RangeCalculatorTests.mqh`**

```mql5
#ifndef BREAKOUTEA_RANGECALCULATORTESTS_MQH
#define BREAKOUTEA_RANGECALCULATORTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Domain/RangeCalculator.mqh>

void RunRangeCalculatorTests()
{
   BeginSuite("RangeCalculator");

   CFakeMarketData *md = new CFakeMarketData();
   // bar 0 (forming) is a deliberate trap: highest high & lowest low overall, must be ignored.
   md.SetBar(0, /*high*/ 9999.0, /*low*/ 0.0, /*close*/ 100.0);
   md.SetBar(1, 110.0, 95.0, 105.0);
   md.SetBar(2, 120.0, 90.0, 100.0);   // highest high among closed bars
   md.SetBar(3, 108.0, 85.0, 100.0);   // lowest low among closed bars

   CRangeCalculator *calc = new CRangeCalculator(md);
   double hh = 0, ll = 0;
   bool ok = calc.Compute(/*lookbackBars*/ 3, /*startShift*/ 1, hh, ll);

   AssertTrue(ok, "Compute returns true for valid lookback");
   AssertNear(120.0, hh, 1e-9, "HighestHigh over closed bars 1..3");
   AssertNear(85.0,  ll, 1e-9, "LowestLow over closed bars 1..3");

   double hh2, ll2;
   AssertFalse(calc.Compute(0, 1, hh2, ll2), "lookbackBars=0 returns false");

   delete calc; delete md;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure**

Add include + `RunRangeCalculatorTests();` to `RunUnitTests.mq5`. Compile.
Expected: **compile error** — `RangeCalculator.mqh` not found. (Red.)

- [ ] **Step 3: Write `RangeCalculator.mqh`**

```mql5
#ifndef BREAKOUTEA_RANGECALCULATOR_MQH
#define BREAKOUTEA_RANGECALCULATOR_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>

// Highest High / Lowest Low over closed bars. Pure logic; reads bars via IMarketData.
class CRangeCalculator
{
private:
   IMarketData *m_md;
public:
   CRangeCalculator(IMarketData *md) { m_md = md; }

   bool Compute(int lookbackBars, int startShift, double &highestHigh, double &lowestLow)
   {
      if(lookbackBars < 1) return false;
      highestHigh = m_md.High(startShift);
      lowestLow   = m_md.Low(startShift);
      for(int i = 1; i < lookbackBars; i++)
      {
         int shift = startShift + i;
         double h = m_md.High(shift);
         double l = m_md.Low(shift);
         if(h > highestHigh) highestHigh = h;
         if(l < lowestLow)   lowestLow   = l;
      }
      return true;
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS**

Run `RunUnitTests.mq5`. Expected: no `FAIL [RangeCalculator]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Domain/RangeCalculator.mqh Include/BreakoutEA/Testing/Suites/RangeCalculatorTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: RangeCalculator (HH/LL over closed bars) with tests"
```

---

## Task 5: LevelBuilder (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/LevelBuilder.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/LevelBuilderTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IMarketData` (`Atr(period,1)`), `SBreakoutConfig`, `CFakeMarketData`.
- Produces:
  - `struct SOrderLevels { double entry; double sl; double tp; }`
  - `class CLevelBuilder { CLevelBuilder(IMarketData *md); SOrderLevels BuildBuy(const SBreakoutConfig &cfg, double highestHigh); SOrderLevels BuildSell(const SBreakoutConfig &cfg, double lowestLow); }`
  - Buffer: Fixed = `FixedBufferPoints × Point`; ATR = `Atr(Buffer_ATR_Period,1) × ATR_Buffer_Multiplier`.
  - Buy: `entry = HH + buffer`, `sl = entry − slDist`, `tp = entry + tpDist`. Sell mirror.
  - slDist/tpDist: Fixed = `points × Point`; ATR = `Atr(SLTP_ATR_Period,1) × multiplier`.
  - `void RunLevelBuilderTests()`.

- [ ] **Step 1: Write the failing test `LevelBuilderTests.mqh`**

```mql5
#ifndef BREAKOUTEA_LEVELBUILDERTESTS_MQH
#define BREAKOUTEA_LEVELBUILDERTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Domain/LevelBuilder.mqh>

void RunLevelBuilderTests()
{
   BeginSuite("LevelBuilder");
   double point = 0.01;

   // --- Fixed buffer + Fixed SL/TP ---
   CFakeMarketData *md = new CFakeMarketData();
   md.SetMarket(0,0,point,2);
   CLevelBuilder *lb = new CLevelBuilder(md);

   SBreakoutConfig c; // set only what LevelBuilder reads
   c.BufferType = BUFFER_FIXED;  c.FixedBufferPoints = 100;        // 100 * 0.01 = 1.0
   c.ATR_Buffer_Multiplier = 0.5; c.Buffer_ATR_Period = 14;
   c.SLTPMode = SLTP_FIXED;      c.StopLossPoints = 300;           // 3.0
   c.TakeProfitPoints = 600;                                       // 6.0
   c.SL_ATR_Multiplier = 1.5; c.TP_ATR_Multiplier = 3.0; c.SLTP_ATR_Period = 14;

   SOrderLevels buy = lb.BuildBuy(c, 2000.0);
   AssertNear(2001.0, buy.entry, 1e-9, "Fixed buy entry = HH + buffer");
   AssertNear(1998.0, buy.sl,    1e-9, "Fixed buy SL = entry - slDist");
   AssertNear(2007.0, buy.tp,    1e-9, "Fixed buy TP = entry + tpDist");

   SOrderLevels sell = lb.BuildSell(c, 1900.0);
   AssertNear(1899.0, sell.entry, 1e-9, "Fixed sell entry = LL - buffer");
   AssertNear(1902.0, sell.sl,    1e-9, "Fixed sell SL = entry + slDist");
   AssertNear(1893.0, sell.tp,    1e-9, "Fixed sell TP = entry - tpDist");

   // --- ATR buffer + ATR SL/TP ---
   SBreakoutConfig a = c;
   a.BufferType = BUFFER_ATR; a.Buffer_ATR_Period = 14; a.ATR_Buffer_Multiplier = 0.5;
   a.SLTPMode = SLTP_ATR; a.SLTP_ATR_Period = 20; a.SL_ATR_Multiplier = 1.5; a.TP_ATR_Multiplier = 3.0;
   md.SetAtr(14, 1, 4.0);   // buffer ATR -> 4.0 * 0.5 = 2.0
   md.SetAtr(20, 1, 10.0);  // SL/TP ATR  -> SL 15.0, TP 30.0
   SOrderLevels buyA = lb.BuildBuy(a, 2000.0);
   AssertNear(2002.0, buyA.entry, 1e-9, "ATR buy entry = HH + atrBuffer");
   AssertNear(1987.0, buyA.sl,    1e-9, "ATR buy SL = entry - 15");
   AssertNear(2032.0, buyA.tp,    1e-9, "ATR buy TP = entry + 30");

   delete lb; delete md;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure**

Add include + `RunLevelBuilderTests();`. Compile. Expected: **compile error** — `LevelBuilder.mqh` not found. (Red.)

- [ ] **Step 3: Write `LevelBuilder.mqh`**

```mql5
#ifndef BREAKOUTEA_LEVELBUILDER_MQH
#define BREAKOUTEA_LEVELBUILDER_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>
#include <BreakoutEA/Config.mqh>

struct SOrderLevels { double entry; double sl; double tp; };

class CLevelBuilder
{
private:
   IMarketData *m_md;

   double Buffer(const SBreakoutConfig &cfg)
   {
      if(cfg.BufferType == BUFFER_ATR)
         return m_md.Atr(cfg.Buffer_ATR_Period, 1) * cfg.ATR_Buffer_Multiplier;
      return cfg.FixedBufferPoints * m_md.Point();
   }
   double SlDist(const SBreakoutConfig &cfg)
   {
      if(cfg.SLTPMode == SLTP_ATR)
         return m_md.Atr(cfg.SLTP_ATR_Period, 1) * cfg.SL_ATR_Multiplier;
      return cfg.StopLossPoints * m_md.Point();
   }
   double TpDist(const SBreakoutConfig &cfg)
   {
      if(cfg.SLTPMode == SLTP_ATR)
         return m_md.Atr(cfg.SLTP_ATR_Period, 1) * cfg.TP_ATR_Multiplier;
      return cfg.TakeProfitPoints * m_md.Point();
   }

public:
   CLevelBuilder(IMarketData *md) { m_md = md; }

   SOrderLevels BuildBuy(const SBreakoutConfig &cfg, double highestHigh)
   {
      SOrderLevels lv;
      lv.entry = highestHigh + Buffer(cfg);
      lv.sl    = lv.entry - SlDist(cfg);
      lv.tp    = lv.entry + TpDist(cfg);
      return lv;
   }
   SOrderLevels BuildSell(const SBreakoutConfig &cfg, double lowestLow)
   {
      SOrderLevels lv;
      lv.entry = lowestLow - Buffer(cfg);
      lv.sl    = lv.entry + SlDist(cfg);
      lv.tp    = lv.entry - TpDist(cfg);
      return lv;
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS**

Run `RunUnitTests.mq5`. Expected: no `FAIL [LevelBuilder]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Domain/LevelBuilder.mqh Include/BreakoutEA/Testing/Suites/LevelBuilderTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: LevelBuilder (buffer + SL/TP, Fixed & ATR) with tests"
```

---

## Task 6: DirectionPolicy (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/DirectionPolicy.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/DirectionPolicyTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IMarketData` (`Close(1)`, `Ema(period,1)`, `Point()`), `SBreakoutConfig`, `CFakeMarketData`.
- Produces:
  - `struct SAllowedSides { bool buy; bool sell; }`
  - `class CDirectionPolicy { CDirectionPolicy(IMarketData *md); SAllowedSides Allowed(const SBreakoutConfig &cfg); }`
  - `UseEMAFilter == false` → `{true,true}`. Else compare `Close(1)` vs `Ema(EMA_Period,1)` with tolerance `Point()/2`: `>` → `{true,false}`, `<` → `{false,true}`, tie → `{false,false}`.
  - `void RunDirectionPolicyTests()`.

- [ ] **Step 1: Write the failing test `DirectionPolicyTests.mqh`**

```mql5
#ifndef BREAKOUTEA_DIRECTIONPOLICYTESTS_MQH
#define BREAKOUTEA_DIRECTIONPOLICYTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Domain/DirectionPolicy.mqh>

void RunDirectionPolicyTests()
{
   BeginSuite("DirectionPolicy");
   CFakeMarketData *md = new CFakeMarketData();
   md.SetMarket(0,0,0.01,2);
   CDirectionPolicy *dp = new CDirectionPolicy(md);

   SBreakoutConfig c; c.UseEMAFilter = true; c.EMA_Period = 200;

   md.SetClose(/*see note*/ 1, 110.0); md.SetEma(200, 1, 100.0); // close > ema
   // NOTE: SetClose is via SetBar; use SetBar to set close at shift 1.
   md.SetBar(1, 0, 0, 110.0); md.SetEma(200, 1, 100.0);
   SAllowedSides up = dp.Allowed(c);
   AssertTrue(up.buy,  "close>ema allows buy");
   AssertFalse(up.sell,"close>ema disallows sell");

   md.SetBar(1, 0, 0, 90.0); md.SetEma(200, 1, 100.0);
   SAllowedSides dn = dp.Allowed(c);
   AssertFalse(dn.buy, "close<ema disallows buy");
   AssertTrue(dn.sell, "close<ema allows sell");

   md.SetBar(1, 0, 0, 100.0); md.SetEma(200, 1, 100.0);
   SAllowedSides tie = dp.Allowed(c);
   AssertFalse(tie.buy,  "tie disallows buy");
   AssertFalse(tie.sell, "tie disallows sell");

   c.UseEMAFilter = false;
   SAllowedSides both = dp.Allowed(c);
   AssertTrue(both.buy,  "filter off allows buy");
   AssertTrue(both.sell, "filter off allows sell");

   delete dp; delete md;
}
#endif
```

> The first two `SetClose` lines in the test above are a mistake left as a reminder that `CFakeMarketData` has no `SetClose`; **delete them** and keep only the `SetBar(1, 0, 0, close)` form. (Listed here so the implementer doesn't reintroduce a `SetClose` method — close is set via `SetBar`.)

Corrected test body (use this — drop the `SetClose` lines):

```mql5
void RunDirectionPolicyTests()
{
   BeginSuite("DirectionPolicy");
   CFakeMarketData *md = new CFakeMarketData();
   md.SetMarket(0,0,0.01,2);
   CDirectionPolicy *dp = new CDirectionPolicy(md);
   SBreakoutConfig c; c.UseEMAFilter = true; c.EMA_Period = 200;

   md.SetBar(1, 0, 0, 110.0); md.SetEma(200, 1, 100.0);
   SAllowedSides up = dp.Allowed(c);
   AssertTrue(up.buy,  "close>ema allows buy");
   AssertFalse(up.sell,"close>ema disallows sell");

   md.SetBar(1, 0, 0, 90.0); md.SetEma(200, 1, 100.0);
   SAllowedSides dn = dp.Allowed(c);
   AssertFalse(dn.buy, "close<ema disallows buy");
   AssertTrue(dn.sell, "close<ema allows sell");

   md.SetBar(1, 0, 0, 100.0); md.SetEma(200, 1, 100.0);
   SAllowedSides tie = dp.Allowed(c);
   AssertFalse(tie.buy,  "tie disallows buy");
   AssertFalse(tie.sell, "tie disallows sell");

   c.UseEMAFilter = false;
   SAllowedSides both = dp.Allowed(c);
   AssertTrue(both.buy,  "filter off allows buy");
   AssertTrue(both.sell, "filter off allows sell");

   delete dp; delete md;
}
```

- [ ] **Step 2: Register + run to verify failure**

Add include + `RunDirectionPolicyTests();`. Compile. Expected: **compile error** — `DirectionPolicy.mqh` not found. (Red.)

- [ ] **Step 3: Write `DirectionPolicy.mqh`**

```mql5
#ifndef BREAKOUTEA_DIRECTIONPOLICY_MQH
#define BREAKOUTEA_DIRECTIONPOLICY_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>
#include <BreakoutEA/Config.mqh>

struct SAllowedSides { bool buy; bool sell; };

class CDirectionPolicy
{
private:
   IMarketData *m_md;
public:
   CDirectionPolicy(IMarketData *md) { m_md = md; }

   SAllowedSides Allowed(const SBreakoutConfig &cfg)
   {
      SAllowedSides s; s.buy = false; s.sell = false;
      if(!cfg.UseEMAFilter) { s.buy = true; s.sell = true; return s; }

      double close = m_md.Close(1);
      double ema   = m_md.Ema(cfg.EMA_Period, 1);
      double tol   = m_md.Point() / 2.0;

      if(MathAbs(close - ema) < tol) return s;   // tie -> neither
      if(close > ema) s.buy  = true;
      else            s.sell = true;
      return s;
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS.** Expected: no `FAIL [DirectionPolicy]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Domain/DirectionPolicy.mqh Include/BreakoutEA/Testing/Suites/DirectionPolicyTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: DirectionPolicy (EMA trend gate) with tests"
```

---

## Task 7: RiskManager (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/RiskManager.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/RiskManagerTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IMarketData` (`TickValue`, `TickSize`, `VolumeMin/Max/Step`), `IAccount` (`Balance`), `SBreakoutConfig`, fakes.
- Produces:
  - `class CRiskManager { CRiskManager(IMarketData *md, IAccount *acct); double Lots(const SBreakoutConfig &cfg, double entry, double sl); }`
  - Fixed → `clamp(FixedLot)`. RiskPercent → `riskMoney = Balance × RiskPercent/100`; `pointValue = TickValue/TickSize`; `slDist = |entry-sl|`; `lots = riskMoney/(slDist × pointValue)`; floor to `VolumeStep`; clamp to `[VolumeMin, VolumeMax]`; below min → `VolumeMin`.
  - `void RunRiskManagerTests()`.

- [ ] **Step 1: Write the failing test `RiskManagerTests.mqh`**

```mql5
#ifndef BREAKOUTEA_RISKMANAGERTESTS_MQH
#define BREAKOUTEA_RISKMANAGERTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Testing/Fakes/FakeAccount.mqh>
#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Domain/RiskManager.mqh>

void RunRiskManagerTests()
{
   BeginSuite("RiskManager");
   CFakeMarketData *md = new CFakeMarketData();
   CFakeAccount *acct = new CFakeAccount();
   CRiskManager *rm = new CRiskManager(md, acct);

   // Fixed mode
   SBreakoutConfig f; f.LotMode = LOT_FIXED; f.FixedLot = 0.07;
   md.SetVolume(0.01, 100.0, 0.01);
   AssertNear(0.07, rm.Lots(f, 2000.0, 1997.0), 1e-9, "fixed lot returned");

   // Risk percent: balance 10000, risk 1% = 100 money.
   // tickValue=1, tickSize=0.01 -> pointValue=100 money per 1.0 price per lot.
   // slDist = |2000-1997| = 3.0 ; lots = 100/(3*100)=0.333... -> floor to step 0.01 = 0.33
   SBreakoutConfig r; r.LotMode = LOT_RISK_PERCENT; r.RiskPercent = 1.0;
   acct.SetBalance(10000.0);
   md.SetTick(1.0, 0.01);
   md.SetVolume(0.01, 100.0, 0.01);
   AssertNear(0.33, rm.Lots(r, 2000.0, 1997.0), 1e-9, "risk-percent lot floored to step");

   // Clamp up to min: tiny risk -> below min -> VolumeMin
   acct.SetBalance(10.0); // risk 0.10 money -> lots ~0.00033 -> below 0.01 -> min
   AssertNear(0.01, rm.Lots(r, 2000.0, 1997.0), 1e-9, "below-min clamps to VolumeMin");

   // Clamp down to max
   acct.SetBalance(100000000.0); // huge -> clamp to VolumeMax 100
   AssertNear(100.0, rm.Lots(r, 2000.0, 1997.0), 1e-9, "above-max clamps to VolumeMax");

   delete rm; delete acct; delete md;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure.** Expected: **compile error** — `RiskManager.mqh` not found.

- [ ] **Step 3: Write `RiskManager.mqh`**

```mql5
#ifndef BREAKOUTEA_RISKMANAGER_MQH
#define BREAKOUTEA_RISKMANAGER_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>
#include <BreakoutEA/Contracts/IAccount.mqh>
#include <BreakoutEA/Config.mqh>

class CRiskManager
{
private:
   IMarketData *m_md;
   IAccount    *m_acct;

   double ClampToBroker(double lots)
   {
      double step = m_md.VolumeStep();
      double mn   = m_md.VolumeMin();
      double mx   = m_md.VolumeMax();
      if(step > 0.0) lots = MathFloor(lots / step) * step;
      if(lots < mn) lots = mn;
      if(lots > mx) lots = mx;
      return lots;
   }

public:
   CRiskManager(IMarketData *md, IAccount *acct) { m_md = md; m_acct = acct; }

   double Lots(const SBreakoutConfig &cfg, double entry, double sl)
   {
      if(cfg.LotMode == LOT_FIXED)
         return ClampToBroker(cfg.FixedLot);

      double riskMoney = m_acct.Balance() * cfg.RiskPercent / 100.0;
      double tickSize  = m_md.TickSize();
      if(tickSize <= 0.0) return m_md.VolumeMin();
      double pointValue = m_md.TickValue() / tickSize; // money per 1.0 price unit per lot
      double slDist     = MathAbs(entry - sl);
      if(slDist <= 0.0 || pointValue <= 0.0) return m_md.VolumeMin();

      double lots = riskMoney / (slDist * pointValue);
      return ClampToBroker(lots);
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS.** Expected: no `FAIL [RiskManager]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Domain/RiskManager.mqh Include/BreakoutEA/Testing/Suites/RiskManagerTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: RiskManager (fixed & risk-percent sizing) with tests"
```

---

## Task 8: SessionManager (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/SessionManager.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/SessionManagerTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IClock` (`Now()`), `SBreakoutConfig`, `CFakeClock`.
- Produces:
  - `class CSessionManager { CSessionManager(IClock *clock); bool IsTradingDay(const SBreakoutConfig &cfg); bool IsWithinHours(const SBreakoutConfig &cfg); bool IsSessionOpen(const SBreakoutConfig &cfg); bool IsFridayCloseActive(const SBreakoutConfig &cfg); }`
  - `IsSessionOpen` = `IsTradingDay && (UseTradingHours ? IsWithinHours : true)`.
  - `IsWithinHours` = `hour ∈ [StartHour, EndHour]` inclusive (no wrap).
  - `IsFridayCloseActive` = `UseFridayClose && weekday==Friday && (hour>FridayCloseHour || (hour==FridayCloseHour && minute>=FridayCloseMinute))`.
  - `void RunSessionManagerTests()`.

> **Weekday source:** use `TimeToStruct(now, dt)`; `dt.day_of_week` is `0=Sunday … 5=Friday … 6=Saturday`.

- [ ] **Step 1: Write the failing test `SessionManagerTests.mqh`**

```mql5
#ifndef BREAKOUTEA_SESSIONMANAGERTESTS_MQH
#define BREAKOUTEA_SESSIONMANAGERTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeClock.mqh>
#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Domain/SessionManager.mqh>

// 2026-06-24 is a Wednesday; 2026-06-26 is a Friday. Times below are server time.
void RunSessionManagerTests()
{
   BeginSuite("SessionManager");
   CFakeClock *clk = new CFakeClock();
   CSessionManager *sm = new CSessionManager(clk);

   SBreakoutConfig c;
   c.UseTradingHours = true; c.StartHour = 8; c.EndHour = 20;
   c.TradeMonday=true; c.TradeTuesday=true; c.TradeWednesday=true; c.TradeThursday=true; c.TradeFriday=true;
   c.UseFridayClose = true; c.FridayCloseHour = 21; c.FridayCloseMinute = 30;

   clk.SetNow(D'2026.06.24 10:00:00'); // Wed 10:00
   AssertTrue(sm.IsTradingDay(c),  "Wednesday is a trading day");
   AssertTrue(sm.IsWithinHours(c), "10:00 within [8,20]");
   AssertTrue(sm.IsSessionOpen(c), "Wed 10:00 session open");

   clk.SetNow(D'2026.06.24 20:00:00'); // boundary EndHour inclusive
   AssertTrue(sm.IsWithinHours(c), "20:00 within [8,20] inclusive");

   clk.SetNow(D'2026.06.24 21:00:00');
   AssertFalse(sm.IsWithinHours(c), "21:00 outside [8,20]");

   SBreakoutConfig noWed = c; noWed.TradeWednesday = false;
   clk.SetNow(D'2026.06.24 10:00:00');
   AssertFalse(sm.IsTradingDay(noWed), "Wednesday disabled -> not trading day");

   // Friday close window
   clk.SetNow(D'2026.06.26 21:29:00'); // Fri, just before close
   AssertFalse(sm.IsFridayCloseActive(c), "21:29 before 21:30 -> not active");
   clk.SetNow(D'2026.06.26 21:30:00'); // exactly at close minute
   AssertTrue(sm.IsFridayCloseActive(c), "21:30 -> active");
   clk.SetNow(D'2026.06.26 22:00:00');
   AssertTrue(sm.IsFridayCloseActive(c), "after close -> active");
   clk.SetNow(D'2026.06.24 22:00:00'); // Wednesday, never Friday-close
   AssertFalse(sm.IsFridayCloseActive(c), "non-Friday -> not active");

   delete sm; delete clk;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure.** Expected: **compile error** — `SessionManager.mqh` not found.

- [ ] **Step 3: Write `SessionManager.mqh`**

```mql5
#ifndef BREAKOUTEA_SESSIONMANAGER_MQH
#define BREAKOUTEA_SESSIONMANAGER_MQH
#include <BreakoutEA/Contracts/IClock.mqh>
#include <BreakoutEA/Config.mqh>

class CSessionManager
{
private:
   IClock *m_clock;
public:
   CSessionManager(IClock *clock) { m_clock = clock; }

   bool IsTradingDay(const SBreakoutConfig &cfg)
   {
      MqlDateTime dt; TimeToStruct(m_clock.Now(), dt);
      switch(dt.day_of_week)
      {
         case 1: return cfg.TradeMonday;
         case 2: return cfg.TradeTuesday;
         case 3: return cfg.TradeWednesday;
         case 4: return cfg.TradeThursday;
         case 5: return cfg.TradeFriday;
         default: return false; // weekend
      }
   }

   bool IsWithinHours(const SBreakoutConfig &cfg)
   {
      MqlDateTime dt; TimeToStruct(m_clock.Now(), dt);
      return (dt.hour >= cfg.StartHour && dt.hour <= cfg.EndHour);
   }

   bool IsSessionOpen(const SBreakoutConfig &cfg)
   {
      if(!IsTradingDay(cfg)) return false;
      if(cfg.UseTradingHours && !IsWithinHours(cfg)) return false;
      return true;
   }

   bool IsFridayCloseActive(const SBreakoutConfig &cfg)
   {
      if(!cfg.UseFridayClose) return false;
      MqlDateTime dt; TimeToStruct(m_clock.Now(), dt);
      if(dt.day_of_week != 5) return false; // Friday only
      if(dt.hour > cfg.FridayCloseHour) return true;
      if(dt.hour == cfg.FridayCloseHour && dt.min >= cfg.FridayCloseMinute) return true;
      return false;
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS.** Expected: no `FAIL [SessionManager]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Domain/SessionManager.mqh Include/BreakoutEA/Testing/Suites/SessionManagerTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: SessionManager (days/hours/Friday-close) with tests"
```

---

## Task 9: Filters + FilterChain (TDD)

**Files:**
- Create: `Include/BreakoutEA/Domain/Filters/IGateFilter.mqh`
- Create: `Include/BreakoutEA/Domain/Filters/SpreadFilter.mqh`
- Create: `Include/BreakoutEA/Domain/Filters/VolatilityFilter.mqh`
- Create: `Include/BreakoutEA/Domain/Filters/TrendStrengthFilter.mqh`
- Create: `Include/BreakoutEA/Domain/Filters/SessionGateFilter.mqh`
- Create: `Include/BreakoutEA/Domain/Filters/FilterChain.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/FilterTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IMarketData`, `CSessionManager` (for `SessionGateFilter`), `SBreakoutConfig`, fakes.
- Produces:
  - `interface IGateFilter { bool PassesGate(const SBreakoutConfig &cfg); string Name(); }`
  - `CSpreadFilter(IMarketData*)`: off → pass; else `(Ask-Bid)/Point <= MaxSpreadPoints`.
  - `CVolatilityFilter(IMarketData*)`: off → pass; else `Atr(ATRFilter_Period,1) >= MinATR`.
  - `CTrendStrengthFilter(IMarketData*)`: off → pass; else `Adx(ADX_Period,1) >= MinADX`.
  - `CSessionGateFilter(CSessionManager*)`: `IsSessionOpen(cfg)`.
  - `class CFilterChain { void Add(IGateFilter *f); bool PassesAll(const SBreakoutConfig &cfg, string &blockedByOut); }` — short-circuits, sets the blocking filter's name.
  - `void RunFilterTests()`.

- [ ] **Step 1: Write the failing test `FilterTests.mqh`**

```mql5
#ifndef BREAKOUTEA_FILTERTESTS_MQH
#define BREAKOUTEA_FILTERTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Testing/Fakes/FakeClock.mqh>
#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Domain/SessionManager.mqh>
#include <BreakoutEA/Domain/Filters/SpreadFilter.mqh>
#include <BreakoutEA/Domain/Filters/VolatilityFilter.mqh>
#include <BreakoutEA/Domain/Filters/TrendStrengthFilter.mqh>
#include <BreakoutEA/Domain/Filters/SessionGateFilter.mqh>
#include <BreakoutEA/Domain/Filters/FilterChain.mqh>

void RunFilterTests()
{
   BeginSuite("Filters");
   CFakeMarketData *md = new CFakeMarketData();

   // Spread: Ask-Bid = 0.30 over point 0.01 => 30 points
   md.SetMarket(2000.30, 2000.00, 0.01, 2);
   SBreakoutConfig c; c.UseSpreadFilter = true; c.MaxSpreadPoints = 50;
   CSpreadFilter *sf = new CSpreadFilter(md);
   AssertTrue(sf.PassesGate(c), "spread 30 <= 50 passes");
   c.MaxSpreadPoints = 20;
   AssertFalse(sf.PassesGate(c), "spread 30 > 20 blocks");
   c.UseSpreadFilter = false;
   AssertTrue(sf.PassesGate(c), "spread filter off passes");

   // Volatility
   SBreakoutConfig v; v.UseATRFilter = true; v.ATRFilter_Period = 14; v.MinATR = 5.0;
   md.SetAtr(14, 1, 6.0);
   CVolatilityFilter *vf = new CVolatilityFilter(md);
   AssertTrue(vf.PassesGate(v), "ATR 6 >= 5 passes");
   md.SetAtr(14, 1, 4.0);
   AssertFalse(vf.PassesGate(v), "ATR 4 < 5 blocks");

   // ADX
   SBreakoutConfig a; a.UseADXFilter = true; a.ADX_Period = 14; a.MinADX = 20.0;
   md.SetAdx(14, 1, 25.0);
   CTrendStrengthFilter *af = new CTrendStrengthFilter(md);
   AssertTrue(af.PassesGate(a), "ADX 25 >= 20 passes");
   md.SetAdx(14, 1, 15.0);
   AssertFalse(af.PassesGate(a), "ADX 15 < 20 blocks");

   // Chain short-circuit + blocked-by name
   CFakeClock *clk = new CFakeClock();
   clk.SetNow(D'2026.06.24 10:00:00');
   CSessionManager *sm = new CSessionManager(clk);
   CSessionGateFilter *sgf = new CSessionGateFilter(sm);

   SBreakoutConfig chainCfg; // session open + spread fail
   chainCfg.UseTradingHours = false;
   chainCfg.TradeMonday=true; chainCfg.TradeTuesday=true; chainCfg.TradeWednesday=true; chainCfg.TradeThursday=true; chainCfg.TradeFriday=true;
   chainCfg.UseSpreadFilter = true; chainCfg.MaxSpreadPoints = 10; // 30 > 10 -> block
   chainCfg.UseATRFilter = false; chainCfg.UseADXFilter = false;

   CFilterChain *chain = new CFilterChain();
   chain.Add(sgf); chain.Add(sf); chain.Add(vf); chain.Add(af);
   string blocked = "";
   AssertFalse(chain.PassesAll(chainCfg, blocked), "chain blocks on spread");
   AssertEqualsString("Spread", blocked, "blocked-by reports Spread");

   delete chain; delete sgf; delete sm; delete clk;
   delete af; delete vf; delete sf; delete md;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure.** Expected: **compile error** — filter headers not found.

- [ ] **Step 3: Write `IGateFilter.mqh`**

```mql5
#ifndef BREAKOUTEA_IGATEFILTER_MQH
#define BREAKOUTEA_IGATEFILTER_MQH
#include <BreakoutEA/Config.mqh>
interface IGateFilter
{
   bool   PassesGate(const SBreakoutConfig &cfg);
   string Name();
};
#endif
```

- [ ] **Step 4: Write `SpreadFilter.mqh`**

```mql5
#ifndef BREAKOUTEA_SPREADFILTER_MQH
#define BREAKOUTEA_SPREADFILTER_MQH
#include <BreakoutEA/Domain/Filters/IGateFilter.mqh>
#include <BreakoutEA/Contracts/IMarketData.mqh>
class CSpreadFilter : public IGateFilter
{
private:
   IMarketData *m_md;
public:
   CSpreadFilter(IMarketData *md) { m_md = md; }
   string Name() override { return "Spread"; }
   bool PassesGate(const SBreakoutConfig &cfg) override
   {
      if(!cfg.UseSpreadFilter) return true;
      double pt = m_md.Point();
      if(pt <= 0.0) return true;
      double spreadPts = (m_md.Ask() - m_md.Bid()) / pt;
      return (spreadPts <= cfg.MaxSpreadPoints);
   }
};
#endif
```

- [ ] **Step 5: Write `VolatilityFilter.mqh`**

```mql5
#ifndef BREAKOUTEA_VOLATILITYFILTER_MQH
#define BREAKOUTEA_VOLATILITYFILTER_MQH
#include <BreakoutEA/Domain/Filters/IGateFilter.mqh>
#include <BreakoutEA/Contracts/IMarketData.mqh>
class CVolatilityFilter : public IGateFilter
{
private:
   IMarketData *m_md;
public:
   CVolatilityFilter(IMarketData *md) { m_md = md; }
   string Name() override { return "Volatility"; }
   bool PassesGate(const SBreakoutConfig &cfg) override
   {
      if(!cfg.UseATRFilter) return true;
      return (m_md.Atr(cfg.ATRFilter_Period, 1) >= cfg.MinATR);
   }
};
#endif
```

- [ ] **Step 6: Write `TrendStrengthFilter.mqh`**

```mql5
#ifndef BREAKOUTEA_TRENDSTRENGTHFILTER_MQH
#define BREAKOUTEA_TRENDSTRENGTHFILTER_MQH
#include <BreakoutEA/Domain/Filters/IGateFilter.mqh>
#include <BreakoutEA/Contracts/IMarketData.mqh>
class CTrendStrengthFilter : public IGateFilter
{
private:
   IMarketData *m_md;
public:
   CTrendStrengthFilter(IMarketData *md) { m_md = md; }
   string Name() override { return "ADX"; }
   bool PassesGate(const SBreakoutConfig &cfg) override
   {
      if(!cfg.UseADXFilter) return true;
      return (m_md.Adx(cfg.ADX_Period, 1) >= cfg.MinADX);
   }
};
#endif
```

- [ ] **Step 7: Write `SessionGateFilter.mqh`**

```mql5
#ifndef BREAKOUTEA_SESSIONGATEFILTER_MQH
#define BREAKOUTEA_SESSIONGATEFILTER_MQH
#include <BreakoutEA/Domain/Filters/IGateFilter.mqh>
#include <BreakoutEA/Domain/SessionManager.mqh>
class CSessionGateFilter : public IGateFilter
{
private:
   CSessionManager *m_session;
public:
   CSessionGateFilter(CSessionManager *session) { m_session = session; }
   string Name() override { return "Session"; }
   bool PassesGate(const SBreakoutConfig &cfg) override
   {
      return m_session.IsSessionOpen(cfg);
   }
};
#endif
```

- [ ] **Step 8: Write `FilterChain.mqh`**

```mql5
#ifndef BREAKOUTEA_FILTERCHAIN_MQH
#define BREAKOUTEA_FILTERCHAIN_MQH
#include <BreakoutEA/Domain/Filters/IGateFilter.mqh>

// Aggregates gate filters (Open/Closed: add a filter without touching others).
class CFilterChain
{
private:
   IGateFilter *m_filters[];
public:
   void Add(IGateFilter *f)
   {
      int n = ArraySize(m_filters);
      ArrayResize(m_filters, n + 1);
      m_filters[n] = f;
   }
   // Cheap gates should be added first; evaluation short-circuits on first block.
   bool PassesAll(const SBreakoutConfig &cfg, string &blockedByOut)
   {
      blockedByOut = "";
      for(int i = 0; i < ArraySize(m_filters); i++)
      {
         if(!m_filters[i].PassesGate(cfg))
         {
            blockedByOut = m_filters[i].Name();
            return false;
         }
      }
      return true;
   }
};
#endif
```

- [ ] **Step 9: Compile & run — verify PASS.** Expected: no `FAIL [Filters]` lines.

- [ ] **Step 10: Commit**

```bash
git add Include/BreakoutEA/Domain/Filters Include/BreakoutEA/Testing/Suites/FilterTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: gate filters (spread/ATR/ADX/session) + FilterChain with tests"
```

---

## Task 10: OrderManager decision logic (TDD)

**Files:**
- Create: `Include/BreakoutEA/OrderManager.mqh`
- Create: `Include/BreakoutEA/Testing/Suites/OrderManagerTests.mqh`
- Modify: `Scripts/BreakoutEA/RunUnitTests.mq5`

**Interfaces:**
- Consumes: `IOrderGateway`, `IMarketData`, `SBreakoutConfig`, `SAllowedSides` (from DirectionPolicy), `SOrderLevels` (from LevelBuilder), `CFakeOrderGateway`, `CFakeMarketData`.
- Produces:
  - `class COrderManager` with:
    - `COrderManager(IOrderGateway *gw, IMarketData *md)`
    - `bool IsBuyEntryValid(double entry)` — `(entry − Ask) ≥ StopsLevelPoints × Point` (covers too-close AND already-breached).
    - `bool IsSellEntryValid(double entry)` — `(Bid − entry) ≥ StopsLevelPoints × Point`.
    - `void RefreshSide(ENUM_BREAKOUT_SIDE side, bool allowedAndValid, const SOrderLevels &lv, double volume, const string comment)` — replace-only-on-change; delete if not allowed/valid.
    - `void DeleteAllPendings()` — delete every EA pending on both sides.
    - `void EnforceOneTradeOnFill()` — idempotent: if an EA position exists, delete all EA pendings.
  - `void RunOrderManagerTests()`.

> **Spec reconciliation:** §12.1 validates the full event-wired OrderManager in the Strategy Tester. We *additionally* unit-test its pure decision logic (validity, refresh-on-change, idempotent sweep) with `CFakeOrderGateway` — that is exactly why the spec ships `FakeOrderGateway`. End-to-end behavior is still confirmed in Task 13's acceptance run.

- [ ] **Step 1: Write the failing test `OrderManagerTests.mqh`**

```mql5
#ifndef BREAKOUTEA_ORDERMANAGERTESTS_MQH
#define BREAKOUTEA_ORDERMANAGERTESTS_MQH
#include <BreakoutEA/Testing/TestFramework.mqh>
#include <BreakoutEA/Testing/Fakes/FakeMarketData.mqh>
#include <BreakoutEA/Testing/Fakes/FakeOrderGateway.mqh>
#include <BreakoutEA/Domain/LevelBuilder.mqh>     // SOrderLevels
#include <BreakoutEA/OrderManager.mqh>

void RunOrderManagerTests()
{
   BeginSuite("OrderManager");

   // --- validity: stops level 50 points, point 0.01 => 0.50 min distance ---
   CFakeMarketData *md = new CFakeMarketData();
   md.SetMarket(/*ask*/ 2000.00, /*bid*/ 1999.90, 0.01, 2);
   md.SetStopsLevel(50);
   CFakeOrderGateway *gw = new CFakeOrderGateway();
   COrderManager *om = new COrderManager(gw, md);

   AssertTrue (om.IsBuyEntryValid(2000.60),  "buy entry 0.60 above ask valid");
   AssertFalse(om.IsBuyEntryValid(2000.40),  "buy entry 0.40 above ask too close");
   AssertFalse(om.IsBuyEntryValid(1999.50),  "buy entry below ask (breached) invalid");
   AssertTrue (om.IsSellEntryValid(1999.30), "sell entry 0.60 below bid valid");
   AssertFalse(om.IsSellEntryValid(1999.60), "sell entry 0.30 below bid too close");

   // --- refresh: no existing pending, allowed+valid -> place ---
   SOrderLevels buyLv; buyLv.entry = 2000.60; buyLv.sl = 1997.60; buyLv.tp = 2006.60;
   om.RefreshSide(SIDE_BUY, true, buyLv, 0.10, "BreakoutEA_Buy");
   AssertEqualsInt(1, gw.m_placedBuy, "places buy when none exists");
   AssertEqualsInt(1, gw.AlivePendingCount(), "one pending alive");

   // --- refresh: same price -> leave (no churn) ---
   om.RefreshSide(SIDE_BUY, true, buyLv, 0.10, "BreakoutEA_Buy");
   AssertEqualsInt(1, gw.m_placedBuy, "unchanged price not re-placed");
   AssertEqualsInt(0, gw.m_deleted, "unchanged price not deleted");

   // --- refresh: changed price -> delete + place ---
   SOrderLevels buyLv2 = buyLv; buyLv2.entry = 2000.80; buyLv2.sl = 1997.80; buyLv2.tp = 2006.80;
   om.RefreshSide(SIDE_BUY, true, buyLv2, 0.10, "BreakoutEA_Buy");
   AssertEqualsInt(2, gw.m_placedBuy, "changed price re-placed");
   AssertEqualsInt(1, gw.m_deleted, "changed price deleted old");

   // --- refresh: not allowed -> delete existing ---
   SOrderLevels dummy; dummy.entry = 0; dummy.sl = 0; dummy.tp = 0;
   om.RefreshSide(SIDE_BUY, false, dummy, 0.10, "BreakoutEA_Buy");
   AssertEqualsInt(0, gw.AlivePendingCount(), "disallowed side deletes pending");

   // --- idempotent one-trade sweep ---
   CFakeOrderGateway *gw2 = new CFakeOrderGateway();
   COrderManager *om2 = new COrderManager(gw2, md);
   gw2.AddExistingPending(SIDE_BUY, 2000.60);
   gw2.AddExistingPending(SIDE_SELL, 1998.00);
   gw2.AddOpenPosition(); // a fill happened
   om2.EnforceOneTradeOnFill();
   AssertEqualsInt(0, gw2.AlivePendingCount(), "fill deletes all pendings");
   om2.EnforceOneTradeOnFill(); // idempotent: second call no error, nothing to delete
   AssertEqualsInt(0, gw2.AlivePendingCount(), "second sweep still zero (idempotent)");

   delete om2; delete gw2;
   delete om; delete gw; delete md;
}
#endif
```

- [ ] **Step 2: Register + run to verify failure.** Expected: **compile error** — `OrderManager.mqh` not found.

- [ ] **Step 3: Write `OrderManager.mqh`**

```mql5
#ifndef BREAKOUTEA_ORDERMANAGER_MQH
#define BREAKOUTEA_ORDERMANAGER_MQH
#include <BreakoutEA/Contracts/IOrderGateway.mqh>
#include <BreakoutEA/Contracts/IMarketData.mqh>
#include <BreakoutEA/Domain/LevelBuilder.mqh>   // SOrderLevels

// Manages the OCO pending pair: validity checks, replace-only-on-change refresh,
// and the idempotent one-trade sweep. Order I/O goes through IOrderGateway.
class COrderManager
{
private:
   IOrderGateway *m_gw;
   IMarketData   *m_md;

   bool PricesEqual(double a, double b)
   {
      return MathAbs(a - b) < (m_md.Point() / 2.0);
   }

   void DeleteSide(ENUM_BREAKOUT_SIDE side)
   {
      ulong tickets[];
      int n = m_gw.PendingTickets(side, tickets);
      for(int i = 0; i < n; i++) m_gw.DeleteOrder(tickets[i]);
   }

   bool Place(ENUM_BREAKOUT_SIDE side, const SOrderLevels &lv, double volume, const string comment)
   {
      int d = m_md.Digits();
      double entry = NormalizeDouble(lv.entry, d);
      double sl    = NormalizeDouble(lv.sl, d);
      double tp    = NormalizeDouble(lv.tp, d);
      if(side == SIDE_BUY) return m_gw.PlaceBuyStop(entry, sl, tp, volume, comment);
      else                 return m_gw.PlaceSellStop(entry, sl, tp, volume, comment);
   }

public:
   COrderManager(IOrderGateway *gw, IMarketData *md) { m_gw = gw; m_md = md; }

   bool IsBuyEntryValid(double entry)
   {
      double minDist = m_md.StopsLevelPoints() * m_md.Point();
      return (entry - m_md.Ask()) >= minDist;
   }
   bool IsSellEntryValid(double entry)
   {
      double minDist = m_md.StopsLevelPoints() * m_md.Point();
      return (m_md.Bid() - entry) >= minDist;
   }

   // Refresh one side: place/replace only when needed; delete if not allowed/valid.
   void RefreshSide(ENUM_BREAKOUT_SIDE side, bool allowedAndValid,
                    const SOrderLevels &lv, double volume, const string comment)
   {
      ulong tickets[];
      int existing = m_gw.PendingTickets(side, tickets);

      if(!allowedAndValid)
      {
         for(int i = 0; i < existing; i++) m_gw.DeleteOrder(tickets[i]);
         return;
      }

      double targetEntry = NormalizeDouble(lv.entry, m_md.Digits());
      if(existing > 0)
      {
         double curPrice;
         if(m_gw.PendingPrice(tickets[0], curPrice) && PricesEqual(curPrice, targetEntry))
            return; // unchanged -> leave it
         for(int i = 0; i < existing; i++) m_gw.DeleteOrder(tickets[i]); // changed -> replace
      }
      Place(side, lv, volume, comment);
   }

   void DeleteAllPendings()
   {
      DeleteSide(SIDE_BUY);
      DeleteSide(SIDE_SELL);
   }

   // Idempotent: once an EA position exists, no pendings may remain.
   void EnforceOneTradeOnFill()
   {
      if(m_gw.HasOpenPosition())
         DeleteAllPendings();
   }
};
#endif
```

- [ ] **Step 4: Compile & run — verify PASS.** Expected: no `FAIL [OrderManager]` lines.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/OrderManager.mqh Include/BreakoutEA/Testing/Suites/OrderManagerTests.mqh Scripts/BreakoutEA/RunUnitTests.mq5
git commit -m "feat: OrderManager decision logic (validity/refresh/OCO sweep) with tests"
```

---

## Task 11: Terminal adapters (production interface implementations)

**Files:**
- Create: `Include/BreakoutEA/Terminal/TerminalClock.mqh`
- Create: `Include/BreakoutEA/Terminal/TerminalAccount.mqh`
- Create: `Include/BreakoutEA/Terminal/TerminalMarketData.mqh`
- Create: `Include/BreakoutEA/Terminal/CTradeOrderGateway.mqh`

**Interfaces:**
- Consumes: the four contracts; `<Trade/Trade.mqh>` (`CTrade`).
- Produces:
  - `CTerminalClock : IClock`.
  - `CTerminalAccount : IAccount`.
  - `CTerminalMarketData : IMarketData` — constructed with `(string symbol, ENUM_TIMEFRAMES tf)`; lazily creates and caches `iMA`/`iATR`/`iADX` handles per period; `Release()` frees them.
  - `CTradeOrderGateway : IOrderGateway` — constructed with `(string symbol, long magic, CTrade *trade)`; reads EA pendings/positions filtered by magic+symbol; ADX main line via buffer 0.

> **This task is verified by compilation + the Task 13 Strategy Tester run**, not unit tests — these adapters only have meaning against a live terminal (spec §12.1).

- [ ] **Step 1: Write `TerminalClock.mqh`, `TerminalAccount.mqh`**

```mql5
// TerminalClock.mqh
#ifndef BREAKOUTEA_TERMINALCLOCK_MQH
#define BREAKOUTEA_TERMINALCLOCK_MQH
#include <BreakoutEA/Contracts/IClock.mqh>
class CTerminalClock : public IClock
{
public:
   datetime Now() override { return TimeCurrent(); } // server time
};
#endif
```

```mql5
// TerminalAccount.mqh
#ifndef BREAKOUTEA_TERMINALACCOUNT_MQH
#define BREAKOUTEA_TERMINALACCOUNT_MQH
#include <BreakoutEA/Contracts/IAccount.mqh>
class CTerminalAccount : public IAccount
{
public:
   double Balance() override { return AccountInfoDouble(ACCOUNT_BALANCE); }
};
#endif
```

- [ ] **Step 2: Write `TerminalMarketData.mqh`**

```mql5
#ifndef BREAKOUTEA_TERMINALMARKETDATA_MQH
#define BREAKOUTEA_TERMINALMARKETDATA_MQH
#include <BreakoutEA/Contracts/IMarketData.mqh>

class CTerminalMarketData : public IMarketData
{
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_tf;

   int             m_emaPeriods[]; int m_emaHandles[];
   int             m_atrPeriods[]; int m_atrHandles[];
   int             m_adxPeriods[]; int m_adxHandles[];

   int FindOrCreate(int &periods[], int &handles[], int period, int kind)
   {
      for(int i = 0; i < ArraySize(periods); i++)
         if(periods[i] == period) return handles[i];
      int h = INVALID_HANDLE;
      if(kind == 0)      h = iMA(m_symbol, m_tf, period, 0, MODE_EMA, PRICE_CLOSE);
      else if(kind == 1) h = iATR(m_symbol, m_tf, period);
      else               h = iADX(m_symbol, m_tf, period);
      int n = ArraySize(periods);
      ArrayResize(periods, n + 1); ArrayResize(handles, n + 1);
      periods[n] = period; handles[n] = h;
      return h;
   }
   double BufferValue(int handle, int bufferIndex, int shift)
   {
      if(handle == INVALID_HANDLE) return 0.0;
      double b[];
      if(CopyBuffer(handle, bufferIndex, shift, 1, b) < 1) return 0.0;
      return b[0];
   }
   void ReleaseArray(int &handles[])
   {
      for(int i = 0; i < ArraySize(handles); i++)
         if(handles[i] != INVALID_HANDLE) IndicatorRelease(handles[i]);
   }

public:
   CTerminalMarketData(const string symbol, ENUM_TIMEFRAMES tf) { m_symbol = symbol; m_tf = tf; }
   void Release()
   {
      ReleaseArray(m_emaHandles); ReleaseArray(m_atrHandles); ReleaseArray(m_adxHandles);
   }

   double High(int shift)  override { return iHigh(m_symbol, m_tf, shift); }
   double Low(int shift)   override { return iLow(m_symbol, m_tf, shift); }
   double Close(int shift) override { return iClose(m_symbol, m_tf, shift); }

   double Ema(int period, int shift) override { return BufferValue(FindOrCreate(m_emaPeriods, m_emaHandles, period, 0), 0, shift); }
   double Atr(int period, int shift) override { return BufferValue(FindOrCreate(m_atrPeriods, m_atrHandles, period, 1), 0, shift); }
   double Adx(int period, int shift) override { return BufferValue(FindOrCreate(m_adxPeriods, m_adxHandles, period, 2), 0, shift); } // buffer 0 = main ADX line

   double Ask() override { return SymbolInfoDouble(m_symbol, SYMBOL_ASK); }
   double Bid() override { return SymbolInfoDouble(m_symbol, SYMBOL_BID); }
   double Point() override { return SymbolInfoDouble(m_symbol, SYMBOL_POINT); }
   int    Digits() override { return (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS); }

   long   StopsLevelPoints()  override { return (long)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_STOPS_LEVEL); }
   long   FreezeLevelPoints() override { return (long)SymbolInfoInteger(m_symbol, SYMBOL_TRADE_FREEZE_LEVEL); }
   double TickValue()  override { return SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_VALUE); }
   double TickSize()   override { return SymbolInfoDouble(m_symbol, SYMBOL_TRADE_TICK_SIZE); }
   double VolumeMin()  override { return SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN); }
   double VolumeMax()  override { return SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX); }
   double VolumeStep() override { return SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP); }
};
#endif
```

- [ ] **Step 3: Write `CTradeOrderGateway.mqh`**

```mql5
#ifndef BREAKOUTEA_CTRADEORDERGATEWAY_MQH
#define BREAKOUTEA_CTRADEORDERGATEWAY_MQH
#include <BreakoutEA/Contracts/IOrderGateway.mqh>
#include <Trade/Trade.mqh>

// Wraps CTrade; only touches orders/positions matching magic + symbol.
class CTradeOrderGateway : public IOrderGateway
{
private:
   string m_symbol;
   long   m_magic;
   CTrade *m_trade;

   bool OrderMatches(ulong ticket, ENUM_ORDER_TYPE wantType, bool checkType)
   {
      if(!OrderSelect(ticket)) return false;
      if(OrderGetString(ORDER_SYMBOL) != m_symbol) return false;
      if(OrderGetInteger(ORDER_MAGIC) != m_magic)  return false;
      if(checkType && (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE) != wantType) return false;
      return true;
   }

public:
   CTradeOrderGateway(const string symbol, long magic, CTrade *trade)
   { m_symbol = symbol; m_magic = magic; m_trade = trade; }

   bool PlaceBuyStop(double price, double sl, double tp, double volume, const string comment) override
   { return m_trade.BuyStop(volume, price, m_symbol, sl, tp, ORDER_TIME_GTC, 0, comment); }

   bool PlaceSellStop(double price, double sl, double tp, double volume, const string comment) override
   { return m_trade.SellStop(volume, price, m_symbol, sl, tp, ORDER_TIME_GTC, 0, comment); }

   bool DeleteOrder(ulong ticket) override   { return m_trade.OrderDelete(ticket); }
   bool ClosePosition(ulong ticket) override { return m_trade.PositionClose(ticket); }

   int PendingTickets(ENUM_BREAKOUT_SIDE side, ulong &tickets[]) override
   {
      ArrayResize(tickets, 0);
      ENUM_ORDER_TYPE want = (side == SIDE_BUY) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
      int c = 0;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
      {
         ulong t = OrderGetTicket(i);
         if(t == 0) continue;
         if(OrderMatches(t, want, true))
         { ArrayResize(tickets, c + 1); tickets[c] = t; c++; }
      }
      return c;
   }

   bool PendingPrice(ulong ticket, double &priceOut) override
   {
      if(!OrderMatches(ticket, ORDER_TYPE_BUY_STOP, false)) return false;
      priceOut = OrderGetDouble(ORDER_PRICE_OPEN);
      return true;
   }

   bool HasOpenPosition() override
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0) continue;
         if(PositionGetString(POSITION_SYMBOL) == m_symbol &&
            PositionGetInteger(POSITION_MAGIC) == m_magic)
            return true;
      }
      return false;
   }

   int OpenPositionTickets(ulong &tickets[]) override
   {
      ArrayResize(tickets, 0); int c = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0) continue;
         if(PositionGetString(POSITION_SYMBOL) == m_symbol &&
            PositionGetInteger(POSITION_MAGIC) == m_magic)
         { ArrayResize(tickets, c + 1); tickets[c] = t; c++; }
      }
      return c;
   }
};
#endif
```

- [ ] **Step 4: Compile-check the adapters**

Temporarily add to `RunUnitTests.mq5` top (then remove after compiling clean):
```mql5
#include <BreakoutEA/Terminal/TerminalClock.mqh>
#include <BreakoutEA/Terminal/TerminalAccount.mqh>
#include <BreakoutEA/Terminal/TerminalMarketData.mqh>
#include <BreakoutEA/Terminal/CTradeOrderGateway.mqh>
```
Compile (F7). Expected: **0 errors, 0 warnings.** Remove the temporary lines; re-run RunUnitTests → all suites still green.

- [ ] **Step 5: Commit**

```bash
git add Include/BreakoutEA/Terminal
git commit -m "feat: terminal adapters (clock/account/market-data/CTrade gateway)"
```

---

## Task 12: BreakoutEA.mq5 entry point (orchestrator)

**Files:**
- Create: `Experts/BreakoutEA/BreakoutEA.mq5`

**Interfaces:**
- Consumes: every module above + all four terminal adapters.
- Produces: the deployable EA. Wires `input`s → `SBreakoutConfig`; constructs adapters + modules in `OnInit`; drives the bar-close cycle in `OnTick`; OCO/one-trade in `OnTradeTransaction`; Friday-close each tick; cleanup in `OnDeinit`.

- [ ] **Step 1: Write `BreakoutEA.mq5`**

```mql5
//+------------------------------------------------------------------+
//| BreakoutEA.mq5 - single-timeframe OCO breakout EA (V1)           |
//+------------------------------------------------------------------+
#property strict
#include <Trade/Trade.mqh>

#include <BreakoutEA/Config.mqh>
#include <BreakoutEA/Terminal/TerminalClock.mqh>
#include <BreakoutEA/Terminal/TerminalAccount.mqh>
#include <BreakoutEA/Terminal/TerminalMarketData.mqh>
#include <BreakoutEA/Terminal/CTradeOrderGateway.mqh>
#include <BreakoutEA/Domain/RangeCalculator.mqh>
#include <BreakoutEA/Domain/LevelBuilder.mqh>
#include <BreakoutEA/Domain/DirectionPolicy.mqh>
#include <BreakoutEA/Domain/RiskManager.mqh>
#include <BreakoutEA/Domain/SessionManager.mqh>
#include <BreakoutEA/Domain/Filters/SpreadFilter.mqh>
#include <BreakoutEA/Domain/Filters/VolatilityFilter.mqh>
#include <BreakoutEA/Domain/Filters/TrendStrengthFilter.mqh>
#include <BreakoutEA/Domain/Filters/SessionGateFilter.mqh>
#include <BreakoutEA/Domain/Filters/FilterChain.mqh>
#include <BreakoutEA/OrderManager.mqh>

//--- inputs (spec §4) -------------------------------------------------
input string            InpSymbol            = "";          // empty = chart symbol
input ENUM_TIMEFRAMES   InpTimeframe         = PERIOD_H1;
input int               LookbackBars         = 20;
input ENUM_BUFFER_TYPE  BufferType           = BUFFER_FIXED;
input int               FixedBufferPoints    = 100;
input double            ATR_Buffer_Multiplier= 0.5;
input int               Buffer_ATR_Period    = 14;
input ENUM_SLTP_MODE    SLTPMode             = SLTP_FIXED;
input int               StopLossPoints       = 300;
input int               TakeProfitPoints     = 600;
input double            SL_ATR_Multiplier    = 1.5;
input double            TP_ATR_Multiplier    = 3.0;
input int               SLTP_ATR_Period      = 14;
input bool              UseEMAFilter         = true;
input int               EMA_Period           = 200;
input ENUM_LOT_MODE     LotMode              = LOT_FIXED;
input double            FixedLot             = 0.01;
input double            RiskPercent          = 1.0;
input int               MaxOpenPositions     = 1;
input bool              UseATRFilter         = false;
input int               ATRFilter_Period     = 14;
input double            MinATR               = 0.0;
input bool              UseADXFilter         = false;
input int               ADX_Period           = 14;
input double            MinADX               = 20.0;
input bool              UseSpreadFilter      = true;
input int               MaxSpreadPoints      = 50;
input bool              UseTradingHours      = false;
input int               StartHour            = 0;
input int               EndHour              = 23;
input bool              TradeMonday          = true;
input bool              TradeTuesday         = true;
input bool              TradeWednesday       = true;
input bool              TradeThursday        = true;
input bool              TradeFriday          = true;
input bool              UseFridayClose       = false;
input int               FridayCloseHour      = 21;
input int               FridayCloseMinute    = 30;
input long              MagicNumber          = 20250101;
input string            OrderComment         = "BreakoutEA";

//--- globals ----------------------------------------------------------
SBreakoutConfig       g_cfg;
string                g_symbol;
CTrade                g_trade;
CTerminalClock       *g_clock        = NULL;
CTerminalAccount     *g_account      = NULL;
CTerminalMarketData  *g_market       = NULL;
CTradeOrderGateway   *g_gateway      = NULL;
CRangeCalculator     *g_range        = NULL;
CLevelBuilder        *g_levels       = NULL;
CDirectionPolicy     *g_direction    = NULL;
CRiskManager         *g_risk         = NULL;
CSessionManager      *g_session      = NULL;
CSpreadFilter        *g_spreadF      = NULL;
CVolatilityFilter    *g_volF         = NULL;
CTrendStrengthFilter *g_adxF         = NULL;
CSessionGateFilter   *g_sessionF     = NULL;
CFilterChain         *g_chain        = NULL;
COrderManager        *g_orders       = NULL;
datetime              g_lastBarTime  = 0;

void BuildConfig()
{
   g_cfg.LookbackBars = LookbackBars;
   g_cfg.BufferType = BufferType; g_cfg.FixedBufferPoints = FixedBufferPoints;
   g_cfg.ATR_Buffer_Multiplier = ATR_Buffer_Multiplier; g_cfg.Buffer_ATR_Period = Buffer_ATR_Period;
   g_cfg.SLTPMode = SLTPMode; g_cfg.StopLossPoints = StopLossPoints; g_cfg.TakeProfitPoints = TakeProfitPoints;
   g_cfg.SL_ATR_Multiplier = SL_ATR_Multiplier; g_cfg.TP_ATR_Multiplier = TP_ATR_Multiplier; g_cfg.SLTP_ATR_Period = SLTP_ATR_Period;
   g_cfg.UseEMAFilter = UseEMAFilter; g_cfg.EMA_Period = EMA_Period;
   g_cfg.LotMode = LotMode; g_cfg.FixedLot = FixedLot; g_cfg.RiskPercent = RiskPercent; g_cfg.MaxOpenPositions = MaxOpenPositions;
   g_cfg.UseATRFilter = UseATRFilter; g_cfg.ATRFilter_Period = ATRFilter_Period; g_cfg.MinATR = MinATR;
   g_cfg.UseADXFilter = UseADXFilter; g_cfg.ADX_Period = ADX_Period; g_cfg.MinADX = MinADX;
   g_cfg.UseSpreadFilter = UseSpreadFilter; g_cfg.MaxSpreadPoints = MaxSpreadPoints;
   g_cfg.UseTradingHours = UseTradingHours; g_cfg.StartHour = StartHour; g_cfg.EndHour = EndHour;
   g_cfg.TradeMonday = TradeMonday; g_cfg.TradeTuesday = TradeTuesday; g_cfg.TradeWednesday = TradeWednesday;
   g_cfg.TradeThursday = TradeThursday; g_cfg.TradeFriday = TradeFriday;
   g_cfg.UseFridayClose = UseFridayClose; g_cfg.FridayCloseHour = FridayCloseHour; g_cfg.FridayCloseMinute = FridayCloseMinute;
   g_cfg.MagicNumber = MagicNumber; g_cfg.OrderComment = OrderComment;
}

int OnInit()
{
   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;
   BuildConfig();

   string err;
   if(!ValidateConfig(g_cfg, err))
   { PrintFormat("Config invalid: %s", err); return INIT_PARAMETERS_INCORRECT; }

   g_trade.SetExpertMagicNumber(MagicNumber);
   g_trade.SetTypeFillingBySymbol(g_symbol);

   g_clock     = new CTerminalClock();
   g_account   = new CTerminalAccount();
   g_market    = new CTerminalMarketData(g_symbol, InpTimeframe);
   g_gateway   = new CTradeOrderGateway(g_symbol, MagicNumber, GetPointer(g_trade));

   g_range     = new CRangeCalculator(g_market);
   g_levels    = new CLevelBuilder(g_market);
   g_direction = new CDirectionPolicy(g_market);
   g_risk      = new CRiskManager(g_market, g_account);
   g_session   = new CSessionManager(g_clock);

   g_spreadF   = new CSpreadFilter(g_market);
   g_volF      = new CVolatilityFilter(g_market);
   g_adxF      = new CTrendStrengthFilter(g_market);
   g_sessionF  = new CSessionGateFilter(g_session);
   g_chain     = new CFilterChain();
   g_chain.Add(g_sessionF);   // cheap gates first
   g_chain.Add(g_spreadF);
   g_chain.Add(g_volF);
   g_chain.Add(g_adxF);

   g_orders    = new COrderManager(g_gateway, g_market);

   // Init reconcile: keep any open position, drop stale pendings (re-placed next bar).
   g_orders.DeleteAllPendings();
   g_lastBarTime = iTime(g_symbol, InpTimeframe, 0);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_market != NULL) g_market.Release();
   if(g_orders!=NULL) delete g_orders;
   if(g_chain!=NULL) delete g_chain;
   if(g_sessionF!=NULL) delete g_sessionF;
   if(g_adxF!=NULL) delete g_adxF;
   if(g_volF!=NULL) delete g_volF;
   if(g_spreadF!=NULL) delete g_spreadF;
   if(g_session!=NULL) delete g_session;
   if(g_risk!=NULL) delete g_risk;
   if(g_direction!=NULL) delete g_direction;
   if(g_levels!=NULL) delete g_levels;
   if(g_range!=NULL) delete g_range;
   if(g_gateway!=NULL) delete g_gateway;
   if(g_market!=NULL) delete g_market;
   if(g_account!=NULL) delete g_account;
   if(g_clock!=NULL) delete g_clock;
}

bool IsNewClosedBar()
{
   datetime t = iTime(g_symbol, InpTimeframe, 0);
   if(t != g_lastBarTime) { g_lastBarTime = t; return true; }
   return false;
}

void RefreshOneSide(ENUM_BREAKOUT_SIDE side, bool allowed, double rangeRef)
{
   SOrderLevels lv = (side == SIDE_BUY) ? g_levels.BuildBuy(g_cfg, rangeRef)
                                        : g_levels.BuildSell(g_cfg, rangeRef);
   bool valid = (side == SIDE_BUY) ? g_orders.IsBuyEntryValid(lv.entry)
                                   : g_orders.IsSellEntryValid(lv.entry);
   double lots = g_risk.Lots(g_cfg, lv.entry, lv.sl);
   string comment = OrderComment + ((side == SIDE_BUY) ? "_Buy" : "_Sell");
   g_orders.RefreshSide(side, allowed && valid, lv, lots, comment);
}

void OnTick()
{
   // Friday close runs every tick.
   if(g_session.IsFridayCloseActive(g_cfg))
   {
      ulong pos[]; int n = g_gateway.OpenPositionTickets(pos);
      for(int i = 0; i < n; i++) g_gateway.ClosePosition(pos[i]);
      g_orders.DeleteAllPendings();
      return;
   }

   if(!IsNewClosedBar()) return;

   // One-trade rule: a position open -> no pendings.
   if(g_gateway.HasOpenPosition()) { g_orders.DeleteAllPendings(); return; }

   // Gate filters.
   string blockedBy;
   if(!g_chain.PassesAll(g_cfg, blockedBy)) { g_orders.DeleteAllPendings(); return; }

   // Range.
   double hh, ll;
   if(!g_range.Compute(g_cfg.LookbackBars, 1, hh, ll)) return;

   // Allowed directions.
   SAllowedSides allowed = g_direction.Allowed(g_cfg);

   RefreshOneSide(SIDE_BUY,  allowed.buy,  hh);
   RefreshOneSide(SIDE_SELL, allowed.sell, ll);
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   if(trans.symbol != g_symbol) return;
   // Idempotent: if a position now exists, sweep all pendings (covers OCO + one-trade).
   g_orders.EnforceOneTradeOnFill();
}
```

> **Memory ownership note:** modules hold *borrowed* pointers to the adapters; `OnDeinit` deletes objects in reverse construction order, and modules are deleted before the adapters they reference, so no module dereferences a freed adapter. `g_trade` is a stack object — pass `GetPointer(g_trade)` to the gateway; never `delete` it.

- [ ] **Step 2: Compile in MetaEditor**

Open `BreakoutEA.mq5`, press F7.
Expected: **0 errors, 0 warnings** (acceptance criterion §14 "Compiles with no errors or warnings"). Fix any compile issue before proceeding.

- [ ] **Step 3: Commit**

```bash
git add Experts/BreakoutEA/BreakoutEA.mq5
git commit -m "feat: BreakoutEA.mq5 orchestrator wiring all modules"
```

---

## Task 13: Strategy Tester acceptance pass

**Files:** none created. This task executes the spec §14 acceptance checklist in the MT5 Strategy Tester and records the outcome.

**Interfaces:** consumes the compiled EA + `RunUnitTests.mq5`.

> All steps here are run by the user in MT5; the agent's role is to interpret results, and to fix code + return to the relevant earlier task if a check fails.

- [ ] **Step 1: Run the full unit suite once more**

Run `RunUnitTests.mq5`. Expected journal: `>>> ALL TESTS PASSED` (covers §14 "All unit-test suites pass — RunUnitTests reports 0 failures").

- [ ] **Step 2: Baseline backtest (Open Prices Only, fast)**

Strategy Tester → symbol **XAUUSD**, timeframe **H1**, model **Open prices only**, a recent multi-month range. Run with defaults.
Expected: completes with **no runtime errors** in the Journal tab (§14 "Runs in the Strategy Tester with no runtime errors"). Confirm in the Journal that Buy Stop + Sell Stop are placed per cycle and that when one fills the sibling is deleted (search for the `_Buy`/`_Sell` comments and delete entries).

- [ ] **Step 3: Verify each behavioral acceptance item**

Run these as targeted Strategy Tester configurations; confirm each in the Journal / Results:
- Range uses only closed bars (entries never reference the forming bar).
- `UseEMAFilter=false` ⇒ both orders placed each cycle; `=true` ⇒ only the trend-aligned order.
- Never more than one position open simultaneously.
- A too-close/breached side is skipped with **no broker-reject error** in the Journal.
- Both Fixed and ATR variants work for buffer and SL/TP (run once each).
- Each filter (spread/ATR/ADX/hours/days) blocks when enabled, inert when disabled.
- Friday close: set `UseFridayClose=true`; confirm EA positions+pendings are closed at the configured time and no new orders after it.
- FixedLot and RiskPercent both produce broker-legal lots.
- Orders carry `MagicNumber` + `OrderComment`; non-matching orders are untouched.

- [ ] **Step 4: Optimization input check**

Open the Strategy Tester **Inputs** tab and confirm every parameter marked optimizable in spec §4 (e.g. `LookbackBars`, `FixedBufferPoints`, `StopLossPoints`, `TakeProfitPoints`, `EMA_Period`, `MinATR`, `MinADX`, `MaxSpreadPoints`, the ATR multipliers) is listed and checkbox-selectable.

- [ ] **Step 5: High-fidelity confirmation (Every Tick Based On Real Ticks)**

Re-run the baseline on **Every Tick Based On Real Ticks**. Expected: no runtime errors; OCO and one-trade behavior unchanged.

- [ ] **Step 6: Record results and commit a short acceptance note**

Create `docs/superpowers/specs/2026-06-23-mt5-breakout-ea-v1-acceptance.md` summarizing pass/fail per §14 item and the tester settings used, then:
```bash
git add docs/superpowers/specs/2026-06-23-mt5-breakout-ea-v1-acceptance.md
git commit -m "docs: V1 Strategy Tester acceptance results"
```

---

## Self-Review

**1. Spec coverage** (each spec section → task):
- §3.1 design principles (SOLID/DI) → enforced via Contracts (Task 2) consumed by all Domain tasks; Global Constraints.
- §3.2 file layout → realized across Tasks 1–12 (matches exactly).
- §4 parameters → `SBreakoutConfig` (Task 3) + EA `input`s (Task 12).
- §5.1 range → Task 4. §5.2/§7 EMA direction → Task 6.
- §6 lifecycle, §6.1 validity, §6.2 GTC/freeze tolerance/init-reconcile → Task 10 (decision logic) + Task 12 (event wiring, init reconcile, GTC via gateway).
- §7 filters → Task 9. §8 money management → Task 7. §9 Friday close → Task 8 (detection) + Task 12 (action each tick).
- §10 identification → Task 12 (magic + `_Buy`/`_Sell` comments) + gateway magic/symbol filtering (Task 11).
- §12 testing → unit suites Tasks 3–10; Strategy Tester Task 13.
- §14 acceptance → Task 13.
- **Gap check:** freeze-level tolerance (§6.2) — handled implicitly: `DeleteOrder`/`RefreshSide` tolerate a failed delete (return value ignored, retried next bar); the idempotent `OnTradeTransaction` sweep covers a sibling that fills before deletion. No dedicated task needed; behavior verified in Task 13 Step 3.

**2. Placeholder scan:** No "TBD/TODO/handle edge cases" left. The one deliberate annotated mistake (the `SetClose` lines in Task 6) is immediately corrected in the same step with a full replacement body and an explicit "use this" instruction — not a placeholder.

**3. Type consistency:** `SBreakoutConfig`, `SOrderLevels`, `SAllowedSides`, `ENUM_BREAKOUT_SIDE {SIDE_BUY,SIDE_SELL}`, and all enum names (`BUFFER_FIXED`, `SLTP_FIXED`, `LOT_FIXED`/`LOT_RISK_PERCENT`) are defined once and used identically downstream. `IMarketData` method names (`High/Low/Close/Ema/Atr/Adx/Ask/Bid/Point/Digits/StopsLevelPoints/...`) match between contract, fake, and terminal adapter. `COrderManager` method names (`IsBuyEntryValid`, `RefreshSide`, `DeleteAllPendings`, `EnforceOneTradeOnFill`) match between Task 10 tests and Task 12 calls.
