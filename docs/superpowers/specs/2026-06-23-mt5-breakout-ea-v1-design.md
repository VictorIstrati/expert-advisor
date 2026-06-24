# MT5 Single-Timeframe Breakout EA — V1 Design Spec

> **Status:** Approved design, ready for the implementation-plan phase.
> **Audience:** Written to be self-explanatory for a developer new to MQL5. Every rule states
> *what* it does, *why*, and the MQL5 function/constant involved. Start with the
> [Glossary](#1-glossary) if any term is unfamiliar.
> **Source brief:** the product instruction "MT5 Single-Timeframe Breakout EA (V1)".
> **How to read this:** §1–§2 orient you; §3 is the architecture; §4–§10 are the behavior;
> §11 lists every decision we locked and why; §12 is the testing strategy; §13 lists the
> MQL5 facts we verified against the official docs; §14 is the acceptance checklist.

---

## 0. Project goal in one paragraph

Build a MetaTrader 5 Expert Advisor (an automated trading robot, written in MQL5) that trades
**range breakouts** on **one configurable timeframe**. Each cycle it looks at the recent high
and low, and places two pending "stop" orders — one just above the high (Buy Stop) and one just
below the low (Sell Stop). Whichever side the market breaks, that order fills and the other is
cancelled (this pairing is called **OCO** — One-Cancels-Other). The robot manages one trade at a
time, with configurable stop-loss/take-profit, position sizing, and a set of filters that can
each be switched on or off. V1's success = it compiles cleanly, runs in the MT5 Strategy Tester
without runtime errors, respects every filter, and exposes every listed parameter for optimization.

The primary instrument is **XAUUSD (Gold)**, but the symbol is configurable.

---

## 1. Glossary

| Term | Meaning |
|------|---------|
| **EA (Expert Advisor)** | An MQL5 program that runs on a chart and can place/manage trades automatically. Entry point file has the `.mq5` extension. |
| **Bar / candle** | One price period (e.g. one hour on H1). Has Open, High, Low, Close. |
| **Closed bar** | A *completed* candle. The currently-forming candle is bar **index 0**; the last *closed* bar is index **1**. We never use bar 0 in calculations — its values are still changing. |
| **Lookback range** | The Highest High and Lowest Low over the last `LookbackBars` *closed* bars (indices `1 … LookbackBars`). |
| **Buffer** | Extra distance added above the high / below the low, so the entry sits slightly beyond the range. |
| **Pending order** | An order to trade later, *if* price reaches a chosen level. A **Buy Stop** triggers when price rises to a level **above** the current market; a **Sell Stop** triggers when price falls to a level **below** it. |
| **OCO (One-Cancels-Other)** | The Buy Stop and Sell Stop are siblings. When one fills, the EA deletes the other, so only one direction is ever live. |
| **SL / TP** | Stop-Loss (price that closes a losing trade) / Take-Profit (price that closes a winning trade). |
| **Point** | The smallest price increment the platform quotes (`_Point`). All distance inputs in this EA are in **points**, converted to price as `points × _Point`. On a 5-digit symbol, 1 pip = 10 points. |
| **Magic number** | An integer the EA stamps on its own orders so it can tell its trades apart from manual trades or other EAs. |
| **Stops level** | Broker-enforced minimum distance (in points) between the current price and a pending/stop order — `SYMBOL_TRADE_STOPS_LEVEL`. An order closer than this is rejected. |
| **Freeze level** | Distance (in points) from market within which an existing order **cannot be modified or deleted** — `SYMBOL_TRADE_FREEZE_LEVEL`. |
| **Strategy Tester** | MT5's built-in backtester. The only way to run/verify an EA's trading behavior; also runs parameter optimization. |
| **Server time** | The broker's clock. All time-of-day logic (hours, days, Friday close) uses server time, not local time. |

---

## 2. Scope

### In scope (V1)
- One configurable timeframe and symbol.
- Breakout detection from Highest High / Lowest Low of the last *N* **closed** bars.
- **Two pending orders per cycle (OCO straddle):** Buy Stop above the high, Sell Stop below the low.
- One active trade at a time (`MaxOpenPositions = 1`).
- Fixed **or** ATR-based buffer, stop loss, and take profit.
- Filters: EMA trend (direction), ATR volatility, ADX, spread, trading hours, trading days, Friday close.
- Fixed-lot **or** risk-percent position sizing.
- Magic number + comment identification.
- **Unit tests** for the pure-logic modules + **Strategy Tester acceptance scenarios** for the trade layer.

### Out of scope (V1 → V2)
- Multiple simultaneous timeframes.
- Multiple simultaneous positions (`MaxOpenPositions > 1`).
- Trailing stop, break-even, partial closes.
- Volume / order-flow / additional confirmation filters.
- Trading-hours filter with midnight wrap-around.

---

## 3. Architecture

### 3.1 Design principles

This project follows **SOLID** and Robert C. Martin's **Clean Code** as a standing rule. Concretely:

- **Single Responsibility** — each module does one thing (compute the range, build levels, size
  the lot, gate on a filter, manage orders, manage the clock).
- **Open/Closed** — adding a new filter means adding a new class to the filter chain; no existing
  code changes.
- **Dependency Inversion** — modules never call MT5 terminal functions directly. They call them
  through **interfaces** (`IMarketData`, `IClock`, `IAccount`, `IOrderGateway`). In production those
  interfaces are backed by the real terminal; in unit tests they are backed by deterministic
  **fakes**. This is what makes the logic testable without a live terminal.

> **Why interfaces matter here:** MQL5 logic normally calls global functions like
> `SymbolInfoDouble`, `iHighest`, `TimeCurrent`, `AccountInfoDouble`. Those need a running terminal
> and live data, so code that calls them directly can only be tested in the Strategy Tester. By
> routing every such call through an interface, the math/logic can be tested in isolation with
> scripted inputs — the core of the TDD approach (§12).

### 3.2 File layout (mirrors the MT5 data folder)

```
Experts/BreakoutEA/
└── BreakoutEA.mq5              # thin orchestrator: inputs + OnInit/OnTick/OnTradeTransaction/OnDeinit
Scripts/BreakoutEA/
└── RunUnitTests.mq5            # runs all unit-test suites, prints PASS/FAIL summary to the journal
Include/BreakoutEA/
├── Config.mqh                 # SBreakoutConfig struct (all params) + ValidateConfig()
├── Contracts/                 # the interfaces (abstractions everything depends on)
│   ├── IMarketData.mqh        # prices, iHighest/iLowest, indicator values, symbol info
│   ├── IClock.mqh             # current server time
│   ├── IAccount.mqh           # account balance
│   └── IOrderGateway.mqh      # place / delete / modify orders + read EA orders/positions
├── Terminal/                  # production implementations of the interfaces (wrap the real terminal)
│   ├── TerminalMarketData.mqh
│   ├── TerminalClock.mqh
│   ├── TerminalAccount.mqh
│   └── CTradeOrderGateway.mqh # wraps the Standard Library CTrade
├── Domain/                    # PURE LOGIC — unit-tested, no direct terminal calls
│   ├── RangeCalculator.mqh    # HighestHigh / LowestLow over closed bars
│   ├── LevelBuilder.mqh       # buffer + entry/SL/TP (Fixed | ATR)
│   ├── DirectionPolicy.mqh    # EMA → allowed { Buy, Sell } set
│   ├── RiskManager.mqh        # lot sizing (FixedLot | RiskPercent off balance)
│   ├── SessionManager.mqh     # trading window (hours/days) + Friday-close detection
│   └── Filters/
│       ├── IGateFilter.mqh    # interface: bool PassesGate()
│       ├── SpreadFilter.mqh
│       ├── VolatilityFilter.mqh   # ATR
│       ├── TrendStrengthFilter.mqh# ADX
│       ├── SessionGateFilter.mqh  # delegates to SessionManager
│       └── FilterChain.mqh    # aggregates IGateFilter* (Open/Closed)
├── OrderManager.mqh           # place/refresh/delete pendings, idempotent OCO, one-trade,
│                              #   init reconcile, price-validity checks (uses IOrderGateway + IMarketData)
└── Testing/                   # unit-test infrastructure
    ├── TestFramework.mqh      # tiny dependency-free assertions: AssertTrue/AssertEqualsInt/AssertNear/...
    ├── Fakes/
    │   ├── FakeMarketData.mqh # scripted bars, indicator values, symbol info
    │   ├── FakeClock.mqh      # settable "current time"
    │   ├── FakeAccount.mqh    # settable balance
    │   └── FakeOrderGateway.mqh # records placed/deleted orders for assertions
    └── Suites/
        ├── RangeCalculatorTests.mqh
        ├── LevelBuilderTests.mqh
        ├── RiskManagerTests.mqh
        ├── DirectionPolicyTests.mqh
        ├── FilterTests.mqh
        └── SessionManagerTests.mqh
```

> **Note on the test framework:** rather than depend on an external library (version drift,
> licensing), V1 ships a ~100-line `TestFramework.mqh` with the handful of assertions we need
> (`AssertTrue`, `AssertFalse`, `AssertEqualsInt`, `AssertEqualsLong`, `AssertNear` for doubles with
> tolerance, `AssertEqualsString`). It collects failures and prints a summary to the Experts journal.
> Dependency-free and beginner-readable.

### 3.3 Data source rule

All data and indicators (range, EMA, ATR, ADX, spread, symbol info) are read for **`InpSymbol`
+ `InpTimeframe`**, regardless of which chart the EA is attached to. The EA is self-contained and
reproducible in the Strategy Tester. `InpSymbol = ""` means "use the chart's symbol".

---

## 4. Configurable Parameters

All parameters are EA `input`s and available for optimization in the Strategy Tester unless noted.
(Booleans and enums are optimizable in MT5 too.)

### 4.1 Instrument & timeframe
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `InpSymbol` | string | `""` | Empty = current chart symbol; otherwise an explicit symbol. |
| `InpTimeframe` | ENUM_TIMEFRAMES | `PERIOD_H1` | Single timeframe for V1. |

### 4.2 Breakout range
| Parameter | Type | Default | Optimizable |
|-----------|------|---------|-------------|
| `LookbackBars` | int | `20` | yes |

### 4.3 Buffer
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `BufferType` | enum {Fixed, ATR} | `Fixed` | Selects the formula. |
| `FixedBufferPoints` | int | `100` | Used when `BufferType = Fixed`. Optimizable. |
| `ATR_Buffer_Multiplier` | double | `0.5` | Used when `BufferType = ATR`. Optimizable. |
| `Buffer_ATR_Period` | int | `14` | ATR period for the buffer. |

- Fixed: `buffer = FixedBufferPoints × _Point`
- ATR: `buffer = ATR(Buffer_ATR_Period) × ATR_Buffer_Multiplier` (ATR value is already a price distance)
- `Buy Stop  = HighestHigh + buffer`
- `Sell Stop = LowestLow  − buffer`

### 4.4 Stop loss / take profit
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `SLTPMode` | enum {Fixed, ATR} | `Fixed` | Selects the formula. |
| `StopLossPoints` | int | `300` | `SLTPMode = Fixed`. Optimizable. |
| `TakeProfitPoints` | int | `600` | `SLTPMode = Fixed`. Optimizable. |
| `SL_ATR_Multiplier` | double | `1.5` | `SLTPMode = ATR`. Optimizable. |
| `TP_ATR_Multiplier` | double | `3.0` | `SLTPMode = ATR`. Optimizable. |
| `SLTP_ATR_Period` | int | `14` | ATR period for SL/TP. |

SL/TP are computed relative to each order's own entry price and side:
- Buy: `SL = entry − slDist`, `TP = entry + tpDist`
- Sell: `SL = entry + slDist`, `TP = entry − tpDist`
- Fixed: `slDist = StopLossPoints × _Point`, `tpDist = TakeProfitPoints × _Point`
- ATR: `slDist = ATR(SLTP_ATR_Period) × SL_ATR_Multiplier`, `tpDist = ATR(...) × TP_ATR_Multiplier`

### 4.5 EMA trend filter
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `UseEMAFilter` | bool | `true` | `true` ⇒ restrict to the trend side; `false` ⇒ place both (full straddle). |
| `EMA_Period` | int | `200` | Optimizable. |

### 4.6 Money management
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `LotMode` | enum {FixedLot, RiskPercent} | `FixedLot` | |
| `FixedLot` | double | `0.01` | Used when `LotMode = FixedLot`. |
| `RiskPercent` | double | `1.0` | % of **balance** risked per trade; sized off the SL distance. |
| `MaxOpenPositions` | int | `1` | V1 fixed at 1. |

### 4.7 Filters
| Parameter | Type | Default |
|-----------|------|---------|
| `UseATRFilter` | bool | `false` |
| `ATRFilter_Period` | int | `14` |
| `MinATR` | double | `0.0` (optimizable) |
| `UseADXFilter` | bool | `false` |
| `ADX_Period` | int | `14` |
| `MinADX` | double | `20.0` (optimizable) |
| `UseSpreadFilter` | bool | `true` |
| `MaxSpreadPoints` | int | `50` (optimizable) |
| `UseTradingHours` | bool | `false` |
| `StartHour` | int | `0` |
| `EndHour` | int | `23` |
| `TradeMonday` … `TradeFriday` | bool | `true` each |
| `UseFridayClose` | bool | `false` |
| `FridayCloseHour` | int | `21` |
| `FridayCloseMinute` | int | `30` |

### 4.8 Identification
| Parameter | Type | Default | Notes |
|-----------|------|---------|-------|
| `MagicNumber` | long | `20250101` | |
| `OrderComment` | string | `"BreakoutEA"` | A `_Buy`/`_Sell` suffix is appended so the OCO siblings are distinguishable in the journal. |

---

## 5. Strategy Logic

**Type:** Single-timeframe breakout, **OCO pair of pending stop orders**, one active trade at a time.

### 5.1 Range (computed on each new closed bar)
- `HighestHigh` = highest High over closed bars `1 … LookbackBars`.
- `LowestLow`   = lowest Low over closed bars `1 … LookbackBars`.
- Bar 0 (forming) is excluded.
- Implemented via `iHighest(InpSymbol, InpTimeframe, MODE_HIGH, LookbackBars, 1)` → index, then
  read the value with `iHigh(...)`; symmetrically `iLowest` + `iLow` for the low.

### 5.2 Order model — OCO straddle
- Place a **Buy Stop** at `HighestHigh + buffer` and a **Sell Stop** at `LowestLow − buffer`,
  each with its SL/TP from §4.4.
- The two are siblings (OCO): when one fills, the EA deletes the other (§6).
- The EMA filter decides which sides are allowed this cycle:
  - `UseEMAFilter = false` → place **both** (full straddle).
  - `UseEMAFilter = true` → place **only** the trend-aligned side:
    - `Close[1] > EMA[1]` → Buy Stop only.
    - `Close[1] < EMA[1]` → Sell Stop only.
    - `Close[1] == EMA[1]` (exact tie) → that side not allowed; with the tie affecting both
      comparisons, no order is placed this cycle.

> **Design note:** the EMA filter *is* the switch between "direction-agnostic straddle" (off) and
> "trend-only single order" (on). No separate mode parameter is needed.

---

## 6. Order & Position Lifecycle

Two triggers drive the EA:
- **New closed bar** of `InpTimeframe` → recompute and refresh pendings.
- **Trade transaction event** (`OnTradeTransaction`) → enforce OCO and the one-trade rule.

```
On new closed bar:
  1. If the Friday-close window is active (§9) → close EA positions, delete EA pendings. Stop. No new orders.
  2. If an EA position is already open on InpSymbol:
        → enforce one-trade rule: place no pendings; delete any stray EA pendings. Stop.
  3. Recompute HighestHigh / LowestLow (§5.1).
  4. Run the gate filters (§7). If any blocks:
        → delete existing EA pending orders. Place none. Stop.
  5. Determine allowed directions from the EMA filter (§7): {Buy, Sell}, {Buy}, {Sell}, or {} .
  6. For each allowed side, build entry/SL/TP and CHECK VALIDITY (§6.1). Skip an invalid side.
  7. Refresh pendings ONLY WHERE LEVELS CHANGED:
        - if a valid side's computed prices equal the existing EA pending on that side → leave it;
        - otherwise delete the old EA pending on that side and place the new one.
        - for a side that is no longer allowed/valid → delete its EA pending if present.

On trade transaction (OnTradeTransaction) — IDEMPOTENT, because event arrival order is not guaranteed:
  1. Consider only transactions for MagicNumber + InpSymbol.
  2. Re-scan current EA orders/positions on InpSymbol:
        - If an EA position now exists → delete ALL remaining EA pendings (this covers OCO sibling
          cancellation AND the one-trade rule in a single sweep).
```

### 6.1 Pending-order validity check (the "skip invalid side" rule)
Before placing a side, verify the computed entry is legal; if not, **skip that side this cycle**
(do not place, do not error). It is re-evaluated next bar.

A side is **invalid** when either:
- **Too close:** the entry is within the broker's `SYMBOL_TRADE_STOPS_LEVEL` of the current price
  (a Buy Stop must be at least stops-level points **above** Ask; a Sell Stop at least stops-level
  points **below** Bid), or
- **Already breached:** price has already moved beyond the level, so a "stop above/below market"
  cannot be placed there (e.g. current Ask ≥ `HighestHigh + buffer` for the Buy Stop).

> **Why skip rather than place-and-log:** placing an illegal order produces a broker rejection,
> which shows as a runtime error in the Strategy Tester — directly failing acceptance criterion
> "runs with no runtime errors". Skipping keeps the run clean and is strategically correct (if the
> breakout already happened, we missed that entry; we wait for the next setup).

### 6.2 Notes
- Pendings are **GTC** (`ORDER_TIME_GTC`); the EA refreshes them, the broker does not expire them.
- Only orders/positions matching `MagicNumber` **and** `InpSymbol` are ever touched.
- While a position is open, no pendings are maintained.
- **Freeze level:** if a pending sits within `SYMBOL_TRADE_FREEZE_LEVEL` of the market, the server
  may reject a modify/delete. The refresh and OCO logic must tolerate a failed delete near market
  (retry next bar). If the sibling fills before it can be deleted, the idempotent one-trade sweep
  in `OnTradeTransaction` handles the result.
- **Init / recompile:** on `OnInit`, keep any open EA position (never auto-close it) and delete any
  stale EA pendings (they are re-placed on the next bar). `OnDeinit` releases indicator handles
  but does **not** delete orders.

---

## 7. Pre-Trade Filters

All filters are independently togglable. A blocking filter must prevent placing any order; the
EMA filter restricts direction instead of blocking. Cheap gates (spread, session) short-circuit first.

| Filter | Rule |
|--------|------|
| **Spread** (`UseSpreadFilter`) | Block all orders when current spread > `MaxSpreadPoints`. Spread is computed as `(Ask − Bid) / _Point` (more precise than the rounded `SYMBOL_SPREAD`). |
| **ATR volatility** (`UseATRFilter`) | Block when `ATR(ATRFilter_Period)[1] < MinATR`. Avoids trading dead markets. |
| **ADX** (`UseADXFilter`) | Block when `ADX(ADX_Period)[1] < MinADX`. Filters weak/consolidating trends and false breakouts. |
| **Trading hours** (`UseTradingHours`) | Block when server hour is outside `[StartHour, EndHour]` (inclusive; no midnight wrap in V1). |
| **Trading days** (`TradeMonday…Friday`) | Block when the current weekday's flag is `false`. |
| **EMA trend** (`UseEMAFilter`) | **Restricts direction, does not block.** Buy allowed only if `Close[1] > EMA[1]`; Sell allowed only if `Close[1] < EMA[1]`; tie ⇒ side disallowed. Off ⇒ both allowed. |

All indicator reads use shift `1` (the last closed bar) for determinism.

---

## 8. Money Management

- `LotMode = FixedLot` → use `FixedLot`.
- `LotMode = RiskPercent` → size so that hitting the SL loses ≈ `RiskPercent`% of account **balance**:

```
riskMoney  = AccountBalance × RiskPercent / 100
tickValue  = SYMBOL_TRADE_TICK_VALUE          // money per tick per 1.0 lot
tickSize   = SYMBOL_TRADE_TICK_SIZE           // price increment per tick
pointValue = tickValue / tickSize             // money per 1.0 price unit per lot
slDistance = | entry − SL |                   // PRICE distance, not points
lots       = riskMoney / (slDistance × pointValue)
lots       = clamp(round_down_to_step(lots), SYMBOL_VOLUME_MIN, SYMBOL_VOLUME_MAX)
```

> **Caveat (verified):** use `SYMBOL_TRADE_TICK_SIZE`/`SYMBOL_TRADE_TICK_VALUE`, never mix `_Point`
> with tick size — they can differ, and on XAUUSD this matters. Always convert the SL to a price
> distance first.
> If the computed lot rounds **below** `SYMBOL_VOLUME_MIN`, the EA uses the broker minimum lot and
> logs that the trade slightly exceeds the requested risk (acceptable for V1).

- `MaxOpenPositions = 1`: if an EA position exists on `InpSymbol`, no new position is opened until it closes.

---

## 9. Friday Close

When `UseFridayClose = true`, the "Friday-close window" is **Friday, at or after
`FridayCloseHour:FridayCloseMinute` (server time)**. While that window is active (checked every tick):
1. Close all positions opened by this EA (matching magic + symbol).
2. Delete all pending orders opened by this EA.
3. Place no new orders until the next session (the window naturally ends when the week rolls over).

When `false`, the EA trades normally on Fridays (subject to `TradeFriday`).

---

## 10. Identification

- Every order/position carries `MagicNumber`.
- `OrderComment` is attached, with a `_Buy` / `_Sell` suffix so the two OCO siblings are
  distinguishable in the journal (e.g. `BreakoutEA_Buy`, `BreakoutEA_Sell`).
- The EA never touches an order/position that does not match both `MagicNumber` and `InpSymbol`.

---

## 11. Decisions Log (locked)

| # | Decision | Resolution | Rationale |
|---|----------|-----------|-----------|
| D1 | Order model | Two-order OCO straddle, single timeframe | From the brief; gives both straddle and trend-only behavior via one EMA switch. |
| D2 | OCO / position lifecycle | Delete sibling on fill; no pendings while a position is open | Consistent with `MaxOpenPositions = 1`; keeping a sibling alive would risk a 2nd position. |
| D3 | OCO handler robustness | `OnTradeTransaction` is **idempotent**: re-scan and delete all pendings once a position exists | Verified: transaction arrival order is **not guaranteed**, so we must not assume one clean fill event. |
| D4 | Invalid/too-close/breached entry | **Skip that side this cycle** | Avoids broker rejections → satisfies "no runtime errors". |
| D5 | EMA reference | `Close[1]` vs `EMA[1]`; exact tie ⇒ side disallowed | Uses only closed-bar data → deterministic, backtest-stable. |
| D6 | RiskPercent basis | Account **balance** | Deterministic across optimization passes. |
| D7 | Timing | Place/refresh on new closed bar; OCO + one-trade in `OnTradeTransaction`; Friday-close each tick | Bar-close logic is stable; fills must be reacted to immediately. |
| D8 | Data source | Always `InpSymbol` + `InpTimeframe` | Self-contained, reproducible regardless of attached chart. |
| D9 | Init / recompile | Keep open position; delete stale pendings; refresh next bar | Safe across recompiles; never orphans/auto-closes a live trade. |
| D10 | Refresh policy | Replace pendings only when range levels change | Fewer order ops, cleaner journal, avoids yanking an about-to-fill order. |
| D11 | Architecture | Modular `.mqh` classes from V1 (not single-file) | Honors the project's SOLID/Clean-Code standing rule. |
| D12 | Testing | Hybrid TDD: unit-test pure logic with fakes; Strategy Tester for the trade/event layer | Matches MQL5's tooling reality (§12). |

### Baked-in assumptions (low-stakes; flagged for veto)
- Default timeframe `PERIOD_H1` (fully configurable).
- All indicator/range reads use shift `1` (last closed bar).
- Pendings are `ORDER_TIME_GTC`.
- Sub-minimum computed lot → broker minimum lot (logged).
- Trading hours: server time, inclusive bounds, no midnight wrap (wrap is V2).
- Touch only orders matching magic **and** symbol.

---

## 12. Testing Strategy (Hybrid TDD)

### 12.1 Two layers
- **Unit layer (test-first, red-green-refactor):** the pure-logic modules in `Include/BreakoutEA/Domain/`
  — `RangeCalculator`, `LevelBuilder`, `DirectionPolicy`, `RiskManager`, `SessionManager`, and each
  filter. They depend only on the interfaces (`IMarketData`, `IClock`, `IAccount`), so tests feed
  **fakes** with scripted data and assert exact outputs. Run via the `RunUnitTests.mq5` script,
  which prints a PASS/FAIL summary to the Experts journal.
- **Integration/acceptance layer:** `OrderManager` + the EA event wiring only have meaning against a
  broker, so they are validated by **Strategy Tester scenarios** (one per acceptance item in §14),
  not unit tests.

### 12.2 Test-first discipline
Each module is built **test-first**: write a failing unit test for the next behavior, then the
minimal code to pass it, then refactor (red → green → refactor). The unit layer is driven green
before the Strategy Tester acceptance scenarios (§14) are run on XAUUSD H1.

### 12.3 Example unit-test targets (illustrative)
- `RangeCalculator`: with scripted highs/lows over N bars, returns the correct HH/LL and ignores bar 0.
- `LevelBuilder`: Fixed and ATR variants produce the expected entry/SL/TP for both sides.
- `RiskManager`: known balance + SL distance + tick value/size → expected lot, clamped to step/min/max.
- `DirectionPolicy`: `Close[1]` above/below/equal to `EMA[1]` → `{Buy}` / `{Sell}` / `{}`.
- `SessionManager`: hour/day/Friday-close boundaries (inclusive bounds; the exact close minute).
- Filters: each returns block/pass correctly at and around its threshold.

---

## 13. Verified MQL5 facts (checked against official docs)

| Claim used in this spec | Verified source |
|-------------------------|-----------------|
| `OnTradeTransaction` fires on `TRADE_TRANSACTION_DEAL_ADD` when an order executes; **arrival order not guaranteed** (→ idempotent handler) | [docs: OnTradeTransaction](https://www.mql5.com/en/docs/event_handlers/ontradetransaction) |
| `iHighest`/`iLowest` exist in MQL5: `iHighest(symbol, timeframe, MODE_HIGH, count, start)`; `start=1, count=N` ⇒ closed bars 1…N; returns an **index** | [docs: iHighest](https://www.mql5.com/en/docs/series/ihighest) |
| `SYMBOL_TRADE_STOPS_LEVEL` = min points from price to place stop orders; `SYMBOL_TRADE_FREEZE_LEVEL` = points within which orders can't be modified/deleted; `SYMBOL_FILLING_MODE` = allowed filling modes; tick value/size + volume min/max/step semantics | [docs: symbol constants](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) |
| Risk-based lot formula `lots = riskMoney / (slDistance × tickValue/tickSize)`; do not mix `_Point` with tick size | [forum: lot-size from risk](https://www.mql5.com/en/forum/1876) |
| MQL5 unit-test frameworks exist (MTUnit / MQLUnit / TestLite-style); run via MetaEditor, results to journal | [MTUnit](https://github.com/rodrigoshaller/MTUnit), [MQLUnit](https://www.mql5.com/en/code/33089) |
| Headless backtest on Linux via Wine: `terminal64.exe /config:tester.ini` | [forum](https://www.mql5.com/en/forum/222565), [MT5 start docs](https://www.metatrader5.com/en/terminal/help/start_advanced/start) |

> **Open verification item (low risk):** the "Buy Stop above market / Sell Stop below market"
> rule is standard MT5 behavior and is implied by the stops-level definition, but the exact
> `orderproperties` page did not state it verbatim. To be confirmed during implementation against
> the order-placement appendix; behavior is not in doubt.

---

## 14. Acceptance Criteria (V1)

**Compilation & run**
- [ ] Compiles in MetaEditor with no errors or warnings.
- [ ] Runs in the Strategy Tester on XAUUSD with no runtime errors.
- [ ] Symbol and timeframe are configurable; default to current chart / `PERIOD_H1`.

**Strategy behavior**
- [ ] Range uses only closed bars (forming bar excluded).
- [ ] Buy Stop + Sell Stop placed per cycle; when one fills, the opposite is deleted (OCO).
- [ ] `UseEMAFilter = false` ⇒ both orders placed; `= true` ⇒ only the trend-aligned order placed.
- [ ] Never more than one position open at a time.
- [ ] A side with an invalid (too-close/breached) entry is skipped without a broker error.
- [ ] Both Fixed and ATR variants work for buffer and for SL/TP.

**Filters & sessions**
- [ ] Every filter blocks/restricts correctly when enabled and is inert when disabled.
- [ ] Trading-days flags gate correctly.
- [ ] Friday close closes EA positions + pendings at the configured time and blocks new orders after it.

**Money & identification**
- [ ] FixedLot and RiskPercent sizing both produce broker-legal lots (clamped to step/min/max).
- [ ] Orders are tagged with `MagicNumber` and `OrderComment`; the EA never touches non-matching orders.

**Optimization & tests**
- [ ] Every parameter marked optimizable appears in the Strategy Tester optimization inputs.
- [ ] All unit-test suites pass (`RunUnitTests.mq5` reports 0 failures).

---

## 15. V2 Backlog (out of scope for V1)

- Multiple simultaneous timeframes.
- Multiple simultaneous positions (`MaxOpenPositions > 1`).
- Trailing stop, break-even, partial closes.
- Volume / order-flow / additional confirmation filters.
- Trading-hours filter with midnight wrap-around.
- Optional headless Wine test runner for an autonomous TDD loop.
