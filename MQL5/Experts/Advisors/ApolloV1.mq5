//+------------------------------------------------------------------+
//|                                                      ApolloV1.mq5|
//|                          Trend-Following Scalper (M1-M5)         |
//|                          Instruments: EURUSD, XAUUSD             |
//|                                                                  |
//|  Strategy:                                                       |
//|    - Triple EMA stack for trend direction                        |
//|    - M15 EMA200 as macro bias filter                             |
//|    - RSI(14) on M5 as pullback timer (never countertrend)        |
//|    - ATR(14) for dynamic SL/TP sizing and volatility gating      |
//|    - ADX + +DI/-DI trend strength and direction confirmation       |
//|    - Hard SL + fixed TP at entry (always); trail is add-on only     |
//|    - PRESET_RUNNER: hard SL + trail after 1.5x ATR (never replaces SL)|
//|                                                                  |
//|  Hard Constraints:                                               |
//|    - Stop Loss on every position, set at order placement         |
//|    - Maximum 1 open position per symbol                          |
//|    - No grid or martingale; lot size never increases after loss  |
//|    - Market orders only                                          |
//|                                                                  |
//|  Version Tag: bump APOLLO_VERSION on EVERY fix or adjustment.    |
//+------------------------------------------------------------------+
#property copyright   "ApolloV1"
#property version     "1.07"
#property description "Trend-Following Scalper | EURUSD & XAUUSD | M1-M5 | v1.07"

// Single source of truth — increment patch (1.07 -> 1.08) on each code change.
#define APOLLO_VERSION     "1.07"
#define APOLLO_VERSION_INT 107          // numeric: major*100 + minor*10 + patch

// --- Changelog (newest first) ---
// v1.07 | 2026-06-24 | STRICT default; Balanced fixed (no partial); RUNNER preset (hard SL + trail)
// v1.05 | 2026-06-24 | M5 signal layer on M1 charts, +DI/-DI confirm, AllowLongs/AllowShorts
// v1.04 | 2026-06-24 | Aligned ApolloV1 source across all MT5 Advisors folders
// v1.02 | 2026-06-24 | ADX trend filter, optional S&R SL, RSI 40/60 defaults
// v1.01 | 2026-06-24 | FillingMode input, HistorySelect fix, ATR scale fix, MaxSpread
// v1.00 | 2026-06-24 | Initial release

#include <Trade\Trade.mqh>
#include <Trade\SymbolInfo.mqh>

// Signal preset profiles — hard SL at entry is ALWAYS set; trail never replaces it.
enum ENUM_SIGNAL_PRESET
{
   PRESET_STRICT   = 0,   // DEFAULT: ADX 25, hard SL + fixed TP (validated PF 1.24)
   PRESET_BALANCED = 1,   // Moderate: ADX 24, more trades, no partial/trail
   PRESET_CUSTOM   = 2,   // Manual ADX/ATR/exit inputs
   PRESET_RUNNER   = 3    // Hard SL at entry + trail after 1.5x ATR, fixed TP kept
};

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+

// --- Indicator Periods ---
input group "=== Indicator Settings ==="
input int    EMA_Fast        = 8;        // Fast EMA period
input int    EMA_Slow        = 21;       // Slow EMA period
input int    EMA_Macro       = 50;       // Macro EMA (entry chart)
input int    EMA_M15_Filter  = 200;      // M15 EMA for higher-TF bias
input int    RSI_Period       = 14;      // RSI period (applied on M5)
input int    ATR_Period       = 14;      // ATR period
// ADX trend-strength filter — the primary fix for low win rate in ranging markets.
// ADX < threshold = price is ranging; EA stands aside. Strongly recommended: 20-25.
// Set to 0 to disable (not recommended; re-enables ranging-market losses).
input int    ADX_Period       = 14;      // ADX period
input double ADX_Min          = 25.0;   // Min ADX to allow entry (0 = disabled; XAUUSD try 25-28)
input bool   UseDIConfirm     = true;   // Require +DI/-DI alignment with trend direction

// --- Signal Timeframe ---
input group "=== Signal Layer ==="
input ENUM_SIGNAL_PRESET SignalPreset = PRESET_STRICT; // Strict=default | Runner=hard SL+trail | Balanced=more trades
input bool   UseM5Signals     = true;   // On M1 chart: use M5 for trend/signal evaluation
input bool   AllowLongs       = true;   // Allow buy entries
input bool   AllowShorts      = false;  // Allow sell entries (XAUUSD backtest: shorts ~29% WR)
input bool   LogFilterBlocks  = false;  // Log which gate blocked entry (once per signal bar)

// --- SL / TP Settings ---
input group "=== SL / TP Settings ==="
input double SL_ATR_Mult     = 1.2;     // Stop Loss = ATR x this (used when UseSRStop=false)
input double TP_ATR_Mult     = 2.0;     // Take Profit = ATR x this (always ATR-based)
// ATR filter uses raw price units (symbol-native), NOT pips.
// EURUSD: ATR_Min=0.0005 (5 pips), ATR_Max=0.0025 (25 pips)
// XAUUSD: ATR_Min=0.80 ($0.80), ATR_Max=5.00 ($5.00) — recommended, prevents flat/news trades
// Set both to 0.0 to disable.
input double ATR_Min         = 0.0;     // Min ATR in price units (0 = disabled)
input double ATR_Max         = 0.0;     // Max ATR in price units (0 = disabled)

// --- S&R Stop Loss (optional, replaces ATR SL distance) ---
// When enabled, SL is placed at the swing high/low of the last SR_Lookback bars,
// with a small ATR buffer beyond the swing point. This is more logical than a
// fixed ATR multiple because it places the stop where the trade is actually wrong.
// WARNING: on M1 with small lookback, swing points can be very close to entry
// and may increase stop-out frequency due to noise. Test before enabling live.
// Recommendation: Use SR_Lookback=10-15 on M5. On M1 use 20+ or keep disabled.
input bool   UseSRStop       = false;   // Use swing S&R for SL instead of ATR multiple
input int    SR_Lookback     = 12;      // Bars to look back for swing high/low
input double SR_Buffer_ATR   = 0.3;     // Extra buffer beyond swing = ATR x this

// --- RSI Thresholds (pullback timer only, never countertrend) ---
// EURUSD defaults: RSI_Long_Lo=45, RSI_Short_Hi=55 (tight, high trade frequency)
// XAUUSD recommended: RSI_Long_Lo=40, RSI_Short_Hi=60 (gold swings deeper before resuming)
// Tighter thresholds (e.g. 45/55) generate more signals but lower win rate on gold.
input group "=== RSI Pullback Settings ==="
input double RSI_Long_Lo     = 40.0;    // Long: RSI must dip below this (XAUUSD=40, EURUSD=45)
input double RSI_Short_Hi    = 60.0;    // Short: RSI must rise above this (XAUUSD=60, EURUSD=55)
input int    RSI_LookbackBars = 6;      // Bars to look back for RSI dip/rise

// --- Risk Management ---
input group "=== Risk Management ==="
input double RiskPercent     = 1.0;     // % account balance risked per trade (0 = use FixedLot)
input double FixedLot        = 0.0;     // Fixed lot size override (0 = use RiskPercent)
input int    MaxTradesPerDay = 6;       // Max new trades per day
input int    MaxConsecLoss   = 3;       // Pause after N consecutive losses (resets midnight)
// MaxSpread is in broker POINTS (integer spread from SYMBOL_SPREAD).
// EURUSD typical: 5-15 pts on ECN. Recommended: 20.
// XAUUSD typical: 15-50 pts on ECN. Recommended: 60.
// Change this input to suit your instrument before attaching the EA.
input double MaxSpread       = 20.0;    // Max allowed spread in points (EURUSD~20, XAUUSD~60)

// --- Session / Time Filters ---
input group "=== Session Filters (UTC) ==="
input string SessionStart1   = "07:00"; // Session 1 start (London)
input string SessionEnd1     = "11:30"; // Session 1 end
input string SessionStart2   = "13:00"; // Session 2 start (NY overlap)
input string SessionEnd2     = "17:00"; // Session 2 end
input bool   PauseForNews    = false;   // Manual news pause toggle (operator-controlled)

// --- Exit Features (hard SL at entry is ALWAYS set in PlaceOrder — never disabled) ---
// Trailing only moves SL after profit threshold; it does NOT replace the entry hard stop.
input group "=== Exit Features (Custom preset only) ==="
input bool   EnableTrailing  = false;   // Trailing stop (RUNNER preset enables automatically)
input double Trail_ATR_Mult  = 0.8;     // Trail distance = ATR x this (once activated)
input double Trail_Activate  = 1.5;     // Start trailing after profit >= ATR x this
input bool   EnablePartial   = false;   // Partial close (not recommended — destroys R:R in backtests)
input double PartialPct      = 50.0;    // Percent of position to close partially
input double Partial_ATR_Mult = 1.5;    // Trigger partial after profit >= ATR x this (if enabled)

// --- EA Identity ---
input group "=== EA Identity ==="
input long                    MagicNumber  = 202501;             // Unique EA identifier
input int                     Slippage     = 20;                 // Max slippage in points
// FillingMode: use ORDER_FILLING_RETURN for Pepperstone and most ECN/STP brokers.
// Switch to ORDER_FILLING_FOK only if your broker specifically requires it.
input ENUM_ORDER_TYPE_FILLING FillingMode  = ORDER_FILLING_RETURN; // Order fill mode
input bool                    EnableLogging = true;              // Print trade log to journal

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
CTrade      trade;
CSymbolInfo symInfo;

// Indicator handles
int hEMA_Fast   = INVALID_HANDLE;
int hEMA_Slow   = INVALID_HANDLE;
int hEMA_Macro  = INVALID_HANDLE;
int hEMA_M15    = INVALID_HANDLE;
int hRSI        = INVALID_HANDLE;
int hATR        = INVALID_HANDLE;
int hADX        = INVALID_HANDLE;

// State tracking
datetime lastBarTime    = 0;
datetime lastDateReset  = 0;
int      dailyTrades    = 0;
int      consecLoss     = 0;
bool     tradingPaused  = false;
ulong    partialDoneTicket = 0;

// Effective filter/exit values (set by ApplySignalPreset in OnInit)
double   effADXMin         = 25.0;
double   effATRMin         = 0.0;
double   effATRMax         = 0.0;
bool     effEnablePartial  = false;
bool     effEnableTrailing = false;
double   effTrailActivate  = 1.5;
double   effTrailMult      = 0.8;

// Filter-block log throttle (one message per signal bar)
datetime lastGateLogBar = 0;

//+------------------------------------------------------------------+
//| Signal timeframe: M5 layer when attached to M1 (reduces noise)     |
//+------------------------------------------------------------------+
ENUM_TIMEFRAMES GetSignalTimeframe()
{
   if(UseM5Signals && Period() == PERIOD_M1)
      return PERIOD_M5;
   return (ENUM_TIMEFRAMES)Period();
}

//+------------------------------------------------------------------+
//| Apply signal preset (maps backtest-proven profiles to filters)   |
//+------------------------------------------------------------------+
void ApplySignalPreset()
{
   switch(SignalPreset)
   {
      case PRESET_STRICT:
         // Validated: +$86, PF 1.24, hard SL 1.2x ATR + fixed TP 2.0x ATR
         effADXMin         = 25.0;
         effATRMin         = 0.0;
         effATRMax         = 0.0;
         effEnablePartial  = false;
         effEnableTrailing = false;
         break;

      case PRESET_BALANCED:
         // More trades without partial (partial+breakeven destroyed R:R in v1.06)
         effADXMin         = 24.0;
         effATRMin         = 0.0;
         effATRMax         = 0.0;
         effEnablePartial  = false;
         effEnableTrailing = false;
         break;

      case PRESET_RUNNER:
         // Hard SL at entry unchanged; trail activates after 1.5x ATR profit only
         effADXMin         = 25.0;
         effATRMin         = 0.0;
         effATRMax         = 0.0;
         effEnablePartial  = false;
         effEnableTrailing = true;
         effTrailActivate  = 1.5;
         effTrailMult      = 0.8;
         break;

      case PRESET_CUSTOM:
      default:
         effADXMin         = ADX_Min;
         effATRMin         = ATR_Min;
         effATRMax         = ATR_Max;
         effEnablePartial  = EnablePartial;
         effEnableTrailing = EnableTrailing;
         effTrailActivate  = Trail_Activate;
         effTrailMult      = Trail_ATR_Mult;
         break;
   }
}

//+------------------------------------------------------------------+
//| Log gate block reason once per signal bar (diagnostics)          |
//+------------------------------------------------------------------+
void LogGateOnce(string reason)
{
   if(!LogFilterBlocks || reason == "") return;
   ENUM_TIMEFRAMES sigTF = GetSignalTimeframe();
   datetime barTime = iTime(_Symbol, sigTF, 0);
   if(barTime == lastGateLogBar) return;
   lastGateLogBar = barTime;
   Log("Gate blocked: " + reason);
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   // --- Input validation ---
   if(RiskPercent <= 0.0 && FixedLot <= 0.0)
   {
      Alert("ApolloV1: Set RiskPercent > 0 OR FixedLot > 0 to enable lot sizing.");
      return INIT_FAILED;
   }
   if(SL_ATR_Mult <= 0.0)
   {
      Alert("ApolloV1: SL_ATR_Mult must be greater than 0.");
      return INIT_FAILED;
   }
   if(TP_ATR_Mult <= SL_ATR_Mult)
   {
      Alert("ApolloV1: TP_ATR_Mult must be greater than SL_ATR_Mult for positive R:R.");
      return INIT_FAILED;
   }
   if(EMA_Fast >= EMA_Slow || EMA_Slow >= EMA_Macro)
   {
      Alert("ApolloV1: EMA periods must satisfy Fast < Slow < Macro.");
      return INIT_FAILED;
   }

   // --- Create indicator handles (signal TF may be M5 even on M1 chart) ---
   ENUM_TIMEFRAMES sigTF = GetSignalTimeframe();

   hEMA_Fast  = iMA(_Symbol, sigTF, EMA_Fast,  0, MODE_EMA, PRICE_CLOSE);
   hEMA_Slow  = iMA(_Symbol, sigTF, EMA_Slow,  0, MODE_EMA, PRICE_CLOSE);
   hEMA_Macro = iMA(_Symbol, sigTF, EMA_Macro, 0, MODE_EMA, PRICE_CLOSE);
   hEMA_M15   = iMA(_Symbol, PERIOD_M15,     EMA_M15_Filter, 0, MODE_EMA, PRICE_CLOSE);
   hRSI       = iRSI(_Symbol, PERIOD_M5, RSI_Period, PRICE_CLOSE);
   hATR       = iATR(_Symbol, sigTF, ATR_Period);
   hADX       = iADX(_Symbol, sigTF, ADX_Period);

   if(hEMA_Fast  == INVALID_HANDLE || hEMA_Slow  == INVALID_HANDLE ||
      hEMA_Macro == INVALID_HANDLE || hEMA_M15   == INVALID_HANDLE ||
      hRSI       == INVALID_HANDLE || hATR       == INVALID_HANDLE ||
      hADX       == INVALID_HANDLE)
   {
      Alert("ApolloV1: One or more indicator handles failed to create.");
      return INIT_FAILED;
   }

   ApplySignalPreset();

   // --- Configure CTrade ---
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(Slippage);
   trade.SetTypeFilling(FillingMode);
   Log("Fill mode: " + EnumToString(FillingMode));
   trade.SetAsyncMode(false);

   // --- Symbol info ---
   symInfo.Name(_Symbol);
   symInfo.RefreshRates();

   Log("ApolloV1 v" + APOLLO_VERSION + " initialized on " + _Symbol +
       " | Chart TF: " + EnumToString(Period()) +
       " | Signal TF: " + EnumToString(GetSignalTimeframe()) +
       " | Magic: " + IntegerToString(MagicNumber));
   Log("Preset: " + EnumToString(SignalPreset) +
       " | effADXMin=" + DoubleToString(effADXMin,1) +
       " | Partial=" + (effEnablePartial ? "ON" : "OFF") +
       " | Trail=" + (effEnableTrailing ? "ON after " + DoubleToString(effTrailActivate,1) + "xATR" : "OFF"));
   Log("Exit model: HARD SL at entry (always) + fixed TP | trail never replaces initial SL");
   Log("Longs=" + (AllowLongs ? "ON" : "OFF") +
       " Shorts=" + (AllowShorts ? "ON" : "OFF") +
       " DIConfirm=" + (UseDIConfirm ? "ON" : "OFF"));
   Log("Risk: " + DoubleToString(RiskPercent,2) + "%" +
       " | SL mult: " + DoubleToString(SL_ATR_Mult,2) +
       " | TP mult: " + DoubleToString(TP_ATR_Mult,2));

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(hEMA_Fast  != INVALID_HANDLE) IndicatorRelease(hEMA_Fast);
   if(hEMA_Slow  != INVALID_HANDLE) IndicatorRelease(hEMA_Slow);
   if(hEMA_Macro != INVALID_HANDLE) IndicatorRelease(hEMA_Macro);
   if(hEMA_M15   != INVALID_HANDLE) IndicatorRelease(hEMA_M15);
   if(hRSI       != INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hATR       != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hADX       != INVALID_HANDLE) IndicatorRelease(hADX);

   Log("ApolloV1 deinitialized. Reason code: " + IntegerToString(reason));
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // --- Reset daily counters at session rollover (midnight UTC) ---
   ResetDailyCounters();

   // --- Continuous exit management: runs every tick ---
   ManageOpenPositions();

   // --- Throttle entry logic to one evaluation per closed signal bar ---
   ENUM_TIMEFRAMES sigTF = GetSignalTimeframe();
   datetime currentBarTime = iTime(_Symbol, sigTF, 0);
   if(currentBarTime == lastBarTime) return;
   lastBarTime = currentBarTime;

   // --- Pre-trade gates ---
   if(tradingPaused)
   {
      Log("Trading paused: max consecutive losses reached.");
      return;
   }
   if(PauseForNews)
   {
      Log("Trading paused: PauseForNews = true (operator-set).");
      return;
   }
   if(dailyTrades >= MaxTradesPerDay)
   {
      Log("Daily trade limit reached (" + IntegerToString(MaxTradesPerDay) + ").");
      return;
   }

   // --- Time-of-day session filter ---
   if(!IsWithinSession())
      return;

   // --- Spread filter ---
   symInfo.RefreshRates();
   double spreadPoints = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spreadPoints > MaxSpread)
   {
      Log("Spread too wide: " + DoubleToString(spreadPoints,1) +
          " pts (max " + DoubleToString(MaxSpread,1) + ")");
      return;
   }

   // --- One open position per symbol gate ---
   if(PositionExistsForMagic())
      return;

   // --- Cache indicator buffers (index 0 = current forming bar, 1 = last closed bar) ---
   double emaFast[3], emaSlow[3], emaMacro[3], emaM15[3];
   double rsi[10], atr[3], adxMain[3], plusDI[3], minusDI[3];

   if(CopyBuffer(hEMA_Fast,  0, 0, 3, emaFast)  < 3) return;
   if(CopyBuffer(hEMA_Slow,  0, 0, 3, emaSlow)  < 3) return;
   if(CopyBuffer(hEMA_Macro, 0, 0, 3, emaMacro) < 3) return;
   if(CopyBuffer(hEMA_M15,   0, 0, 3, emaM15)   < 3) return;
   if(CopyBuffer(hRSI, 0, 0, 10, rsi)           < 10) return;
   if(CopyBuffer(hATR, 0, 0, 3, atr)            < 3) return;
   if(CopyBuffer(hADX, 0, 0, 3, adxMain)        < 3) return; // buffer 0 = ADX
   if(CopyBuffer(hADX, 1, 0, 3, plusDI)         < 3) return; // buffer 1 = +DI
   if(CopyBuffer(hADX, 2, 0, 3, minusDI)        < 3) return; // buffer 2 = -DI

   // Use bar[1] (last fully closed signal bar) for all signal evaluation
   double atrVal    = atr[1];
   double adxVal    = adxMain[1];
   double plusDIVal = plusDI[1];
   double minusDIVal = minusDI[1];

   // --- Gate 1: Trend Filter (ADX strength + DI direction + long/short toggles) ---
   string blockReason = "";
   int trend = GetTrendDirection(emaFast[1], emaSlow[1], emaMacro[1], emaM15[1],
                                 atrVal, adxVal, plusDIVal, minusDIVal, blockReason);
   if(trend == 0)
   {
      LogGateOnce(blockReason);
      return;
   }

   // --- Gate 2: RSI Pullback Signal + Candle Confirmation (on signal TF) ---
   if(!IsSignalValid(trend, rsi, sigTF, blockReason))
   {
      LogGateOnce(blockReason);
      return;
   }

   // --- Calculate position sizing ---
   double slDistance = atrVal * SL_ATR_Mult;
   double tpDistance = atrVal * TP_ATR_Mult;
   double lots = CalculateLots(slDistance);

   if(lots <= 0.0)
   {
      Log("Lot calculation returned 0. Check account balance and RiskPercent.");
      return;
   }

   // --- Place market order ---
   PlaceOrder(trend, lots, slDistance, tpDistance, atrVal, sigTF);
}

//+------------------------------------------------------------------+
//| Gate 1: Trend Direction                                          |
//| Returns: 1 = Long trend, -1 = Short trend, 0 = No valid trend   |
//+------------------------------------------------------------------+
int GetTrendDirection(double fast, double slow, double macro,
                      double m15ema, double atrVal, double adxVal,
                      double plusDI, double minusDI, string &blockReason)
{
   blockReason = "";

   if(effATRMin > 0.0 && atrVal < effATRMin)
   {
      blockReason = "ATR below minimum (" + DoubleToString(atrVal, _Digits) + ")";
      return 0;
   }
   if(effATRMax > 0.0 && atrVal > effATRMax)
   {
      blockReason = "ATR above maximum (" + DoubleToString(atrVal, _Digits) + ")";
      return 0;
   }

   if(effADXMin > 0.0 && adxVal < effADXMin)
   {
      blockReason = "ADX too low (" + DoubleToString(adxVal, 1) + " < " + DoubleToString(effADXMin, 1) + ")";
      return 0;
   }

   double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   if(fast > slow && slow > macro && price > m15ema)
   {
      if(!AllowLongs) { blockReason = "Longs disabled"; return 0; }
      if(UseDIConfirm && plusDI <= minusDI)
      {
         blockReason = "DI misaligned for long (+DI=" + DoubleToString(plusDI,1) +
                       " -DI=" + DoubleToString(minusDI,1) + ")";
         return 0;
      }
      return 1;
   }

   if(fast < slow && slow < macro && price < m15ema)
   {
      if(!AllowShorts) { blockReason = "Shorts disabled"; return 0; }
      if(UseDIConfirm && minusDI <= plusDI)
      {
         blockReason = "DI misaligned for short (-DI=" + DoubleToString(minusDI,1) +
                       " +DI=" + DoubleToString(plusDI,1) + ")";
         return 0;
      }
      return -1;
   }

   blockReason = "No EMA trend stack / M15 bias";
   return 0;
}

//+------------------------------------------------------------------+
//| Gate 2: RSI Pullback Timer + Candle Confirmation                 |
//| RSI is used ONLY to time pullback re-entry in trend direction.   |
//| It is NEVER used for countertrend entries.                       |
//+------------------------------------------------------------------+
bool IsSignalValid(int trend, double &rsi[], ENUM_TIMEFRAMES sigTF, string &blockReason)
{
   blockReason = "";
   bool dippedOrSpiked = false;
   bool recovered      = false;

   if(trend == 1)
   {
      for(int i = 2; i <= RSI_LookbackBars && i < 10; i++)
      {
         if(rsi[i] < RSI_Long_Lo) { dippedOrSpiked = true; break; }
      }
      if(rsi[1] > RSI_Long_Lo) recovered = true;
      if(!dippedOrSpiked) blockReason = "RSI no pullback dip below " + DoubleToString(RSI_Long_Lo, 0);
      else if(!recovered) blockReason = "RSI not recovered above " + DoubleToString(RSI_Long_Lo, 0);
   }
   else if(trend == -1)
   {
      for(int i = 2; i <= RSI_LookbackBars && i < 10; i++)
      {
         if(rsi[i] > RSI_Short_Hi) { dippedOrSpiked = true; break; }
      }
      if(rsi[1] < RSI_Short_Hi) recovered = true;
      if(!dippedOrSpiked) blockReason = "RSI no spike above " + DoubleToString(RSI_Short_Hi, 0);
      else if(!recovered) blockReason = "RSI not recovered below " + DoubleToString(RSI_Short_Hi, 0);
   }

   if(!dippedOrSpiked || !recovered) return false;

   double open1  = iOpen(_Symbol, sigTF, 1);
   double close1 = iClose(_Symbol, sigTF, 1);

   if(trend == 1  && close1 <= open1) { blockReason = "No bullish candle on signal bar"; return false; }
   if(trend == -1 && close1 >= open1) { blockReason = "No bearish candle on signal bar"; return false; }

   return true;
}

//+------------------------------------------------------------------+
//| Order Placement — HARD SL is mandatory on every market order.      |
//| Trailing (RUNNER preset) only modifies SL later via ManageOpenPositions.|
//+------------------------------------------------------------------+
void PlaceOrder(int trend, double lots, double slDist, double tpDist,
                double atrVal, ENUM_TIMEFRAMES sigTF)
{
   double sl, tp, entry;
   double minStopDist = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   string slMethod = "HARD-ATR";

   if(trend == 1) // Buy
   {
      entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

      if(UseSRStop)
      {
         int lowestBar = iLowest(_Symbol, sigTF, MODE_LOW, SR_Lookback, 1);
         double swingLow = iLow(_Symbol, sigTF, lowestBar);
         sl = swingLow - (atrVal * SR_Buffer_ATR); // buffer beyond the swing
         slMethod = "S&R";

         // Fallback: if S&R SL is too close or above entry, revert to ATR SL
         if(sl >= entry - minStopDist || sl >= entry)
         {
            sl = entry - slDist;
            slMethod = "ATR(fallback)";
         }
      }
      else
      {
         sl = entry - slDist;
      }

      // TP is always ATR-based
      tp = entry + tpDist;

      // Enforce broker minimum stop distance
      if((entry - sl) < minStopDist) sl = entry - minStopDist;
      if((tp - entry) < minStopDist) tp = entry + minStopDist;

      sl = NormalizeDouble(sl, _Digits);
      tp = NormalizeDouble(tp, _Digits);

      if(trade.Buy(lots, _Symbol, entry, sl, tp, "ApolloV1 Long"))
      {
         dailyTrades++;
         partialDoneTicket = 0;
         Log("BUY OPEN | SL=" + slMethod +
             " Lots=" + DoubleToString(lots,2) +
             " Entry~" + DoubleToString(entry,_Digits) +
             " SL=" + DoubleToString(sl,_Digits) +
             " TP=" + DoubleToString(tp,_Digits));
      }
      else
      {
         Log("BUY FAILED | Error: " + IntegerToString(trade.ResultRetcode()) +
             " " + trade.ResultComment());
      }
   }
   else if(trend == -1) // Sell
   {
      entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);

      if(UseSRStop)
      {
         int highestBar = iHighest(_Symbol, sigTF, MODE_HIGH, SR_Lookback, 1);
         double swingHigh = iHigh(_Symbol, sigTF, highestBar);
         sl = swingHigh + (atrVal * SR_Buffer_ATR); // buffer beyond the swing
         slMethod = "S&R";

         // Fallback: if S&R SL is too close or below entry, revert to ATR SL
         if(sl <= entry + minStopDist || sl <= entry)
         {
            sl = entry + slDist;
            slMethod = "ATR(fallback)";
         }
      }
      else
      {
         sl = entry + slDist;
      }

      tp = entry - tpDist;

      // Enforce broker minimum stop distance
      if((sl - entry) < minStopDist) sl = entry + minStopDist;
      if((entry - tp) < minStopDist) tp = entry - minStopDist;

      sl = NormalizeDouble(sl, _Digits);
      tp = NormalizeDouble(tp, _Digits);

      if(trade.Sell(lots, _Symbol, entry, sl, tp, "ApolloV1 Short"))
      {
         dailyTrades++;
         partialDoneTicket = 0;
         Log("SELL OPEN | SL=" + slMethod +
             " Lots=" + DoubleToString(lots,2) +
             " Entry~" + DoubleToString(entry,_Digits) +
             " SL=" + DoubleToString(sl,_Digits) +
             " TP=" + DoubleToString(tp,_Digits));
      }
      else
      {
         Log("SELL FAILED | Error: " + IntegerToString(trade.ResultRetcode()) +
             " " + trade.ResultComment());
      }
   }
}

//+------------------------------------------------------------------+
//| Exit Manager: runs every tick for open positions                 |
//| Handles trailing stop and optional partial close                 |
//+------------------------------------------------------------------+
void ManageOpenPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetInteger(POSITION_MAGIC)  != MagicNumber)  continue;
      if(PositionGetString(POSITION_SYMBOL)  != _Symbol)      continue;

      double openPrice  = PositionGetDouble(POSITION_PRICE_OPEN);
      double currentSL  = PositionGetDouble(POSITION_SL);
      double currentTP  = PositionGetDouble(POSITION_TP);
      double posLots    = PositionGetDouble(POSITION_VOLUME);
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      // Get current ATR for dynamic trailing
      double atrBuf[2];
      if(CopyBuffer(hATR, 0, 0, 2, atrBuf) < 2) continue;
      double atrVal = atrBuf[1];

      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

      // --- Partial Close (preset or manual EnablePartial) ---
      if(effEnablePartial && partialDoneTicket != ticket && posLots > 0)
      {
         double profitDist = (posType == POSITION_TYPE_BUY)
                             ? (bid - openPrice)
                             : (openPrice - ask);

         if(profitDist >= atrVal * Partial_ATR_Mult)
         {
            double closeLots = NormalizeLot(posLots * PartialPct / 100.0);
            if(closeLots >= SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN))
            {
               if(trade.PositionClosePartial(ticket, closeLots))
               {
                  partialDoneTicket = ticket;
                  double newSL = NormalizeDouble(openPrice, _Digits);
                  trade.PositionModify(ticket, newSL, currentTP);
                  Log("PARTIAL CLOSE | Lots=" + DoubleToString(closeLots,2) +
                      " SL moved to breakeven " + DoubleToString(newSL,_Digits));
               }
            }
         }
      }

      // --- Optional Trailing Stop (add-on only — initial hard SL remains until trail moves it up) ---
      if(effEnableTrailing)
      {
         double trailDist    = atrVal * effTrailMult;
         double activateDist = atrVal * effTrailActivate;

         if(posType == POSITION_TYPE_BUY)
         {
            double profitDist = bid - openPrice;
            if(profitDist >= activateDist)
            {
               double newSL = NormalizeDouble(bid - trailDist, _Digits);
               // Never trail below original hard SL (entry - initial risk)
               if(newSL > currentSL + _Point)
               {
                  trade.PositionModify(ticket, newSL, currentTP);
                  Log("TRAIL SL updated BUY | New SL=" + DoubleToString(newSL,_Digits) +
                      " (hard SL floor preserved)");
               }
            }
         }
         else if(posType == POSITION_TYPE_SELL)
         {
            double profitDist = openPrice - ask;
            if(profitDist >= activateDist)
            {
               double newSL = NormalizeDouble(ask + trailDist, _Digits);
               if(newSL < currentSL - _Point)
               {
                  trade.PositionModify(ticket, newSL, currentTP);
                  Log("TRAIL SL updated SELL | New SL=" + DoubleToString(newSL,_Digits) +
                      " (hard SL floor preserved)");
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| OnTradeTransaction: track deal results for consecutive loss count|
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   // Only process completed deal additions
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

   ulong dealTicket = trans.deal;
   // Must call HistorySelect to load deal into local cache before HistoryDealSelect
   HistorySelect(TimeCurrent() - 86400, TimeCurrent() + 1);
   if(!HistoryDealSelect(dealTicket)) return;

   // Filter by our magic number
   if(HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != MagicNumber) return;

   // Only look at exit deals (position close)
   ENUM_DEAL_ENTRY dealEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
   if(dealEntry != DEAL_ENTRY_OUT && dealEntry != DEAL_ENTRY_INOUT) return;

   double dealProfit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT)
                     + HistoryDealGetDouble(dealTicket, DEAL_SWAP)
                     + HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);

   if(dealProfit < 0.0)
   {
      consecLoss++;
      Log("Trade closed at LOSS. Consecutive losses: " + IntegerToString(consecLoss));
      if(consecLoss >= MaxConsecLoss)
      {
         tradingPaused = true;
         Log("*** TRADING PAUSED: " + IntegerToString(MaxConsecLoss) +
             " consecutive losses. Resumes at midnight UTC. ***");
      }
   }
   else
   {
      if(consecLoss > 0)
         Log("Trade closed at PROFIT. Consecutive loss streak reset.");
      consecLoss = 0;
   }
}

//+------------------------------------------------------------------+
//| Lot Sizing: percent risk or fixed lot                            |
//+------------------------------------------------------------------+
double CalculateLots(double slDistancePrice)
{
   if(FixedLot > 0.0)
      return NormalizeLot(FixedLot);

   if(slDistancePrice <= 0.0) return 0.0;

   double balance    = AccountInfoDouble(ACCOUNT_BALANCE);
   double riskAmount = balance * RiskPercent / 100.0;
   double tickValue  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);

   if(tickValue <= 0.0 || tickSize <= 0.0) return 0.0;

   double slTicks = slDistancePrice / tickSize;
   double lots    = riskAmount / (slTicks * tickValue);

   return NormalizeLot(lots);
}

//+------------------------------------------------------------------+
//| Normalize lot size to broker constraints                         |
//+------------------------------------------------------------------+
double NormalizeLot(double lots)
{
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);

   if(stepLot <= 0.0) return 0.0;
   lots = MathFloor(lots / stepLot) * stepLot;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   return NormalizeDouble(lots, 2);
}

//+------------------------------------------------------------------+
//| Check if a position with our MagicNumber is already open         |
//+------------------------------------------------------------------+
bool PositionExistsForMagic()
{
   for(int i = 0; i < PositionsTotal(); i++)
   {
      if(PositionGetSymbol(i) == _Symbol &&
         PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Session time filter (UTC-based)                                  |
//+------------------------------------------------------------------+
bool IsWithinSession()
{
   MqlDateTime dt;
   datetime    utcNow = TimeGMT();
   TimeToStruct(utcNow, dt);

   int nowMinutes = dt.hour * 60 + dt.min;

   int s1Start = TimeToMinutes(SessionStart1);
   int s1End   = TimeToMinutes(SessionEnd1);
   int s2Start = TimeToMinutes(SessionStart2);
   int s2End   = TimeToMinutes(SessionEnd2);

   if(s1Start >= 0 && s1End > s1Start)
      if(nowMinutes >= s1Start && nowMinutes < s1End) return true;

   if(s2Start >= 0 && s2End > s2Start)
      if(nowMinutes >= s2Start && nowMinutes < s2End) return true;

   return false;
}

//+------------------------------------------------------------------+
//| Convert "HH:MM" string to total minutes                          |
//+------------------------------------------------------------------+
int TimeToMinutes(string timeStr)
{
   string parts[];
   if(StringSplit(timeStr, ':', parts) < 2) return -1;
   int h = (int)StringToInteger(parts[0]);
   int m = (int)StringToInteger(parts[1]);
   if(h < 0 || h > 23 || m < 0 || m > 59) return -1;
   return h * 60 + m;
}

//+------------------------------------------------------------------+
//| Reset daily counters at midnight UTC                             |
//+------------------------------------------------------------------+
void ResetDailyCounters()
{
   MqlDateTime dt;
   datetime    utcNow = TimeGMT();
   TimeToStruct(utcNow, dt);

   // Build a datetime representing midnight of today UTC
   datetime todayMidnight = StringToTime(
      StringFormat("%04d.%02d.%02d 00:00", dt.year, dt.mon, dt.day));

   if(todayMidnight != lastDateReset)
   {
      lastDateReset  = todayMidnight;
      dailyTrades    = 0;
      consecLoss     = 0;
      tradingPaused  = false;
      Log("Daily counters reset. New session: " +
          TimeToString(todayMidnight, TIME_DATE));
   }
}

//+------------------------------------------------------------------+
//| Logging utility                                                  |
//+------------------------------------------------------------------+
void Log(string msg)
{
   if(EnableLogging)
      Print("[ApolloV1] ", msg);
}
//+------------------------------------------------------------------+
