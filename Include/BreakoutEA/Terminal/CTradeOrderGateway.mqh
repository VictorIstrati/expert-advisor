#ifndef BREAKOUTEA_CTRADEORDERGATEWAY_MQH
#define BREAKOUTEA_CTRADEORDERGATEWAY_MQH

#include <Trade/Trade.mqh>
#include "../Contracts/IOrderGateway.mqh"
#include "../Domain/Types.mqh"

const ulong  NO_TICKET    = 0;     // PositionGetTicket()/FindPosition() return this when there is no position
const double MARKET_PRICE = 0.0;   // CTrade's price argument of 0.0 = fill at the current market price

// IOrderGateway over CTrade. Only ever touches positions matching magic+symbol.
class CTradeOrderGateway : public IOrderGateway
{
private:
   CTrade  m_trade;
   string  m_symbol;
   long    m_magic;

   ulong FindPosition(ENUM_BREAKOUT_SIDE &sideOut)
   {
      sideOut = SIDE_NONE;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(ticket == NO_TICKET) continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol) continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)  continue;

         long type = PositionGetInteger(POSITION_TYPE);
         sideOut = (type == POSITION_TYPE_BUY) ? SIDE_BUY : SIDE_SELL;
         return ticket;
      }
      return NO_TICKET;
   }

public:
   CTradeOrderGateway(const long magic, const string symbol)
   {
      m_magic  = magic;
      m_symbol = symbol;
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetTypeFillingBySymbol(symbol);   // detect filling mode, never hardcode FOK
   }

   bool Buy(double volume, double stopLoss, double takeProfit, const string comment) override
   {
      return m_trade.Buy(volume, m_symbol, MARKET_PRICE, stopLoss, takeProfit, comment);
   }
   bool Sell(double volume, double stopLoss, double takeProfit, const string comment) override
   {
      return m_trade.Sell(volume, m_symbol, MARKET_PRICE, stopLoss, takeProfit, comment);
   }

   bool CloseAll() override
   {
      ENUM_BREAKOUT_SIDE side;
      ulong ticket = FindPosition(side);
      if(ticket == NO_TICKET) return true;
      return m_trade.PositionClose(ticket);
   }

   bool HasPosition() override
   {
      ENUM_BREAKOUT_SIDE side;
      return FindPosition(side) != NO_TICKET;
   }

   ENUM_BREAKOUT_SIDE PositionSide() override
   {
      ENUM_BREAKOUT_SIDE side;
      FindPosition(side);
      return side;
   }
};

#endif // BREAKOUTEA_CTRADEORDERGATEWAY_MQH
