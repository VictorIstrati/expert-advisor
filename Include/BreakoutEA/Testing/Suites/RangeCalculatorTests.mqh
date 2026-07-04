#ifndef BREAKOUTEA_RANGECALCULATOR_TESTS_MQH
#define BREAKOUTEA_RANGECALCULATOR_TESTS_MQH

#include "../Asserts.mqh"
#include "../Fakes/FakeMarketData.mqh"
#include "../../Domain/RangeCalculator.mqh"

void RunRangeCalculatorTests()
{
   BeginSuite("RangeCalculator");

   CFakeMarketData *md = new CFakeMarketData();
   md.SetBar(0, 9999.0, 0.0, 100.0);   // forming bar: extreme HH/LL, must be excluded
   md.SetBar(1, 110.0, 95.0, 105.0);
   md.SetBar(2, 120.0, 90.0, 100.0);
   md.SetBar(3, 108.0, 85.0, 100.0);

   CRangeCalculator *calc = new CRangeCalculator(md);
   double hh = 0, ll = 0;
   bool ok = calc.Compute(3, 1, hh, ll);

   ASSERT_TRUE(ok, "Compute returns true for valid lookback");
   ASSERT_NEAR(120.0, hh, 1e-9, "HighestHigh over bars 1..3");
   ASSERT_NEAR(85.0,  ll, 1e-9, "LowestLow over bars 1..3");

   double hh2 = 0, ll2 = 0;
   calc.Compute(2, 2, hh2, ll2);
   ASSERT_NEAR(120.0, hh2, 1e-9, "HH over bars 2..3 (bar 1 excluded)");
   ASSERT_NEAR(85.0,  ll2, 1e-9, "LL over bars 2..3 (bar 1 excluded)");

   double hh3, ll3;
   ASSERT_FALSE(calc.Compute(0, 1, hh3, ll3), "lookbackBars=0 returns false");

   delete calc; delete md;
}

#endif // BREAKOUTEA_RANGECALCULATOR_TESTS_MQH
