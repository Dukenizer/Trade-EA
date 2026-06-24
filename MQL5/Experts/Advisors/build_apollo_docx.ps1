# Build ApolloV1_Parameters.docx - MT5 input reference + Run A/B backtest guide

$outPath = "C:\CURSOR\Cursor - Trade-EA\MQL5\Experts\Advisors\ApolloV1_Parameters.docx"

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
$clrRed    = 0xC00000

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

function AddRunTable($doc, $rows) {
    $tbl = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, $rows.Count + 1, 4)
    $tbl.Borders.Enable = $true
    $tbl.AllowAutoFit   = $true
    $headers = @("Input Parameter (MT5 label)", "Run A - STRICT", "Run B - BALANCED", "Notes")
    for ($c = 1; $c -le 4; $c++) {
        $cell = $tbl.Cell(1, $c)
        SetCell $cell $headers[$c-1] $true 1 9 $clrWhite
        $cell.Shading.BackgroundPatternColor = RgbToWd($clrBlue)
    }
    $tbl.Columns.Item(1).Width = $word.InchesToPoints(2.4)
    $tbl.Columns.Item(2).Width = $word.InchesToPoints(1.3)
    $tbl.Columns.Item(3).Width = $word.InchesToPoints(1.3)
    $tbl.Columns.Item(4).Width = $word.InchesToPoints(2.5)
    $alt = $false
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $row  = $rows[$r]
        $tRow = $tbl.Rows.Item($r + 2)
        if ($alt) { ShadeRow $tRow $clrLtGray } else { ShadeRow $tRow $clrWhite }
        $alt = -not $alt
        for ($c = 0; $c -lt 4; $c++) {
            $colr = $clrDkGray
            if ($c -eq 1) { $colr = $clrBlack }
            if ($c -eq 2 -and $row[1] -ne $row[2]) { $colr = $clrOrange }
            SetCell $tRow.Cells.Item($c + 1) $row[$c] $false 0 9 $colr
        }
    }
    $doc.Content.Paragraphs.Add() | Out-Null
    return $tbl
}

function AddSimpleTable($doc, $headers, $rows, $colWidths) {
    $cols = $headers.Count
    $tbl = $doc.Tables.Add($doc.Content.Paragraphs.Item($doc.Paragraphs.Count).Range, $rows.Count + 1, $cols)
    $tbl.Borders.Enable = $true
    $tbl.AllowAutoFit   = $true
    for ($c = 1; $c -le $cols; $c++) {
        $cell = $tbl.Cell(1, $c)
        SetCell $cell $headers[$c-1] $true 1 9 $clrWhite
        $cell.Shading.BackgroundPatternColor = RgbToWd($clrNavy)
    }
    for ($i = 0; $i -lt $colWidths.Count; $i++) {
        $tbl.Columns.Item($i + 1).Width = $word.InchesToPoints($colWidths[$i])
    }
    $alt = $false
    for ($r = 0; $r -lt $rows.Count; $r++) {
        $tRow = $tbl.Rows.Item($r + 2)
        if ($alt) { ShadeRow $tRow $clrLtGray } else { ShadeRow $tRow $clrWhite }
        $alt = -not $alt
        for ($c = 0; $c -lt $cols; $c++) {
            SetCell $tRow.Cells.Item($c + 1) $rows[$r][$c] $false 0 9 $clrDkGray
        }
    }
    $doc.Content.Paragraphs.Add() | Out-Null
    return $tbl
}

# -------------------------------------------------------
# TITLE BLOCK
# -------------------------------------------------------
$p = $doc.Content.Paragraphs.Add()
$p.Range.Text = "Apollo V1 - MT5 Parameter Reference and Backtest Guide"
$p.Range.Font.Size  = 18
$p.Range.Font.Bold  = $true
$p.Range.Font.Color = RgbToWd($clrWhite)
$p.Alignment   = $wdCenter
$p.SpaceBefore = 4
$p.SpaceAfter  = 0
$p.Shading.BackgroundPatternColor = RgbToWd($clrNavy)
$p.Range.InsertParagraphAfter()

$p2 = $doc.Content.Paragraphs.Add()
$p2.Range.Text = "Instrument: XAUUSD (primary)  |  Chart: M1 with M5 signal layer  |  Platform: MetaTrader 5  |  EA Version: 1.07  |  Generated: June 2026"
$p2.Range.Font.Size   = 9
$p2.Range.Font.Italic = $true
$p2.Range.Font.Color  = RgbToWd($clrDkGray)
$p2.Alignment   = $wdCenter
$p2.SpaceBefore = 2
$p2.SpaceAfter  = 2
$p2.Range.InsertParagraphAfter()

$p3 = $doc.Content.Paragraphs.Add()
$p3.Range.Text = "GOAL: Validate whether ApolloV1 can reliably earn ~$50 USD per month on a $2,000 account at 1% risk. Run A (STRICT) vs Run B (BALANCED) on the same 6-month window before any live deployment."
$p3.Range.Font.Size  = 8
$p3.Range.Font.Bold  = $true
$p3.Range.Font.Color = RgbToWd($clrGreen)
$p3.SpaceBefore = 0
$p3.SpaceAfter  = 6
$p3.Shading.BackgroundPatternColor = RgbToWd($clrLtGrn)
$p3.Range.InsertParagraphAfter()

# -------------------------------------------------------
# SECTION 1 - STRATEGY TESTER (LOCKED)
# -------------------------------------------------------
AddSectionHeader $doc "1.  Strategy Tester Settings (same for Run A and Run B)" | Out-Null
AddNote $doc "Open MT5 > View > Strategy Tester (Ctrl+R). Set these ONCE. Do not change between Run A and Run B except the EA Inputs tab (Signal Preset)." | Out-Null

AddSimpleTable $doc @("Field", "Value") @(
    @("Expert", "Advisors\ApolloV1.ex5"),
    @("Symbol", "XAUUSD"),
    @("Timeframe", "M1"),
    @("Period", "Custom: 2026.01.01 to 2026.06.21"),
    @("Forward testing", "No"),
    @("Execution delays", "5 ms - emulate slippage and requotes: ON"),
    @("Modelling", "Every tick based on real ticks"),
    @("Deposit", "2000 USD"),
    @("Leverage", "1:100 (or match Pepperstone demo)"),
    @("Optimization", "Disabled"),
    @("Visual mode", "Off"),
    @("Profit in pips for faster calculations", "UNCHECKED")
) @(2.5, 4.0) | Out-Null

AddNote $doc "Before testing: MetaEditor > open ApolloV1.mq5 > press F7 (0 errors). Recompile on each MT5 terminal you use." | Out-Null

# -------------------------------------------------------
# SECTION 2 - INDICATOR SETTINGS
# -------------------------------------------------------
AddSectionHeader $doc "2.  === Indicator Settings ===" | Out-Null
AddNote $doc "Expert properties (gear icon) > Inputs tab. Labels below match MT5 exactly." | Out-Null

$indRows = @(
    @("Fast EMA period", "8", "8", "Standard fast trend EMA."),
    @("Slow EMA period", "21", "21", "Intermediate EMA in the stack."),
    @("Macro EMA (entry chart)", "50", "50", "Macro trend filter on signal TF."),
    @("M15 EMA for higher-TF bias", "200", "200", "Price must align with M15 bias."),
    @("RSI period (applied on M5)", "14", "14", "RSI always calculated on M5."),
    @("ATR period", "14", "14", "Used for SL/TP distance and trail."),
    @("ADX period", "14", "14", "Trend strength filter period."),
    @("Min ADX to allow entry (0 = disabled; XAUUSD try 25-28)", "25.0", "25.0*", "*BALANCED preset uses ADX 24 internally at runtime."),
    @("Require +DI/-DI alignment with trend direction", "true", "true", "Blocks misaligned DI entries.")
)
AddRunTable $doc $indRows | Out-Null

# -------------------------------------------------------
# SECTION 3 - SIGNAL LAYER
# -------------------------------------------------------
AddSectionHeader $doc "3.  === Signal Layer ===" | Out-Null
AddNote $doc "ONLY difference between Run A and Run B is the Signal Preset row." | Out-Null

$sigRows = @(
    @("Strict=default | Runner=hard SL+trail | Balanced=more trades", "PRESET_STRICT", "PRESET_BALANCED", "ONLY row that changes between Run A and B."),
    @("On M1 chart: use M5 for trend/signal evaluation", "true", "true", "Reduces M1 noise; keep ON."),
    @("Allow buy entries", "true", "true", "Long entries enabled."),
    @("Allow sell entries (XAUUSD backtest: shorts ~29% WR)", "false", "false", "Keep OFF for XAUUSD until validated."),
    @("Log which gate blocked entry (once per signal bar)", "false", "false", "Set true only for diagnostics.")
)
AddRunTable $doc $sigRows | Out-Null

# -------------------------------------------------------
# SECTION 4 - SL / TP SETTINGS
# -------------------------------------------------------
AddSectionHeader $doc "4.  === SL / TP Settings ===" | Out-Null
AddNote $doc "Hard SL is ALWAYS set at order placement. Trailing never replaces the initial stop." | Out-Null

$slRows = @(
    @("Stop Loss = ATR x this (used when UseSRStop=false)", "1.2", "1.2", "Validated SL distance."),
    @("Take Profit = ATR x this (always ATR-based)", "2.0", "2.0", "Fixed TP; R:R ~ 1.67:1 vs SL."),
    @("Min ATR in price units (0 = disabled)", "0.0", "0.0", "Optional: 0.80 for XAUUSD in custom tests."),
    @("Max ATR in price units (0 = disabled)", "0.0", "0.0", "Optional: 5.00 for XAUUSD in custom tests."),
    @("Use swing S&R for SL instead of ATR multiple", "false", "false", "Keep OFF unless separately tested."),
    @("Bars to look back for swing high/low", "12", "12", "Used only if S&R SL enabled."),
    @("Extra buffer beyond swing = ATR x this", "0.3", "0.3", "Used only if S&R SL enabled.")
)
AddRunTable $doc $slRows | Out-Null

# -------------------------------------------------------
# SECTION 5 - RSI PULLBACK
# -------------------------------------------------------
AddSectionHeader $doc "5.  === RSI Pullback Settings ===" | Out-Null
AddNote $doc "RSI is a pullback timer only - never used for countertrend entries." | Out-Null

$rsiRows = @(
    @("Long: RSI must dip below this (XAUUSD=40, EURUSD=45)", "40.0", "40.0", "Gold default; EURUSD use 45 separately."),
    @("Short: RSI must rise above this (XAUUSD=60, EURUSD=55)", "60.0", "60.0", "Irrelevant while shorts disabled."),
    @("Bars to look back for RSI dip/rise", "6", "6", "Lookback for pullback detection.")
)
AddRunTable $doc $rsiRows | Out-Null

# -------------------------------------------------------
# SECTION 6 - RISK MANAGEMENT
# -------------------------------------------------------
AddSectionHeader $doc "6.  === Risk Management ===" | Out-Null
AddNote $doc "Max spread = 60 is critical for XAUUSD. Default EA file shows 20 - you MUST set 60 for gold backtests." | Out-Null

$riskRows = @(
    @("% account balance risked per trade (0 = use FixedLot)", "1.0", "1.0", "Run C: change to 1.25 on winning preset only."),
    @("Fixed lot size override (0 = use RiskPercent)", "0.0", "0.0", "Keep 0 to use percent risk."),
    @("Max new trades per day", "6", "6", "Caps daily exposure."),
    @("Pause after N consecutive losses (resets midnight)", "3", "3", "Auto-pause safety."),
    @("Max allowed spread in points (EURUSD~20, XAUUSD~60)", "60", "60", "REQUIRED for XAUUSD - not 20.")
)
AddRunTable $doc $riskRows | Out-Null

# -------------------------------------------------------
# SECTION 7 - SESSION FILTERS
# -------------------------------------------------------
AddSectionHeader $doc "7.  === Session Filters (UTC) ===" | Out-Null

$sessRows = @(
    @("Session 1 start (London)", "07:00", "07:00", "London open window."),
    @("Session 1 end", "11:30", "11:30", ""),
    @("Session 2 start (NY overlap)", "13:00", "13:00", "NY overlap window."),
    @("Session 2 end", "17:00", "17:00", ""),
    @("Manual news pause toggle (operator-controlled)", "false", "false", "Operator sets manually.")
)
AddRunTable $doc $sessRows | Out-Null

# -------------------------------------------------------
# SECTION 8 - EXIT FEATURES
# -------------------------------------------------------
AddSectionHeader $doc "8.  === Exit Features (Custom preset only) ===" | Out-Null
AddNote $doc "Partial close destroyed R:R in v1.06 backtests - keep OFF. RUNNER preset enables trail automatically when selected." | Out-Null

$exitRows = @(
    @("Trailing stop (RUNNER preset enables automatically)", "false", "false", "OFF for STRICT and BALANCED."),
    @("Trail distance = ATR x this (once activated)", "0.8", "0.8", ""),
    @("Start trailing after profit >= ATR x this", "1.5", "1.5", ""),
    @("Partial close (not recommended - destroys R:R in backtests)", "false", "false", "NEVER enable for validation."),
    @("Percent of position to close partially", "50.0", "50.0", "Ignored when partial OFF."),
    @("Trigger partial after profit >= ATR x this (if enabled)", "1.5", "1.5", "Ignored when partial OFF.")
)
AddRunTable $doc $exitRows | Out-Null

# -------------------------------------------------------
# SECTION 9 - EA IDENTITY
# -------------------------------------------------------
AddSectionHeader $doc "9.  === EA Identity ===" | Out-Null

$idRows = @(
    @("Unique EA identifier", "202501", "202501", "Magic number."),
    @("Max slippage in points", "20", "20", ""),
    @("Order fill mode", "ORDER_FILLING_RETURN", "ORDER_FILLING_RETURN", "Pepperstone / ECN default."),
    @("Print trade log to journal", "true", "true", "Experts tab logging.")
)
AddRunTable $doc $idRows | Out-Null

# -------------------------------------------------------
# SECTION 10 - HOW TO RUN A AND B
# -------------------------------------------------------
AddSectionHeader $doc "10.  Step-by-Step: Run A then Run B" | Out-Null

AddSimpleTable $doc @("Step", "Action") @(
    @("1", "Set Strategy Tester fields from Section 1."),
    @("2", "Expert properties > Inputs: set ALL values from Sections 2-9 (Run A column)."),
    @("3", "Confirm Signal Preset = PRESET_STRICT and Max spread = 60."),
    @("4", "Click Start. Wait for completion (real ticks may take time)."),
    @("5", "Record results in Section 11. Save HTML report: ApolloV1_STRICT_Jan-Jun.html"),
    @("6", "Change ONLY Signal Preset to PRESET_BALANCED."),
    @("7", "Click Start again. Save report: ApolloV1_BALANCED_Jan-Jun.html"),
    @("8", "Fill Section 11 comparison table. Apply decision rules in Section 12.")
) @(0.6, 6.0) | Out-Null

# -------------------------------------------------------
# SECTION 11 - RESULTS TABLE
# -------------------------------------------------------
AddSectionHeader $doc "11.  Results - Fill In After Each Run" | Out-Null

AddSimpleTable $doc @("Metric", "Run A - STRICT", "Run B - BALANCED", "Winner?") @(
    @("Total Net Profit ($)", "", "", ""),
    @("Profit Factor", "", "", ""),
    @("Total Trades", "", "", ""),
    @("Profit Trades (% of total)", "", "", ""),
    @("Balance Drawdown Maximal (%)", "", "", ""),
    @("Average profit trade ($)", "", "", ""),
    @("Average loss trade ($)", "", "", ""),
    @("Months with net >= $50 (of 6)", "", "", "")
) @(2.2, 1.5, 1.5, 1.3) | Out-Null

AddNote $doc "Monthly breakdown (optional): group closed trades by month in the HTML report for Jan-Jun 2026." | Out-Null

AddSimpleTable $doc @("Month", "Run A net ($)", "Run B net ($)") @(
    @("Jan 2026", "", ""),
    @("Feb 2026", "", ""),
    @("Mar 2026", "", ""),
    @("Apr 2026", "", ""),
    @("May 2026", "", ""),
    @("Jun 2026 (partial to 21st)", "", ""),
    @("TOTAL", "", "")
) @(1.8, 2.0, 2.0) | Out-Null

# -------------------------------------------------------
# SECTION 12 - DECISION RULES
# -------------------------------------------------------
AddSectionHeader $doc "12.  Decision Rules ($50/month goal)" | Out-Null

AddSimpleTable $doc @("Scenario", "Condition", "Action") @(
    @("BALANCED wins", "Net > STRICT AND PF >= 1.15 AND Trades >= 50 AND Max DD <= 10%", "Switch working preset to BALANCED. Proceed to Run C."),
    @("STRICT wins", "Net >= BALANCED OR BALANCED PF < 1.10", "Keep STRICT. Proceed to Run C only if PF >= 1.15 and Trades >= 30."),
    @("Both fail", "Total net < $150 OR PF < 1.10 OR Trades < 30", "Do NOT deploy. Request v1.08 (ADX rising filter, symbol spread defaults)."),
    @("Goal met", ">= 4 of 6 months net >= $50 AND 6-month total >= $300", "Eligible for demo validation (Section 13).")
) @(1.3, 3.2, 2.0) | Out-Null

# -------------------------------------------------------
# SECTION 13 - RUN C (RISK 1.25%)
# -------------------------------------------------------
AddSectionHeader $doc "13.  Run C - Raise Risk (after A vs B winner chosen)" | Out-Null
AddNote $doc "Change ONE input on the winning preset. All other inputs identical to the winning run." | Out-Null

AddSimpleTable $doc @("Input Parameter (MT5 label)", "Value", "Notes") @(
    @("% account balance risked per trade (0 = use FixedLot)", "1.25", "Was 1.0 in Run A/B."),
    @("Signal Preset", "Winner from Run A or B", "Do not change anything else.")
) @(3.5, 1.2, 2.8) | Out-Null

AddSimpleTable $doc @("Run C pass check", "Target") @(
    @("Net profit vs winner at 1%", ">= 25% higher"),
    @("Max drawdown", "<= 12%"),
    @("Profit Factor", ">= 1.12")
) @(3.5, 2.0) | Out-Null

# -------------------------------------------------------
# SECTION 14 - DEMO THEN LIVE
# -------------------------------------------------------
AddSectionHeader $doc "14.  Demo Validation Then Live (only if backtest passes)" | Out-Null

AddSimpleTable $doc @("Phase", "Setting / Rule") @(
    @("Demo account", "Pepperstone demo, XAUUSD, winning preset + Max spread 60"),
    @("Demo duration", "4 weeks minimum, no manual interference"),
    @("Demo pass", "PF >= 1.10 over >= 15 trades, net positive, no fill errors"),
    @("Live start risk", "0.5% for 2 weeks, then 1.0% (or 1.25% if Run C passed)"),
    @("Live symbol", "XAUUSD only - EURUSD OFF until separate profile validated"),
    @("Stop live", "Month DD > 6% or repeated order failures")
) @(2.0, 4.5) | Out-Null

# -------------------------------------------------------
# SECTION 15 - CHECKLIST
# -------------------------------------------------------
AddSectionHeader $doc "15.  Pre-Flight Checklist" | Out-Null

AddSimpleTable $doc @("Done?", "Item") @(
    @("[ ]", "F7 compiled ApolloV1 v1.07 (0 errors)"),
    @("[ ]", "Strategy Tester: Every tick, pips box OFF, 2026.01.01 to 2026.06.21"),
    @("[ ]", "Run A: PRESET_STRICT, Max spread = 60, Risk = 1.0"),
    @("[ ]", "Run B: PRESET_BALANCED only, everything else identical"),
    @("[ ]", "Section 11 results table completed"),
    @("[ ]", "Decision rule applied (Section 12)"),
    @("[ ]", "Run C completed if applicable (Section 13)"),
    @("[ ]", "Demo 4 weeks before any live capital")
) @(0.5, 6.0) | Out-Null

# -------------------------------------------------------
# DISCLAIMER
# -------------------------------------------------------
$pd = $doc.Content.Paragraphs.Add()
$pd.Range.Text = "DISCLAIMER: ApolloV1 parameters and backtest procedures are guides based on strategy development to date. No configuration guarantees profit. Past backtest results do not guarantee future performance. Always validate on demo before live trading. EURUSD is not validated on these XAUUSD-tuned defaults."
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
