//+------------------------------------------------------------------+
//|                                            XauBreakoutEA.mq5     |
//|                                                                  |
//|  A transparent XAUUSD breakout EA.                               |
//|                                                                  |
//|  Structure (deliberately layered, so each part is testable):     |
//|    1. Signal   : Donchian breakout and/or impulse-bar momentum    |
//|    2. Filter   : confirmation (close beyond level, session, news) |
//|    3. Risk     : ATR-based stop, percent-risk sizing, hard caps  |
//|    4. Execute  : market entry on signal, SL/TP, trailing stop     |
//|                                                                  |
//|  Scalping-grade controls (added after the MQL5 Market scan):      |
//|    - Relative cost gate: skip trades whose spread+fees exceed a   |
//|      fixed fraction of R. This is what separates a scalp that     |
//|      clears its costs from one that pays the broker.              |
//|    - Optional time stop: dead scalps are closed, not held.        |
//|                                                                  |
//|  Design rules this EA follows on purpose:                        |
//|    - No grid. No martingale. Every position has a hard stop.     |
//|    - Size is derived from the *actual* stop distance.            |
//|    - Trading only on completed bars (no intra-bar repaint).      |
//|    - Nothing hard-coded to a broker/symbol suffix.               |
//+------------------------------------------------------------------+
#property copyright   "OpenHands"
#property version     "1.22"
#property description "XAUUSD EA - M5 scalping (S/R breakout+retest) or H1 breakout. Hard stops, percent-risk sizing, no grid."

#include <Trade/Trade.mqh>
#include <Trade/SymbolInfo.mqh>
#include <RiskManager.mqh>
#include <NewsGuard.mqh>

//--- inputs ---------------------------------------------------------
input group "=== Strategy engine ==="
enum ENUM_EA_MODE
{
   MODE_BREAKOUT_H1,   // Donchian breakout on the chart TF (legacy)
   MODE_SCALP_M5       // Pivot S/R breakout + retest, EMA/RSI confirmed
};
input ENUM_EA_MODE InpMode = MODE_SCALP_M5;  // Strategy engine

input group "=== Signal ==="
input int    InpLookbackBars     = 60;      // Breakout lookback (bars)
input int    InpAtrPeriod        = 14;      // ATR period
input bool   InpRequireCloseOut  = true;    // Require bar close beyond level

input group "=== Signal mode ==="
enum ENUM_SIGNAL_MODE { SIGNAL_BREAKOUT, SIGNAL_MOMENTUM, SIGNAL_BOTH };
input ENUM_SIGNAL_MODE InpSignalMode = SIGNAL_BREAKOUT; // Entry family
input double InpImpulseAtr       = 0.80;    // Momentum: min impulse body (x ATR)

input group "=== Scalp: support/resistance ==="
input int    InpSRPivotWing      = 3;       // Pivot wing (bars each side)
input int    InpSRLookbackBars   = 120;     // S/R scan depth (bars)
input double InpSRBufferAtr      = 0.15;    // Breakout buffer (x ATR)
input double InpSRRetestTolAtr   = 0.35;    // Retest tolerance (x ATR)
input int    InpSRRetestWindow   = 12;      // Bars to look back for the breakout
input bool   InpAllowSRBreakout  = true;    // Allow breakout entries
input bool   InpAllowSRetest     = true;    // Allow retest entries

input group "=== Scalp: frequency ==="
input int    InpMaxTradesPerDay  = 8;       // Max entries per day (0=unlimited)
input int    InpMinBarsBetween   = 4;       // Min completed bars between entries (0=off)

input group "=== Scalp: volatility ==="
input double InpMinAtrPercent    = 0.02;    // Min ATR as % of price (0=off)
input double InpMaxAtrPercent    = 0.80;    // Max ATR as % of price (0=off)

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
input int    InpTimeStopBars     = 0;       // Close after N bars if below MinR (0=off)
input double InpTimeStopMinR     = 0.30;    // Time-stop profit threshold (R)

input group "=== Filters ==="
input bool   InpUseSession       = true;    // Restrict to London/NY hours
input int    InpSessionStartHour = 7;       // Session start (server hour)
input int    InpSessionEndHour   = 20;      // Session end (server hour)
input int    InpFridayStopHour   = 20;      // Stop new trades Fri after this hour (25=off)
input double InpMaxSpreadPoints  = 0;       // Hard spread cap in points (0=off; digit-dependent)
input double InpMaxCostR         = 0.08;    // Max (spread+fee)/stop as R fraction (0=off)
input double InpCommPerLotUSD    = 0.0;     // Round-turn commission per lot (USD, cost gate)

input group "=== News ==="
input bool   InpUseNewsFilter    = true;    // Block around high-impact news
input int    InpNewsBeforeMin    = 15;      // Minutes before event
input int    InpNewsAfterMin     = 15;      // Minutes after event

input group "=== Safety ==="
input bool   InpDemoOnly        = true;     // Refuse to trade a live-money account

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
ENUM_TIMEFRAMES g_trend_tf = PERIOD_H4;  // TF the EMA pair is built on
datetime       g_last_entry_time = 0;
int            g_trades_today = 0;
int            g_trade_day = -1;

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

   //--- scalp mode reads trend off the chart TF (M5); legacy keeps H4
   g_trend_tf = (InpMode == MODE_SCALP_M5) ? PERIOD_CURRENT : InpTrendTF;

   h_atr=iATR(_Symbol,PERIOD_CURRENT,InpAtrPeriod);
   h_ema_fast=iMA(_Symbol,g_trend_tf,InpFastEMA,0,MODE_EMA,PRICE_CLOSE);
   h_ema_slow=iMA(_Symbol,g_trend_tf,InpSlowEMA,0,MODE_EMA,PRICE_CLOSE);
   h_rsi=iRSI(_Symbol,PERIOD_CURRENT,InpRSIPeriod,PRICE_CLOSE);
   if(h_atr==INVALID_HANDLE || h_ema_fast==INVALID_HANDLE || h_ema_slow==INVALID_HANDLE || h_rsi==INVALID_HANDLE)
   {
      Print("Failed to create ATR handle");
      return(INIT_FAILED);
   }

   //--- hard stop on the account type: this EA is demo-tested only
   ENUM_ACCOUNT_TRADE_MODE acc_mode = (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(InpDemoOnly && acc_mode != ACCOUNT_TRADE_MODE_DEMO)
   {
      PrintFormat("XauBreakoutEA refused to start: account %I64d is %s and InpDemoOnly is true.",
                  (long)AccountInfoInteger(ACCOUNT_LOGIN),
                  (acc_mode == ACCOUNT_TRADE_MODE_CONTEST ? "a contest account" : "a REAL-money account"));
      return(INIT_FAILED);
   }
   PrintFormat("XauBreakoutEA account check: %I64d, %s, balance %.2f, leverage 1:%I64d",
               (long)AccountInfoInteger(ACCOUNT_LOGIN),
               (acc_mode == ACCOUNT_TRADE_MODE_DEMO ? "DEMO" : "NOT DEMO"),
               AccountInfoDouble(ACCOUNT_BALANCE),
               (long)AccountInfoInteger(ACCOUNT_LEVERAGE));

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   MathSrand((uint)TimeLocal() + (uint)InpMagic);   // seed once, not per tick

   PrintFormat("XauBreakoutEA init on %s, digits=%d, point=%.5f, tickvalue=%.5f",
               _Symbol, sym.Digits(), sym.Point(), sym.TickValue());
   PrintFormat("XauBreakoutEA mode=%s, trendTF=%s, EMA %d/%d, risk=%.2f%%, stop=%.2fxATR, RR=%.2f, minLot=%.2f, equity=%.2f",
               (InpMode == MODE_SCALP_M5 ? "SCALP_M5" : "BREAKOUT"),
               EnumToString(g_trend_tf), InpFastEMA, InpSlowEMA, InpRiskPercent,
               InpStopAtrMult, InpRewardRisk, sym.LotsMin(),
               AccountInfoDouble(ACCOUNT_EQUITY));

   if(InpMode == MODE_SCALP_M5)
      Print("XauBreakoutEA note: SCALP_M5 runs the trend EMA on the chart TF, so InpTrendTF is inactive. "
            "InpLookbackBars, InpSignalMode, InpImpulseAtr and InpRequireCloseOut belong to MODE_BREAKOUT_H1 and are ignored.");

   //--- tell the user up front when the broker minimum makes trading impossible
   double atr0 = AtrValue();
   if(atr0 > 0.0 && sym.TickSize() > 0.0)
   {
      double stop0        = InpStopAtrMult * atr0;
      double min_lot_risk = stop0 * sym.TickValue() / sym.TickSize() * sym.LotsMin();
      double equity       = AccountInfoDouble(ACCOUNT_EQUITY);
      double budget       = equity * InpRiskPercent / 100.0;
      if(min_lot_risk > budget)
         PrintFormat("XauBreakoutEA WARNING: minimum %.2f lot risks %.2f over a %.2f stop, but %.2f%% of %.2f equity is %.2f. Signals will be skipped until balance grows or the stop tightens.",
                     sym.LotsMin(), min_lot_risk, stop0, InpRiskPercent, equity, budget);
      else
         PrintFormat("XauBreakoutEA sizing OK: minimum lot risks %.2f vs budget %.2f", min_lot_risk, budget);
   }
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
//| Cost gate: refuse trades whose spread+fees eat too much of R.    |
//| A fixed point cap cannot tell a 3-pip scalp from a 40-pip swing; |
//| this compares the real cost against the actual stop distance, so |
//| fast timeframes that cannot clear their costs simply do not trade|
//+------------------------------------------------------------------+
bool CostGateOk(const double atr)
{
   if(InpMaxCostR <= 0.0)
      return(true);
   double stop_dist = InpStopAtrMult * atr;
   if(stop_dist <= 0.0)
      return(false);

   sym.RefreshRates();
   double spread_price = sym.Ask() - sym.Bid();
   double comm_price   = 0.0;
   double contract     = sym.ContractSize();
   if(InpCommPerLotUSD > 0.0 && contract > 0.0)
      comm_price = InpCommPerLotUSD / contract;

   double cost_r = (spread_price + comm_price) / stop_dist;
   if(cost_r > InpMaxCostR)
   {
      PrintFormat("XauBreakoutEA: entry blocked by cost gate (cost %.3fR > max %.3fR; spread %.2f, stop %.2f)",
                  cost_r, InpMaxCostR, spread_price, stop_dist);
      return(false);
   }
   return(true);
}

//+------------------------------------------------------------------+
//| Volatility band. ATR as a percentage of price means the same     |
//| thing on any instrument and digit convention, unlike raw points. |
//+------------------------------------------------------------------+
bool VolatilityOk(const double atr)
{
   if(atr <= 0.0)
      return(false);
   double price = sym.Bid();
   if(price <= 0.0)
      return(false);

   double atr_pct = 100.0 * atr / price;
   if(InpMinAtrPercent > 0.0 && atr_pct < InpMinAtrPercent)
   {
      PrintFormat("XauBreakoutEA: entry blocked by low volatility (ATR %.2f = %.3f%% of price, min %.3f%%)",
                  atr, atr_pct, InpMinAtrPercent);
      return(false);
   }
   if(InpMaxAtrPercent > 0.0 && atr_pct > InpMaxAtrPercent)
   {
      PrintFormat("XauBreakoutEA: entry blocked by volatility spike (ATR %.2f = %.3f%% of price, max %.3f%%)",
                  atr, atr_pct, InpMaxAtrPercent);
      return(false);
   }
   return(true);
}

//+------------------------------------------------------------------+
//| Frequency caps: a scalper that fires on every bar is paying the  |
//| spread, not trading an edge.                                     |
//+------------------------------------------------------------------+
bool FrequencyOk(void)
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_year != g_trade_day)
   {
      g_trade_day    = t.day_of_year;
      g_trades_today = 0;
   }

   if(InpMaxTradesPerDay > 0 && g_trades_today >= InpMaxTradesPerDay)
   {
      PrintFormat("XauBreakoutEA: entry blocked by daily trade cap (%d taken today)", g_trades_today);
      return(false);
   }

   if(InpMinBarsBetween > 0 && g_last_entry_time > 0)
   {
      int bars = iBarShift(_Symbol, PERIOD_CURRENT, g_last_entry_time, false);
      if(bars >= 0 && bars < InpMinBarsBetween)
      {
         PrintFormat("XauBreakoutEA: entry blocked by spacing rule (%d bars since last entry, min %d)",
                     bars, InpMinBarsBetween);
         return(false);
      }
   }
   return(true);
}

//+------------------------------------------------------------------+
//| Four levels, all pivot-based, all from completed bars:           |
//|   res_above        nearest pivot high above price (resistance)   |
//|   sup_below        nearest pivot low  below price (support)      |
//|   broken_res_below pivot high below price - already broken up,   |
//|                    so it can hold as support on a retest         |
//|   broken_sup_above pivot low above price - already broken down,  |
//|                    so it can cap price on a retest               |
//| Tracking the type of each level is what makes a retest mean      |
//| something. The previous version tested "did any recent bar close |
//| above the level", which is trivially true for a level below      |
//| price, so every touch qualified.                                 |
//+------------------------------------------------------------------+
bool FindLevels(double &res_above, double &sup_below,
                double &broken_res_below, double &broken_sup_above)
{
   res_above = 0.0; sup_below = 0.0;
   broken_res_below = 0.0; broken_sup_above = 0.0;

   int need = InpSRLookbackBars + 2 * InpSRPivotWing + 2;
   if(Bars(_Symbol, PERIOD_CURRENT) < need)
      return(false);

   double price = iClose(_Symbol, PERIOD_CURRENT, 1);
   int    from  = InpSRPivotWing + 2;
   int    to    = InpSRLookbackBars + InpSRPivotWing;
   int    recent_to = MathMin(to, InpSRRetestWindow + InpSRPivotWing);

   for(int i = from; i <= to; i++)
   {
      double h = iHigh(_Symbol, PERIOD_CURRENT, i);
      double l = iLow (_Symbol, PERIOD_CURRENT, i);
      bool is_high = true, is_low = true;

      for(int k = 1; k <= InpSRPivotWing; k++)
      {
         if(iHigh(_Symbol, PERIOD_CURRENT, i - k) >= h || iHigh(_Symbol, PERIOD_CURRENT, i + k) >= h)
            is_high = false;
         if(iLow(_Symbol, PERIOD_CURRENT, i - k) <= l || iLow(_Symbol, PERIOD_CURRENT, i + k) <= l)
            is_low = false;
         if(!is_high && !is_low)
            break;
      }

      if(is_high)
      {
         if(h > price)
         {
            if(res_above == 0.0 || h < res_above) res_above = h;
         }
         else if(i <= recent_to && (broken_res_below == 0.0 || h > broken_res_below))
            broken_res_below = h;
      }
      if(is_low)
      {
         if(l < price)
         {
            if(sup_below == 0.0 || l > sup_below) sup_below = l;
         }
         else if(i <= recent_to && (broken_sup_above == 0.0 || l < broken_sup_above))
            broken_sup_above = l;
      }
   }
   return(res_above > 0.0 || sup_below > 0.0 || broken_res_below > 0.0 || broken_sup_above > 0.0);
}

//+------------------------------------------------------------------+
//| Scalp signals, completed bar only:                               |
//|   breakout long  - close above nearest resistance + buffer       |
//|   breakout short - close below nearest support - buffer          |
//|   retest long    - price dips into a broken pivot high and closes |
//|                    back above it                                 |
//|   retest short   - price rallies into a broken pivot low and      |
//|                    closes back below it                          |
//+------------------------------------------------------------------+
void ScalpSignals(const double atr, bool &long_ok, bool &short_ok)
{
   long_ok  = false;
   short_ok = false;

   double res_above = 0.0, sup_below = 0.0, broken_res = 0.0, broken_sup = 0.0;
   if(!FindLevels(res_above, sup_below, broken_res, broken_sup))
   {
      Print("XauBreakoutEA: no scalp signal - not enough bars for S/R detection");
      return;
   }

   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   double open1  = iOpen (_Symbol, PERIOD_CURRENT, 1);
   double high1  = iHigh (_Symbol, PERIOD_CURRENT, 1);
   double low1   = iLow  (_Symbol, PERIOD_CURRENT, 1);
   double buffer = InpSRBufferAtr    * atr;
   double tol    = InpSRRetestTolAtr * atr;

   if(InpAllowSRBreakout)
   {
      if(res_above > 0.0 && close1 > res_above + buffer && close1 > open1) long_ok  = true;
      if(sup_below > 0.0 && close1 < sup_below - buffer && close1 < open1) short_ok = true;
   }

   if(!long_ok && !short_ok && InpAllowSRetest)
   {
      if(broken_res > 0.0 && low1 <= broken_res + tol && close1 > broken_res && close1 > open1)
         long_ok = true;
      if(!long_ok && broken_sup > 0.0 && high1 >= broken_sup - tol && close1 < broken_sup && close1 < open1)
         short_ok = true;
   }

   if(!long_ok && !short_ok)
      PrintFormat("XauBreakoutEA: no scalp signal; close=%.2f res=%.2f sup=%.2f brokenRes=%.2f brokenSup=%.2f atr=%.2f",
                  close1, res_above, sup_below, broken_res, broken_sup, atr);
}

//+------------------------------------------------------------------+
//| Trailing stop: move SL to lock in profit once trade is in R      |
//+------------------------------------------------------------------+
bool ConfirmSignal(const bool buy,const double atr)
{
 if(InpUseHTFTrend){double f[],s[];ArraySetAsSeries(f,true);ArraySetAsSeries(s,true);
  if(CopyBuffer(h_ema_fast,0,1,1,f)!=1||CopyBuffer(h_ema_slow,0,1,1,s)!=1)return(false);
  double hc=iClose(_Symbol,g_trend_tf,1);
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

//+------------------------------------------------------------------+
//| Time stop: a scalp that has not moved in N bars is dead money.    |
//| Close it if it is still below MinR after the bar budget expires.  |
//+------------------------------------------------------------------+
void ManageTimeStop(void)
{
   if(InpTimeStopBars <= 0)
      return;

   int sec_per_bar = PeriodSeconds(PERIOD_CURRENT);
   if(sec_per_bar <= 0)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;

      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      if(TimeCurrent() - opened < (long)InpTimeStopBars * sec_per_bar)
         continue;

      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      long   type = PositionGetInteger(POSITION_TYPE);
      double initial_risk = (tp > 0.0 && InpRewardRisk > 0.0) ? MathAbs(tp - open) / InpRewardRisk
                                                              : MathAbs(open - sl);
      if(initial_risk <= 0.0)
         continue;

      double r_now = (type == POSITION_TYPE_BUY ? (sym.Bid() - open) : (open - sym.Ask())) / initial_risk;
      if(r_now >= InpTimeStopMinR)
         continue;

      if(trade.PositionClose(ticket))
         PrintFormat("XauBreakoutEA: time stop closed %I64u after %d bars at %.2fR",
                     ticket, InpTimeStopBars, r_now);
   }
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
//| Signal: breakout and/or impulse-bar momentum, per InpSignalMode   |
//+------------------------------------------------------------------+
void OnTick(void)
{
   //--- ManageTrailing reads sym.Bid()/Ask() on every tick, and it runs
   //--- before the filter helpers below refresh the symbol. Without this
   //--- the trailing stop acts on the prices cached by the previous tick.
   sym.RefreshRates();

   double atr = AtrValue();
   if(atr <= 0.0)
      return;

   ManageTrailing(atr);          // responsive: runs on every tick

   if(!NewBar())                 // signal logic only on completed bars
      return;

   ManageTimeStop();             // bar-granular, so it belongs here not per tick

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
   if(!CostGateOk(atr))
      return;
   if(InpUseNewsFilter && news.IsBlocked())
   {
      Print("XauBreakoutEA: entry blocked by high-impact news filter");
      return;
   }
   if(!VolatilityOk(atr))
      return;
   if(!FrequencyOk())
      return;

   bool long_ok = false, short_ok = false;

   if(InpMode == MODE_SCALP_M5)
   {
      ScalpSignals(atr, long_ok, short_ok);
   }
   else
   {
      //--- Donchian channel from bars *before* the breakout bar (shift 2),
      //    so the channel never includes the bar whose close we test.
      int    highest = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpLookbackBars, 2);
      int    lowest  = iLowest (_Symbol, PERIOD_CURRENT, MODE_LOW,  InpLookbackBars, 2);
      if(highest < 0 || lowest < 0)
         return;

      double hi = iHigh(_Symbol, PERIOD_CURRENT, highest);
      double lo = iLow (_Symbol, PERIOD_CURRENT, lowest);
      double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
      double open1  = iOpen (_Symbol, PERIOD_CURRENT, 1);

      bool breakout_long  = InpRequireCloseOut ? (close1 > hi)
                                               : (iHigh(_Symbol, PERIOD_CURRENT, 1) > hi);
      bool breakout_short = InpRequireCloseOut ? (close1 < lo)
                                               : (iLow(_Symbol, PERIOD_CURRENT, 1) < lo);

      //--- momentum: a completed impulse bar larger than InpImpulseAtr * ATR
      double body   = close1 - open1;
      bool mom_long = (body  >  InpImpulseAtr * atr);
      bool mom_short= (-body >  InpImpulseAtr * atr);

      switch(InpSignalMode)
      {
         case SIGNAL_BREAKOUT: long_ok = breakout_long;  short_ok = breakout_short;  break;
         case SIGNAL_MOMENTUM: long_ok = mom_long;       short_ok = mom_short;       break;
         case SIGNAL_BOTH:     long_ok = breakout_long || mom_long;
                               short_ok = breakout_short || mom_short;              break;
      }

      if(!long_ok && !short_ok)
      {
         PrintFormat("XauBreakoutEA: no signal on completed bar; close=%.2f, upper=%.2f, lower=%.2f, body=%.2f",
                     close1, hi, lo, body);
         return;
      }
   }

   if(!long_ok && !short_ok)
      return;

   if(long_ok&&!ConfirmSignal(true,atr)){Print("XauBreakoutEA: bullish signal rejected by confirmation filters");return;}
   if(short_ok&&!ConfirmSignal(false,atr)){Print("XauBreakoutEA: bearish signal rejected by confirmation filters");return;}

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

   //--- size from the broker's own profit calculation at the real entry and
   //--- stop prices, so the budget is what the terminal will actually book
   bool   is_buy    = long_ok;
   double entry_px  = is_buy ? sym.Ask() : sym.Bid();
   double stop_dist = InpStopAtrMult * atr;
   double sl_px     = is_buy ? entry_px - stop_dist : entry_px + stop_dist;
   double stops_level = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(stops_level > 0.0 && stop_dist / sym.Point() < stops_level)
   {
      PrintFormat("XauBreakoutEA: entry skipped - stop %.0f points is inside the broker minimum of %.0f points",
                  stop_dist / sym.Point(), stops_level);
      return;
   }

   double lots      = risk.LotsForRiskAtPrices(use_risk, entry_px, sl_px, is_buy);
   if(lots <= 0.0)
   {
      double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
      double budget   = equity * use_risk / 100.0;
      double per_lot  = 0.0;
      risk.LossPerLot(entry_px, sl_px, is_buy, per_lot);
      double min_risk = per_lot * sym.LotsMin();
      PrintFormat("XauBreakoutEA: trade skipped - %.2f%% of %.2f equity is %.2f, but the minimum %.2f lot risks %.2f over a %.2f stop (%.0f points). Need %.2f more risk budget or a %.0f%% tighter stop.",
                  use_risk, equity, budget, sym.LotsMin(), min_risk, stop_dist,
                  stop_dist / sym.Point(), MathMax(0.0, min_risk - budget),
                  (min_risk > 0.0 ? 100.0 * (1.0 - budget / min_risk) : 0.0));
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
         g_last_entry_time = TimeCurrent();
         g_trades_today++;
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
         g_last_entry_time = TimeCurrent();
         g_trades_today++;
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
