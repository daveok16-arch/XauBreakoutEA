//+------------------------------------------------------------------+
//| ListSymbols.mq5 - diagnostics: dump symbols matching a substring  |
//+------------------------------------------------------------------+
#property script_show_inputs
input string InpFilter = "XAU";

void OnStart()
{
   int fh = FileOpen("symbols.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) return;
   FileWrite(fh, StringFormat("selected_only=%d all=%d", SymbolsTotal(true), SymbolsTotal(false)));
   for(int pass = 0; pass < 2; pass++)
   {
      bool sel = (pass == 0);
      int total = SymbolsTotal(sel);
      for(int i = 0; i < total; i++)
      {
         string name = SymbolName(i, sel);
         if(StringFind(name, InpFilter) >= 0)
            FileWrite(fh, StringFormat("selected=%d name=[%s] len=%d digits=%d contract=%.1f tickvalue=%.4f",
                      sel, name, StringLen(name),
                      (int)SymbolInfoInteger(name, SYMBOL_DIGITS),
                      SymbolInfoDouble(name, SYMBOL_TRADE_CONTRACT_SIZE),
                      SymbolInfoDouble(name, SYMBOL_TRADE_TICK_VALUE)));
      }
   }
   FileClose(fh);
}
