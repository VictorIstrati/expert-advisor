#ifndef BREAKOUTEA_BREAKOUTSIGNAL_MQH
#define BREAKOUTEA_BREAKOUTSIGNAL_MQH

#include "../Contracts/IMarketData.mqh"
#include "Types.mqh"
#include "RangeCalculator.mqh"

class CBreakoutSignal
{
private:
   IMarketData      *m_marketData;
   CRangeCalculator  m_range;

public:
   CBreakoutSignal(IMarketData *marketData) : m_range(marketData) { m_marketData = marketData; }

   ENUM_BREAKOUT_SIDE Evaluate(int lookbackBars)
   {
      const int    testedBarShift  = 1;                  // the just-closed bar we test for a break
      const int    rangeStartShift = testedBarShift + 1; // range is the bars BEFORE the tested bar
      const double tolerancePoints = 0.5;                // break must clear the level by half a point

      double highestHigh = 0.0, lowestLow = 0.0;
      if(!m_range.Compute(lookbackBars, rangeStartShift, highestHigh, lowestLow)) return SIDE_NONE;

      double close     = m_marketData.Close(testedBarShift);
      double tolerance = m_marketData.Point() * tolerancePoints;   // never compare doubles with ==

      if(close - highestHigh > tolerance) return SIDE_BUY;
      if(lowestLow - close   > tolerance) return SIDE_SELL;
      return SIDE_NONE;
   }
};

#endif // BREAKOUTEA_BREAKOUTSIGNAL_MQH
