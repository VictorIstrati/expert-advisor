#ifndef BREAKOUTEA_FAKEMARKETDATA_MQH
#define BREAKOUTEA_FAKEMARKETDATA_MQH

#include "../../Contracts/IMarketData.mqh"

// Scripted IMarketData for unit tests: feed bars/market via Set*, read via the interface.
class CFakeMarketData : public IMarketData
{
private:
   double m_high[];
   double m_low[];
   double m_close[];

   double m_ask, m_bid, m_point;
   int    m_digits;

   double SeriesAt(const double &arr[], int shift)
   {
      if(shift < 0 || shift >= ArraySize(arr)) return 0.0;
      return arr[shift];
   }
   void EnsureSize(double &arr[], int shift)
   {
      if(shift >= ArraySize(arr)) ArrayResize(arr, shift + 1);
   }

public:
   CFakeMarketData()
   {
      m_ask = 0.0; m_bid = 0.0; m_point = 0.01; m_digits = 2;
   }

   void SetBar(int shift, double high, double low, double close)
   {
      EnsureSize(m_high, shift); EnsureSize(m_low, shift); EnsureSize(m_close, shift);
      m_high[shift] = high; m_low[shift] = low; m_close[shift] = close;
   }
   void SetMarket(double ask, double bid, double point, int digits)
   {
      m_ask = ask; m_bid = bid; m_point = point; m_digits = digits;
   }

   double High(int shift)  override { return SeriesAt(m_high, shift); }
   double Low(int shift)   override { return SeriesAt(m_low, shift); }
   double Close(int shift) override { return SeriesAt(m_close, shift); }
   double Ask()    override { return m_ask; }
   double Bid()    override { return m_bid; }
   double Point()  override { return m_point; }
   int    Digits() override { return m_digits; }
};

#endif // BREAKOUTEA_FAKEMARKETDATA_MQH
