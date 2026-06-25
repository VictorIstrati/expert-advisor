# Expert Advisor

A single MQL5 Expert Advisor for MetaTrader 5, kept under version control.
This document is a stable guide to how the project is laid out, where it must
live, and how to compile and run it. It does not track day-to-day code changes.

## What gets built

MetaTrader runs compiled .ex5 binaries, never .mq5 source. You compile the
single entry point ExpertAdvisor.mq5 into ExpertAdvisor.ex5; any headers it
#includes are pulled in automatically, so you never compile includes directly.

    ExpertAdvisor.mq5  ->  MetaEditor compile  ->  ExpertAdvisor.ex5  ->  MetaTrader runs it

## Where the project must live

MetaTrader only sees code inside its data folder. In MetaTrader 5 open
File -> Open Data Folder, then go to MQL5\Experts. This repository must be
located at:

    MQL5\Experts\expert-advisor\

ExpertAdvisor.ex5 is written next to ExpertAdvisor.mq5. It is a build artifact
(git-ignored) and is rebuilt on every compile.

## Compile in MetaEditor

1. Open MetaEditor (from MetaTrader: toolbar IDE button, or F4).
2. In the Navigator, switch to the MQL5 tab and open
   Experts\expert-advisor\ExpertAdvisor.mq5.
3. Press F7 (or click Compile).
4. Check the Errors tab: a clean build reads "0 errors, 0 warnings" and
   produces ExpertAdvisor.ex5. Double-click an error to jump to its line.

## Compile from the command line (optional)

MetaEditor can compile headlessly, useful for scripts or CI:

    metaeditor64.exe /compile:"MQL5\Experts\expert-advisor\ExpertAdvisor.mq5" /log

On Linux, run the same Windows metaeditor64.exe through Wine. Results are
written to the log file rather than standard output.

## Run in MetaTrader

After a clean compile the EA appears under Expert Advisors -> expert-advisor in
MetaTrader's Navigator (right-click -> Refresh if needed).

- On a chart: enable Algo Trading (Ctrl+E), drag the EA onto a chart, adjust the
  inputs in the dialog, and confirm.
- In the Strategy Tester (Ctrl+R): select the EA, set symbol, timeframe, date
  range, and modeling mode, then start.

Always validate in the Strategy Tester and on a demo account before live use.

## Project structure

    expert-advisor/
    |-- ExpertAdvisor.mq5   Entry point and compile target.
    |-- Include/            Reusable modules (.mqh) included by the entry point.
    `-- README.md           This guide.

## File types

    *.mq5   Entry point source (the compile target)
    *.mqh   Include / module headers
    *.set   Saved tester / input presets (tracked)
    *.ex5   Compiled binary (ignored - rebuilt on compile)
