#ifndef BREAKOUTEA_RANGECALCULATOR_MQH
#define BREAKOUTEA_RANGECALCULATOR_MQH

#include "../Contracts/IMarketData.mqh"

class CRangeCalculator
{
private:
   IMarketData *m_marketData;

public:
   CRangeCalculator(IMarketData *marketData) { m_marketData = marketData; }

   // HH/LL over shifts [startShift .. startShift+lookbackBars-1]. False if lookbackBars < 1.
   bool Compute(int lookbackBars, int startShift, double &highestHigh, double &lowestLow)
   {
      if(lookbackBars < 1) return false;

      highestHigh = m_marketData.High(startShift);
      lowestLow   = m_marketData.Low(startShift);
      for(int i = 1; i < lookbackBars; i++)
      {
         int shift = startShift + i;
         double high = m_marketData.High(shift);
         double low  = m_marketData.Low(shift);
         if(high > highestHigh) highestHigh = high;
         if(low  < lowestLow)   lowestLow   = low;
      }
      return true;
   }
};

#endif // BREAKOUTEA_RANGECALCULATOR_MQH
