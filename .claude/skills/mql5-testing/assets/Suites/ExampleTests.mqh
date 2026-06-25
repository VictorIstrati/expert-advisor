//+------------------------------------------------------------------+
//| ExampleTests.mqh                                                 |
//| A sample suite showing the one-suite-per-class pattern. Copy it  |
//| to MQL5/Include/<YourProject>/Testing/Suites/<Class>Tests.mqh,   |
//| rename RunExampleTests() to Run<Class>Tests(), include the class |
//| under test, and replace the demo function with real assertions.  |
//+------------------------------------------------------------------+
#ifndef MQL5_TESTING_EXAMPLE_TESTS_MQH
#define MQL5_TESTING_EXAMPLE_TESTS_MQH

#include <YourProject/Testing/Asserts.mqh>
// #include <YourProject/RiskManager.mqh>   // <- the real class under test

//--- A pure function stands in for your unit. Real units live in    |
//--- their own .mqh under Include/<YourProject>/ and are included    |
//--- above; here we inline one so the sample runs as-is.            |
double LotFromRisk(const double equity, const double riskPct,
                   const double slPoints, const double tickValue)
{
   if(slPoints <= 0.0 || tickValue <= 0.0) return 0.0; // guard: no divide-by-zero
   return (equity * riskPct / 100.0) / (slPoints * tickValue);
}

//--- One function per suite. The runner includes this file and      |
//--- calls this function inside OnStart().                          |
void RunExampleTests()
{
   BeginSuite("Example: LotFromRisk");

   // 1% of 10,000 = 100 risk; 200 pts * $1/pt = 200 risk per lot -> 0.5 lot.
   // Note ASSERT_NEAR, never ==, for doubles.
   ASSERT_NEAR(0.5, LotFromRisk(10000, 1.0, 200, 1.0), 1e-8,
               "1% of 10k over a 200-point stop should size 0.5 lot");

   // Edge cases are where bugs hide — assert them explicitly.
   ASSERT_NEAR(0.0, LotFromRisk(10000, 1.0, 0, 1.0), 1e-8,
               "zero stop distance returns 0 lots, not a divide-by-zero");
   ASSERT_TRUE(LotFromRisk(10000, 1.0, 200, 1.0) > 0.0,
               "positive risk and stop yields a positive lot size");
}

#endif // MQL5_TESTING_EXAMPLE_TESTS_MQH
//+------------------------------------------------------------------+
