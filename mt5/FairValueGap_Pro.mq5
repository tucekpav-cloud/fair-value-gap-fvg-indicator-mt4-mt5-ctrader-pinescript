//+------------------------------------------------------------------+
//|                                            FairValueGap_Pro.mq5  |
//|                      Zero-Repainting FVG + 50% CE & Mitigation   |
//|                                   https://forex-scalping.com     |
//+------------------------------------------------------------------+
#property copyright "Forex-Scalping.com"
#property link      "https://forex-scalping.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   4

#property indicator_label1  "Bull FVG Top"
#property indicator_type1   DRAW_NONE
#property indicator_label2  "Bull FVG Bottom"
#property indicator_type2   DRAW_NONE
#property indicator_label3  "Bear FVG Top"
#property indicator_type3   DRAW_NONE
#property indicator_label4  "Bear FVG Bottom"
#property indicator_type4   DRAW_NONE

enum ENUM_MITIGATION_MODE
{
   MIT_WICK_TOUCH = 0, // Wick Touch (Proximal)
   MIT_CE_50      = 1, // 50% Consequent Encroachment
   MIT_FULL_WICK  = 2, // Full Wick (Distal)
   MIT_FULL_CLOSE = 3  // Full Candle Close (Distal)
};

//--- Inputs
input bool                 InpUseAtrFilter   = true;           // Use ATR Noise Filter
input int                  InpAtrPeriod      = 14;             // ATR Period
input double               InpAtrMultiplier  = 0.5;            // Min Gap (ATR Multiplier)
input int                  InpMinPoints      = 20;             // Min Gap in Points (if ATR off)
input bool                 InpRequireBodyDir = true;           // Require Impulse Body Direction
input ENUM_MITIGATION_MODE InpMitMode        = MIT_CE_50;      // Mitigation Mode
input bool                 InpHideMitigated  = false;          // Delete Mitigated Zones
input int                  InpMaxLookback    = 500;            // Max Bars to Scan
input int                  InpMaxZones       = 25;             // Max Stored Zones
input int                  InpExtendBars     = 10;             // Right Extension (Bars)
input bool                 InpShowCE         = true;           // Show 50% CE Line
input color                InpBullColor      = C'22,74,64';    // Bullish FVG Color
input color                InpBearColor      = C'92,32,36';    // Bearish FVG Color
input color                InpMitColor       = C'55,58,64';    // Mitigated FVG Color
input color                InpCeColor        = clrSilver;      // 50% CE Line Color
input bool                 InpEnableAlerts   = false;          // Enable Popup Alerts

//--- Indicator Buffers (for EA iCustom access)
double BullTopBuf[];
double BullBotBuf[];
double BearTopBuf[];
double BearBotBuf[];

struct FvgZone
{
   int      id;
   datetime startTime;
   datetime endTime;
   double   top;
   double   bottom;
   double   ce;
   bool     isBull;
   bool     mitigated;
   int      createdBarIndex;
};

FvgZone  g_zones[];
int      g_nextId      = 1;
int      g_atrHandle   = INVALID_HANDLE;
datetime g_lastBarTime = 0;
string   g_prefix      = "FVGPRO_";

//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BullTopBuf, INDICATOR_DATA);
   SetIndexBuffer(1, BullBotBuf, INDICATOR_DATA);
   SetIndexBuffer(2, BearTopBuf, INDICATOR_DATA);
   SetIndexBuffer(3, BearBotBuf, INDICATOR_DATA);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   g_atrHandle = iATR(_Symbol, _Period, InpAtrPeriod);
   if(g_atrHandle == INVALID_HANDLE)
      return(INIT_FAILED);

   ObjectsDeleteAll(0, g_prefix);
   ArrayResize(g_zones, 0);
   g_nextId      = 1;
   g_lastBarTime = 0;

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, g_prefix);
   if(g_atrHandle != INVALID_HANDLE)
      IndicatorRelease(g_atrHandle);
}

//+------------------------------------------------------------------+
void DeleteZoneObjects(int id)
{
   ObjectDelete(0, g_prefix + "BOX_" + IntegerToString(id));
   ObjectDelete(0, g_prefix + "CE_"  + IntegerToString(id));
}

//+------------------------------------------------------------------+
void DrawOrUpdateZone(const FvgZone &z, datetime activeRightTime)
{
   string boxName = g_prefix + "BOX_" + IntegerToString(z.id);
   string ceName  = g_prefix + "CE_"  + IntegerToString(z.id);

   datetime rightTime = z.mitigated ? z.endTime : activeRightTime;
   color    boxColor  = z.mitigated ? InpMitColor : (z.isBull ? InpBullColor : InpBearColor);

   if(ObjectFind(0, boxName) < 0)
   {
      ObjectCreate(0, boxName, OBJ_RECTANGLE, 0, z.startTime, z.top, rightTime, z.bottom);
      ObjectSetInteger(0, boxName, OBJPROP_FILL, true);
      ObjectSetInteger(0, boxName, OBJPROP_BACK, true);
      ObjectSetInteger(0, boxName, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, boxName, OBJPROP_HIDDEN, true);
   }
   else
   {
      ObjectSetInteger(0, boxName, OBJPROP_TIME, 1, rightTime);
   }
   ObjectSetInteger(0, boxName, OBJPROP_COLOR, boxColor);

   if(InpShowCE)
   {
      if(ObjectFind(0, ceName) < 0)
      {
         ObjectCreate(0, ceName, OBJ_TREND, 0, z.startTime, z.ce, rightTime, z.ce);
         ObjectSetInteger(0, ceName, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, ceName, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, ceName, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, ceName, OBJPROP_BACK, true);
         ObjectSetInteger(0, ceName, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, ceName, OBJPROP_HIDDEN, true);
      }
      else
      {
         ObjectSetInteger(0, ceName, OBJPROP_TIME, 1, rightTime);
      }
      ObjectSetInteger(0, ceName, OBJPROP_COLOR, z.mitigated ? InpMitColor : InpCeColor);
   }
}

//+------------------------------------------------------------------+
void RemoveZoneAt(int idx)
{
   DeleteZoneObjects(g_zones[idx].id);
   int total = ArraySize(g_zones);
   for(int k = idx; k < total - 1; k++)
      g_zones[k] = g_zones[k + 1];
   ArrayResize(g_zones, total - 1);
}

//+------------------------------------------------------------------+
void AddZone(datetime startTime, double top, double bottom, bool isBull, int barIdx)
{
   FvgZone z;
   z.id              = g_nextId++;
   z.startTime       = startTime;
   z.endTime         = startTime;
   z.top             = top;
   z.bottom          = bottom;
   z.ce              = (top + bottom) * 0.5;
   z.isBull          = isBull;
   z.mitigated       = false;
   z.createdBarIndex = barIdx;

   int sz = ArraySize(g_zones);
   ArrayResize(g_zones, sz + 1);
   g_zones[sz] = z;

   while(ArraySize(g_zones) > InpMaxZones)
      RemoveZoneAt(0);
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < MathMax(5, InpAtrPeriod + 3))
      return(0);

   if(BarsCalculated(g_atrHandle) < rates_total)
      return(0);

   bool isFullScan = (prev_calculated == 0);
   bool isNewBar   = (time[rates_total - 1] != g_lastBarTime);

   if(!isFullScan && !isNewBar)
      return(rates_total);

   double atrBuf[];
   if(CopyBuffer(g_atrHandle, 0, 0, rates_total, atrBuf) < rates_total)
      return(prev_calculated);

   int startIdx;
   if(isFullScan)
   {
      ObjectsDeleteAll(0, g_prefix);
      ArrayResize(g_zones, 0);
      g_nextId = 1;

      ArrayInitialize(BullTopBuf, EMPTY_VALUE);
      ArrayInitialize(BullBotBuf, EMPTY_VALUE);
      ArrayInitialize(BearTopBuf, EMPTY_VALUE);
      ArrayInitialize(BearBotBuf, EMPTY_VALUE);

      startIdx = MathMax(2, rates_total - InpMaxLookback);
   }
   else
   {
      startIdx = MathMax(2, prev_calculated - 1);
      BullTopBuf[rates_total - 1] = EMPTY_VALUE;
      BullBotBuf[rates_total - 1] = EMPTY_VALUE;
      BearTopBuf[rates_total - 1] = EMPTY_VALUE;
      BearBotBuf[rates_total - 1] = EMPTY_VALUE;
   }

   int lastClosed = rates_total - 2;
   datetime activeRightTime = time[rates_total - 1] + (datetime)(PeriodSeconds(_Period) * InpExtendBars);

   for(int i = startIdx; i <= lastClosed; i++)
   {
      BullTopBuf[i] = EMPTY_VALUE;
      BullBotBuf[i] = EMPTY_VALUE;
      BearTopBuf[i] = EMPTY_VALUE;
      BearBotBuf[i] = EMPTY_VALUE;

      // 1. Check mitigation of existing zones on closed bar i
      for(int j = ArraySize(g_zones) - 1; j >= 0; j--)
      {
         if(g_zones[j].mitigated || i <= g_zones[j].createdBarIndex)
            continue;

         bool hit = false;
         if(g_zones[j].isBull)
         {
            switch(InpMitMode)
            {
               case MIT_WICK_TOUCH: hit = (low[i]   <= g_zones[j].top);    break;
               case MIT_CE_50:      hit = (low[i]   <= g_zones[j].ce);     break;
               case MIT_FULL_WICK:  hit = (low[i]   <= g_zones[j].bottom); break;
               case MIT_FULL_CLOSE: hit = (close[i] <= g_zones[j].bottom); break;
            }
         }
         else
         {
            switch(InpMitMode)
            {
               case MIT_WICK_TOUCH: hit = (high[i]  >= g_zones[j].bottom); break;
               case MIT_CE_50:      hit = (high[i]  >= g_zones[j].ce);     break;
               case MIT_FULL_WICK:  hit = (high[i]  >= g_zones[j].top);    break;
               case MIT_FULL_CLOSE: hit = (close[i] >= g_zones[j].top);    break;
            }
         }

         if(hit)
         {
            if(InpHideMitigated)
               RemoveZoneAt(j);
            else
            {
               g_zones[j].mitigated = true;
               g_zones[j].endTime   = time[i];
            }
         }
      }

      // 2. Detect new FVG confirmed on closed bar i (candle 1 = i-2, candle 2 = i-1, candle 3 = i)
      double minGap = InpUseAtrFilter ? (atrBuf[i - 1] * InpAtrMultiplier) : (InpMinPoints * _Point);

      bool bullBodyOk = (!InpRequireBodyDir || close[i - 1] > open[i - 1]);
      bool bearBodyOk = (!InpRequireBodyDir || close[i - 1] < open[i - 1]);

      if(low[i] > high[i - 2] && bullBodyOk && (low[i] - high[i - 2]) >= minGap)
      {
         AddZone(time[i - 2], low[i], high[i - 2], true, i);
         BullTopBuf[i] = low[i];
         BullBotBuf[i] = high[i - 2];
         if(!isFullScan && InpEnableAlerts && i == lastClosed)
            Alert(_Symbol, " ", EnumToString(_Period), " — Bullish FVG confirmed");
      }
      else if(high[i] < low[i - 2] && bearBodyOk && (low[i - 2] - high[i]) >= minGap)
      {
         AddZone(time[i - 2], low[i - 2], high[i], false, i);
         BearTopBuf[i] = low[i - 2];
         BearBotBuf[i] = high[i];
         if(!isFullScan && InpEnableAlerts && i == lastClosed)
            Alert(_Symbol, " ", EnumToString(_Period), " — Bearish FVG confirmed");
      }
   }

   // 3. Render / extend stored zones
   for(int j = 0; j < ArraySize(g_zones); j++)
      DrawOrUpdateZone(g_zones[j], activeRightTime);

   g_lastBarTime = time[rates_total - 1];
   return(rates_total);
}
//+------------------------------------------------------------------+
