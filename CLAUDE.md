# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

Greenfield. As of this writing the repo contains **no MQL source yet** — only the
`mql-developer` skill (pinned in `skills-lock.json`) and the `strategy-review` skill. The intended
deliverable is an **MQL5 Expert Advisor for MetaTrader 5** (decided in project brainstorming).
Treat the first real coding task as scaffolding this EA from scratch.

## Skill setup (new machine / after clone)

The `mql-developer` skill is **not committed** — it is managed by [`npx skills`](https://github.com/vercel-labs/skills)
and pinned in `skills-lock.json` (the dependency manifest; treat the skill files like `node_modules`).
On a fresh clone, install it once with:

```bash
npx skills add thomaspraun/mql-developer --copy
```

`--copy` writes real files into `.claude/skills/mql-developer/` (cross-platform; avoids the symlink
line-ending hash bug). The `strategy-review` skill, by contrast, is authored here and **is** committed.

## The mql-developer skill is the primary reference

Before writing MQL, consult the skill at `.claude/skills/mql-developer/`. It is the
authoritative reference for this project and is structured for targeted lookup:

| Need | File |
|------|------|
| MQL5 syntax, OOP, CTrade, Standard Library, SQLite, sockets | `references/mql5-reference.md` |
| MQL4 syntax (only if porting) | `references/mql4-reference.md` |
| EA architecture, design patterns, project structure | `references/architecture-patterns.md` |
| Orders, positions, risk management, trailing stops | `references/trading-operations.md` |
| Indicators, UI panels, scripts, chart objects | `references/indicators-and-ui.md` |
| WebRequest, JSON, REST, external integration | `references/external-communication.md` |
| Strategy Tester, optimization, walk-forward, Monte Carlo | `references/backtesting.md` |
| Code protection, licensing | `references/security-licensing.md` |

`.claude/skills/mql-developer/SKILL.md` has section-header search patterns for grepping these
large files. `skills-lock.json` pins the skill version — do not hand-edit it.

## Build / compile / test

There is **no local build, lint, or test toolchain** and there are no package-manager commands.
MQL5 compiles only with MetaTrader's MetaEditor, which is not present in this Linux dev
environment:

- **Compilation** happens in MetaEditor (F7), or headless via `metaeditor64.exe /compile:<file.mq5> /log`
  on a machine with MetaTrader 5 installed (typically Windows, or Wine).
- **Testing** is done in the MT5 **Strategy Tester** (backtest), not a code-level test runner.
  Use "Open Prices Only" for fast iteration, then "Every Tick Based On Real Ticks" before trusting results.

Because of this, Claude generally **cannot compile or run the code here** — write code to be
correct-by-construction against the references above, and have the user verify in MetaEditor /
Strategy Tester.

## Deployment layout (MT5 data folder)

Source written here maps into the MT5 data directory when deployed. Mirror that structure in-repo:

```
Experts/        -> .mq5 EA entry points
Indicators/     -> custom indicators
Scripts/        -> one-shot scripts
Include/        -> .mqh shared modules (Core/, Communication/, UI/, Utils/)
Libraries/      -> compiled .ex5 libraries
```

For a modular EA, split responsibilities into `Include/Core/` modules (e.g. trade execution +
retries, risk/position sizing, signal interface) rather than one monolithic `.mq5`. A single-file
EA is acceptable only for genuinely simple strategies.

## MQL5 conventions for this project

- `m_` prefix for class members (`m_magicNumber`); `g_` prefix for globals (`g_isInitialized`).
- User parameters use `input`, never `extern`.
- **Never compare doubles with `==`** — use `NormalizeDouble()` or a tolerance.
- Normalize prices before sending to the server: `NormalizeDouble(price, _Digits)`.
- Detect **5-digit vs 4-digit** brokers; 1 pip = 10 points on 5-digit. Never hardcode point math.
- Detect the symbol **filling mode** via `SYMBOL_FILLING_MODE`; never hardcode FOK.
- Always check return values of trade operations and `*Select()` calls; add retry logic for
  transient trade errors.
- Prefer the `CTrade` Standard Library wrapper over raw `OrderSend` for position management.

## Workflow note

`/mql-developer` (Skill tool: `mql-developer`) loads the skill. Project decisions and specs from
brainstorming are written to `docs/superpowers/specs/`.
