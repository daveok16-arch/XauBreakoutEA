//+------------------------------------------------------------------+
//| DiagConfirm.mq5                                                   |
//| Diagnostic: how often each confirmation gate passes, for the       |
//| broker feed and the imported feed side by side. Mirrors            |
//| ConfirmSignal exactly. Trades nothing, changes no rule.            |
//+------------------------------------------------------------------+
#property script_show_inputs
input ENUM_TIMEFRAMES InpTF      = PERIOD_H1;
input ENUM_TIMEFRAMES InpTrendTF = PERIOD_H4;
input int    InpFastEMA = 50, InpSlowEMA = 200;
input int    InpRSIPeriod = 14, InpAtrPeriod = 14;
input double InpLongRSIMin = 55.0, InpShortRSIMax = 45.0;
input double InpMinBodyAtr = 0.25, InpMinAtrActivity = 0.65;
input string InpFile = "diag_confirm.txt";

void Analyse(const string sym, int fh)
{
   int hef=iMA(sym,InpTrendTF,InpFastEMA,0,MODE_EMA,PRICE_CLOSE);
   int hes=iMA(sym,InpTrendTF,InpSlowEMA,0,MODE_EMA,PRICE_CLOSE);
   int hr =iRSI(sym,InpTF,InpRSIPeriod,PRICE_CLOSE);
   int ha =iATR(sym,InpTF,InpAtrPeriod);

   int bars=Bars(sym,InpTF);
   FileWrite(fh,StringFormat("=== %s %s bars=%d",sym,EnumToString(InpTF),bars));

   int n=0,cTrend=0,cRsi=0,cBody=0,cRatio=0,cAct=0,allB=0,allS=0,bull=0,bear=0;
   for(int i=bars-300; i>=1; i--)
   {
      double o=iOpen(sym,InpTF,i), c=iClose(sym,InpTF,i);
      double h=iHigh(sym,InpTF,i), l=iLow(sym,InpTF,i), range=h-l;
      if(range<=0) continue;
      double atr[],a20[],f[],s[],r[];
      ArraySetAsSeries(atr,true); ArraySetAsSeries(a20,true);
      ArraySetAsSeries(f,true); ArraySetAsSeries(s,true); ArraySetAsSeries(r,true);
      if(CopyBuffer(ha,0,i,1,atr)!=1) continue;
      if(CopyBuffer(ha,0,i,20,a20)!=20) continue;
      if(CopyBuffer(hef,0,i,1,f)!=1||CopyBuffer(hes,0,i,1,s)!=1) continue;
      if(CopyBuffer(hr,0,i,1,r)!=1) continue;
      double hc=iClose(sym,InpTrendTF,i);
      if(hc<=0) continue;
      double avg=0; for(int k=0;k<20;k++) avg+=a20[k]; avg/=20.0;
      if(avg<=0) continue;

      n++;
      bool bodyOk = MathAbs(c-o)>=atr[0]*InpMinBodyAtr;
      bool actOk  = atr[0]>=avg*InpMinAtrActivity;
      if(bodyOk) cBody++;
      if(actOk) cAct++;

      if(c>o)
      {
         bull++;
         bool trend = (f[0]>s[0] && hc>f[0]);
         bool rsi   = (r[0]>=InpLongRSIMin);
         bool ratio = ((c-l)/range>=0.65);
         if(trend) cTrend++;
         if(rsi) cRsi++;
         if(ratio) cRatio++;
         if(trend&&rsi&&bodyOk&&ratio&&actOk) allB++;
      }
      else
      {
         bear++;
         bool trend = (f[0]<s[0] && hc<f[0]);
         bool rsi   = (r[0]<=InpShortRSIMax);
         bool ratio = ((h-c)/range>=0.65);
         if(trend) cTrend++;
         if(rsi) cRsi++;
         if(ratio) cRatio++;
         if(trend&&rsi&&bodyOk&&ratio&&actOk) allS++;
      }
   }
   FileWrite(fh,StringFormat("evaluated=%d bull=%d bear=%d",n,bull,bear));
   FileWrite(fh,StringFormat("trend_ok=%d rsi_ok=%d body_ok=%d close_in_top=%d activity_ok=%d",
             cTrend,cRsi,cBody,cRatio,cAct));
   FileWrite(fh,StringFormat("ALL_LONG=%d (%.2f%% of bull)  ALL_SHORT=%d (%.2f%% of bear)",
             allB, bull>0?100.0*allB/bull:0, allS, bear>0?100.0*allS/bear:0));
}

void OnStart()
{
   int fh=FileOpen(InpFile,FILE_WRITE|FILE_TXT|FILE_ANSI);
   Analyse("XAUUSD", fh);
   Analyse("XAUUSD_HD", fh);
   FileClose(fh);
}
