#property copyright "Victor Istrati"
#property link      "https://github.com/VictorIstrati/expert-advisor"
#property version   "1.00"

// Single-timeframe breakout EA (iteration 1). On each new closed bar, if the close
// breaks the prior N-bar high/low, go long/short at market. One position at a time;
// an opposite signal reverses it. Thin orchestrator: logic lives in Include/BreakoutEA.

#include "../../Include/BreakoutEA/Domain/Types.mqh"
#include "../../Include/BreakoutEA/Domain/BreakoutSignal.mqh"
#include "../../Include/BreakoutEA/Terminal/TerminalMarketData.mqh"
#include "../../Include/BreakoutEA/Terminal/CTradeOrderGateway.mqh"

input string          InpSymbol           = "";          // Symbol ("" = chart symbol)
input ENUM_TIMEFRAMES InpTimeframe        = PERIOD_H1;   // Timeframe
input int             InpLookbackBars     = 20;          // Breakout lookback (closed bars)
input double          InpLotSize          = 0.01;        // Trade volume (lots)
input int             InpStopLossPoints   = 300;         // Stop loss (points, 0 = none)
input int             InpTakeProfitPoints = 600;         // Take profit (points, 0 = none)
input long            InpMagic            = 20250101;    // Magic number
input string          InpComment          = "BreakoutEA";// Order comment

CTerminalMarketData *g_marketData = NULL;
CTradeOrderGateway  *g_gateway    = NULL;
CBreakoutSignal     *g_signal     = NULL;

string   g_symbol      = "";
datetime g_lastBarTime = 0;

bool IsNewBar()
{
   datetime currentBarTime = iTime(g_symbol, InpTimeframe, 0);
   if(currentBarTime == g_lastBarTime) return false;
   g_lastBarTime = currentBarTime;
   return true;
}

void BuildExitPrices(ENUM_BREAKOUT_SIDE side, double &stopLoss, double &takeProfit)
{
   double point              = g_marketData.Point();
   int    digits             = g_marketData.Digits();
   double stopLossDistance   = InpStopLossPoints   * point;
   double takeProfitDistance = InpTakeProfitPoints * point;

   stopLoss = 0.0; takeProfit = 0.0;
   if(side == SIDE_BUY)
   {
      double ask = g_marketData.Ask();
      if(InpStopLossPoints   > 0) stopLoss   = NormalizeDouble(ask - stopLossDistance,   digits);
      if(InpTakeProfitPoints > 0) takeProfit = NormalizeDouble(ask + takeProfitDistance, digits);
   }
   else
   {
      double bid = g_marketData.Bid();
      if(InpStopLossPoints   > 0) stopLoss   = NormalizeDouble(bid + stopLossDistance,   digits);
      if(InpTakeProfitPoints > 0) takeProfit = NormalizeDouble(bid - takeProfitDistance, digits);
   }
}

int OnInit()
{
   g_symbol = (InpSymbol == "") ? _Symbol : InpSymbol;

   if(InpLookbackBars < 1) { Print("BreakoutEA: InpLookbackBars must be >= 1"); return INIT_PARAMETERS_INCORRECT; }
   if(InpLotSize <= 0.0)   { Print("BreakoutEA: InpLotSize must be > 0");       return INIT_PARAMETERS_INCORRECT; }
   if(!SymbolSelect(g_symbol, true))
   {
      PrintFormat("BreakoutEA: symbol '%s' is not available", g_symbol);
      return INIT_PARAMETERS_INCORRECT;
   }

   g_marketData = new CTerminalMarketData(g_symbol, InpTimeframe);
   g_gateway    = new CTradeOrderGateway(InpMagic, g_symbol);
   g_signal     = new CBreakoutSignal(g_marketData);

   g_lastBarTime = iTime(g_symbol, InpTimeframe, 0);   // seed so we act only on the next closed bar

   PrintFormat("BreakoutEA: init ok (symbol=%s, tf=%s, lookback=%d, lot=%.2f, magic=%I64d)",
               g_symbol, EnumToString(InpTimeframe), InpLookbackBars, InpLotSize, InpMagic);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(g_signal     != NULL) { delete g_signal;     g_signal     = NULL; }
   if(g_gateway    != NULL) { delete g_gateway;    g_gateway    = NULL; }
   if(g_marketData != NULL) { delete g_marketData; g_marketData = NULL; }
}

void OnTick()
{
   if(!IsNewBar()) return;

   ENUM_BREAKOUT_SIDE signal = g_signal.Evaluate(InpLookbackBars);
   if(signal == SIDE_NONE) return;

   ENUM_BREAKOUT_SIDE current = g_gateway.PositionSide();
   if(current == signal) return;

   if(current != SIDE_NONE && !g_gateway.CloseAll())
   {
      Print("BreakoutEA: failed to close existing position; retry next bar");
      return;
   }

   double stopLoss, takeProfit;
   BuildExitPrices(signal, stopLoss, takeProfit);

   bool ok = (signal == SIDE_BUY)
             ? g_gateway.Buy (InpLotSize, stopLoss, takeProfit, InpComment + "_Buy")
             : g_gateway.Sell(InpLotSize, stopLoss, takeProfit, InpComment + "_Sell");

   if(!ok)
   {
      PrintFormat("BreakoutEA: order send failed (side=%s)", (signal == SIDE_BUY) ? "BUY" : "SELL");
   }
}
