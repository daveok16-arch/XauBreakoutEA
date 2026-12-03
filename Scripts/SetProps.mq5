//+------------------------------------------------------------------+
//| SetProps.mq5 - set margin rate on the imported symbols            |
//| Custom symbols do not inherit account leverage, so without a       |
//| margin rate every entry is charged full notional and rejected.     |
//+------------------------------------------------------------------+
#property script_show_inputs
input double InpMarginRate = 0.0005;   // 1:2000

void OnStart()
{
   string syms[] = {"XAUUSD_HD", "XAUUSD_HD250"};
   int fh = FileOpen("setprops.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   for(int i = 0; i < ArraySize(syms); i++)
   {
      CustomSymbolSetDouble(syms[i], SYMBOL_MARGIN_INITIAL, InpMarginRate);
      CustomSymbolSetDouble(syms[i], SYMBOL_MARGIN_MAINTENANCE, InpMarginRate);
      FileWrite(fh, StringFormat("%s initial=%.6f maint=%.6f", syms[i],
                SymbolInfoDouble(syms[i], SYMBOL_MARGIN_INITIAL),
                SymbolInfoDouble(syms[i], SYMBOL_MARGIN_MAINTENANCE)));
   }
   FileClose(fh);
   TerminalClose(0);
}
