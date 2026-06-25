//+------------------------------------------------------------------+
//| RunUnitTests.mq5                                                 |
//| The single runnable test entry point. A Script (OnStart) runs    |
//| once when dropped on any chart — no ticks, no Strategy Tester,   |
//| results in the Experts journal in under a second.                |
//|                                                                  |
//| INSTALL: copy into  MQL5/Scripts/<YourProject>/                  |
//| Replace every "YourProject" below with your project namespace    |
//| (the subfolder you created under MQL5/Include/), e.g. BreakoutEA.|
//+------------------------------------------------------------------+
#include <YourProject/Testing/Asserts.mqh>

// Add one include + one call per suite as you write them:
// #include <YourProject/Testing/Suites/ExampleTests.mqh>
// #include <YourProject/Testing/Suites/RiskManagerTests.mqh>

void OnStart()
{
   ResetTestCounters();

   // RunExampleTests();
   // RunRiskManagerTests();

   TestSummary();   // prints SUMMARY + ALL TESTS PASSED / N FAILED
}
//+------------------------------------------------------------------+
