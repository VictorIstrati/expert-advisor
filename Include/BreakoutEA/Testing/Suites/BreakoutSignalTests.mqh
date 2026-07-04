#ifndef BREAKOUTEA_BREAKOUTSIGNAL_TESTS_MQH
#define BREAKOUTEA_BREAKOUTSIGNAL_TESTS_MQH

#include "../Asserts.mqh"
#include "../Fakes/FakeMarketData.mqh"
#include "../../Domain/BreakoutSignal.mqh"
#include "../../Domain/Types.mqh"

// Range over bars 2..4 is HH=120, LL=85; bar 1 close = closeAt; lookback = 3.
CFakeMarketData *MakeBreakoutFake(double closeAt)
{
   CFakeMarketData *md = new CFakeMarketData();
   md.SetMarket(0, 0, 0.01, 2);
   md.SetBar(1, 0, 0, closeAt);
   md.SetBar(2, 110.0, 95.0, 100.0);
   md.SetBar(3, 120.0, 90.0, 100.0);
   md.SetBar(4, 108.0, 85.0, 100.0);
   return md;
}

void RunBreakoutSignalTests()
{
   BeginSuite("BreakoutSignal");

   {
      CFakeMarketData *md = MakeBreakoutFake(121.0);
      CBreakoutSignal *sig = new CBreakoutSignal(md);
      ASSERT_EQ_INT(SIDE_BUY, sig.Evaluate(3), "close above HH gives SIDE_BUY");
      delete sig; delete md;
   }
   {
      CFakeMarketData *md = MakeBreakoutFake(84.0);
      CBreakoutSignal *sig = new CBreakoutSignal(md);
      ASSERT_EQ_INT(SIDE_SELL, sig.Evaluate(3), "close below LL gives SIDE_SELL");
      delete sig; delete md;
   }
   {
      CFakeMarketData *md = MakeBreakoutFake(110.0);
      CBreakoutSignal *sig = new CBreakoutSignal(md);
      ASSERT_EQ_INT(SIDE_NONE, sig.Evaluate(3), "close inside range gives SIDE_NONE");
      delete sig; delete md;
   }
   {
      CFakeMarketData *md = MakeBreakoutFake(120.0);
      CBreakoutSignal *sig = new CBreakoutSignal(md);
      ASSERT_EQ_INT(SIDE_NONE, sig.Evaluate(3), "close == HH is not a breakout");
      delete sig; delete md;
   }
   {
      CFakeMarketData *md = MakeBreakoutFake(121.0);
      CBreakoutSignal *sig = new CBreakoutSignal(md);
      ASSERT_EQ_INT(SIDE_NONE, sig.Evaluate(0), "lookback 0 gives SIDE_NONE");
      delete sig; delete md;
   }
}

#endif // BREAKOUTEA_BREAKOUTSIGNAL_TESTS_MQH
