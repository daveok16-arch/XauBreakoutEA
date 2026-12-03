//+------------------------------------------------------------------+
//| ExportDaily.mq5                                                   |
//| Dumps daily XAUUSD bars to MQL5/Files/xauusd_d1.csv so the regime |
//| can be measured from prices rather than guessed from results.     |
//| Diagnostics only - it never trades and touches no EA logic.       |
//+------------------------------------------------------------------+
#property script_show_inputs

input string InpSymbol = "XAUUSD";
input datetime InpFrom = D'2021.10.01';   // extra lead-in for indicators

void OnStart()
{
   if(!SymbolSelect(InpSymbol, true))
   {
      PrintFormat("ExportDaily: cannot select %s", InpSymbol);
      return;
   }

   MqlRates r[];
   int n = CopyRates(InpSymbol, PERIOD_D1, InpFrom, TimeCurrent(), r);
   if(n <= 0)
   {
      PrintFormat("ExportDaily: no daily history, error %d", GetLastError());
      return;
   }

   int fh = FileOpen("xauusd_d1.csv", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE)
   {
      PrintFormat("ExportDaily: cannot open file, error %d", GetLastError());
      return;
   }

   FileWrite(fh, "date,open,high,low,close,volume");
   for(int i = 0; i < n; i++)
      FileWrite(fh, StringFormat("%s,%.3f,%.3f,%.3f,%.3f,%I64d",
                TimeToString(r[i].time, TIME_DATE), r[i].open, r[i].high,
                r[i].low, r[i].close, r[i].tick_volume));

   FileClose(fh);
   PrintFormat("ExportDaily: wrote %d daily bars", n);
}
