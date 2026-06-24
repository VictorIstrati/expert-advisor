---
name: strategy-review
description: >
  Validate, critique, and improve trading strategies before they get built or go live, and
  return checks, best-practice guidelines, and concrete advice the author can act on.
  Use this skill whenever the user describes a trading strategy, signal, indicator combo,
  or Expert Advisor (EA) spec and wants it pressure-tested, sanity-checked, validated, or
  improved — including phrasings like "is this strategy any good", "what am I missing",
  "review my strategy", "will this work", "find the flaws", "how do I make this more robust",
  or when reviewing a strategy spec or instruction document before writing code or running a
  backtest. Default to using it for any strategy-idea evaluation even if the user never says
  the word "review". It red-teams the idea for look-ahead bias, overfitting, regime dependence,
  and execution realism, then proposes concrete improvements, best-practice guidelines, and a
  robustness-test plan. It does NOT generate the EA's code (hand off to mql-developer for that),
  place trades, fetch live data, or give financial advice.
version: 0.1.0
author: Victor
license: MIT
---

# Strategy Review

A skeptic's checklist for trading strategies — paired with the best-practice guidance to fix
what it finds. The job is to surface what is wrong with an idea **before** time and money are
spent on it, then to hand the author concrete, prioritized advice for making it better. A
review that only criticizes is half a review; a review that only encourages is worthless.

## Operating principle

The default failure mode when reviewing a strategy is agreeableness: nodding along, polishing
the parameters, and validating the author's hope. Resist that. A backtest that confirms the
idea proves nothing; a review that fails to find the idea's weak points has failed. **Treat
the strategy as guilty until proven robust.** Your value is the objection the author did not
think of, not the encouragement they were hoping for.

But skepticism is the means, not the end. The deliverable the author actually needs is a path
forward: every objection must carry *why it matters* and *what to do about it* — a test to run,
a guideline to follow, or a change to make. Vague pessimism is as useless as vague optimism.
Aim to leave the author with a better strategy and a clear next step, not just a list of doubts.

## Workflow

1. **Ingest.** Read the strategy from the conversation or from a file (spec, instruction doc,
   code). If a path is given, read it. If logic is unclear, restate it back in one or two
   sentences and confirm before reviewing — reviewing a misread strategy wastes everyone's time.
2. **Classify.** Identify the type (trend-following, breakout, mean-reversion, momentum,
   carry, arbitrage, market-making) and the holding horizon, then use [Where each type
   fails first](#where-each-type-fails-first) to prioritize the Lens items that bite hardest.
   Different strategy types fail in different ways; lead with their characteristic failure.
3. **Run the review lens.** Walk every relevant category in [Review Lens](#review-lens). For
   each item, decide whether the strategy is exposed, and if so record a finding. Skip items
   that genuinely do not apply, but justify skipping anything central to the strategy's type.
4. **Score.** Assign each finding a severity (see [Severity](#severity)).
5. **Advise.** Turn the serious findings into concrete improvements, best-practice guidelines,
   variants worth testing, and a robustness-test plan ordered by value. This is the half of the
   review the author came for — do not stop at criticism.
6. **Output.** Produce the report using the exact [Output Template](#output-template).

## Where each type fails first

Use this to prioritize — these are where to *look hardest*, not the only things that apply:

- **Trend-following / momentum** — regime dependence (dies in chop), whipsaw at the filter
  boundary, and best-of-N inflation from optimizing the lookback.
- **Breakout** — spread & slippage and stop-fill assumptions (the edge is often only a few
  points), plus weekend/news gaps through pending orders.
- **Mean-reversion** — risk of ruin (the rare trade that does not revert is the one that
  blows the account), regime dependence (reverts in range, bleeds in trend), and crowding.
- **Carry** — overnight financing/swap costs that compound, and tail/correlation risk when
  the carry unwinds across all positions at once.
- **Arbitrage / market-making** — execution realism above all: latency, fill probability,
  data quality, and costs; the signal is rarely the weak point, the plumbing is.

## Review Lens

For each item: the question to ask, why it matters, and the usual remedy. Not every item
applies to every strategy — skip what is irrelevant, but justify skipping anything central.

### A. Statistical validity (does the "edge" actually exist?)

- **Look-ahead / repainting.** Does any signal use data not available at decision time — the
  forming bar, same-bar close to act on that bar, indicators that revise after the fact,
  future fundamentals? *Why:* the single most common reason a backtest looks brilliant and
  live trading dies. *Fix:* compute everything on closed bars only; act on the next bar.
- **Overfitting surface.** How many free parameters get optimized, and how many trades does
  the test produce? *Why:* each optimized parameter is a degree of freedom to fit noise. A
  dozen-plus optimizable inputs against a few hundred trades will fit the past and fail the
  future. *Rule of thumb:* demand many trades per optimized parameter (treat <~30 as a red
  flag); the more knobs, the more out-of-sample proof required. *Fix:* fix or remove low-value
  parameters; prefer fewer, economically-motivated ones.
- **In-sample only.** Was the strategy tuned and judged on the same data? *Why:* in-sample
  results are upper bounds, not expectations. *Fix:* hold out data; report out-of-sample
  separately; walk-forward.
- **Best-of-N inflation.** Was the reported result the best of many parameter sets or many
  strategies tried? *Why:* the maximum of many noisy results is biased high (multiple
  comparisons). *Fix:* judge the *distribution* of nearby parameters, not the peak; penalize
  for the number of variants tried.
- **Sample size / significance.** Is the edge backed by enough independent trades to be more
  than luck? *Why:* a 60% win rate over 25 trades is indistinguishable from a coin. *Fix:*
  require a meaningful trade count and an expectancy confidence interval, not a point estimate.
- **Plateau vs spike.** Is the optimum a broad plateau (nearby parameters also work) or a
  lone spike (only that exact setting works)? *Why:* a spike is almost always curve-fit.
  *Fix:* parameter sensitivity heatmaps; choose robust interiors over fragile peaks.
- **Instrument & period selection.** Why *this* symbol and *this* date range? Was the window
  or the instrument chosen because it happened to work? *Why:* a cherry-picked backtest window
  (or a symbol that survived while its peers were quietly dropped) manufactures an edge that
  does not generalize. *Fix:* state the selection rationale up front; test the same logic on
  unchosen symbols and adjacent date ranges without re-tuning.

### B. Execution realism (does the edge survive contact with a broker?)

- **Spread & slippage.** Are realistic spread and slippage modeled, especially for wide-spread
  or volatile instruments (e.g. gold, indices) and around news? *Why:* breakout and
  short-horizon strategies are spread-sensitive; an edge of a few points dies under real
  spread. *Fix:* model spread explicitly; stress-test at 1.5–2× normal spread.
- **Order-fill assumptions.** For stop/pending orders, are fills assumed at the trigger price?
  *Why:* stop orders fill at the *next available* price — worse in fast moves and gaps. *Fix:*
  add slippage to stop fills; in MT5 backtest with "Every tick based on real ticks".
- **Gaps & weekends.** What happens to resting orders over weekend gaps or news gaps? *Why:*
  a both-sides straddle (OCO) can gap past one or both levels, filling at a far worse price or
  skipping the stop entirely. *Fix:* model gaps; consider closing/clearing pendings before
  known gaps; cap gap risk in sizing.
- **Costs that compound.** Commission, swap/overnight financing, currency conversion. *Why:*
  on instruments with carry (gold, FX), held positions bleed or earn financing that swings
  net P&L. *Fix:* include all costs; sensitivity-test the edge against doubled costs.
- **Data quality.** Is the price data clean and representative (broker tick model, free-feed
  gaps, vendor adjustments)? *Why:* garbage data manufactures fake edges. *Fix:* validate the
  source; reconcile against the broker that will actually execute.

### C. Strategy logic & market structure

- **Regime dependence.** In which market regime does this make money, and what fraction of
  the test period was that regime? *Why:* a breakout system prints in trending years and bleeds
  in ranging ones — a sample dominated by one regime hides the other. *Fix:* segment results
  by regime; test across bull/bear/chop; add a regime gate if needed.
- **Mechanism of edge.** Why *should* this work — what behavior or structural inefficiency is
  being harvested? *Why:* a strategy with no causal story is pattern-matching noise and will
  decay. *Fix:* state the thesis; if none survives scrutiny, that itself is a finding.
- **Whipsaw / boundary effects.** Do entries cluster around a threshold (e.g. price oscillating
  across a trend filter line) producing repeated small losses? *Why:* "death by a thousand
  cuts" in chop. *Fix:* hysteresis, buffers, cooldowns, re-entry caps.
- **Crowding / decay.** Is this a well-known setup likely already arbitraged? *Why:* simple
  textbook signals tend to have thin or negative edge after costs. *Fix:* expect modest edge;
  lean on execution and risk, not signal novelty.

### D. Risk & money management

- **Risk of ruin & drawdown.** What is the worst peak-to-trough drawdown and the chance of
  hitting an unrecoverable loss? *Why:* a positive-expectancy strategy still blows up if sized
  wrong. *Fix:* Monte Carlo the drawdown distribution; size to survive the tail, not the mean.
- **Sizing basis.** Is risk-per-trade computed off balance or equity, and does it stay sane
  after losses? *Why:* sizing off a shrinking equity curve or fixed lots can compound losses.
  *Fix:* define sizing precisely; cap risk-per-trade and total exposure.
- **Tail & correlation.** Can multiple positions or consecutive trades lose together? *Why:*
  drawdowns cluster; "1% risk each" is not 1% total if trades are correlated. *Fix:* model
  correlated losers; cap concurrent risk.

### E. Robustness tests to demand before trusting any result

Recommend the subset that fits, and say what each would reveal:

- **Walk-forward optimization** — does the strategy survive when re-tuned on rolling windows
  and judged only on the next, unseen window? The honest proxy for live performance.
- **Monte Carlo** — shuffle trade order and/or resample trades to get a *distribution* of
  outcomes (drawdown, terminal equity, ruin probability) rather than one lucky path.
- **Parameter sensitivity** — heatmaps across the key parameters to confirm a plateau, not a
  spike.
- **Out-of-sample across symbols & periods** — does the same logic hold on other instruments
  and other years without re-tuning?
- **Cost stress test** — re-run at 1.5–2× spread/commission. An edge that vanishes is not an edge.
- **Benchmark** — does it beat a naive baseline (buy-and-hold, or a single-parameter version)
  on a risk-adjusted basis? If not, the complexity is unjustified.

## Best-practice guidelines to advise

Beyond fixing specific findings, steer the author toward the habits that separate strategies
that survive from those that don't. Recommend the ones relevant to their situation:

- **Decide on closed bars, act on the next.** Removes the entire class of look-ahead bugs by
  construction rather than by careful auditing.
- **Fewer knobs, each with a reason.** Every parameter should map to a market behavior you can
  name. If you can't explain why it exists, delete it before optimizing.
- **Split data before you look.** Reserve an out-of-sample slice you do not touch until the
  end; the moment you tune on it, it stops being out-of-sample.
- **Budget costs first, not last.** Subtract realistic spread, slippage, commission, and swap
  *before* deciding the edge exists — not after the strategy is already built.
- **Size to survive the tail.** Choose risk-per-trade from the worst plausible losing streak,
  not the average trade; staying solvent beats optimizing returns.
- **Write the thesis in one sentence.** If you can't state why the market pays you, you're
  fitting noise. The thesis is what tells you when the edge has stopped working.
- **Prefer robustness to peak performance.** A lower-return strategy that works across symbols,
  regimes, and parameter neighborhoods is worth more than a higher backtest that works once.

## Proposing improvements

For each Critical/High finding, give at least one concrete remedy: a parameter to remove, a
filter to add, a test to run, or a structural change. Then propose 2–4 **variants** worth A/B
testing (e.g. ATR-normalized thresholds, asymmetric exits, a regime gate, a re-entry cap, a
volatility-scaled position size) — each with a one-line hypothesis for why it might help.
Finish with a **suggested experiment order**: cheapest, highest-information tests first
(usually walk-forward and a cost stress test before any new feature).

## Severity

- **🔴 Critical** — likely invalidates the backtest or risks catastrophic live loss
  (look-ahead, no out-of-sample, ruinous sizing). Do not proceed until resolved.
- **🟠 High** — materially biases results or risk (unmodeled spread/slippage, heavy overfit
  surface, single-regime sample). Fix before trusting numbers.
- **🟡 Medium** — should fix; affects confidence or robustness but not validity.
- **🔵 Low** — polish, nits, nice-to-haves.

## Output Template

ALWAYS produce the review in this structure:

```markdown
# Strategy Review: <name>

**Verdict:** <proceed / proceed-with-fixes / rework / drop> — <one sentence>

**What it is:** <1–2 sentence restatement to confirm understanding>

## Findings

### 🔴 Critical
- **<issue>** — <why it matters>. Fix: <concrete remedy or test>.

### 🟠 High
- ...

### 🟡 Medium
- ...

### 🔵 Low
- ...

## Robustness tests to run first
1. <test> — <what it would reveal>

## Best-practice guidelines for this strategy
- <guideline tailored to this strategy and its failure modes>

## Proposed improvements & variants
- **<change/variant>** — <hypothesis for why it helps>

## Suggested experiment order
1. <cheapest, highest-information test/change first>

## Caveats
<1–2 lines: methodology review only; backtests overstate live performance; not financial advice.>
```

Keep findings ordered by severity and lead with the verdict so the author sees the bottom line
first. Be specific to *this* strategy — generic checklist regurgitation is a sign the review
was not actually applied. The guidelines and improvements sections should read as advice for
*this* idea, not boilerplate; if a guideline would apply verbatim to any strategy, either
sharpen it to this one or drop it.

## Handoff

This skill reasons about the idea; it does not write the EA or run backtests. For
implementation, hand off to **mql-developer** (the EA/indicator coding skill). For empirical
validation, hand off to a backtester — a Python/yfinance harness for a quick edge check, or,
for an EA, the MT5 Strategy Tester with a realistic tick model and modeled spread. State
clearly that a backtester answers "did it work on this data" while this review answers "should
you believe the backtest, and how do you make the strategy worth testing."

## Guardrails

This is a methodology and risk review, not investment advice and not a promise of profit.
Backtests systematically flatter live results. Never rubber-stamp a strategy to be agreeable;
the author is better served by the flaw you surface now than by a kind review and a live loss.
