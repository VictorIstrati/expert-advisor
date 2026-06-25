//+------------------------------------------------------------------+
//|                                                 TradeManager.mqh  |
//|   Thin wrapper around the standard CTrade library.               |
//|   Single Responsibility: own order execution for one symbol.     |
//+------------------------------------------------------------------+
#ifndef TRADE_MANAGER_MQH
#define TRADE_MANAGER_MQH

#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| CTradeManager                                                     |
//| Encapsulates buying and selling at market for the current        |
//| symbol with a fixed volume and magic number. Strategy code        |
//| calls Buy()/Sell() and never touches CTrade directly.            |
//+------------------------------------------------------------------+
class CTradeManager
  {
private:
   CTrade            m_trade;   // standard-library trade executor
   double            m_lot;     // fixed trade volume

public:
                     CTradeManager(const long magic, const double lot);
   bool              Buy(void);
   bool              Sell(void);
  };

//+------------------------------------------------------------------+
//| Constructor                                                       |
//+------------------------------------------------------------------+
CTradeManager::CTradeManager(const long magic, const double lot)
  {
   m_lot = lot;
   m_trade.SetExpertMagicNumber(magic);
   m_trade.SetTypeFillingBySymbol(_Symbol);
  }

//+------------------------------------------------------------------+
//| Open a market buy of the configured volume                        |
//+------------------------------------------------------------------+
bool CTradeManager::Buy(void)
  {
   return(m_trade.Buy(m_lot, _Symbol));
  }

//+------------------------------------------------------------------+
//| Open a market sell of the configured volume                       |
//+------------------------------------------------------------------+
bool CTradeManager::Sell(void)
  {
   return(m_trade.Sell(m_lot, _Symbol));
  }

#endif // TRADE_MANAGER_MQH
//+------------------------------------------------------------------+
