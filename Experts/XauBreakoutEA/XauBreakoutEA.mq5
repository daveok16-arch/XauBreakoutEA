//+------------------------------------------------------------------+
//|                                            XauBreakoutEA.mq5     |
//|                                                                  |
//|  A transparent XAUUSD breakout EA.                               |
//|                                                                  |
//|  Structure (deliberately layered, so each part is testable):     |
//|    1. Signal   : Donchian breakout of the prior N completed bars  |
//|    2. Filter   : confirmation (close beyond level, session, news)|
//|    3. Risk     : ATR-based stop, percent-risk sizing, hard caps  |
//|    4. Execute  : market entry on breakout, SL/TP, trailing stop   |
//|                                                                  |
//|  Design rules this EA follows on purpose:                        |
//|    - No grid. No martingale. Every position has a hard stop.     |
//|    - Size is derived from the *actual* stop distance.            |
//|    - Trading only on completed bars (no intra-bar repaint).      |
//|    - Nothing hard-coded to a broker/symbol suffix.               |
//+------------------------------------------------------------------+
#property copyright   "OpenHands"
#property version     "1.00"
#property description "XAUUSD breakout EA - hard stops, percent-risk sizing, no grid."

#include <Trade/Trade.mqh>
#include <Trade/SymbolInfo.mqh>
#include <RiskManager.mqh>
#include <NewsGuard.mqh>

//--- inputs ---------------------------------------------------------
input group "=== Signal ==="
input int    InpLookbackBars     = 60;      // Breakout lookback (bars)
input int    InpAtrPeriod        = 14;      // ATR period
input bool   InpRequireCloseOut  = true;    // Require bar close beyond level

input group "=== Confirmation filters ==="
input bool InpUseHTFTrend=true;
input ENUM_TIMEFRAMES InpTrendTF=PERIOD_H4;
input int InpFastEMA=50;
input int InpSlowEMA=200;
input bool InpUseRSIConfirm=true;
input int InpRSIPeriod=14;
input double InpLongRSIMin=55.0;
input double InpShortRSIMax=45.0;
input double InpMinBodyAtr=0.25;
input double InpMinAtrActivity=0.65;
input group "=== Risk ==="
input double InpRiskPercent      = 0.75;    // Risk per trade (% of equity)
input double InpStopAtrMult      = 1.50;    // Stop distance (x ATR)
input double InpRewardRisk       = 2.00;    // Take profit (R multiple)
input double InpMaxTotalRiskPct  = 3.00;    // Max total open risk (% equity)
input double InpMaxDailyLossPct  = 2.00;    // Max daily loss (% equity), 0=off
input int    InpMaxPositions     = 1;       // Max simultaneous positions

input group "=== Trade management ==="
input bool   InpUseTrailing      = true;    // Enable ATR trailing stop
input double InpTrailAtrMult     = 2.00;    // Trailing distance (x ATR)
input double InpTrailStartR      = 1.25;    // Start trailing after this R
input double InpBreakEvenAtR      = 1.00;    // Break-even trigger

input group "=== Filters ==="
input bool   InpUseSession       = true;    // Restrict to London/NY hours
input int    InpSessionStartHour = 7;       // Session start (server hour)
input int    InpSessionEndHour   = 20;      // Session end (server hour)
input int    InpFridayStopHour   = 20;      // Stop new trades Fri after this hour (25=off)
input double InpMaxSpreadPoints  = 60;      // Max spread in points (0=off)

input group "=== News ==="
input bool   InpUseNewsFilter    = true;    // Block around high-impact news
input int    InpNewsBeforeMin    = 15;      // Minutes before event
input int    InpNewsAfterMin     = 15;      // Minutes after event

input group "=== Execution ==="
input ulong  InpMagic            = 20261003; // Magic number
input int    InpSlippagePoints   = 30;      // Slippage (points)
input int    InpRandomSpread     = 0;       // Randomise entry by 0..N points (0=off)

//--- globals --------------------------------------------------------
CTrade         trade;
CRiskManager   risk;
CNewsGuard     news;
CSymbolInfo    sym;
int h_atr=INVALID_HANDLE;
int h_ema_fast=INVALID_HANDLE;
int h_ema_slow=INVALID_HANDLE;
int h_rsi=INVALID_HANDLE;
datetime       last_bar_time = 0;

//--- trade-event state (see OnTradeTransaction) ---------------------
ulong          g_pending_request = 0;   // request id we are still waiting to confirm

//+------------------------------------------------------------------+
int OnInit(void)
{
   if(!sym.Name(_Symbol))
      return(INIT_FAILED);
   sym.RefreshRates();

   if(!risk.Init(_Symbol))
   {
      Print("RiskManager init failed");
      return(INIT_FAILED);
   }
   if(!risk.Validate())
   {
      Print("XauBreakoutEA refused to start: symbol contract failed validation");
      return(INIT_FAILED);
   }
   news.Init(_Symbol, InpNewsBeforeMin, InpNewsAfterMin);

   h_atr=iATR(_Symbol,PERIOD_CURRENT,InpAtrPeriod);
   h_ema_fast=iMA(_Symbol,InpTrendTF,InpFastEMA,0,MODE_EMA,PRICE_CLOSE);
   h_ema_slow=iMA(_Symbol,InpTrendTF,InpSlowEMA,0,MODE_EMA,PRICE_CLOSE);
   h_rsi=iRSI(_Symbol,PERIOD_CURRENT,InpRSIPeriod,PRICE_CLOSE);
   if(h_atr==INVALID_HANDLE || h_ema_fast==INVALID_HANDLE || h_ema_slow==INVALID_HANDLE || h_rsi==INVALID_HANDLE)
   {
      Print("Failed to create ATR handle");
      return(INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   MathSrand((uint)TimeLocal() + (uint)InpMagic);   // seed once, not per tick

   PrintFormat("XauBreakoutEA init on %s, digits=%d, point=%.5f, tickvalue=%.5f",
               _Symbol, sym.Digits(), sym.Point(), sym.TickValue());
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(h_atr != INVALID_HANDLE) IndicatorRelease(h_atr);
   if(h_ema_fast != INVALID_HANDLE) IndicatorRelease(h_ema_fast);
   if(h_ema_slow != INVALID_HANDLE) IndicatorRelease(h_ema_slow);
   if(h_rsi != INVALID_HANDLE) IndicatorRelease(h_rsi);
}

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
bool NewBar(void)
{
   datetime t = (datetime)iTime(_Symbol, PERIOD_CURRENT, 0);
   if(t == last_bar_time)
      return(false);
   last_bar_time = t;
   return(true);
}

double AtrValue(void)
{
   double buf[];
   if(CopyBuffer(h_atr, 0, 0, 2, buf) < 2)
      return(0.0);
   return(buf[1]);          // last completed bar's ATR
}

bool SessionOk(void)
{
   if(!InpUseSession)
      return(true);
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_week == 0 || t.day_of_week == 6)
      return(false);
   if(t.day_of_week == 5 && InpFridayStopHour <= 23 && t.hour >= InpFridayStopHour)
      return(false);
   return(t.hour >= InpSessionStartHour && t.hour < InpSessionEndHour);
}

bool SpreadOk(void)
{
   if(InpMaxSpreadPoints <= 0.0)
      return(true);
   sym.RefreshRates();
   double spread_pts = (sym.Ask() - sym.Bid()) / sym.Point();
   return(spread_pts <= InpMaxSpreadPoints);
}

//+------------------------------------------------------------------+
//| Trailing stop: move SL to lock in profit once trade is in R      |
//+------------------------------------------------------------------+
bool ConfirmSignal(const bool buy,const double atr)
{
 if(InpUseHTFTrend){double f[],s[];ArraySetAsSeries(f,true);ArraySetAsSeries(s,true);
  if(CopyBuffer(h_ema_fast,0,1,1,f)!=1||CopyBuffer(h_ema_slow,0,1,1,s)!=1)return(false);
  double hc=iClose(_Symbol,InpTrendTF,1);
  if(buy&&!(f[0]>s[0]&&hc>f[0]))return(false);
  if(!buy&&!(f[0]<s[0]&&hc<f[0]))return(false);}
 if(InpUseRSIConfirm){double r[];ArraySetAsSeries(r,true);if(CopyBuffer(h_rsi,0,1,1,r)!=1)return(false);
  if(buy&&r[0]<InpLongRSIMin)return(false);if(!buy&&r[0]>InpShortRSIMax)return(false);}
 double o=iOpen(_Symbol,PERIOD_CURRENT,1),c=iClose(_Symbol,PERIOD_CURRENT,1);
 double h=iHigh(_Symbol,PERIOD_CURRENT,1),l=iLow(_Symbol,PERIOD_CURRENT,1),range=h-l;
 if(range<=0||MathAbs(c-o)<atr*InpMinBodyAtr)return(false);
 if(buy&&(c<=o||(c-l)/range<0.65))return(false);
 if(!buy&&(c>=o||(h-c)/range<0.65))return(false);
 double a[];ArraySetAsSeries(a,true);if(CopyBuffer(h_atr,0,1,20,a)!=20)return(false);
 double avg=0;for(int i=0;i<20;i++)avg+=a[i];avg/=20.0;
 if(avg<=0||atr<avg*InpMinAtrActivity)return(false);return(true);
}

void ManageTrailing(const double atr)
{
   if(!InpUseTrailing || atr <= 0.0)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      double open   = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl     = PositionGetDouble(POSITION_SL);
      double tp     = PositionGetDouble(POSITION_TP);
      long   type   = PositionGetInteger(POSITION_TYPE);
      double point  = sym.Point();
      double trail=InpTrailAtrMult*atr;
      double initial_risk=(tp>0.0&&InpRewardRisk>0.0)?MathAbs(tp-open)/InpRewardRisk:MathAbs(open-sl);
      if(initial_risk<=0.0)continue;

      if(type == POSITION_TYPE_BUY)
      {
         double profit_dist=sym.Bid()-open;
         if(profit_dist>=InpBreakEvenAtR*initial_risk && sl<open)
         { double be=NormalizeDouble(open+point,sym.Digits()); if(be<sym.Bid() && trade.PositionModify(ticket,be,tp)) sl=be; }
         if(profit_dist<InpTrailStartR*initial_risk) continue;
         double new_sl = sym.Bid() - trail;
         if(new_sl > sl + point && new_sl < sym.Bid())
            trade.PositionModify(ticket, NormalizeDouble(new_sl, sym.Digits()), tp);
      }
      else if(type == POSITION_TYPE_SELL)
      {
         double profit_dist=open-sym.Ask();
         if(profit_dist>=InpBreakEvenAtR*initial_risk && (sl==0.0 || sl>open))
         { double be=NormalizeDouble(open-point,sym.Digits()); if(be>sym.Ask() && trade.PositionModify(ticket,be,tp)) sl=be; }
         if(profit_dist<InpTrailStartR*initial_risk) continue;
         double new_sl = sym.Ask() + trail;
         if((sl == 0.0 || new_sl < sl - point) && new_sl > sym.Ask())
            trade.PositionModify(ticket, NormalizeDouble(new_sl, sym.Digits()), tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Signal: Donchian breakout of prior N bars, buffered by ATR       |
//+------------------------------------------------------------------+
void OnTick(void)
{
   double atr = AtrValue();
   if(atr <= 0.0)
      return;

   ManageTrailing(atr);          // responsive: runs on every tick

   if(!NewBar())                 // signal logic only on completed bars
      return;

   //--- account guards
   if(risk.DailyLossBreached((long)InpMagic, InpMaxDailyLossPct))
   {
      Print("XauBreakoutEA: entry blocked by daily loss limit");
      return;
   }
   if(risk.CountPositions((long)InpMagic) >= InpMaxPositions)
   {
      Print("XauBreakoutEA: entry blocked by maximum position limit");
      return;
   }
   if(!SessionOk())
   {
      Print("XauBreakoutEA: entry blocked by trading session filter (server time)");
      return;
   }
   if(!SpreadOk())
   {
      Print("XauBreakoutEA: entry blocked by maximum spread filter");
      return;
   }
   if(InpUseNewsFilter && news.IsBlocked())
   {
      Print("XauBreakoutEA: entry blocked by high-impact news filter");
      return;
   }

   //--- Donchian channel from bars *before* the breakout bar (shift 2),
   //    so the channel never includes the bar whose close we test.
   int    highest = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpLookbackBars, 2);
   int    lowest  = iLowest (_Symbol, PERIOD_CURRENT, MODE_LOW,  InpLookbackBars, 2);
   if(highest < 0 || lowest < 0)
      return;

   double hi = iHigh(_Symbol, PERIOD_CURRENT, highest);
   double lo = iLow (_Symbol, PERIOD_CURRENT, lowest);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);

   bool long_ok  = InpRequireCloseOut ? (close1 > hi)
                                      : (iHigh(_Symbol, PERIOD_CURRENT, 1) > hi);
   bool short_ok = InpRequireCloseOut ? (close1 < lo)
                                      : (iLow(_Symbol, PERIOD_CURRENT, 1) < lo);

   if(!long_ok && !short_ok)
   {
      PrintFormat("XauBreakoutEA: no breakout on completed bar; close=%.2f, upper=%.2f, lower=%.2f",
                  close1, hi, lo);
      return;
   }

   if(long_ok&&!ConfirmSignal(true,atr)){Print("XauBreakoutEA: bullish breakout rejected by confirmation filters");return;}
   if(short_ok&&!ConfirmSignal(false,atr)){Print("XauBreakoutEA: bearish breakout rejected by confirmation filters");return;}

   //--- risk budget check (only if a cap is set)
   double use_risk = InpRiskPercent;
   if(InpMaxTotalRiskPct > 0.0)
   {
      double budget_pct = risk.RemainingRiskBudgetPercent((long)InpMagic, InpMaxTotalRiskPct);
      use_risk = MathMin(InpRiskPercent, budget_pct);
   }
   if(use_risk <= 0.0)
   {
      Print("XauBreakoutEA: entry blocked because no risk budget remains");
      return;
   }

   double stop_pts = (InpStopAtrMult * atr) / sym.Point();
   double lots     = risk.LotsForRisk(use_risk, stop_pts);
   if(lots <= 0.0)
   {
      Print("XauBreakoutEA: calculated safe lot size is below broker minimum; trade skipped to protect risk limit");
      return;
   }

   double buffer_pts = (InpRandomSpread > 0)
                       ? (double)(MathRand() % (InpRandomSpread + 1))
                       : 0.0;

   if(long_ok)
   {
      double entry = NormalizeDouble(sym.Ask() + buffer_pts * sym.Point(), sym.Digits());
      double sl    = NormalizeDouble(entry - InpStopAtrMult * atr, sym.Digits());
      double tp    = NormalizeDouble(entry + InpRewardRisk * InpStopAtrMult * atr, sym.Digits());
      MqlTradeResult trade_result;
      if(trade.Buy(lots, _Symbol, 0.0, sl, tp, "XauBreakout"))
      {
         trade.Result(trade_result);
         g_pending_request = trade_result.request_id;
      }
      else
         Print("XauBreakoutEA entry rejected: ", trade.ResultRetcodeDescription());
   }
   else if(short_ok)
   {
      double entry = NormalizeDouble(sym.Bid() - buffer_pts * sym.Point(), sym.Digits());
      double sl    = NormalizeDouble(entry + InpStopAtrMult * atr, sym.Digits());
      double tp    = NormalizeDouble(entry - InpRewardRisk * InpStopAtrMult * atr, sym.Digits());
      MqlTradeResult trade_result;
      if(trade.Sell(lots, _Symbol, 0.0, sl, tp, "XauBreakout"))
      {
         trade.Result(trade_result);
         g_pending_request = trade_result.request_id;
      }
      else
         Print("XauBreakoutEA entry rejected: ", trade.ResultRetcodeDescription());
   }
}

//+------------------------------------------------------------------+
//| Trade transactions                                               |
//|                                                                  |
//| The terminal may report a request's stages (accepted, order      |
//| placed, deal executed, position opened) in any order, so we do   |
//| not assume a sequence. We only:                                  |
//|   - confirm that the position we asked for actually appeared      |
//|   - record server rejections so they are visible, not silent      |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   //--- surface a rejection for the request we were waiting on
   if(trans.type == TRADE_TRANSACTION_REQUEST && result.request_id == g_pending_request)
   {
      if(result.retcode != TRADE_RETCODE_DONE && result.retcode != TRADE_RETCODE_PLACED)
      {
         PrintFormat("XauBreakoutEA request %I64u rejected: %d (%s)",
                     result.request_id, result.retcode, result.comment);
         g_pending_request = 0;
      }
   }

   //--- confirm the entry: a deal for our symbol/order actually executed
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD && trans.symbol == _Symbol)
   {
      if(trans.order == g_pending_request && g_pending_request != 0)
      {
         PrintFormat("XauBreakoutEA entry confirmed: deal %I64u, price %.2f, vol %.2f",
                     trans.deal, trans.price, trans.volume);
         g_pending_request = 0;
      }
   }
}

//+------------------------------------------------------------------+
//| Custom optimisation criterion: prefer return, punish drawdown    |
//+------------------------------------------------------------------+
double OnTester(void)
{
   double profit = TesterStatistics(STAT_PROFIT);
   double dd_pct = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   double trades = TesterStatistics(STAT_TRADES);
   double pf     = TesterStatistics(STAT_PROFIT_FACTOR);

   if(trades < 30 || dd_pct <= 0.0)
      return(0.0);
   if(pf < 1.1)
      return(0.0);
   return(profit / dd_pct);
}
//+------------------------------------------------------------------+
