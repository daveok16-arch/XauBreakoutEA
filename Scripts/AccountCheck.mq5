//+------------------------------------------------------------------+
//| AccountCheck.mq5 - deployment pre-flight                          |
//| Reports account type, balance and XAUUSD contract specs so the     |
//| go/no-go decision is made on facts, not assumptions.               |
//+------------------------------------------------------------------+
#property script_show_inputs
input string InpSymbol = "XAUUSD";

void OnStart()
{
   int fh = FileOpen("account_check.txt", FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(fh == INVALID_HANDLE) return;

   long   mode  = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   string mode_s = (mode == ACCOUNT_TRADE_MODE_DEMO)    ? "DEMO"
                 : (mode == ACCOUNT_TRADE_MODE_CONTEST) ? "CONTEST"
                 :                                        "REAL";

   FileWrite(fh, "=== ACCOUNT ===");
   FileWrite(fh, StringFormat("login=%I64d", AccountInfoInteger(ACCOUNT_LOGIN)));
   FileWrite(fh, StringFormat("server=%s", AccountInfoString(ACCOUNT_SERVER)));
   FileWrite(fh, StringFormat("company=%s", AccountInfoString(ACCOUNT_COMPANY)));
   FileWrite(fh, StringFormat("trade_mode=%s", mode_s));
   FileWrite(fh, StringFormat("currency=%s", AccountInfoString(ACCOUNT_CURRENCY)));
   FileWrite(fh, StringFormat("balance=%.2f", AccountInfoDouble(ACCOUNT_BALANCE)));
   FileWrite(fh, StringFormat("equity=%.2f", AccountInfoDouble(ACCOUNT_EQUITY)));
   FileWrite(fh, StringFormat("leverage=1:%d", (int)AccountInfoInteger(ACCOUNT_LEVERAGE)));
   FileWrite(fh, StringFormat("account_trade_allowed=%s",
             AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) ? "true" : "false"));
   FileWrite(fh, StringFormat("account_trade_expert=%s",
             AccountInfoInteger(ACCOUNT_TRADE_EXPERT) ? "true" : "false"));
   FileWrite(fh, StringFormat("terminal_trade_allowed=%s",
             TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "true" : "false"));

   FileWrite(fh, "=== SYMBOL ===");
   bool sel = SymbolSelect(InpSymbol, true);
   FileWrite(fh, StringFormat("symbol=%s selected=%s", InpSymbol, sel ? "true" : "false"));
   FileWrite(fh, StringFormat("path=%s", SymbolInfoString(InpSymbol, SYMBOL_PATH)));
   FileWrite(fh, StringFormat("digits=%d point=%.5f",
             (int)SymbolInfoInteger(InpSymbol, SYMBOL_DIGITS),
             SymbolInfoDouble(InpSymbol, SYMBOL_POINT)));
   FileWrite(fh, StringFormat("contract_size=%.2f", SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_CONTRACT_SIZE)));
   FileWrite(fh, StringFormat("tick_size=%.5f tick_value=%.4f",
             SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_SIZE),
             SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_VALUE)));
   FileWrite(fh, StringFormat("volume_min=%.2f step=%.2f max=%.2f",
             SymbolInfoDouble(InpSymbol, SYMBOL_VOLUME_MIN),
             SymbolInfoDouble(InpSymbol, SYMBOL_VOLUME_STEP),
             SymbolInfoDouble(InpSymbol, SYMBOL_VOLUME_MAX)));
   FileWrite(fh, StringFormat("stops_level=%d points freeze_level=%d",
             (int)SymbolInfoInteger(InpSymbol, SYMBOL_TRADE_STOPS_LEVEL),
             (int)SymbolInfoInteger(InpSymbol, SYMBOL_TRADE_FREEZE_LEVEL)));
   FileWrite(fh, StringFormat("spread_current=%d points",
             (int)SymbolInfoInteger(InpSymbol, SYMBOL_SPREAD)));
   long smode = SymbolInfoInteger(InpSymbol, SYMBOL_TRADE_MODE);
   FileWrite(fh, StringFormat("symbol_trade_mode=%s",
             smode == SYMBOL_TRADE_MODE_FULL ? "FULL" :
             smode == SYMBOL_TRADE_MODE_LONGONLY ? "LONG ONLY" :
             smode == SYMBOL_TRADE_MODE_SHORTONLY ? "SHORT ONLY" :
             smode == SYMBOL_TRADE_MODE_CLOSEONLY ? "CLOSE ONLY" : "DISABLED"));
   FileWrite(fh, StringFormat("bid=%.3f ask=%.3f",
             SymbolInfoDouble(InpSymbol, SYMBOL_BID), SymbolInfoDouble(InpSymbol, SYMBOL_ASK)));
   FileWrite(fh, StringFormat("swap_long=%.2f swap_short=%.2f swap_mode=%d",
             SymbolInfoDouble(InpSymbol, SYMBOL_SWAP_LONG),
             SymbolInfoDouble(InpSymbol, SYMBOL_SWAP_SHORT),
             (int)SymbolInfoInteger(InpSymbol, SYMBOL_SWAP_MODE)));
   FileWrite(fh, StringFormat("margin_initial=%.4f",
             SymbolInfoDouble(InpSymbol, SYMBOL_MARGIN_INITIAL)));

   // what a 0.01-lot trade would actually risk on a typical stop
   double atr = 0.0;
   int h = iATR(InpSymbol, PERIOD_H1, 14);
   double b[]; ArraySetAsSeries(b, true);
   if(h != INVALID_HANDLE && CopyBuffer(h, 0, 0, 1, b) == 1) atr = b[0];
   double stop = atr * 1.5;
   double minl = SymbolInfoDouble(InpSymbol, SYMBOL_VOLUME_MIN);
   double tv   = SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_VALUE);
   double ts   = SymbolInfoDouble(InpSymbol, SYMBOL_TRADE_TICK_SIZE);
   double loss_per_lot = (ts > 0.0) ? (stop / ts) * tv : 0.0;
   double min_risk = loss_per_lot * minl;
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double budget = equity * 0.75 / 100.0;

   FileWrite(fh, "=== MIN-LOT RISK CHECK (0.75%, 1.5x ATR stop) ===");
   FileWrite(fh, StringFormat("atr_h1=%.3f stop=%.3f loss_per_lot=%.2f", atr, stop, loss_per_lot));
   FileWrite(fh, StringFormat("min_lot=%.2f min_risk=%.2f budget=%.2f => %s",
             minl, min_risk, budget, (min_risk <= budget) ? "TRADEABLE" : "SKIP (over budget)"));

   FileWrite(fh, "=== TIMEFRAMES AVAILABLE ===");
   FileWrite(fh, StringFormat("H1 bars=%d  M5 bars=%d",
             Bars(InpSymbol, PERIOD_H1), Bars(InpSymbol, PERIOD_M5)));
   FileClose(fh);
}
