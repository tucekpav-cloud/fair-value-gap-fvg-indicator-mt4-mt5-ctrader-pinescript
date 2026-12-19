# Fair Value Gap (FVG) Pro — Multi-Platform Indicator

A clean, **zero-repainting** Fair Value Gap (FVG) indicator implemented with identical institutional logic across **TradingView (Pine Script v6)**, **MetaTrader 5 (MQL5)**, **MetaTrader 4 (MQL4)**, and **cTrader (C#)**.

Designed for intraday scalping and algorithmic integration on Forex majors (EURUSD, GBPUSD), Metals (XAUUSD, XAGUSD), and Indices.

![Fair Value Gap Pro Preview](screenshots/fvg_overview.png)

> **Live Backtests, Optimal Session Presets & Support:**
> For XAUUSD / EURUSD backtest statistics, recommended ATR thresholds per timeframe, ECN spread impact analysis, and community Q&A, visit the dedicated thread on **[Forex Scalping FVG indicator discussion](https://forex-scalping.com/viewtopic.php?t=20115)**.

---

## Core Logic & Features

- **Zero Repainting:** Zones are confirmed strictly on the close of candle 3.
  - **Bullish FVG:** `Low[candle 3] > High[candle 1]` (optional bullish displacement body check on candle 2).
  - **Bearish FVG:** `High[candle 3] < Low[candle 1]` (optional bearish displacement body check on candle 2).
- **Dynamic ATR Noise Filter:** Filters out micro-imbalances using `ATR(14) * Multiplier` (or fixed minimum points/pips).
- **Consequent Encroachment (50% CE):** Plots the exact equilibrium midpoint of every active imbalance.
- **4 Mitigation Modes:**
  1. `Wick Touch` — zone mitigates on first touch of the proximal edge.
  2. `50% CE` — zone mitigates when price reaches the midpoint equilibrium.
  3. `Full Wick` — zone mitigates when price sweeps the distal edge.
  4. `Full Close` — zone mitigates only on a full candle close beyond the distal edge.
- **EA / cBot Ready:** MT4, MT5, and cTrader versions expose 4 data buffers (`BullTop`, `BullBottom`, `BearTop`, `BearBottom`) for direct `iCustom()` / indicator referencing.

---

## Platform Matrix

| Platform | File | Version / API | Data Buffers (`iCustom` / cBot) | Alerts |
| :--- | :--- | :--- | :---: | :---: |
| **TradingView** | `tradingview/FairValueGap_Pro.pine` | Pine Script v6 | N/A | Built-in |
| **MetaTrader 5** | `mt5/FairValueGap_Pro.mq5` | MQL5 | 4 buffers (`DRAW_NONE`) | Optional |
| **MetaTrader 4** | `mt4/FairValueGap_Pro.mq4` | MQL4 (`#property strict`) | 4 buffers (`DRAW_NONE`) | Optional |
| **cTrader** | `ctrader/FairValueGapPro.cs` | cAlgo / .NET 6 | 4 `IndicatorDataSeries` | N/A |

---

## Installation

### TradingView (Pine Script v6)
1. Open [TradingView](https://www.tradingview.com/) and launch **Pine Editor**.
2. Copy the code from `tradingview/FairValueGap_Pro.pine` and click **Add to chart**.

### MetaTrader 5 / MetaTrader 4
1. Open `File → Open Data Folder` in your terminal.
2. Copy `FairValueGap_Pro.mq5` into `MQL5/Indicators/` (or `FairValueGap_Pro.mq4` into `MQL4/Indicators/`).
3. Compile in MetaEditor (`F7`) and attach to any chart.

### cTrader
1. Open **Automate → Indicators → New**.
2. Paste `ctrader/FairValueGapPro.cs`, click **Build** (`Ctrl+B`), and add to your chart.

---

## Key Parameters

| Parameter | Default | Description |
| :--- | :--- | :--- |
| `Use ATR Filter` | `true` | Scales minimum gap threshold dynamically to current volatility. |
| `ATR Period / Multiplier` | `14` / `0.5` | Imbalance must exceed `ATR * Multiplier` to qualify. |
| `Require Body Direction` | `true` | Middle impulse candle must close in the direction of the FVG. |
| `Mitigation Mode` | `50% CE` | Condition that stops extending the active box. |
| `Hide Mitigated Zones` | `false` | Deletes filled zones instead of dimming them. |
| `Max Active Zones` | `20` | Caps drawn objects to keep chart rendering fast. |

---

## Related Open-Source Tools
- [EURUSD Frankfurt Fix Strategy](https://github.com/tucekpav-cloud/eurusd-frankfurt-fix-strategy)
- [XAUUSD / XAGUSD Correlation SMT (Pine Script)](https://github.com/tucekpav-cloud/xauusd-xagusd-correlation-smt-pinescript)
- [XAUUSD Scalping Indicator (Pine Script)](https://github.com/tucekpav-cloud/xauusd-scalping-indicator-pinescript)

---

## License
MIT License — free for personal and commercial use.
