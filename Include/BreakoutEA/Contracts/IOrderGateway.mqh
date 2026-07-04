#ifndef BREAKOUTEA_IORDERGATEWAY_MQH
#define BREAKOUTEA_IORDERGATEWAY_MQH

#include "../Domain/Types.mqh"

// Order execution + reads of the EA's own (magic+symbol) state. stopLoss/takeProfit
// are final prices, 0.0 = none. Returns reflect broker acceptance.
interface IOrderGateway
{
   bool Buy (double volume, double stopLoss, double takeProfit, const string comment);
   bool Sell(double volume, double stopLoss, double takeProfit, const string comment);
   bool CloseAll();

   bool               HasPosition();
   ENUM_BREAKOUT_SIDE PositionSide();   // SIDE_NONE when flat
};

#endif // BREAKOUTEA_IORDERGATEWAY_MQH
