---
name: mql5-developer
description: >
  Professional MQL5 development for the MetaTrader 5 platform. Use whenever writing,
  reviewing, debugging, refactoring, or architecting MetaTrader 5 code: Expert Advisors
  (EAs), custom indicators, scripts, libraries (.mqh), or graphical panels — even if the
  user only says "trading bot", "MetaTrader", "MT5", ".mq5", "CTrade", "OnTick", or names
  a strategy to automate. Also use for: order and position management, risk management and
  position sizing, trailing stops, Strategy Tester backtesting / optimization / walk-forward
  / Monte Carlo, external API integration (WebRequest, REST, JSON), SQLite, sockets,
  inter-program communication, and EA code protection / licensing. This is the authoritative
  MQL5 reference — consult it before writing any MetaTrader 5 / MQL5 code rather than relying
  on memory. MetaTrader 5 / MQL5 only (no MQL4 / MetaTrader 4).
---

# MQL5 Developer

Guide for professional MQL5 development on the MetaTrader 5 platform. Use it to write
correct-by-construction code: MQL5 compiles only in MetaEditor, so the goal is code that is
right the first time and verifiable in the Strategy Tester.

## Quick Reference Navigation

SKILL.md is the map. Load the reference file that matches the task — don't load everything.

| Task | Reference File |
|------|---------------|
| MQL5 syntax, OOP, CTrade, Standard Library, enums, SQLite, sockets, WebRequest | [references/mql5-reference.md](references/mql5-reference.md) |
| Project structure, EA architecture, design patterns | [references/architecture-patterns.md](references/architecture-patterns.md) |
| Orders, positions, risk management, position sizing, trailing stops | [references/trading-operations.md](references/trading-operations.md) |
| Custom indicators, indicator handles, UI panels, scripts, chart objects | [references/indicators-and-ui.md](references/indicators-and-ui.md) |
| WebRequest, JSON, REST, Node.js integration, sockets, inter-program comms | [references/external-communication.md](references/external-communication.md) |
| Strategy Tester, optimization, walk-forward, Monte Carlo | [references/backtesting.md](references/backtesting.md) |
| Code protection, licensing, anti-decompilation | [references/security-licensing.md](references/security-licensing.md) |

### Search Patterns for Large References

The reference files are large. For targeted lookup, grep for these section headers rather
than reading whole files:

**mql5-reference.md:** `OOP Features`, `Trade Functions`, `CTrade`, `Native Trade`, `Event Handlers`, `Standard Library`, `Key Enumerations`, `Database (SQLite)`, `Network Sockets`, `Resources`, `OpenCL`, `WebRequest`, `Indicator Handle Pattern`

**architecture-patterns.md:** `Project Structure`, `Simple Single-File`, `Modular EA`, `State Machine`, `Multi-Timeframe`, `Multi-Symbol`, `Singleton`, `Strategy Pattern`, `Observer`, `Include File Design`, `Complete Templates`, `When to Use Each Pattern`

**trading-operations.md:** `Order Management`, `CTrade Setup`, `Filling Policy Detection`, `Trade with Retry`, `Position Loop`, `Position Sizing`, `Drawdown Control`, `Margin Verification`, `CTrailingManager`, `Trade Return Codes`

## MT5 Trade & Account Model

MetaTrader 5 is position-centric, not order-centric. Internalize this before writing trade code:

- **Orders → Deals → Positions.** An order is an instruction; when it executes it produces a
  deal; deals open, modify, and close **positions**. You manage *positions*, not orders, for
  open trades. Prefer the `CTrade` Standard Library wrapper over raw `OrderSend()`.
- **Netting vs Hedging accounts.** Netting allows one aggregate position per symbol (a new
  opposite deal reduces/reverses it); hedging allows multiple independent positions per symbol,
  each with its own ticket. Detect with `ACCOUNT_MARGIN_MODE`; never assume one model.
- **Up to 512 indicator buffers** and 18 draw styles (basic + color variants).
- **Built-in SQLite**, TCP/TLS **sockets**, and **OpenCL** are available natively.

## Core Workflow

### Creating an Expert Advisor

1. Define the strategy signal logic (entry/exit conditions) precisely.
2. Choose architecture: simple single-file for a genuinely simple strategy, or modular
   (Signal + Trade + Risk + Filter) for anything real. See architecture-patterns.md.
3. Implement position management via `CTrade` with proper error handling and retries on
   transient errors. Detect the filling mode via `SYMBOL_FILLING_MODE` — never hardcode FOK.
4. Add risk management: risk-based position sizing and drawdown control.
5. Add filters (time/session, spread, volatility).
6. Backtest in the Strategy Tester — "Open Prices Only" for fast iteration, then "Every Tick
   Based On Real Ticks" before trusting results.
7. Walk-forward validate and Monte Carlo test before going live.

### Creating a Custom Indicator

1. Choose the window: `indicator_chart_window` or `indicator_separate_window`.
2. Declare buffers and plots (`indicator_buffers`, `indicator_plots`).
3. Implement `OnCalculate()` with efficient recalculation using `prev_calculated` — recompute
   only new/changed bars, not the whole history every tick.
4. Set draw styles, colors, and labels.
5. To consume an indicator from an EA, use the **handle pattern**: create the handle once in
   `OnInit()` (e.g. `iMA`, `iCustom`), then `CopyBuffer()` each tick. Never create handles per tick.

### Communicating with External APIs

1. Whitelist the URL in Tools > Options > Expert Advisors.
2. Use `WebRequest()` for REST calls (note: synchronous/blocking; unavailable in indicators
   and in the Strategy Tester).
3. Build JSON manually (MQL5 has no native JSON) and parse the response with string functions.
4. Poll with `EventSetTimer()` where appropriate; handle network errors with retries/backoff.

## Critical Gotchas

- **Double comparison**: never use `==` with doubles. Use `NormalizeDouble()` or a tolerance.
- **5-digit vs 4-digit brokers**: 1 pip = 10 points on 5-digit symbols, 1 point on 3/4-digit.
  Detect from `_Digits` / `SYMBOL_POINT`; never hardcode point math.
- **Filling policy**: always detect via `SYMBOL_FILLING_MODE`; never hardcode FOK/IOC.
- **Normalize prices** before sending to the server: `NormalizeDouble(price, _Digits)`.
- **Stops level**: respect `SYMBOL_TRADE_STOPS_LEVEL` / freeze level when placing SL/TP.
- **Indicator handles**: create once in `OnInit()`, reuse via `CopyBuffer()`; creating a handle
  every tick leaks resources and silently fails.
- **Series arrays**: index 0 = newest bar only after `ArraySetAsSeries(arr, true)`. Set it
  explicitly; don't assume direction.
- **WebRequest**: blocking, and not available in indicators or the Strategy Tester — design
  network calls to live in the EA's `OnTimer`/`OnTick`, not in indicators.
- **Always check return values** of `CTrade` calls, `PositionSelect()`, `OrderSelect()`,
  `CopyBuffer()`, and add retry logic for transient trade errors.

## Project Structure (Recommended)

```
MQL5/
├── Experts/
│   └── MyEA/
│       └── MyEA.mq5            // EA entry point
├── Indicators/
│   └── MyIndicator.mq5
├── Scripts/
│   └── MyScript.mq5
├── Include/
│   ├── Core/
│   │   ├── CTradeManager.mqh   // Position execution + retries
│   │   ├── CRiskManager.mqh    // Position sizing + drawdown
│   │   └── CSignalBase.mqh     // Signal interface
│   ├── Communication/
│   │   ├── CHttpClient.mqh     // WebRequest wrapper
│   │   └── CJsonHelper.mqh     // JSON build/parse
│   ├── UI/
│   │   └── CPanel.mqh          // Trading panel
│   └── Utils/
│       ├── CTimeFilter.mqh     // Session/time filters
│       └── CSymbolHelper.mqh   // Multi-market helpers
└── Libraries/
```

Split a real EA into `Include/Core/` modules rather than one monolithic `.mq5`. A single-file
EA is acceptable only for a genuinely simple strategy.

## Code Style Conventions

- Prefix member variables with `m_` (e.g. `m_magicNumber`); globals with `g_` (e.g. `g_isInitialized`).
- Use `input` for user parameters, never `extern`.
- Normalize all prices before sending to the server: `NormalizeDouble(price, _Digits)`.
- Never compare doubles with `==`; use `NormalizeDouble()` or a tolerance.
- Always check return values of trade operations and `*Select()` / `Copy*()` calls; retry on
  transient errors.
- Prefer the `CTrade` Standard Library wrapper over raw `OrderSend` for position management.
- Comment magic numbers and explain non-obvious trading logic.

## Official Documentation

- MQL5 docs: https://www.mql5.com/en/docs
- MQL5 Articles: https://www.mql5.com/en/articles
- MQL5 Code Base: https://www.mql5.com/en/code
