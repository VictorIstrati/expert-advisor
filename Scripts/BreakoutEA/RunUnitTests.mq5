// Unit-test runner: compile (F7), drop on any chart, read results in the Experts journal.
#include "../../Include/BreakoutEA/Testing/Asserts.mqh"
#include "../../Include/BreakoutEA/Testing/Suites/RangeCalculatorTests.mqh"
#include "../../Include/BreakoutEA/Testing/Suites/BreakoutSignalTests.mqh"

void OnStart()
{
   ResetTestCounters();
   RunRangeCalculatorTests();
   RunBreakoutSignalTests();
   TestSummary();
}
