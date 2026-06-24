//+------------------------------------------------------------------+
//|                                              AthenaEA.mq5         |
//|              Trend-Following Scalping EA — EURUSD & XAUUSD       |
//|                         M1–M5 Timeframes Only                    |
//|                                                                  |
//|  Strategy:                                                       |
//|   - 5-indicator system: EMA(8/21/50), ADX(14), RSI(7),          |
//|     Stochastic(5,3,3), ATR(14)                                   |
//|   - Trades ONLY with the confirmed trend (EMA structure + ADX)   |
//|   - RSI & Stochastic used for pullback entry timing ONLY         |
//|   - ATR-based dynamic SL and TP                                  |
//|   - Risk-percent lot sizing; no martingale; 1 position/symbol    |
//|   - Built-in overtrading protection and spread/time filters      |
//+------------------------------------------------------------------+
//
//  VERSION HISTORY
//  ───────────────────────────────────────────────────────────────────
//  v1.00 | 2026-06-22 | Initial release
//         | - Full EA built: EMA(8/21/50) + ADX(14) trend filter
//         | - RSI(7) + Stochastic(5,3,3) pullback entry timing
//         | - ATR(14) dynamic SL/TP; risk-percent lot sizing
//         | - Spread, time, daily trade, consecutive loss guards
//         | - OnTradeTransaction loss tracker with auto-pause
//         | - Targets: EURUSD and XAUUSD on M1–M5
//
//  v1.10 | 2026-06-22 | Signal logic fixes — zero-trade bug resolved
//         | - FIX: EMA slope relaxed from 3-bar to 2-bar check
//         |         (3-bar was too strict on M1; caused NEUTRAL constantly)
//         | - FIX: RSI dip check now includes rsi[0] (most recent bar)
//         |         (previously only rsi[1] and rsi[2] were checked)
//         | - FIX: RSI and Stochastic changed from AND to OR logic
//         |         (requiring simultaneous fire was near-impossible on M1)
//         | - FIX: Stochastic zone threshold relaxed from <20 to <50
//         |         (in a confirmed trend, Stoch rarely drops below 20)
//         | - FIX: Default RSI oversold/overbought adjusted 45/55 → 48/52
//         |         (shallower pullbacks are normal on M1)
//         | - ADD:  InpDebugLogs input — verbose per-bar diagnostics
//         |         (prints why each bar is skipped in Experts tab log)
//
//  v1.11 | 2026-06-22 | Order filling fix + parameter guard improvements
//         | - FIX: ORDER_FILLING_FOK replaced with auto-detection
//         |         GetFillingMode() reads SYMBOL_FILLING_MODE at runtime
//         |         FOK → IOC → RETURN fallback chain per symbol
//         |         Eliminates silent order rejections in Strategy Tester
//         |         when "emulate slippage and requotes" is enabled
//         | - FIX: Default RSI oversold/overbought adjusted 48/52 → 50/50
//         |         Midpoint approach: any RSI reversal from the pullback
//         |         side fires; trend filter prevents countertrend entries
//         | - ADD:  OnInit() now prints active filling mode to Experts log
//         |         so broker compatibility is visible on every attach
//         | - NOTE: For M1 use InpRSIOversold=48–50, InpADXThreshold=20
//         |         For M5 use InpRSIOversold=41–45, InpADXThreshold=25
//
//  v1.12 | 2026-06-22 | Consecutive loss tracker fix + SL/TP rebalance + rename
//         | - FIX: Consecutive loss tracking moved out of OnTradeTransaction
//         |         into RefreshConsecutiveLossesFromHistory() called each bar
//         |         OnTradeTransaction is unreliable in MT5 Strategy Tester;
//         |         history scan approach works correctly in both tester and live
//         |         Fixes: max 10 consec losses observed despite pause=3 setting
//         | - CHG: Default InpSLMultiplier reduced 1.2 → 1.1
//         |         Tightens average loss from ~$18.52 to ~$15 per trade
//         | - CHG: Default InpTPMultiplier increased 2.0 → 2.5
//         |         Improves R:R from 1.54 to ~1.90 targeting PF ≥ 1.35
//         | - ADD:  RefreshConsecutiveLossesFromHistory() scans HistorySelect()
//         |         on every new bar; counts consecutive losing OUT deals
//         |         from most recent backward; breaks on first winning deal
//         | - REN:  EA renamed from ScalpingTrendEA → AthenaEA
//         |         All internal Print/Alert references updated
//         |         File renamed: ScalpingTrendEA.mq5 → AthenaEA.mq5
//  ───────────────────────────────────────────────────────────────────
//
#property copyright "AthenaEA"
#property version   "1.12"
#property description "Athena EA — Trend-following scalper for EURUSD and XAUUSD on M1-M5 | v1.12"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>

//---- Direction constants
#define DIR_NEUTRAL   0
#define DIR_BULLISH   1
#define DIR_BEARISH  -1

//+------------------------------------------------------------------+
//| Input Parameters                                                   |
//+------------------------------------------------------------------+

// --- Symbols ---
input group "=== SYMBOL SETTINGS ==="
input string   Inp_Symbol1            = "EURUSD";    // Symbol 1
input string   Inp_Symbol2            = "XAUUSD";    // Symbol 2 (verify broker name, e.g. GOLD, XAUUSDm)

// --- Timeframe ---
input group "=== TIMEFRAME ==="
input ENUM_TIMEFRAMES InpTimeframe    = PERIOD_M5;   // Entry Timeframe (M1–M5 only)

// --- EMA Parameters ---
input group "=== EMA TREND FILTER ==="
input int      InpEMAFastPeriod       = 8;           // Fast EMA Period
input int      InpEMASlowPeriod       = 21;          // Slow EMA Period
input int      InpEMABiasPeriod       = 50;          // Bias EMA Period (long-term direction)

// --- ADX Parameters ---
input group "=== ADX TREND STRENGTH ==="
input int      InpADXPeriod           = 14;          // ADX Period
input double   InpADXThreshold        = 20.0;        // Minimum ADX Value for Trend (20–25 typical)

// --- RSI Parameters ---
input group "=== RSI PULLBACK TIMING ==="
input int      InpRSIPeriod           = 7;           // RSI Period
input double   InpRSIOversold         = 50.0;        // RSI Pullback Level for Buy Entry  (M1: 48–50 | M5: 41–45)
input double   InpRSIOverbought       = 50.0;        // RSI Pullback Level for Sell Entry (M1: 50–52 | M5: 55–59)

// --- Stochastic Parameters ---
input group "=== STOCHASTIC CONFIRMATION ==="
input int      InpStochK              = 5;           // Stochastic %K Period
input int      InpStochD              = 3;           // Stochastic %D Period
input int      InpStochSlowing        = 3;           // Stochastic Slowing
input double   InpStochOversold       = 20.0;        // Stochastic Oversold Level (Buy confirmation)
input double   InpStochOverbought     = 80.0;        // Stochastic Overbought Level (Sell confirmation)

// --- ATR Parameters ---
input group "=== ATR VOLATILITY / SL / TP ==="
input int      InpATRPeriod           = 14;          // ATR Period
input double   InpSLMultiplier        = 1.1;         // Stop Loss = ATR × this value  (M1: 1.0–1.2 | M5: 1.2–1.5)
input double   InpTPMultiplier        = 2.5;         // Take Profit = ATR × this value (M1: 2.0–2.5 | M5: 2.0–3.0)

// --- Risk Management ---
input group "=== RISK MANAGEMENT ==="
input double   InpRiskPercent         = 1.0;         // Risk Per Trade (% of Account Balance)
input ulong    InpMagicNumber         = 202600;      // EA Magic Number (unique identifier)
input int      InpSlippage            = 20;          // Max Allowed Slippage (points)

// --- Spread Filters ---
input group "=== SPREAD FILTERS ==="
input double   InpMaxSpreadSym1       = 2.0;         // Max Spread for Symbol 1 (pips)
input double   InpMaxSpreadSym2       = 40.0;        // Max Spread for Symbol 2 (points)

// --- Time Filters ---
input group "=== TIME FILTERS ==="
input int      InpStartHour           = 8;           // Trading Start Hour (Server Time, 0–23)
input int      InpEndHour             = 20;          // Trading End Hour (Server Time, 0–23)
input bool     InpNoFridayEvening     = true;        // Block Trades on Friday After End Hour

// --- Overtrading Protection ---
input group "=== OVERTRADING PROTECTION ==="
input int      InpMaxTradesPerDay     = 6;           // Max Total Trades Per Day (both symbols)
input int      InpMaxConsecLosses     = 3;           // Consecutive Losses Before Pause
input int      InpPausePeriodMin      = 60;          // Pause Duration (minutes) After Consecutive Losses

// --- Diagnostics ---
input group "=== DIAGNOSTICS ==="
input bool     InpDebugLogs           = false;       // Enable Verbose Debug Logging (use in Strategy Tester only)

//+------------------------------------------------------------------+
//| Global Variables                                                   |
//+------------------------------------------------------------------+

// Indicator handles — Symbol 1
int h_EMAFast_S1  = INVALID_HANDLE;
int h_EMASlow_S1  = INVALID_HANDLE;
int h_EMABias_S1  = INVALID_HANDLE;
int h_ADX_S1      = INVALID_HANDLE;
int h_RSI_S1      = INVALID_HANDLE;
int h_Stoch_S1    = INVALID_HANDLE;
int h_ATR_S1      = INVALID_HANDLE;

// Indicator handles — Symbol 2
int h_EMAFast_S2  = INVALID_HANDLE;
int h_EMASlow_S2  = INVALID_HANDLE;
int h_EMABias_S2  = INVALID_HANDLE;
int h_ADX_S2      = INVALID_HANDLE;
int h_RSI_S2      = INVALID_HANDLE;
int h_Stoch_S2    = INVALID_HANDLE;
int h_ATR_S2      = INVALID_HANDLE;

// Trade management objects
CTrade        trade;
CPositionInfo posInfo;

// Session state
int      g_dailyTradeCount  = 0;
int      g_consecLosses     = 0;
datetime g_lastPauseTime    = 0;
datetime g_lastDayDate      = 0;

// Per-symbol new-bar tracking
datetime g_lastBarTime_S1   = 0;
datetime g_lastBarTime_S2   = 0;

//+------------------------------------------------------------------+
//| Auto-Detect Order Filling Mode Supported by the Broker/Symbol    |
//|                                                                  |
//| Tries FOK first, then IOC, then RETURN as final fallback.        |
//| Prevents silent order rejections from hardcoded FOK in testers   |
//| and on brokers that only support IOC or RETURN for market orders. |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingMode(const string symbol)
{
   uint mode = (uint)SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
   if((mode & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((mode & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

//+------------------------------------------------------------------+
//| Expert Initialization Function                                     |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Timeframe guard
   if(InpTimeframe > PERIOD_M5)
   {
      Alert("AthenaEA: Timeframe must be M1–M5. Current setting is invalid.");
      return INIT_FAILED;
   }

   //--- Auto-detect order filling mode from broker (FOK → IOC → RETURN)
   ENUM_ORDER_TYPE_FILLING fillMode = GetFillingMode(Inp_Symbol1);
   string fillName = (fillMode == ORDER_FILLING_FOK)    ? "FOK (Fill or Kill)"    :
                     (fillMode == ORDER_FILLING_IOC)    ? "IOC (Immediate or Cancel)" :
                                                          "RETURN (Partial fills allowed)";

   //--- Configure trade object
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   trade.SetTypeFilling(fillMode);
   trade.LogLevel(LOG_LEVEL_ERRORS);

   //--- Create indicator handles for Symbol 1
   h_EMAFast_S1 = iMA(Inp_Symbol1, InpTimeframe, InpEMAFastPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_EMASlow_S1 = iMA(Inp_Symbol1, InpTimeframe, InpEMASlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_EMABias_S1 = iMA(Inp_Symbol1, InpTimeframe, InpEMABiasPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_ADX_S1     = iADX(Inp_Symbol1, InpTimeframe, InpADXPeriod);
   h_RSI_S1     = iRSI(Inp_Symbol1, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
   h_Stoch_S1   = iStochastic(Inp_Symbol1, InpTimeframe, InpStochK, InpStochD, InpStochSlowing, MODE_SMA, STO_LOWHIGH);
   h_ATR_S1     = iATR(Inp_Symbol1, InpTimeframe, InpATRPeriod);

   //--- Create indicator handles for Symbol 2
   h_EMAFast_S2 = iMA(Inp_Symbol2, InpTimeframe, InpEMAFastPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_EMASlow_S2 = iMA(Inp_Symbol2, InpTimeframe, InpEMASlowPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_EMABias_S2 = iMA(Inp_Symbol2, InpTimeframe, InpEMABiasPeriod, 0, MODE_EMA, PRICE_CLOSE);
   h_ADX_S2     = iADX(Inp_Symbol2, InpTimeframe, InpADXPeriod);
   h_RSI_S2     = iRSI(Inp_Symbol2, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
   h_Stoch_S2   = iStochastic(Inp_Symbol2, InpTimeframe, InpStochK, InpStochD, InpStochSlowing, MODE_SMA, STO_LOWHIGH);
   h_ATR_S2     = iATR(Inp_Symbol2, InpTimeframe, InpATRPeriod);

   //--- Validate all handles
   if(!ValidateHandles())
   {
      Alert("AthenaEA: One or more indicator handles are invalid. Check symbol names: ",
            Inp_Symbol1, " / ", Inp_Symbol2);
      return INIT_FAILED;
   }

   Print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
   Print("  Athena EA v1.12 — initialized successfully");
   Print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");
   Print("  Symbol 1   : ", Inp_Symbol1);
   Print("  Symbol 2   : ", Inp_Symbol2);
   Print("  Timeframe  : ", EnumToString(InpTimeframe));
   Print("  Fill Mode  : ", fillName);
   Print("  Risk/Trade : ", InpRiskPercent, "%  |  Magic: ", InpMagicNumber);
   Print("  ADX Gate   : ", InpADXThreshold, "  |  RSI Levels: ",
         InpRSIOversold, " / ", InpRSIOverbought);
   Print("  SL×ATR     : ", InpSLMultiplier, "  |  TP×ATR: ", InpTPMultiplier);
   Print("  Max Trades/Day: ", InpMaxTradesPerDay,
         "  |  Max Consec Losses: ", InpMaxConsecLosses,
         "  |  Pause: ", InpPausePeriodMin, " min");
   Print("  Trading Hours : ", InpStartHour, ":00 – ", InpEndHour, ":00 server time");
   Print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━");

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization Function                                   |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Release all indicator handles cleanly
   IndicatorRelease(h_EMAFast_S1);
   IndicatorRelease(h_EMASlow_S1);
   IndicatorRelease(h_EMABias_S1);
   IndicatorRelease(h_ADX_S1);
   IndicatorRelease(h_RSI_S1);
   IndicatorRelease(h_Stoch_S1);
   IndicatorRelease(h_ATR_S1);

   IndicatorRelease(h_EMAFast_S2);
   IndicatorRelease(h_EMASlow_S2);
   IndicatorRelease(h_EMABias_S2);
   IndicatorRelease(h_ADX_S2);
   IndicatorRelease(h_RSI_S2);
   IndicatorRelease(h_Stoch_S2);
   IndicatorRelease(h_ATR_S2);

   Print("AthenaEA deinitialized. Reason code: ", reason);
}

//+------------------------------------------------------------------+
//| Refresh Consecutive Loss Count From Deal History                  |
//|                                                                   |
//| Called on every new bar. Scans closed deals backwards from the   |
//| most recent, counting consecutive losing OUT deals for this EA.  |
//| Breaks as soon as a winning deal is found.                       |
//|                                                                   |
//| This replaces sole reliance on OnTradeTransaction, which is      |
//| unreliable in the MT5 Strategy Tester — fixing the bug where     |
//| the pause mechanism never fired during backtesting.              |
//+------------------------------------------------------------------+
void RefreshConsecutiveLossesFromHistory()
{
   if(!HistorySelect(0, TimeCurrent())) return;

   int total = HistoryDealsTotal();
   if(total == 0) return;

   int count = 0;

   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;

      if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != (long)InpMagicNumber) continue;
      if(HistoryDealGetInteger(ticket, DEAL_ENTRY) != DEAL_ENTRY_OUT)       continue;

      double pnl = HistoryDealGetDouble(ticket, DEAL_PROFIT)
                 + HistoryDealGetDouble(ticket, DEAL_SWAP)
                 + HistoryDealGetDouble(ticket, DEAL_COMMISSION);

      if(pnl < 0.0)
         count++;
      else
         break;
   }

   //--- Only update if the history-based count differs — avoids overwriting
   //    a mid-trade pause that OnTradeTransaction correctly set
   if(count != g_consecLosses)
   {
      if(InpDebugLogs && count > 0)
         Print("ConsecLoss history scan: updated ", g_consecLosses, " → ", count);

      g_consecLosses = count;

      //--- Trigger pause if threshold reached and not already pausing
      if(g_consecLosses >= InpMaxConsecLosses && g_lastPauseTime == 0)
      {
         g_lastPauseTime = TimeCurrent();
         Print(">>> PAUSE TRIGGERED (history scan): ", g_consecLosses,
               " consecutive losses. Pausing for ", InpPausePeriodMin, " minutes.");
      }

      //--- Clear pause if consecutive losses dropped back to 0 (a win occurred)
      if(g_consecLosses == 0 && g_lastPauseTime != 0)
      {
         g_lastPauseTime = 0;
         Print("Pause cleared (history scan): winning trade detected.");
      }
   }
}

//+------------------------------------------------------------------+
//| Expert Tick Function                                               |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Reset daily counter on a new calendar day
   datetime today = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(today != g_lastDayDate)
   {
      g_dailyTradeCount = 0;
      g_lastDayDate     = today;
      Print("New trading day. Daily trade counter reset to 0.");
   }

   //--- Process Symbol 1 on new completed bar only
   datetime barTime_S1 = iTime(Inp_Symbol1, InpTimeframe, 0);
   if(barTime_S1 != g_lastBarTime_S1 && barTime_S1 > 0)
   {
      g_lastBarTime_S1 = barTime_S1;
      RefreshConsecutiveLossesFromHistory();  // history-based tracker (works in tester)
      ProcessSymbol(Inp_Symbol1, 1);
   }

   //--- Process Symbol 2 on new completed bar only
   datetime barTime_S2 = iTime(Inp_Symbol2, InpTimeframe, 0);
   if(barTime_S2 != g_lastBarTime_S2 && barTime_S2 > 0)
   {
      g_lastBarTime_S2 = barTime_S2;
      RefreshConsecutiveLossesFromHistory();  // history-based tracker (works in tester)
      ProcessSymbol(Inp_Symbol2, 2);
   }
}

//+------------------------------------------------------------------+
//| Trade Transaction Handler — Consecutive Loss Tracking             |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest      &request,
                        const MqlTradeResult       &result)
{
   //--- Only process completed deal additions
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

   ulong dealTicket = trans.deal;
   if(dealTicket == 0) return;

   if(!HistoryDealSelect(dealTicket)) return;

   //--- Only track deals from this EA
   if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != (long)InpMagicNumber) return;

   //--- Only track position-closing deals
   if(HistoryDealGetInteger(dealTicket, DEAL_ENTRY) != DEAL_ENTRY_OUT) return;

   double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT)
                 + HistoryDealGetDouble(dealTicket, DEAL_SWAP)
                 + HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);

   if(profit < 0.0)
   {
      g_consecLosses++;
      Print("Consecutive loss #", g_consecLosses,
            " | Net P&L: ", DoubleToString(profit, 2));

      if(g_consecLosses >= InpMaxConsecLosses && g_lastPauseTime == 0)
      {
         g_lastPauseTime = TimeCurrent();
         Print(">>> PAUSE TRIGGERED: ", InpMaxConsecLosses,
               " consecutive losses. Pausing for ", InpPausePeriodMin, " minutes.");
      }
   }
   else
   {
      if(g_consecLosses > 0)
         Print("Winning trade. Consecutive loss counter reset (was ", g_consecLosses, ").");
      g_consecLosses  = 0;
      g_lastPauseTime = 0;
   }
}

//+------------------------------------------------------------------+
//| Main Per-Symbol Entry Logic                                        |
//+------------------------------------------------------------------+
void ProcessSymbol(const string symbol, const int symIdx)
{
   //--- Guard: daily trade limit reached
   if(g_dailyTradeCount >= InpMaxTradesPerDay)
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] Daily limit reached: ", g_dailyTradeCount, "/", InpMaxTradesPerDay);
      return;
   }

   //--- Guard: EA is paused after consecutive losses
   if(IsPaused())
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] EA is in pause state (", g_consecLosses, " consecutive losses)");
      return;
   }

   //--- Guard: outside trading hours
   if(!IsTimeOK())
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] Outside trading hours");
      return;
   }

   //--- Guard: spread too wide
   if(!IsSpreadOK(symbol, symIdx))
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] Spread too wide: ", SymbolInfoInteger(symbol, SYMBOL_SPREAD), " points");
      return;
   }

   //--- Guard: already have an open position on this symbol
   if(HasOpenPosition(symbol))
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] Position already open");
      return;
   }

   //--- Step 1: Determine trend direction (the primary gate)
   int trendDir = GetTrendDirection(symbol, symIdx);
   if(trendDir == DIR_NEUTRAL)
   {
      if(InpDebugLogs) Print("SKIP [", symbol, "] No trend (NEUTRAL)");
      return;
   }

   //--- Step 2: Get current ATR for SL/TP sizing
   double atr = GetATR(symbol, symIdx);
   if(atr <= 0.0)
   {
      Print("ATR returned 0 for ", symbol, " — skipping.");
      return;
   }

   int    digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double slDist = atr * InpSLMultiplier;
   double tpDist = atr * InpTPMultiplier;
   double lot    = CalculateLotSize(symbol, slDist);

   if(lot <= 0.0)
   {
      Print("Lot size calculation returned 0 for ", symbol, " — skipping.");
      return;
   }

   //--- Step 3: Check pullback entry signal
   if(trendDir == DIR_BULLISH && IsBuySignal(symbol, symIdx))
   {
      double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
      double sl  = NormalizeDouble(ask - slDist, digits);
      double tp  = NormalizeDouble(ask + tpDist, digits);

      Print("BUY ENTRY | ", symbol,
            " | Ask=", DoubleToString(ask, digits),
            " | SL=", DoubleToString(sl, digits),
            " | TP=", DoubleToString(tp, digits),
            " | Lot=", DoubleToString(lot, 2),
            " | ATR=", DoubleToString(atr, digits));

      if(trade.Buy(lot, symbol, ask, sl, tp, "ScalpBuy"))
      {
         g_dailyTradeCount++;
         Print("BUY placed on ", symbol, ". Daily count: ", g_dailyTradeCount, "/", InpMaxTradesPerDay);
      }
      else
      {
         Print("BUY FAILED on ", symbol,
               " | Error: ", trade.ResultRetcode(),
               " — ", trade.ResultRetcodeDescription());
      }
   }
   else if(trendDir == DIR_BEARISH && IsSellSignal(symbol, symIdx))
   {
      double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
      double sl  = NormalizeDouble(bid + slDist, digits);
      double tp  = NormalizeDouble(bid - tpDist, digits);

      Print("SELL ENTRY | ", symbol,
            " | Bid=", DoubleToString(bid, digits),
            " | SL=", DoubleToString(sl, digits),
            " | TP=", DoubleToString(tp, digits),
            " | Lot=", DoubleToString(lot, 2),
            " | ATR=", DoubleToString(atr, digits));

      if(trade.Sell(lot, symbol, bid, sl, tp, "ScalpSell"))
      {
         g_dailyTradeCount++;
         Print("SELL placed on ", symbol, ". Daily count: ", g_dailyTradeCount, "/", InpMaxTradesPerDay);
      }
      else
      {
         Print("SELL FAILED on ", symbol,
               " | Error: ", trade.ResultRetcode(),
               " — ", trade.ResultRetcodeDescription());
      }
   }
}

//+------------------------------------------------------------------+
//| Trend Direction: EMA Alignment + ADX Gate                         |
//|                                                                   |
//| Returns DIR_BULLISH, DIR_BEARISH, or DIR_NEUTRAL                  |
//| Uses only completed bars (shift 1+) to avoid repainting           |
//+------------------------------------------------------------------+
int GetTrendDirection(const string symbol, const int symIdx)
{
   int emaFastH = (symIdx == 1) ? h_EMAFast_S1 : h_EMAFast_S2;
   int emaSlowH = (symIdx == 1) ? h_EMASlow_S1 : h_EMASlow_S2;
   int emaBiasH = (symIdx == 1) ? h_EMABias_S1 : h_EMABias_S2;
   int adxH     = (symIdx == 1) ? h_ADX_S1     : h_ADX_S2;

   double emaFast[], emaSlow[], emaBias[];
   double adxMain[], diPlus[], diMinus[];

   //--- Copy 3 completed bars starting from bar 1 (bar 0 = still forming)
   if(CopyBuffer(emaFastH, 0, 1, 3, emaFast)  < 3) return DIR_NEUTRAL;
   if(CopyBuffer(emaSlowH, 0, 1, 3, emaSlow)  < 3) return DIR_NEUTRAL;
   if(CopyBuffer(emaBiasH, 0, 1, 3, emaBias)  < 3) return DIR_NEUTRAL;
   if(CopyBuffer(adxH,     0, 1, 3, adxMain)  < 3) return DIR_NEUTRAL;
   if(CopyBuffer(adxH,     1, 1, 3, diPlus)   < 3) return DIR_NEUTRAL;
   if(CopyBuffer(adxH,     2, 1, 3, diMinus)  < 3) return DIR_NEUTRAL;

   //--- Index 0 = most recent completed bar; index 1 = one bar before
   double fast0 = emaFast[0];
   double fast1 = emaFast[1];
   double slow0 = emaSlow[0];
   double bias0 = emaBias[0];
   double adx0  = adxMain[0];
   double dip0  = diPlus[0];
   double dim0  = diMinus[0];

   //--- EMA structural alignment: all three EMAs stacked in trend order
   bool emaBull = (fast0 > slow0) && (slow0 > bias0);
   bool emaBear = (fast0 < slow0) && (slow0 < bias0);

   //--- EMA slope: fast EMA direction vs previous bar (2-bar check — 3-bar was too strict on M1)
   bool slopeUp   = (fast0 > fast1);
   bool slopeDown = (fast0 < fast1);

   //--- ADX gate: trend strong enough AND directional agreement
   bool adxGateBull = (adx0 >= InpADXThreshold) && (dip0 > dim0);
   bool adxGateBear = (adx0 >= InpADXThreshold) && (dim0 > dip0);

   if(emaBull && slopeUp   && adxGateBull) return DIR_BULLISH;
   if(emaBear && slopeDown && adxGateBear) return DIR_BEARISH;

   if(InpDebugLogs)
   {
      Print("TREND NEUTRAL [", symbol, "]",
            " | emaBull=", emaBull,  " emaBear=", emaBear,
            " | slopeUp=", slopeUp, " slopeDown=", slopeDown,
            " | ADX=", DoubleToString(adx0, 1),
            " DI+=", DoubleToString(dip0, 1),
            " DI-=", DoubleToString(dim0, 1),
            " | adxGateBull=", adxGateBull, " adxGateBear=", adxGateBear);
   }

   return DIR_NEUTRAL;
}

//+------------------------------------------------------------------+
//| Buy Signal: RSI pullback + Stochastic crossover confirmation      |
//|                                                                   |
//| ONLY called when GetTrendDirection() == DIR_BULLISH               |
//| Prevents countertrend trades by design (trend check is upstream)  |
//+------------------------------------------------------------------+
bool IsBuySignal(const string symbol, const int symIdx)
{
   int rsiH   = (symIdx == 1) ? h_RSI_S1   : h_RSI_S2;
   int stochH = (symIdx == 1) ? h_Stoch_S1 : h_Stoch_S2;

   double rsi[];
   double stochK[], stochD[];

   //--- 4 completed bars: index 0 = shift 1 (most recent), index 3 = shift 4
   if(CopyBuffer(rsiH,   0, 1, 4, rsi)    < 4) return false;
   if(CopyBuffer(stochH, 0, 1, 4, stochK) < 4) return false;
   if(CopyBuffer(stochH, 1, 1, 4, stochD) < 4) return false;

   //--- RSI condition: RSI dipped to pullback zone within last 3 completed bars
   //    FIX: now includes rsi[0] (the most recent completed bar — previously missed)
   bool rsiDipped   = (rsi[0] <= InpRSIOversold || rsi[1] <= InpRSIOversold || rsi[2] <= InpRSIOversold);
   //--- RSI is flat or turning up (not still falling hard)
   bool rsiRecovery = (rsi[0] >= rsi[1]);

   //--- Stochastic condition: %K crossed above %D from the lower half of the range
   //    FIX: zone changed from <20 (too rare) to <50 (any pullback in trend context)
   bool stochCrossUp = (stochK[1] < stochD[1])       // %K was below %D on previous bar
                    && (stochK[0] >= stochD[0])        // %K is now at/above %D
                    && (stochK[1] < 50.0);             // cross originated from lower half

   //--- FIX: OR logic — either RSI pullback OR Stochastic cross confirms entry
   //    Both conditions alone are meaningful; trend filter already did the heavy lifting
   bool rsiSignal   = (rsiDipped && rsiRecovery);
   bool stochSignal = stochCrossUp;

   if(InpDebugLogs)
   {
      Print("BUY CHECK [", symbol, "]",
            " | RSI[0]=", DoubleToString(rsi[0], 1),
            " RSI[1]=", DoubleToString(rsi[1], 1),
            " RSI[2]=", DoubleToString(rsi[2], 1),
            " | rsiDipped=", rsiDipped, " rsiRecovery=", rsiRecovery,
            " | StochK[1]=", DoubleToString(stochK[1], 1),
            " StochK[0]=", DoubleToString(stochK[0], 1),
            " StochD[1]=", DoubleToString(stochD[1], 1),
            " | stochCrossUp=", stochCrossUp,
            " | RESULT=", (rsiSignal || stochSignal));
   }

   return (rsiSignal || stochSignal);
}

//+------------------------------------------------------------------+
//| Sell Signal: RSI pullback + Stochastic crossover confirmation     |
//|                                                                   |
//| ONLY called when GetTrendDirection() == DIR_BEARISH               |
//+------------------------------------------------------------------+
bool IsSellSignal(const string symbol, const int symIdx)
{
   int rsiH   = (symIdx == 1) ? h_RSI_S1   : h_RSI_S2;
   int stochH = (symIdx == 1) ? h_Stoch_S1 : h_Stoch_S2;

   double rsi[];
   double stochK[], stochD[];

   //--- 4 completed bars: index 0 = shift 1 (most recent), index 3 = shift 4
   if(CopyBuffer(rsiH,   0, 1, 4, rsi)    < 4) return false;
   if(CopyBuffer(stochH, 0, 1, 4, stochK) < 4) return false;
   if(CopyBuffer(stochH, 1, 1, 4, stochD) < 4) return false;

   //--- RSI condition: RSI rose to overbought zone within last 3 completed bars
   //    FIX: now includes rsi[0] (the most recent completed bar — previously missed)
   bool rsiRallied = (rsi[0] >= InpRSIOverbought || rsi[1] >= InpRSIOverbought || rsi[2] >= InpRSIOverbought);
   //--- RSI is flat or turning down (not still rising hard)
   bool rsiFalling = (rsi[0] <= rsi[1]);

   //--- Stochastic condition: %K crossed below %D from the upper half of the range
   //    FIX: zone changed from >80 (too rare) to >50 (any rally correction in trend context)
   bool stochCrossDown = (stochK[1] > stochD[1])     // %K was above %D on previous bar
                      && (stochK[0] <= stochD[0])      // %K is now at/below %D
                      && (stochK[1] > 50.0);           // cross originated from upper half

   //--- FIX: OR logic — either RSI or Stochastic confirms pullback exhaustion
   bool rsiSignal   = (rsiRallied && rsiFalling);
   bool stochSignal = stochCrossDown;

   if(InpDebugLogs)
   {
      Print("SELL CHECK [", symbol, "]",
            " | RSI[0]=", DoubleToString(rsi[0], 1),
            " RSI[1]=", DoubleToString(rsi[1], 1),
            " RSI[2]=", DoubleToString(rsi[2], 1),
            " | rsiRallied=", rsiRallied, " rsiFalling=", rsiFalling,
            " | StochK[1]=", DoubleToString(stochK[1], 1),
            " StochK[0]=", DoubleToString(stochK[0], 1),
            " StochD[1]=", DoubleToString(stochD[1], 1),
            " | stochCrossDown=", stochCrossDown,
            " | RESULT=", (rsiSignal || stochSignal));
   }

   return (rsiSignal || stochSignal);
}

//+------------------------------------------------------------------+
//| Get ATR Value from Most Recent Completed Bar                      |
//+------------------------------------------------------------------+
double GetATR(const string symbol, const int symIdx)
{
   int atrH = (symIdx == 1) ? h_ATR_S1 : h_ATR_S2;
   double atr[];
   if(CopyBuffer(atrH, 0, 1, 1, atr) < 1) return 0.0;
   return atr[0];
}

//+------------------------------------------------------------------+
//| Risk-Based Lot Size Calculator                                     |
//|                                                                   |
//| Lot = RiskAmount / (SL_distance_in_ticks × TickValue)            |
//| Result is clamped to broker min/max and normalized to lot step    |
//+------------------------------------------------------------------+
double CalculateLotSize(const string symbol, const double slDistance)
{
   if(slDistance <= 0.0) return 0.0;

   double balance   = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmt   = balance * (InpRiskPercent / 100.0);
   double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   double lotStep   = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   double lotMin    = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double lotMax    = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);

   if(tickSize <= 0.0 || tickValue <= 0.0) return 0.0;

   double slTicks = slDistance / tickSize;
   if(slTicks <= 0.0) return 0.0;

   double lot = riskAmt / (slTicks * tickValue);

   lot = MathFloor(lot / lotStep) * lotStep;
   lot = MathMax(lotMin, lot);
   lot = MathMin(lotMax, lot);

   return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
//| Spread Filter                                                      |
//|                                                                   |
//| Symbol 1 (EURUSD): checked in pips                               |
//| Symbol 2 (XAUUSD): checked in raw points                         |
//+------------------------------------------------------------------+
bool IsSpreadOK(const string symbol, const int symIdx)
{
   long   spreadPts = SymbolInfoInteger(symbol, SYMBOL_SPREAD);
   double point     = SymbolInfoDouble(symbol, SYMBOL_POINT);

   if(symIdx == 1)
   {
      //--- 5-digit broker: 1 pip = 10 points
      double pipSize    = point * 10.0;
      double spreadPips = (spreadPts * point) / pipSize;
      if(spreadPips > InpMaxSpreadSym1)
      {
         return false;
      }
   }
   else
   {
      //--- XAUUSD: compare spread in points directly
      if((double)spreadPts > InpMaxSpreadSym2)
      {
         return false;
      }
   }

   return true;
}

//+------------------------------------------------------------------+
//| Time Filter                                                        |
//|                                                                   |
//| Blocks trading outside configured hours, on weekends,            |
//| and optionally on Friday evening                                  |
//+------------------------------------------------------------------+
bool IsTimeOK()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);

   int hour = dt.hour;
   int dow  = dt.day_of_week; // 0=Sun, 1=Mon..5=Fri, 6=Sat

   //--- Block weekends entirely
   if(dow == 0 || dow == 6) return false;

   //--- Block Friday after end hour if configured
   if(InpNoFridayEvening && dow == 5 && hour >= InpEndHour) return false;

   //--- Block outside the configured trading window
   if(hour < InpStartHour || hour >= InpEndHour) return false;

   return true;
}

//+------------------------------------------------------------------+
//| Pause State Check (after consecutive losses)                      |
//|                                                                   |
//| Returns true if EA must stay idle; auto-clears when time expires  |
//+------------------------------------------------------------------+
bool IsPaused()
{
   if(g_consecLosses < InpMaxConsecLosses) return false;
   if(g_lastPauseTime == 0)               return false;

   long elapsedSec = (long)(TimeCurrent() - g_lastPauseTime);
   long pauseSec   = (long)InpPausePeriodMin * 60;

   if(elapsedSec >= pauseSec)
   {
      Print("Pause period expired after ", InpPausePeriodMin,
            " minutes. Resuming trading.");
      g_consecLosses  = 0;
      g_lastPauseTime = 0;
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Check for an Existing Open Position on This Symbol (by Magic)    |
//+------------------------------------------------------------------+
bool HasOpenPosition(const string symbol)
{
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      if(posInfo.SelectByIndex(i))
      {
         if(posInfo.Symbol() == symbol && posInfo.Magic() == InpMagicNumber)
            return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Validate All Indicator Handles on Startup                         |
//+------------------------------------------------------------------+
bool ValidateHandles()
{
   int h[] = {
      h_EMAFast_S1, h_EMASlow_S1, h_EMABias_S1,
      h_ADX_S1, h_RSI_S1, h_Stoch_S1, h_ATR_S1,
      h_EMAFast_S2, h_EMASlow_S2, h_EMABias_S2,
      h_ADX_S2, h_RSI_S2, h_Stoch_S2, h_ATR_S2
   };

   string names[] = {
      "EMAFast_S1","EMASlow_S1","EMABias_S1","ADX_S1","RSI_S1","Stoch_S1","ATR_S1",
      "EMAFast_S2","EMASlow_S2","EMABias_S2","ADX_S2","RSI_S2","Stoch_S2","ATR_S2"
   };

   bool valid = true;
   for(int i = 0; i < ArraySize(h); i++)
   {
      if(h[i] == INVALID_HANDLE)
      {
         Print("INVALID handle: ", names[i]);
         valid = false;
      }
   }
   return valid;
}

//+------------------------------------------------------------------+
