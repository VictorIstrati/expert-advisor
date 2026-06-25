//+------------------------------------------------------------------+
//| Asserts.mqh                                                      |
//| Dependency-free unit-test assertions for MQL5.                   |
//|                                                                  |
//| No external framework, no library, no license strings attached  |
//| — just a handful of helper functions you own. Include this in a  |
//| Script runner, write suites that call the ASSERT_* macros, and   |
//| read PASS/FAIL in the Experts journal.                           |
//|                                                                  |
//| The macros capture __FILE__ / __LINE__ so a failure points at    |
//| the exact source line (double-click it in MetaEditor).           |
//+------------------------------------------------------------------+
#ifndef MQL5_TESTING_ASSERTS_MQH
#define MQL5_TESTING_ASSERTS_MQH

//--- counters (globals in the runner's translation unit) ----------
int    g_testsRun    = 0;
int    g_testsFailed = 0;
string g_suiteName   = "";

void ResetTestCounters()
{
   g_testsRun    = 0;
   g_testsFailed = 0;
   g_suiteName   = "";
}

void BeginSuite(const string name)
{
   g_suiteName = name;
   PrintFormat("=== Suite: %s ===", name);
}

void RecordPass() { g_testsRun++; }

void RecordFail(const string msg, const string file, const int line)
{
   g_testsRun++;
   g_testsFailed++;
   PrintFormat("FAIL [%s] %s @ %s:%d", g_suiteName, msg, file, line);
}

//--- backing functions: call via the ASSERT_* macros below --------
void AssertTrueAt(const bool cond, const string msg, const string f, const int l)
{
   if(cond) RecordPass();
   else     RecordFail(msg + " (expected true, got false)", f, l);
}

void AssertFalseAt(const bool cond, const string msg, const string f, const int l)
{
   if(!cond) RecordPass();
   else      RecordFail(msg + " (expected false, got true)", f, l);
}

void AssertEqualsLongAt(const long expected, const long actual,
                        const string msg, const string f, const int l)
{
   if(expected == actual) RecordPass();
   else RecordFail(msg + " (expected " + IntegerToString(expected)
                   + ", got " + IntegerToString(actual) + ")", f, l);
}

// Doubles are never compared with == in MQL5. Always assert within a
// tolerance. This is THE reason a shared assert helper earns its keep.
void AssertNearAt(const double expected, const double actual, const double tol,
                  const string msg, const string f, const int l)
{
   if(MathAbs(expected - actual) <= tol) RecordPass();
   else RecordFail(msg + " (expected " + DoubleToString(expected, 10)
                   + ", got " + DoubleToString(actual, 10)
                   + ", tol " + DoubleToString(tol, 10) + ")", f, l);
}

void AssertEqualsStringAt(const string expected, const string actual,
                          const string msg, const string f, const int l)
{
   if(expected == actual) RecordPass();
   else RecordFail(msg + " (expected '" + expected + "', got '" + actual + "')", f, l);
}

//--- the API you actually call (macros inject file + line) --------
#define ASSERT_TRUE(cond, msg)           AssertTrueAt((cond), (msg), __FILE__, __LINE__)
#define ASSERT_FALSE(cond, msg)          AssertFalseAt((cond), (msg), __FILE__, __LINE__)
#define ASSERT_EQ_INT(exp, act, msg)     AssertEqualsLongAt((exp), (act), (msg), __FILE__, __LINE__)
#define ASSERT_EQ_LONG(exp, act, msg)    AssertEqualsLongAt((exp), (act), (msg), __FILE__, __LINE__)
#define ASSERT_NEAR(exp, act, tol, msg)  AssertNearAt((exp), (act), (tol), (msg), __FILE__, __LINE__)
#define ASSERT_EQ_STR(exp, act, msg)     AssertEqualsStringAt((exp), (act), (msg), __FILE__, __LINE__)

//--- print totals; returns the failure count (0 == all green) -----
int TestSummary()
{
   PrintFormat("SUMMARY: %d run, %d failed", g_testsRun, g_testsFailed);
   if(g_testsFailed == 0) Print(">>> ALL TESTS PASSED");
   else                   PrintFormat(">>> %d TEST(S) FAILED", g_testsFailed);
   return g_testsFailed;
}

#endif // MQL5_TESTING_ASSERTS_MQH
//+------------------------------------------------------------------+
