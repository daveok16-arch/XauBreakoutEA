//+------------------------------------------------------------------+
//| ImportSymbol.mq5                                                  |
//| Builds custom MT5 symbols from an independent M1 CSV so the real  |
//| EA can be tested on data from another source.                     |
//| CSV: time,open,high,low,close (server time, YYYY.MM.DD HH:MM:SS)  |
//| Two symbols are built so spread sensitivity can be measured:      |
//|   <base>      -> InpSpreadMain points                             |
//|   <base>+25   -> InpSpreadWide points                             |
//+------------------------------------------------------------------+
#property script_show_inputs

input string InpSymbol     = "XAUUSD_HD";
input string InpBase       = "XAUUSD";
input string InpFile       = "xauusd_m1_server.csv";
input int    InpSpreadMain = 140;     // points, 0.001 each -> $0.14
input int    InpSpreadWide = 250;     // points -> $0.25
input double InpSwapLong   = -572.8;  // points per lot per day
input double InpSwapShort  = 0.0;

bool BuildSymbol(const string name, const int spread, MqlRates &rates[], const int n, int &sh)
{
   CustomSymbolDelete(name);   // stale bars would otherwise merge into the new series
   bool created = CustomSymbolCreate(name, "Custom", InpBase);
   FileWrite(sh, StringFormat("%s create=%s err=%d", name, created ? "true" : "false", GetLastError()));

   CustomSymbolSetInteger(name, SYMBOL_DIGITS, 3);
   CustomSymbolSetDouble(name, SYMBOL_POINT, 0.001);
   CustomSymbolSetDouble(name, SYMBOL_TRADE_TICK_SIZE, 0.001);
   CustomSymbolSetDouble(name, SYMBOL_TRADE_TICK_VALUE, 0.1);
   CustomSymbolSetDouble(name, SYMBOL_TRADE_TICK_VALUE_PROFIT, 0.1);
   CustomSymbolSetDouble(name, SYMBOL_TRADE_TICK_VALUE_LOSS, 0.1);
   CustomSymbolSetDouble(name, SYMBOL_TRADE_CONTRACT_SIZE, 100.0);
   CustomSymbolSetInteger(name, SYMBOL_TRADE_CALC_MODE, SYMBOL_CALC_MODE_CFD);
   CustomSymbolSetInteger(name, SYMBOL_SPREAD, spread);
   CustomSymbolSetInteger(name, SYMBOL_SWAP_MODE, SYMBOL_SWAP_MODE_POINTS);
   CustomSymbolSetDouble(name, SYMBOL_SWAP_LONG, InpSwapLong);
   CustomSymbolSetDouble(name, SYMBOL_SWAP_SHORT, InpSwapShort);
   CustomSymbolSetDouble(name, SYMBOL_VOLUME_MIN, 0.01);
   CustomSymbolSetDouble(name, SYMBOL_VOLUME_STEP, 0.01);
   CustomSymbolSetDouble(name, SYMBOL_VOLUME_MAX, 100.0);
   CustomSymbolSetInteger(name, SYMBOL_TRADE_MODE, SYMBOL_TRADE_MODE_FULL);
   CustomSymbolSetInteger(name, SYMBOL_TRADE_STOPS_LEVEL, 0);
   CustomSymbolSetInteger(name, SYMBOL_TRADE_FREEZE_LEVEL, 0);

   // Model 1 takes the spread from each M1 bar, not from SYMBOL_SPREAD
   for(int i = 0; i < n; i++) rates[i].spread = spread;
   int added = CustomRatesUpdate(name, rates);

   // a custom symbol has no live feed; without a last quote the risk
   // manager sees bid=0 at init and the EA refuses to start
   MqlTick tick[1];
   tick[0].time   = rates[n - 1].time;
   tick[0].bid    = rates[n - 1].close;
   tick[0].ask    = rates[n - 1].close + spread * 0.001;
   tick[0].last   = rates[n - 1].close;
   tick[0].volume = 1;
   CustomTicksAdd(name, tick, 1);

   bool sel = SymbolSelect(name, true);
   FileWrite(sh, StringFormat("%s rows=%d update=%d select=%s bid=%.3f",
             name, n, added, sel ? "true" : "false",
             SymbolInfoDouble(name, SYMBOL_BID)));
   return added > 0;
}

void OnStart()
{
   int sh = FileOpen("import_status.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(sh == INVALID_HANDLE) return;

   int fh = FileOpen(InpFile, FILE_READ | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE)
   {
      FileWrite(sh, StringFormat("cannot open %s err=%d", InpFile, GetLastError()));
      FileClose(sh);
      return;
   }

   MqlRates rates[];
   ArrayResize(rates, 0, 2000000);
   FileReadString(fh);
   int n = 0;
   while(!FileIsEnding(fh))
   {
      string line = FileReadString(fh);
      if(StringLen(line) < 20) continue;
      string p[];
      if(StringSplit(line, ',', p) != 5) continue;
      MqlRates r;
      r.time        = StringToTime(p[0]);
      r.open        = (float)StringToDouble(p[1]);
      r.high        = (float)StringToDouble(p[2]);
      r.low         = (float)StringToDouble(p[3]);
      r.close       = (float)StringToDouble(p[4]);
      r.tick_volume = 1;
      r.real_volume = 0;
      r.spread      = InpSpreadMain;
      ArrayResize(rates, n + 1, 2000000);
      rates[n++] = r;
   }
   FileClose(fh);
   FileWrite(sh, StringFormat("parsed=%d first=%s last=%s", n,
             TimeToString(rates[0].time), TimeToString(rates[n - 1].time)));

   BuildSymbol(InpSymbol, InpSpreadMain, rates, n, sh);
   BuildSymbol(InpSymbol + IntegerToString(InpSpreadWide), InpSpreadWide, rates, n, sh);

   FileWrite(sh, StringFormat("symbols_all=%d", SymbolsTotal(false)));
   FileClose(sh);
   TerminalClose(0);   // symbol base is only persisted on a clean shutdown
}
