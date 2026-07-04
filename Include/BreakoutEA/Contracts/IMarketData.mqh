#ifndef BREAKOUTEA_IMARKETDATA_MQH
#define BREAKOUTEA_IMARKETDATA_MQH

// Price/symbol reads for one symbol+timeframe. shift 0 = forming bar, 1 = last closed.
interface IMarketData
{
   double High(int shift);
   double Low(int shift);
   double Close(int shift);

   double Ask();
   double Bid();
   double Point();
   int    Digits();
};

#endif // BREAKOUTEA_IMARKETDATA_MQH
