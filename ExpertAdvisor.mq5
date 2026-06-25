//+------------------------------------------------------------------+
//|                                                ExpertAdvisor.mq5  |
//|   Single entry point. Wires the MT5 lifecycle to the trading     |
//|   layer and holds no strategy logic yet (skeleton).              |
//+------------------------------------------------------------------+
#property copyright "Victor Istrati"
#property link      "https://github.com/VictorIstrati/expert-advisor"
#property version   "1.00"

#include "Include/TradeManager.mqh"

//--- inputs (adjustable before the EA starts)
input double InpLotSize = 0.10;    // Trade volume (lots)
input long   InpMagic   = 123456;  // Magic number (identifies this EA's trades)

//--- single owned dependency
CTradeManager *g_trader = NULL;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   g_trader = new CTradeManager(InpMagic, InpLotSize);
   Print("ExpertAdvisor: initialized (lot=", InpLotSize, ", magic=", InpMagic, ")");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_trader != NULL)
     {
      delete g_trader;
      g_trader = NULL;
     }
  }

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//| Strategy decisions go here. Call g_trader.Buy() / g_trader.Sell()|
//| once your entry conditions are met.                              |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   // No strategy yet - skeleton only.
  }
//+------------------------------------------------------------------+
