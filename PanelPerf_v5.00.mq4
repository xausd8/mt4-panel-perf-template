//+------------------------------------------------------------------+
//|                                                  PanelPerf.mq4   |
//|  MQL4 面板：字号驱动自动缩放 + DPI 感知 + 拖动节流                 |
//|                                                                  |
//|  本文件是策略面板的性能基底模板，包含以下完整能力：              |
//|  1. 原生对象方案：OBJ_RECTANGLE_LABEL 做背景，OBJ_LABEL 做文字    |
//|  2. Arial 系统字体，直接支持中文，无需自定义点阵字体             |
//|  3. 对象注册表记录相对坐标，拖动时批量移动，不重建对象            |
//|  4. 鼠标事件只写目标状态，OnTimer 节流消费，不卡 CPU              |
//|  5. 滚动只更新可视行文字内容，200 行数据拖动也不卡               |
//|  6. DPI 感知：读 TERMINAL_SCREEN_DPI，高 DPI 屏幕自动等比放大    |
//|  7. 字号缩放：UserFontSize 输入参数，调字号后面板整体放大        |
//|  8. 基准尺寸全部用 BASE_ 前缀定义，改一处全局生效                |
//+------------------------------------------------------------------+
#property strict
#property version   "5.00"
#property description "面板：字号自动缩放 + DPI 感知 + 30ms 节流"

//--- 用户配置
input int  UserFontSize  = 9;        // 字号：调大后面板自动等比放大（推荐 9~18）

//--- 基准尺寸（字号 9、DPI 96 时的标准值） -------------------------
#define BASE_FONT_SIZE  9            // 基准字号
#define BASE_PANEL_W    580          // 基准面板宽度
#define BASE_PANEL_H    500          // 基准面板高度
#define BASE_TITLE_H    26           // 基准标题栏高度
#define BASE_HEAD_H     20           // 基准表头高度
#define BASE_ROW_H      18           // 基准行高
#define BASE_SCROLL_W   12           // 基准滚动条宽度
#define BASE_INSET      3            // 基准文字内边距
#define BASE_INFO_OFFSET 190         // 基准统计信息距右边距

//--- 不变常量 ----------------------------------------------------
#define COLS            8            // 列数（不随字号变化）
#define TOTAL_ROWS      200          // 数据总行数（不随字号变化）
#define MAX_VIS_ROWS    80           // 数组预分配上限
#define MAX_OBJECTS     3000         // 对象注册表上限
#define TIMER_MS        30           // 节流间隔（毫秒）

//--- 颜色 --------------------------------------------------------
#define CLR_TITLE     C'45,91,158'
#define CLR_TITLE_LN  C'36,74,130'
#define CLR_HEAD      C'58,58,58'
#define CLR_ROW_A     C'37,37,37'
#define CLR_ROW_B     C'46,46,46'
#define CLR_GRID      C'64,64,64'
#define CLR_TEXT      C'224,224,224'
#define CLR_TEXT_HI   C'144,192,255'
#define CLR_WHITE     C'255,255,255'
#define CLR_INFO      C'192,224,255'
#define CLR_SCROLL_BG C'48,48,48'
#define CLR_SCROLL_TH C'96,112,144'
#define CLR_SCROLL_HI C'128,144,176'

//--- 数据 --------------------------------------------------------
string DATA[TOTAL_ROWS][COLS];
string COL_NAMES[COLS];
int    COL_W[COLS];

//--- 运行时尺寸（由 OnInit 根据字号和 DPI 计算） -----------------
int    g_font_size  = 9;             // 当前实际字号
double g_scale      = 1.0;           // 综合缩放因子
int    g_panel_w    = 580;           // 面板宽
int    g_panel_h    = 500;           // 面板高
int    g_title_h    = 26;            // 标题栏高
int    g_head_h     = 20;            // 表头高
int    g_row_h      = 18;            // 行高
int    g_scroll_w   = 12;            // 滚动条宽
int    g_visible_rows = 25;          // 可视行数

//--- 面板状态 ----------------------------------------------------
int    g_panel_x = 50;               // 面板左上角 X
int    g_panel_y = 50;               // 面板左上角 Y
int    g_target_x = 50;              // 节流目标 X
int    g_target_y = 50;              // 节流目标 Y
int    g_scroll = 0;                 // 当前滚动偏移
int    g_target_scroll = 0;          // 节流目标滚动
bool   g_move_pending = false;       // 面板移动待处理
bool   g_scroll_pending = false;     // 滚动待处理
int    g_track_top = 0;              // 轨道顶部 Y
int    g_track_h = 0;                // 轨道高度
int    g_thumb_h = 0;                // 滑块高度
int    g_thumb_y = 0;                // 滑块顶部 Y

//--- 交互状态 ----------------------------------------------------
bool   g_dragging = false;
int    g_drag_off_x = 0;
int    g_drag_off_y = 0;
bool   g_scrollbar_drag = false;
bool   g_content_drag = false;
int    g_content_drag_y = 0;
int    g_content_drag_scroll = 0;
bool   g_mouse_down = false;
bool   g_orig_scroll = true;

//--- 对象注册表 --------------------------------------------------
string g_obj_names[MAX_OBJECTS];
int    g_rel_x[MAX_OBJECTS];
int    g_rel_y[MAX_OBJECTS];
int    g_obj_count = 0;
int    g_sb_thumb_index = -1;

//--- 对象名缓存 --------------------------------------------------
string g_sb_thumb_name = "PERF_SB_THUMB";
string g_info_name     = "PERF_INFO_TXT";
string g_cell_names[MAX_VIS_ROWS][COLS];
string g_head_names[COLS];

//+------------------------------------------------------------------+
//| 缩放函数：把基准像素值按 g_scale 换算成实际像素                   |
//+------------------------------------------------------------------+
int S(int v)
  {
   int r = (int)(v * g_scale + 0.5);
   return (r < 1) ? 1 : r;            // 至少 1 像素，避免除零
  }

//+------------------------------------------------------------------+
//| 注册对象                                                          |
//+------------------------------------------------------------------+
void RegisterObject(string name, int rel_x, int rel_y)
  {
   if(g_obj_count >= MAX_OBJECTS)
      return;
   g_obj_names[g_obj_count] = name;
   g_rel_x[g_obj_count] = rel_x;
   g_rel_y[g_obj_count] = rel_y;
   g_obj_count++;
  }

//+------------------------------------------------------------------+
//| 创建矩形背景                                                      |
//+------------------------------------------------------------------+
void CreateRect(string name, int rel_x, int rel_y, int w, int h, color bg, color border)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER,      CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,   g_panel_x + rel_x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE,   g_panel_y + rel_y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE,       w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE,       h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,     bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR,       border);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_WIDTH,       1);
   ObjectSetInteger(0, name, OBJPROP_BACK,        false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE,  false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN,      true);
   RegisterObject(name, rel_x, rel_y);
  }

//+------------------------------------------------------------------+
//| 创建文字 label（字号统一用 g_font_size）                           |
//+------------------------------------------------------------------+
void CreateLabel(string name, string text, int rel_x, int rel_y, color clr)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER,     CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,  g_panel_x + rel_x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE,  g_panel_y + rel_y);
   ObjectSetString(0, name, OBJPROP_TEXT,       text);
   ObjectSetInteger(0, name, OBJPROP_COLOR,      clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE,   g_font_size);
   ObjectSetString(0, name, OBJPROP_FONT,       "Arial");
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
   ObjectSetInteger(0, name, OBJPROP_BACK,       false);
   RegisterObject(name, rel_x, rel_y);
  }

//+------------------------------------------------------------------+
//| 移动所有对象到 (nx, ny)                                            |
//+------------------------------------------------------------------+
void MoveAllObjects(int nx, int ny)
  {
   for(int i = 0; i < g_obj_count; i++)
     {
      ObjectSetInteger(0, g_obj_names[i], OBJPROP_XDISTANCE, nx + g_rel_x[i]);
      ObjectSetInteger(0, g_obj_names[i], OBJPROP_YDISTANCE, ny + g_rel_y[i]);
     }
   ChartRedraw();
  }

//+------------------------------------------------------------------+
string GetInfoString()
  {
   return "ROWS " + IntegerToString(TOTAL_ROWS) + "  SCROLL " + IntegerToString(g_scroll);
  }

//+------------------------------------------------------------------+
void UpdateCellTexts()
  {
   for(int r = 0; r < g_visible_rows; r++)
     {
      int dr = g_scroll + r;
      for(int c = 0; c < COLS; c++)
        {
         string txt = (dr < TOTAL_ROWS) ? DATA[dr][c] : "";
         ObjectSetString(0, g_cell_names[r][c], OBJPROP_TEXT, txt);
        }
     }
   ObjectSetString(0, g_info_name, OBJPROP_TEXT, GetInfoString());
  }

//+------------------------------------------------------------------+
void CalcThumb()
  {
   int max_scroll = TOTAL_ROWS - g_visible_rows;
   if(max_scroll > 0)
     {
      double ratio = (double)g_visible_rows / TOTAL_ROWS;
      g_thumb_h = (int)MathMax((double)S(24), ratio * g_track_h);
      g_thumb_y = g_track_top + (int)((double)g_scroll / max_scroll * (g_track_h - g_thumb_h));
     }
   else
     {
      g_thumb_h = g_track_h;
      g_thumb_y = g_track_top;
     }
  }

//+------------------------------------------------------------------+
void UpdateThumbPosition()
  {
   ObjectSetInteger(0, g_sb_thumb_name, OBJPROP_XDISTANCE, g_panel_x + g_panel_w - g_scroll_w + S(2));
   ObjectSetInteger(0, g_sb_thumb_name, OBJPROP_YDISTANCE, g_panel_y + g_thumb_y);
   ObjectSetInteger(0, g_sb_thumb_name, OBJPROP_YSIZE,     g_thumb_h);
   if(g_sb_thumb_index >= 0)
      g_rel_y[g_sb_thumb_index] = g_thumb_y;
  }

//+------------------------------------------------------------------+
void ApplyScroll()
  {
   CalcThumb();
   UpdateThumbPosition();
   UpdateCellTexts();
   ChartRedraw();
  }

//+------------------------------------------------------------------+
void ComputeTargetScroll(int my)
  {
   int max_scroll = TOTAL_ROWS - g_visible_rows;
   if(max_scroll <= 0)
      return;
   int span = g_track_h - g_thumb_h;
   if(span <= 0)
      return;
   int rel = my - g_panel_y - g_track_top - g_thumb_h / 2;
   if(rel < 0)
      rel = 0;
   if(rel > span)
      rel = span;
   int ns = (int)((double)rel / span * max_scroll + 0.5);
   if(ns != g_target_scroll)
     {
      g_target_scroll = ns;
      g_scroll_pending = true;
     }
  }

//+------------------------------------------------------------------+
//| OnInit：计算缩放，创建所有对象                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
//--- 读取 DPI
   int dpi = 96;
   int raw_dpi = (int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   if(raw_dpi > 0)
      dpi = raw_dpi;
   double dpi_scale = (double)dpi / 96.0;
//--- 计算综合缩放因子
   g_font_size = UserFontSize;
   if(g_font_size < 5)
      g_font_size = 5;
   if(g_font_size > 36)
      g_font_size = 36;
   g_scale = ((double)g_font_size / BASE_FONT_SIZE) * dpi_scale;
   if(g_scale < 0.4)
      g_scale = 0.4;
   if(g_scale > 4.0)
      g_scale = 4.0;
//--- 根据缩放计算所有尺寸
   g_panel_w   = S(BASE_PANEL_W);
   g_panel_h   = S(BASE_PANEL_H);
   g_title_h   = S(BASE_TITLE_H);
   g_head_h    = S(BASE_HEAD_H);
   g_row_h     = S(BASE_ROW_H);
   g_scroll_w  = S(BASE_SCROLL_W);
   g_visible_rows = (g_panel_h - g_title_h - g_head_h) / g_row_h;
   if(g_visible_rows > MAX_VIS_ROWS)
      g_visible_rows = MAX_VIS_ROWS;
   if(g_visible_rows < 1)
      g_visible_rows = 1;
//--- 列宽
   int total_width = g_panel_w - g_scroll_w - S(2);
   int base_width  = total_width / COLS;
   for(int i = 0; i < COLS; i++)
      COL_W[i] = base_width;
   COL_W[COLS - 1] += total_width - base_width * COLS;
//--- 列名
   COL_NAMES[0] = "SYMBOL";
   COL_NAMES[1] = "PRICE";
   COL_NAMES[2] = "CHG%";
   COL_NAMES[3] = "VOL";
   COL_NAMES[4] = "BID";
   COL_NAMES[5] = "ASK";
   COL_NAMES[6] = "SPRD";
   COL_NAMES[7] = "TIME";
//--- 生成数据
   MathSrand(12345);
   for(int r = 0; r < TOTAL_ROWS; r++)
     {
      double price = 1.0 + MathRand() / 32767.0 * 100.0;
      DATA[r][0] = "SYM" + IntegerToString(r);
      DATA[r][1] = DoubleToString(price, 4);
      DATA[r][2] = DoubleToString((MathRand() / 32767.0 * 10.0 - 5.0), 2);
      DATA[r][3] = IntegerToString(MathRand() % 100000);
      DATA[r][4] = DoubleToString(price - 0.0002, 4);
      DATA[r][5] = DoubleToString(price + 0.0002, 4);
      DATA[r][6] = "0.2";
      DATA[r][7] = IntegerToString(10 + r % 10) + ":" + IntegerToString(r % 60);
     }
//--- 布局
   g_track_top = g_title_h + g_head_h;
   g_track_h   = g_panel_h - g_track_top;
   CalcThumb();
//--- 节流目标初始化
   g_target_x = g_panel_x;
   g_target_y = g_panel_y;
   g_target_scroll = g_scroll;
//--- 记录图表原始滚动状态
   g_orig_scroll = (bool)ChartGetInteger(0, CHART_MOUSE_SCROLL);
//--- 重置注册表
   g_obj_count = 0;
   g_sb_thumb_index = -1;
//--- 表格主体背景
   CreateRect("PERF_TABLE_BG", 0, g_title_h + g_head_h,
              g_panel_w - g_scroll_w, g_panel_h - g_title_h - g_head_h,
              CLR_ROW_A, CLR_GRID);
//--- 奇数行条纹（隔行着色）
   for(int r = 1; r < g_visible_rows; r += 2)
     {
      string n = "PERF_ROW_" + IntegerToString(r);
      CreateRect(n, 0, g_title_h + g_head_h + r * g_row_h,
                 g_panel_w - g_scroll_w, g_row_h, CLR_ROW_B, CLR_ROW_B);
     }
//--- 列分隔线
   int x = S(2);
   for(int c = 0; c < COLS - 1; c++)
     {
      x += COL_W[c];
      string n = "PERF_VLINE_" + IntegerToString(c);
      CreateRect(n, x, g_title_h + g_head_h, 1, g_panel_h - g_title_h - g_head_h, CLR_GRID, CLR_GRID);
     }
//--- 滚动槽
   CreateRect("PERF_SB_TRACK", g_panel_w - g_scroll_w, g_track_top,
              g_scroll_w, g_track_h, CLR_SCROLL_BG, CLR_GRID);
//--- 滑块
   CreateRect(g_sb_thumb_name, g_panel_w - g_scroll_w + S(2), g_thumb_y,
              g_scroll_w - S(4), g_thumb_h, CLR_SCROLL_TH, CLR_SCROLL_HI);
   g_sb_thumb_index = g_obj_count - 1;
//--- 标题栏
   CreateRect("PERF_TITLE_BG", 0, 0, g_panel_w, g_title_h, CLR_TITLE, CLR_TITLE_LN);
//--- 表头
   CreateRect("PERF_HEAD_BG", 0, g_title_h, g_panel_w, g_head_h, CLR_HEAD, CLR_GRID);
//--- 标题文字
   CreateLabel("PERF_TITLE_TXT", "PERFORMANCE DATA PANEL",
               S(8), S(7), CLR_WHITE);
//--- 统计信息文字
   CreateLabel(g_info_name, GetInfoString(),
               g_panel_w - S(BASE_INFO_OFFSET), S(7), CLR_INFO);
//--- 表头文字
   x = S(2);
   for(int c = 0; c < COLS; c++)
     {
      g_head_names[c] = "PERF_HEAD_" + IntegerToString(c);
      CreateLabel(g_head_names[c], COL_NAMES[c],
                  x + S(BASE_INSET), g_title_h + S(4), CLR_TEXT_HI);
      x += COL_W[c];
     }
//--- 单元格文字
   for(int r = 0; r < g_visible_rows; r++)
     {
      int ry = g_title_h + g_head_h + r * g_row_h + S(BASE_INSET);
      int cx = S(2);
      for(int c = 0; c < COLS; c++)
        {
         g_cell_names[r][c] = "PERF_CELL_" + IntegerToString(r) + "_" + IntegerToString(c);
         color clr = (c == 0) ? CLR_TEXT_HI : CLR_TEXT;
         CreateLabel(g_cell_names[r][c], "", cx + S(BASE_INSET), ry, clr);
         cx += COL_W[c];
        }
     }
   UpdateCellTexts();
//--- 开启鼠标事件和定时器
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   EventSetMillisecondTimer(TIMER_MS);
   ChartRedraw();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, false);
   ChartSetInteger(0, CHART_MOUSE_SCROLL, g_orig_scroll);
   EventKillTimer();
   for(int i = 0; i < g_obj_count; i++)
      ObjectDelete(0, g_obj_names[i]);
   g_obj_count = 0;
  }

//+------------------------------------------------------------------+
void OnTick() { }

//+------------------------------------------------------------------+
//| OnTimer：节流执行                                                 |
//+------------------------------------------------------------------+
void OnTimer()
  {
   if(g_move_pending)
     {
      g_move_pending = false;
      if(g_target_x != g_panel_x || g_target_y != g_panel_y)
        {
         g_panel_x = g_target_x;
         g_panel_y = g_target_y;
         MoveAllObjects(g_panel_x, g_panel_y);
        }
     }
   if(g_scroll_pending)
     {
      g_scroll_pending = false;
      if(g_target_scroll != g_scroll)
        {
         g_scroll = g_target_scroll;
         ApplyScroll();
        }
     }
  }

//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_MOUSE_MOVE)
      return;
   int mx = (int)lparam;
   int my = (int)dparam;
   if(mx < 0 || my < 0)                                      // 鼠标出界
     {
      if(g_mouse_down)
        {
         g_mouse_down = false;
         if(g_move_pending)
           {
            g_move_pending = false;
            g_panel_x = g_target_x;
            g_panel_y = g_target_y;
            MoveAllObjects(g_panel_x, g_panel_y);
           }
         if(g_scroll_pending)
           {
            g_scroll_pending = false;
            g_scroll = g_target_scroll;
            ApplyScroll();
           }
         g_dragging = false;
         g_scrollbar_drag = false;
         g_content_drag = false;
         ChartSetInteger(0, CHART_MOUSE_SCROLL, g_orig_scroll);
        }
      return;
     }
   bool down = (StringSubstr(sparam, 0, 1) == "1");
   int px = mx - g_panel_x;
   int py = my - g_panel_y;
   bool inside = (px >= 0 && px < g_panel_w && py >= 0 && py < g_panel_h);
   if(down && !g_mouse_down)                                 // 按下
     {
      g_mouse_down = true;
      if(inside)
        {
         ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
         if(py < g_title_h)
           {
            g_dragging = true;
            g_drag_off_x = px;
            g_drag_off_y = py;
           }
         else
            if(px >= g_panel_w - g_scroll_w && py >= g_track_top)
              {
               g_scrollbar_drag = true;
               ComputeTargetScroll(my);
              }
            else
               if(py >= g_track_top)
                 {
                  g_content_drag = true;
                  g_content_drag_y = my;
                  g_content_drag_scroll = g_scroll;
                 }
        }
     }
   else
      if(!down && g_mouse_down)                            // 松开
        {
         g_mouse_down = false;
         if(g_move_pending)
           {
            g_move_pending = false;
            g_panel_x = g_target_x;
            g_panel_y = g_target_y;
            MoveAllObjects(g_panel_x, g_panel_y);
           }
         if(g_scroll_pending)
           {
            g_scroll_pending = false;
            g_scroll = g_target_scroll;
            ApplyScroll();
           }
         g_dragging = false;
         g_scrollbar_drag = false;
         g_content_drag = false;
         ChartSetInteger(0, CHART_MOUSE_SCROLL, g_orig_scroll);
        }
   if(g_dragging)                                            // 拖动面板：只记录目标
     {
      int nx = mx - g_drag_off_x;
      int ny = my - g_drag_off_y;
      int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
      int ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
      if(nx < -g_panel_w + S(40))
         nx = -g_panel_w + S(40);
      if(ny < 0)
         ny = 0;
      if(nx > cw - S(40))
         nx = cw - S(40);
      if(ny > ch - g_title_h)
         ny = ch - g_title_h;
      if(nx != g_target_x || ny != g_target_y)
        {
         g_target_x = nx;
         g_target_y = ny;
         g_move_pending = true;
        }
     }
   else
      if(g_scrollbar_drag)
        {
         ComputeTargetScroll(my);
        }
      else
         if(g_content_drag)
           {
            int dy = my - g_content_drag_y;
            int ns = g_content_drag_scroll - dy / g_row_h;
            int max_scroll = TOTAL_ROWS - g_visible_rows;
            if(ns < 0)
               ns = 0;
            if(ns > max_scroll)
               ns = max_scroll;
            if(ns != g_target_scroll)
              {
               g_target_scroll = ns;
               g_scroll_pending = true;
              }
           }
  }
//+------------------------------------------------------------------+
