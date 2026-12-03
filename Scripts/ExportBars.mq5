//+------------------------------------------------------------------+
//| ExportBars.mq5                                                    |
//| Dumps bars for one symbol and timeframe to MQL5/Files/<name>.csv  |
//| so regime can be measured from prices rather than guessed from    |
//| results. Diagnostics only - it never trades and touches no EA.    |
//+------------------------------------------------------------------+
#property script_show_inputs

input string          InpSymbol = "XAUUSD";
input ENUM_TIMEFRAMES InpTF     = PERIOD_D1;
input string          InpFile   = "xauusd_d1.csv";
input datetime        InpFrom   = D'2021.10.01';   // lead-in for indicators

void OnStart()
{
   if(!SymbolSelect(InpSymbol, true))
   {
      PrintFormat("ExportBars: cannot select %s", InpSymbol);
      return;
   }

   MqlRates r[];
   int n = CopyRates(InpSymbol, InpTF, InpFrom, TimeCurrent(), r);
   if(n <= 0)
   {
      PrintFormat("ExportBars: no history, error %d", GetLastError());
      return;
   }

   int fh = FileOpen(InpFile, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE)
   {
      PrintFormat("ExportBars: cannot open %s, error %d", InpFile, GetLastError());
      return;
   }

   FileWrite(fh, "time,open,high,low,close,volume");
   for(int i = 0; i < n; i++)
      FileWrite(fh, StringFormat("%s,%.3f,%.3f,%.3f,%.3f,%I64d",
                TimeToString(r[i].time, TIME_DATE | TIME_MINUTES), r[i].open,
                r[i].high, r[i].low, r[i].close, r[i].tick_volume));

   FileClose(fh);
   PrintFormat("ExportBars: wrote %d bars to %s", n, InpFile);
}
