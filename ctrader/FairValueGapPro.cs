using System;
using System.Collections.Generic;
using cAlgo.API;
using cAlgo.API.Indicators;

namespace cAlgo
{
    public enum MitigationMode
    {
        WickTouch,
        MidpointCE,
        FullWick,
        FullClose
    }

    [Indicator(IsOverlay = true, TimeZone = TimeZones.UTC, AccessRights = AccessRights.None)]
    public class FairValueGapPro : Indicator
    {
        [Parameter("Use ATR Filter", DefaultValue = true, Group = "Detection & Filter")]
        public bool UseAtrFilter { get; set; }

        [Parameter("ATR Period", DefaultValue = 14, MinValue = 1, Group = "Detection & Filter")]
        public int AtrPeriod { get; set; }

        [Parameter("Min Gap (ATR Multiplier)", DefaultValue = 0.5, MinValue = 0.0, Step = 0.1, Group = "Detection & Filter")]
        public double AtrMultiplier { get; set; }

        [Parameter("Min Gap (Pips, ATR off)", DefaultValue = 2.0, MinValue = 0.0, Step = 0.5, Group = "Detection & Filter")]
        public double MinPips { get; set; }

        [Parameter("Require Impulse Body Direction", DefaultValue = true, Group = "Detection & Filter")]
        public bool RequireBodyDir { get; set; }

        [Parameter("Mitigation Mode", DefaultValue = MitigationMode.MidpointCE, Group = "Mitigation & Limits")]
        public MitigationMode MitMode { get; set; }

        [Parameter("Delete Mitigated Zones", DefaultValue = false, Group = "Mitigation & Limits")]
        public bool HideMitigated { get; set; }

        [Parameter("Max Stored Zones", DefaultValue = 25, MinValue = 1, MaxValue = 200, Group = "Mitigation & Limits")]
        public int MaxZones { get; set; }

        [Parameter("Show 50% CE Line", DefaultValue = true, Group = "Visuals")]
        public bool ShowCe { get; set; }

        [Parameter("Bullish FVG Color", DefaultValue = "#3826A69A", Group = "Visuals")]
        public Color BullColor { get; set; }

        [Parameter("Bearish FVG Color", DefaultValue = "#38EF5350", Group = "Visuals")]
        public Color BearColor { get; set; }

        [Parameter("Mitigated FVG Color", DefaultValue = "#24787B86", Group = "Visuals")]
        public Color MitigatedColor { get; set; }

        [Parameter("50% CE Line Color", DefaultValue = "#99FFFFFF", Group = "Visuals")]
        public Color CeColor { get; set; }

        // Exposed data series for cBots
        [Output("Bull FVG Top", LineColor = "Transparent")]
        public IndicatorDataSeries BullTopSeries { get; set; }

        [Output("Bull FVG Bottom", LineColor = "Transparent")]
        public IndicatorDataSeries BullBotSeries { get; set; }

        [Output("Bear FVG Top", LineColor = "Transparent")]
        public IndicatorDataSeries BearTopSeries { get; set; }

        [Output("Bear FVG Bottom", LineColor = "Transparent")]
        public IndicatorDataSeries BearBotSeries { get; set; }

        private sealed class FvgZone
        {
            public int Id;
            public int StartIndex;
            public int CreatedIndex;
            public int EndIndex;
            public double Top;
            public double Bottom;
            public double Ce;
            public bool IsBull;
            public bool Mitigated;
        }

        private readonly List<FvgZone> _zones = new List<FvgZone>();
        private AverageTrueRange _atr;
        private int _nextId = 1;
        private int _lastProcessedClosedBar = -1;
        private const string Prefix = "FVGPRO_CT_";

        protected override void Initialize()
        {
            _atr = Indicators.AverageTrueRange(AtrPeriod, MovingAverageType.Simple);
        }

        public override void Calculate(int index)
        {
            if (index < 3)
                return;

            int closedIdx = index - 1;

            // Process each closed candle exactly once (zero repainting)
            if (closedIdx > _lastProcessedClosedBar)
            {
                _lastProcessedClosedBar = closedIdx;

                BullTopSeries[closedIdx] = double.NaN;
                BullBotSeries[closedIdx] = double.NaN;
                BearTopSeries[closedIdx] = double.NaN;
                BearBotSeries[closedIdx] = double.NaN;

                // 1. Evaluate mitigation on the newly closed bar
                for (int j = _zones.Count - 1; j >= 0; j--)
                {
                    var z = _zones[j];
                    if (z.Mitigated || closedIdx <= z.CreatedIndex)
                        continue;

                    bool hit = IsMitigated(z, closedIdx);
                    if (hit)
                    {
                        if (HideMitigated)
                        {
                            RemoveZoneAt(j);
                        }
                        else
                        {
                            z.Mitigated = true;
                            z.EndIndex = closedIdx;
                            DrawOrUpdateZone(z, closedIdx);
                        }
                    }
                }

                // 2. Detect new FVG (candle 1 = closedIdx - 2, candle 2 = closedIdx - 1, candle 3 = closedIdx)
                double minGap = UseAtrFilter
                    ? _atr.Result[closedIdx - 1] * AtrMultiplier
                    : MinPips * Symbol.PipSize;

                bool bullBodyOk = !RequireBodyDir || Bars.ClosePrices[closedIdx - 1] > Bars.OpenPrices[closedIdx - 1];
                bool bearBodyOk = !RequireBodyDir || Bars.ClosePrices[closedIdx - 1] < Bars.OpenPrices[closedIdx - 1];

                double low3  = Bars.LowPrices[closedIdx];
                double high1 = Bars.HighPrices[closedIdx - 2];
                double high3 = Bars.HighPrices[closedIdx];
                double low1  = Bars.LowPrices[closedIdx - 2];

                if (low3 > high1 && bullBodyOk && (low3 - high1) >= minGap)
                {
                    AddZone(closedIdx - 2, closedIdx, low3, high1, true);
                    BullTopSeries[closedIdx] = low3;
                    BullBotSeries[closedIdx] = high1;
                }
                else if (high3 < low1 && bearBodyOk && (low1 - high3) >= minGap)
                {
                    AddZone(closedIdx - 2, closedIdx, low1, high3, false);
                    BearTopSeries[closedIdx] = low1;
                    BearBotSeries[closedIdx] = high3;
                }
            }

            // 3. Extend unmitigated zones to current bar
            for (int j = 0; j < _zones.Count; j++)
            {
                if (!_zones[j].Mitigated)
                    DrawOrUpdateZone(_zones[j], index);
            }
        }

        private bool IsMitigated(FvgZone z, int barIdx)
        {
            if (z.IsBull)
            {
                switch (MitMode)
                {
                    case MitigationMode.WickTouch:  return Bars.LowPrices[barIdx]   <= z.Top;
                    case MitigationMode.MidpointCE: return Bars.LowPrices[barIdx]   <= z.Ce;
                    case MitigationMode.FullWick:   return Bars.LowPrices[barIdx]   <= z.Bottom;
                    case MitigationMode.FullClose:  return Bars.ClosePrices[barIdx] <= z.Bottom;
                }
            }
            else
            {
                switch (MitMode)
                {
                    case MitigationMode.WickTouch:  return Bars.HighPrices[barIdx]  >= z.Bottom;
                    case MitigationMode.MidpointCE: return Bars.HighPrices[barIdx]  >= z.Ce;
                    case MitigationMode.FullWick:   return Bars.HighPrices[barIdx]  >= z.Top;
                    case MitigationMode.FullClose:  return Bars.ClosePrices[barIdx] >= z.Top;
                }
            }
            return false;
        }

        private void AddZone(int startIdx, int createdIdx, double top, double bottom, bool isBull)
        {
            var z = new FvgZone
            {
                Id = _nextId++,
                StartIndex = startIdx,
                CreatedIndex = createdIdx,
                EndIndex = createdIdx,
                Top = top,
                Bottom = bottom,
                Ce = (top + bottom) * 0.5,
                IsBull = isBull,
                Mitigated = false
            };

            _zones.Add(z);
            while (_zones.Count > MaxZones)
                RemoveZoneAt(0);
        }

        private void RemoveZoneAt(int idx)
        {
            int id = _zones[idx].Id;
            Chart.RemoveObject(Prefix + "BOX_" + id);
            Chart.RemoveObject(Prefix + "CE_" + id);
            _zones.RemoveAt(idx);
        }

        private void DrawOrUpdateZone(FvgZone z, int rightIdx)
        {
            string boxName = Prefix + "BOX_" + z.Id;
            string ceName  = Prefix + "CE_"  + z.Id;

            int endX = z.Mitigated ? z.EndIndex : rightIdx;
            Color fill = z.Mitigated ? MitigatedColor : (z.IsBull ? BullColor : BearColor);

            var rect = Chart.DrawRectangle(boxName, z.StartIndex, z.Top, endX, z.Bottom, fill);
            rect.IsFilled = true;

            if (ShowCe)
            {
                Color lineCol = z.Mitigated ? MitigatedColor : CeColor;
                Chart.DrawTrendLine(ceName, z.StartIndex, z.Ce, endX, z.Ce, lineCol, 1, LineStyle.Dots);
            }
        }
    }
}
