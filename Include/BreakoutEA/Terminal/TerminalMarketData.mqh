#ifndef BREAKOUTEA_TERMINALMARKETDATA_MQH
#define BREAKOUTEA_TERMINALMARKETDATA_MQH

#include "../Contracts/IMarketData.mqh"

// IMarketData bound to the live terminal for a fixed symbol+timeframe.
class CTerminalMarketData : public IMarketData
{
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_timeframe;

public:
   CTerminalMarketData(const string symbol, const ENUM_TIMEFRAMES timeframe)
   {
      m_symbol    = symbol;
      m_timeframe = timeframe;
   }

   double High(int shift)  override { return iHigh (m_symbol, m_timeframe, shift); }
   double Low(int shift)   override { return iLow  (m_symbol, m_timeframe, shift); }
   double Close(int shift) override { return iClose(m_symbol, m_timeframe, shift); }

   double Ask()    override { return SymbolInfoDouble(m_symbol, SYMBOL_ASK); }
   double Bid()    override { return SymbolInfoDouble(m_symbol, SYMBOL_BID); }
   double Point()  override { return SymbolInfoDouble(m_symbol, SYMBOL_POINT); }
   int    Digits() override { return (int)SymbolInfoInteger(m_symbol, SYMBOL_DIGITS); }
};

#endif // BREAKOUTEA_TERMINALMARKETDATA_MQH
