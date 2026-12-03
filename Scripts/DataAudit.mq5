//+------------------------------------------------------------------+
//| DataAudit.mq5                                                     |
//| Reports how much XAUUSD history the terminal actually holds,      |
//| plus gap statistics, so a backtest range can be chosen from       |
//| evidence instead of from an assumption.                           |
//| Writes MQL5/Files/data_audit.txt                                  |
//+------------------------------------------------------------------+
#property script_show_inputs

input string InpSymbol = "XAUUSD";
input int    InpMaxBars = 3000000;   // request cap for the history pull

void OnStart()
{
   if(!SymbolSelect(InpSymbol, true))
   {
      PrintFormat("DataAudit: cannot select %s", InpSymbol);
      return;
   }

   int fh = FileOpen("data_audit.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE)
   {
      PrintFormat("DataAudit: cannot open output file, error %d", GetLastError());
      return;
   }

   FileWrite(fh, "symbol," + InpSymbol);
   FileWrite(fh, "digits," + IntegerToString((int)SymbolInfoInteger(InpSymbol, SYMBOL_DIGITS)));
   FileWrite(fh, "contract," + DoubleToString(SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_CONTRACT_SIZE), 2));

   ENUM_TIMEFRAMES tfs[3] = {PERIOD_M1, PERIOD_M5, PERIOD_H1};
   string        names[3] = {"M1", "M5", "H1"};

   for(int i = 0; i < 3; i++)
   {
      MqlRates r[];
      int got = CopyRates(InpSymbol, tfs[i], 0, InpMaxBars, r);
      long first = (long)SeriesInfoInteger(InpSymbol, tfs[i], SERIES_FIRSTDATE);
      long last  = (long)SeriesInfoInteger(InpSymbol, tfs[i], SERIES_LASTBAR_DATE);
      long bars  = (long)SeriesInfoInteger(InpSymbol, tfs[i], SERIES_BARS_COUNT);
      FileWrite(fh, StringFormat("%s,requested=%d,received=%d,first=%s,last=%s,bars=%I64d",
                names[i], InpMaxBars, got,
                TimeToString((datetime)first, TIME_DATE),
                TimeToString((datetime)last, TIME_DATE), bars));

      //--- gap audit on the pulled series
      if(got > 1)
      {
         int gaps_1h = 0, gaps_1d = 0;
         long biggest = 0;
         datetime biggest_at = 0;
         int step = PeriodSeconds(tfs[i]);
         for(int k = 1; k < got; k++)
         {
            long d = (long)(r[k].time - r[k - 1].time);
            if(d <= step) continue;
            if(d >= 3600) gaps_1h++;
            if(d >= 86400)
            {
               gaps_1d++;
               if(d > biggest) { biggest = d; biggest_at = r[k - 1].time; }
            }
         }
         FileWrite(fh, StringFormat("%s_gaps,gaps_over_1h=%d,gaps_over_1d=%d,largest_gap_hours=%.1f,largest_gap_after=%s",
                   names[i], gaps_1h, gaps_1d, biggest / 3600.0,
                   TimeToString(biggest_at, TIME_DATE | TIME_MINUTES)));
      }
   }

   FileWrite(fh, "spread_now_points," +
             DoubleToString((SymbolInfoInteger(InpSymbol, SYMBOL_SPREAD)), 0));
   FileWrite(fh, "swap_long," + DoubleToString(SymbolInfoDouble(InpSymbol, SYMBOL_SWAP_LONG), 3));
   FileWrite(fh, "swap_short," + DoubleToString(SymbolInfoDouble(InpSymbol, SYMBOL_SWAP_SHORT), 3));
   FileWrite(fh, "stops_level_points," +
             IntegerToString((int)SymbolInfoInteger(InpSymbol, SYMBOL_TRADE_STOPS_LEVEL)));

   FileClose(fh);
   Print("DataAudit: wrote MQL5/Files/data_audit.txt");
}
