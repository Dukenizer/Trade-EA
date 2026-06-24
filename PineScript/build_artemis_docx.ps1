# Build ArtemisV1_Parameters.docx

$outPath = "C:\CURSOR\Cursor - Trade-EA\PineScript\ArtemisV1_Parameters.docx"

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$doc  = $word.Documents.Add()

$doc.PageSetup.Orientation  = 1
$doc.PageSetup.TopMargin    = $word.InchesToPoints(0.6)
$doc.PageSetup.BottomMargin = $word.InchesToPoints(0.6)
$doc.PageSetup.LeftMargin   = $word.InchesToPoints(0.7)
$doc.PageSetup.RightMargin  = $word.InchesToPoints(0.7)

$wdCenter = 1
$wdLeft   = 0

$clrNavy   = 0x1F3864
$clrBlue   = 0x2E75B6
$clrLtGray = 0xF2F2F2
$clrOrange = 0xC55A11
$clrWhite  = 0xFFFFFF
$clrBlack  = 0x000000
$clrDkGray = 0x404040
$clrGreen  = 0x375623
$clrLtGrn  = 0xE2EFDA

function RgbToWd($hex) {
    $r = ($hex -shr 16) -band 0xFF
    $g = ($hex -shr 8)  -band 0xFF
    $b = $hex            -band 0xFF
    return ($b -shl 16) -bor ($g -shl 8) -bor $r
}

function ShadeRow($row, $hexColor) {
    foreach ($cell in $row.Cells) {
        $cell.Shading.BackgroundPatternColor = RgbToWd($hexColor)
    }
}

function SetCell($cell, $text, $bold=$false, $align=0, $fontSize=9, $color=$clrBlack) {
    $cell.Range.Text = $text
    $cell.Range.Font.Bold      = $bold
    $cell.Range.Font.Size      = $fontSize
    $cell.Range.Font.Color     = RgbToWd($color)
    $cell.Range.ParagraphFormat.Alignment   = $align
    $cell.Range.ParagraphFormat.SpaceBefore = 1
    $cell.Range.ParagraphFormat.SpaceAfter  = 1
}

function AddSectionHeader($doc, $text) {
    $para = $doc.Content.Paragraphs.Add()
    $para.Range.Text = $text
    $para.Range.Font.Size  = 11
    $para.Range.Font.Bold  = $true
    $para.Range.Font.Color = RgbToWd($clrWhite)
    $para.SpaceBefore = 8
    $para.SpaceAfter  = 2
    $para.Shading.BackgroundPatternColor = RgbToWd($clrBlue)
    $para.Range.InsertParagraphAfter()
    return $para
}

function AddNote($doc, $text) {
    $para = $doc.Content.Paragraphs.Add()
    $para.Range.Text = $text
    $para.Range.Font.Size   = 9
    $para.Range.Font.Italic = $true
    $para.SpaceBefore = 0
    $para.SpaceAfter  = 3
    $para.Range.InsertParagraphAfter()
    return $para
}

function AddParamTable($doc, $rows) {
    $tbl = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, $rows.Count + 1, 7)
    $tbl.Borders.Enable = $true
    $tbl.AllowAutoFit   = $true
    $headers = @("Input Parameter","EURUSD Value","XAUUSD Value","Start","Step","Stop","Notes")
    for ($c = 1; $c -le 7; $c++) {
        $cell = $tbl.Cell(1, $c)
        SetCell $cell $headers[$c-1] $true 1 9 $clrWhite
        $cell.Shading.BackgroundPatternColor = RgbToWd($clrBlue)
    }
    $tbl.Columns.Item(1).Width = $word.InchesToPoints(1.5)
    $tbl.Columns.Item(2).Width = $word.InchesToPoints(1.1)
    $tbl.Columns.Item(3).Width = $word.InchesToPoints(1.1)
    $tbl.Columns.Item(4).Width = $word.InchesToPoints(0.6)
    $tbl.Columns.Item(5).Width = $word.InchesToPoints(0.5)
    $tbl.Columns.Item(6).Width = $word.InchesToPoints(0.6)
    $tbl.Columns.Item(7).Width = $word.InchesToPoints(3.5)
    $alt = $false
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $row  = $rows[$r]
        $tRow = $tbl.Rows.Item($r + 2)
        if ($alt) { ShadeRow $tRow $clrLtGray } else { ShadeRow $tRow $clrWhite }
        $alt = -not $alt
        for ($c = 0; $c -lt 7; $c++) {
            $colr = if ($c -eq 2) { $clrOrange } else { $clrDkGray }
            SetCell $tRow.Cells.Item($c + 1) $row[$c] $false 0 9 $colr
        }
    }
    $doc.Content.Paragraphs.Add() | Out-Null
    return $tbl
}

function AddSummaryTable($doc, $rows) {
    $tbl = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, $rows.Count + 1, 3)
    $tbl.Borders.Enable = $true
    $tbl.AllowAutoFit   = $true
    $hdrs = @("Input Parameter","EURUSD Start Value","XAUUSD Start Value")
    for ($c = 1; $c -le 3; $c++) {
        $cell = $tbl.Cell(1,$c)
        SetCell $cell $hdrs[$c-1] $true 1 9 $clrWhite
        $cell.Shading.BackgroundPatternColor = RgbToWd($clrNavy)
    }
    $tbl.Columns.Item(1).Width = $word.InchesToPoints(2.2)
    $tbl.Columns.Item(2).Width = $word.InchesToPoints(2.0)
    $tbl.Columns.Item(3).Width = $word.InchesToPoints(2.0)
    $alt = $false
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $row  = $rows[$r]
        $tRow = $tbl.Rows.Item($r + 2)
        if ($alt) { ShadeRow $tRow $clrLtGray } else { ShadeRow $tRow $clrWhite }
        $alt = -not $alt
        SetCell $tRow.Cells.Item(1) $row[0] $false 0 9 $clrDkGray
        SetCell $tRow.Cells.Item(2) $row[1] $false 0 9 $clrBlack
        SetCell $tRow.Cells.Item(3) $row[2] $false 0 9 $clrOrange
    }
    $doc.Content.Paragraphs.Add() | Out-Null
    return $tbl
}

# -------------------------------------------------------
# TITLE BLOCK
# -------------------------------------------------------
$p = $doc.Content.Paragraphs.Add()
$p.Range.Text = "Artemis V1 - Pine Script v6 Parameter Reference Guide"
$p.Range.Font.Size  = 18
$p.Range.Font.Bold  = $true
$p.Range.Font.Color = RgbToWd($clrWhite)
$p.Alignment   = $wdCenter
$p.SpaceBefore = 4
$p.SpaceAfter  = 0
$p.Shading.BackgroundPatternColor = RgbToWd($clrNavy)
$p.Range.InsertParagraphAfter()

$p2 = $doc.Content.Paragraphs.Add()
$p2.Range.Text = "Instruments: EURUSD and XAUUSD (Gold)  |  Timeframe: M1-M5  |  Platform: TradingView Pine Script v6  |  Version: 1.0  |  Generated: June 2026"
$p2.Range.Font.Size   = 9
$p2.Range.Font.Italic = $true
$p2.Range.Font.Color  = RgbToWd($clrDkGray)
$p2.Alignment   = $wdCenter
$p2.SpaceBefore = 2
$p2.SpaceAfter  = 2
$p2.Range.InsertParagraphAfter()

$p3 = $doc.Content.Paragraphs.Add()
$p3.Range.Text = "v6 UPGRADE NOTES: ADX now uses ta.dmi() built-in (fixes division-by-zero on early bars). Dead variable entryPrice removed. Duplicate entry blocks merged. Bool values never na in v6."
$p3.Range.Font.Size  = 8
$p3.Range.Font.Bold  = $true
$p3.Range.Font.Color = RgbToWd($clrGreen)
$p3.SpaceBefore = 0
$p3.SpaceAfter  = 6
$p3.Shading.BackgroundPatternColor = RgbToWd($clrLtGrn)
$p3.Range.InsertParagraphAfter()

# -------------------------------------------------------
# SECTION 1 - EMA TREND FILTER
# -------------------------------------------------------
AddSectionHeader $doc "1.  EMA Trend Filter" | Out-Null
AddNote $doc "Three EMAs define trend direction. Bullish: price > EMA Fast > EMA Mid > EMA Slow. Bearish: mirror. If structure breaks, no trades fire." | Out-Null

$emaRows = @(
    @("emaFastLen",  "20",  "20",  "10", "2",  "30",  "Fast EMA. Reacts quickly. Lower = faster signals, more noise."),
    @("emaMidLen",   "50",  "50",  "30", "5",  "65",  "Mid EMA. Intermediate trend anchor."),
    @("emaSlowLen",  "200", "200", "100","20", "250", "Slow EMA. Long-term bias. Keep at 200 (standard widely-watched level).")
)
AddParamTable $doc $emaRows | Out-Null

# -------------------------------------------------------
# SECTION 2 - ADX TREND STRENGTH
# -------------------------------------------------------
AddSectionHeader $doc "2.  ADX Trend Strength Filter  [v6: uses ta.dmi() built-in]" | Out-Null
AddNote $doc "ADX measures trend power regardless of direction. Only trades fire when ADX exceeds the threshold. ta.dmi(diLength, adxSmoothing) handles edge cases internally - no manual division-by-zero guard needed." | Out-Null

$adxRows = @(
    @("adxLen",    "14","14","10","2","20","ADX/DMI period. 14 is standard for both symbols."),
    @("adxThresh", "20","25","18","2","30","ADX minimum for trade permission. Gold: 25 filters weak drift moves.")
)
AddParamTable $doc $adxRows | Out-Null

# -------------------------------------------------------
# SECTION 3 - RSI PULLBACK TIMING
# -------------------------------------------------------
AddSectionHeader $doc "3.  RSI Pullback Timing" | Out-Null
AddNote $doc "IMPORTANT: RSI is used ONLY for pullback timing within the trend - NOT for countertrend signals. In a bull trend, RSI must dip below rsiBullLo within 5 bars then recover - confirming a healthy pullback before continuation." | Out-Null

$rsiRows = @(
    @("rsiLen",    "14","14","7","1","21","RSI period. 14 standard. Try 7 on M1 for faster response."),
    @("rsiBullLo", "40","40","35","2","48","Bull pullback - RSI must dip below this level within 5 bars."),
    @("rsiBullHi", "60","60","50","2","68","Bull pullback upper bound - RSI must be below this on signal bar."),
    @("rsiBearLo", "40","40","32","2","50","Bear pullback lower bound - RSI must stay above this."),
    @("rsiBearHi", "60","60","52","2","65","Bear pullback - RSI must rise above this level within 5 bars.")
)
AddParamTable $doc $rsiRows | Out-Null

# -------------------------------------------------------
# SECTION 4 - STOCHASTIC CONFIRMATION
# -------------------------------------------------------
AddSectionHeader $doc "4.  Stochastic Confirmation" | Out-Null
AddNote $doc "Stochastic K/D cross provides the final entry trigger. Bullish cross below 60 confirms momentum resumption. Bearish cross above 40 confirms downside continuation." | Out-Null

$stochRows = @(
    @("stochK",     "14","14","5","1","21","%K period. 14 standard; reduce to 5 on M1 for more signals."),
    @("stochD",     "3", "3", "2","1","5", "%D smoothing period."),
    @("stochSmooth","3", "3", "2","1","4", "Stochastic additional smoothing period.")
)
AddParamTable $doc $stochRows | Out-Null

# -------------------------------------------------------
# SECTION 5 - ATR STOP LOSS AND TAKE PROFIT
# -------------------------------------------------------
AddSectionHeader $doc "5.  ATR Volatility - Stop Loss and Take Profit" | Out-Null
AddNote $doc "ATR adapts to current market volatility automatically. Wider multipliers required for gold due to larger intrabar wicks and higher pip value per point." | Out-Null

$atrRows = @(
    @("atrLen",      "14",   "14",   "10","2",  "20", "ATR period. 14 is the standard for both symbols."),
    @("atrSlMult",   "1.5",  "2.5",  "0.8","0.1","3.0","SL = ATR x multiplier. Gold wicks are larger - use 2.0-2.5."),
    @("rrRatio",     "1.5",  "2.0",  "1.0","0.1","3.0","TP = SL distance x R:R. Gold trends harder - try 2.0."),
    @("useTrail",    "true", "true", "-",  "-",  "-",  "Toggle trailing stop. Recommended ON for both symbols."),
    @("trailAtrMult","1.0",  "1.5",  "0.3","0.1","2.5","Trailing distance = ATR x value. Use wider value for gold.")
)
AddParamTable $doc $atrRows | Out-Null

$ph = $doc.Content.Paragraphs.Add()
$ph.Range.Text = "Typical SL/TP at default settings:"
$ph.Range.Font.Size = 9; $ph.Range.Font.Bold = $true
$ph.SpaceBefore = 2; $ph.SpaceAfter = 2
$ph.Range.InsertParagraphAfter()

$tbl2 = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, 3, 5)
$tbl2.Borders.Enable = $true
$hdrs2 = @("Symbol","Typical M5 ATR","SL at multiplier","TP at multiplier","Approx R:R")
for ($c=1;$c-le 5;$c++) {
    $cell = $tbl2.Cell(1,$c)
    SetCell $cell $hdrs2[$c-1] $true 1 9 $clrWhite
    $cell.Shading.BackgroundPatternColor = RgbToWd($clrBlue)
}
$d2 = @(
    @("EURUSD","8-12 pips","~12-18 pips","~18-27 pips","1 : 1.5"),
    @("XAUUSD","2.5-5.0 USD","~5.0-12.5 USD","~10-25 USD","1 : 2.0")
)
for ($r=0;$r-lt 2;$r++) {
    if ($r%2 -eq 0) { ShadeRow $tbl2.Rows.Item($r+2) $clrWhite } else { ShadeRow $tbl2.Rows.Item($r+2) $clrLtGray }
    for ($c=0;$c-lt 5;$c++) {
        $colr = if ($c -eq 1) { $clrOrange } else { $clrDkGray }
        SetCell $tbl2.Rows.Item($r+2).Cells.Item($c+1) $d2[$r][$c] $false 0 9 $colr
    }
}
$doc.Content.Paragraphs.Add() | Out-Null

# -------------------------------------------------------
# SECTION 6 - TRADE CONTROLS
# -------------------------------------------------------
AddSectionHeader $doc "6.  Trade Controls and Overtrading Protection" | Out-Null
AddNote $doc "Controls that cap daily exposure and prevent revenge trading. Gold is more volatile - fewer daily trades and longer cooldown recommended." | Out-Null

$ctrlRows = @(
    @("maxTradesDay","3","2","1","1","8","Max entries per day. 0 = unlimited. Gold: keep at 2-3."),
    @("cooldownBars","10","15","0","5","30","Bars to skip after a losing trade. Prevents revenge entries.")
)
AddParamTable $doc $ctrlRows | Out-Null

# -------------------------------------------------------
# SECTION 7 - CHART DISPLAY
# -------------------------------------------------------
AddSectionHeader $doc "7.  Chart Display Settings" | Out-Null
AddNote $doc "Visual aids drawn directly on the TradingView chart. Keep both ON while testing and reviewing entries." | Out-Null

$dispRows = @(
    @("showSLLine","true","true","-","-","-","Draws a dashed red SL line from entry bar for 20 bars. Always keep ON."),
    @("showLabels","true","true","-","-","-","Shows BUY/SELL arrows and SL/TP price labels on chart.")
)
AddParamTable $doc $dispRows | Out-Null

# -------------------------------------------------------
# SECTION 8 - STRATEGY TESTER SETTINGS
# -------------------------------------------------------
AddSectionHeader $doc "8.  TradingView Strategy Tester Settings for Backtesting" | Out-Null
AddNote $doc "Recommended settings for the TradingView Strategy Tester. process_orders_on_close = false is already set in script for realistic fill simulation." | Out-Null

$stRows = @(
    @("Symbol",               "EURUSD",                 "XAUUSD",                 "-","-","-",""),
    @("Timeframe",            "M5 (M1 for more trades)","M5 (M1 for more trades)","-","-","-","M1 needs paid plan for full history"),
    @("Commission",           "0.01% per side",         "0.01% per side",         "-","-","-","Adjust to your broker. ECN: 0.005-0.01%"),
    @("Slippage",             "1 tick",                 "1-2 ticks",              "-","-","-","Gold spreads are larger intraday"),
    @("Initial Capital",      "Match live account",     "Match live account",     "-","-","-","Use same size for realistic % drawdown"),
    @("Default Qty",          "2% of equity",           "1% of equity",           "-","-","-","Start lower on gold until backtest validated"),
    @("Date Range",           "Jan 2022 - Dec 2024",    "Jan 2022 - Dec 2024",    "-","-","-","3 years minimum for statistical validity"),
    @("Out-of-Sample",        "Jan 2025 - present",     "Jan 2025 - present",     "-","-","-","Always hold back recent data for forward test"),
    @("Target Profit Factor", ">=1.4",                  ">=1.4",                  "-","-","-","Below 1.3 = not worth trading live"),
    @("Target Max DD",        "<=15%",                  "<=15%",                  "-","-","-","Above 20% = too risky for a scalper"),
    @("Min Trade Count",      ">=200 trades",           ">=150 trades",           "-","-","-","Gold has fewer setups; lower min is acceptable")
)
AddParamTable $doc $stRows | Out-Null

# -------------------------------------------------------
# SECTION 9 - QUICK COPY-PASTE SUMMARY
# -------------------------------------------------------
AddSectionHeader $doc "9.  Quick Copy-Paste Summary" | Out-Null
AddNote $doc "Use this table when setting up Artemis V1 for the first time. Open TradingView > Pine Script Editor > paste ArtemisV1.pine > click the Settings gear icon > enter values below." | Out-Null

$sumRows = @(
    @("emaFastLen",   "20",   "20"),
    @("emaMidLen",    "50",   "50"),
    @("emaSlowLen",   "200",  "200"),
    @("adxLen",       "14",   "14"),
    @("adxThresh",    "20",   "25"),
    @("rsiLen",       "14",   "14"),
    @("rsiBullLo",    "40",   "40"),
    @("rsiBullHi",    "60",   "60"),
    @("rsiBearLo",    "40",   "40"),
    @("rsiBearHi",    "60",   "60"),
    @("stochK",       "14",   "14"),
    @("stochD",       "3",    "3"),
    @("stochSmooth",  "3",    "3"),
    @("atrLen",       "14",   "14"),
    @("atrSlMult",    "1.5",  "2.5"),
    @("rrRatio",      "1.5",  "2.0"),
    @("useTrail",     "true", "true"),
    @("trailAtrMult", "1.0",  "1.5"),
    @("maxTradesDay", "3",    "2"),
    @("cooldownBars", "10",   "15"),
    @("showSLLine",   "true", "true"),
    @("showLabels",   "true", "true")
)
AddSummaryTable $doc $sumRows | Out-Null

# -------------------------------------------------------
# SECTION 10 - OPTIMIZATION PRIORITY
# -------------------------------------------------------
AddSectionHeader $doc "10.  Optimization Priority - Tune in This Order" | Out-Null
AddNote $doc "Do NOT optimize all inputs simultaneously. Overfitting is the #1 killer of scalping strategies. Follow this priority sequence strictly." | Out-Null

$optTbl = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, 7, 4)
$optTbl.Borders.Enable = $true
$optHdr = @("Priority","Input","Reason","Tune Range")
for ($c=1;$c-le 4;$c++) {
    $cell = $optTbl.Cell(1,$c)
    SetCell $cell $optHdr[$c-1] $true 1 9 $clrWhite
    $cell.Shading.BackgroundPatternColor = RgbToWd($clrNavy)
}
$optTbl.Columns.Item(1).Width = $word.InchesToPoints(0.7)
$optTbl.Columns.Item(2).Width = $word.InchesToPoints(1.5)
$optTbl.Columns.Item(3).Width = $word.InchesToPoints(3.5)
$optTbl.Columns.Item(4).Width = $word.InchesToPoints(2.0)
$optData = @(
    @("1","atrSlMult",            "Single largest impact on win-rate and drawdown.",              "EURUSD: 1.0-2.0  |  XAUUSD: 1.5-3.0"),
    @("2","rrRatio",              "Controls expectancy directly. Too low = not worth the risk.",   "EURUSD: 1.3-2.0  |  XAUUSD: 1.5-2.5"),
    @("3","adxThresh",            "Filters ranging periods. Critical to avoid whipsaw entries.",   "EURUSD: 18-26  |  XAUUSD: 22-30"),
    @("4","rsiBullLo / rsiBearHi","Controls how deep a pullback must be before entry qualifies.", "Both: 35-48"),
    @("5","emaFastLen / emaMidLen","Adjust if signals are consistently too early or too late.",   "Fast: 10-30  |  Mid: 30-65"),
    @("6","cooldownBars",         "Tune only if consecutive losses are a recurring backtest issue.","Both: 0-30")
)
for ($r=0;$r-lt 6;$r++) {
    if ($r%2 -eq 0) { ShadeRow $optTbl.Rows.Item($r+2) $clrWhite } else { ShadeRow $optTbl.Rows.Item($r+2) $clrLtGray }
    for ($c=0;$c-lt 4;$c++) {
        SetCell $optTbl.Rows.Item($r+2).Cells.Item($c+1) $optData[$r][$c] $false 0 9 $clrDkGray
    }
}
$doc.Content.Paragraphs.Add() | Out-Null

# -------------------------------------------------------
# DISCLAIMER
# -------------------------------------------------------
$pd = $doc.Content.Paragraphs.Add()
$pd.Range.Text = "DISCLAIMER: These parameters are starting points based on strategy design principles. No parameter set guarantees profit. Always validate on a TradingView Paper Trading account before live trading. Past backtest results do not guarantee future performance."
$pd.Range.Font.Size   = 8
$pd.Range.Font.Italic = $true
$pd.Range.Font.Color  = RgbToWd($clrDkGray)
$pd.Alignment   = $wdCenter
$pd.SpaceBefore = 6
$pd.SpaceAfter  = 2
$pd.Shading.BackgroundPatternColor = RgbToWd($clrLtGray)
$pd.Range.InsertParagraphAfter()

# -------------------------------------------------------
# SAVE
# -------------------------------------------------------
$doc.SaveAs([ref]$outPath, [ref]16)
$doc.Close()
$word.Quit()
[System.Runtime.Interopservices.Marshal]::ReleaseComObject($word) | Out-Null
Write-Output "SUCCESS: $outPath"
