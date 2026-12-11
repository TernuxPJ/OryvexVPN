#ifndef ORYVEX_TRAY_POPUP_H_
#define ORYVEX_TRAY_POPUP_H_

#include <windows.h>
#include <dwmapi.h>
#include <algorithm>
#include <atomic>
#include <cstring>
#include <cwchar>
#include <initializer_list>
#include <mutex>
#include <string>
#include <vector>

#pragma comment(lib, "dwmapi.lib")

namespace oryvex_tray {

inline std::atomic<HWND> g_active_popup{nullptr};
inline std::once_flag g_fonts_once;
inline std::once_flag g_class_once;
inline bool g_class_registered = false;

inline void RegisterFontsInDirectory(const std::wstring& dir) {
  std::wstring pattern = dir + L"\\*.ttf";
  WIN32_FIND_DATAW fd{};
  HANDLE h = ::FindFirstFileW(pattern.c_str(), &fd);
  if (h == INVALID_HANDLE_VALUE) return;
  do {
    if ((fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
      std::wstring full = dir + L"\\" + fd.cFileName;
      ::AddFontResourceExW(full.c_str(), FR_PRIVATE, nullptr);
    }
  } while (::FindNextFileW(h, &fd));
  ::FindClose(h);
}

inline void EnsureBundledFontsLoaded() {
  std::call_once(g_fonts_once, []() {
    wchar_t exe_path[MAX_PATH] = {};
    DWORD len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) return;
    std::wstring exe_dir(exe_path, len);
    size_t slash = exe_dir.find_last_of(L"\\/");
    if (slash == std::wstring::npos) return;
    exe_dir.resize(slash);

    // Flutter Windows bundles shared package fonts under:
    //   <exe_dir>\data\flutter_assets\packages\oryvex_shared\fonts\*.ttf
    RegisterFontsInDirectory(
        exe_dir + L"\\data\\flutter_assets\\packages\\oryvex_shared\\fonts");
    RegisterFontsInDirectory(exe_dir + L"\\data\\flutter_assets\\fonts");
  });
}

inline int CALLBACK CheckFontEnumProc(const LOGFONTW*, const TEXTMETRICW*,
                                      DWORD, LPARAM lp) {
  auto* found = reinterpret_cast<bool*>(lp);
  if (found) *found = true;
  return 0;  // stop enumeration once found
}

inline bool FontFaceExists(HDC hdc, const wchar_t* face) {
  if (!hdc || !face || !face[0]) return false;
  LOGFONTW lf{};
  lf.lfCharSet = DEFAULT_CHARSET;
  wcsncpy_s(lf.lfFaceName, LF_FACESIZE, face, _TRUNCATE);
  bool found = false;
  ::EnumFontFamiliesExW(hdc, &lf, CheckFontEnumProc,
                         reinterpret_cast<LPARAM>(&found), 0);
  return found;
}

inline const wchar_t* PickFontFace(HDC hdc,
                                   const std::initializer_list<const wchar_t*>& candidates,
                                   const wchar_t* fallback) {
  for (const wchar_t* face : candidates) {
    if (FontFaceExists(hdc, face)) return face;
  }
  return fallback;
}

struct MenuItem {
  std::wstring id;
  std::wstring label;
  bool selected = false;
};

struct TraySpec {
  std::wstring state;       // connected | busy | disconnected
  std::wstring route_name;
  std::wstring location;
  std::wstring http_port;
  bool sys_proxy = false;
  std::wstring update_label;
  bool has_update = false;
  std::vector<MenuItem> routes;
  std::vector<MenuItem> xrays;
};

enum class Page { kMain, kRoutes, kXrays };

struct HitRow {
  RECT rect{};
  std::wstring action;
  bool is_primary = false;
  bool is_danger = false;
  bool is_toggle = false;
  bool toggle_on = false;
  bool is_sub = false;
  bool is_check = false;
  bool checked = false;
  bool is_back = false;
  bool is_badge = false;
  std::wstring label;
  std::wstring right_text;
};

inline std::vector<std::wstring> SplitPipe(const std::wstring& line) {
  std::vector<std::wstring> out;
  size_t start = 0;
  while (start <= line.size()) {
    size_t pos = line.find(L'|', start);
    if (pos == std::wstring::npos) {
      out.push_back(line.substr(start));
      break;
    }
    out.push_back(line.substr(start, pos - start));
    start = pos + 1;
  }
  return out;
}

inline TraySpec ParseSpec(const wchar_t* raw) {
  TraySpec spec;
  if (!raw) return spec;
  std::wstring s(raw);
  size_t start = 0;
  while (start < s.size()) {
    size_t nl = s.find(L'\n', start);
    std::wstring line = (nl == std::wstring::npos) ? s.substr(start) : s.substr(start, nl - start);
    if (!line.empty() && line.back() == L'\r') line.pop_back();
    if (!line.empty()) {
      auto parts = SplitPipe(line);
      if (!parts.empty()) {
        if (parts[0] == L"STATUS" && parts.size() >= 8) {
          spec.state = parts[1];
          spec.route_name = parts[2];
          spec.location = parts[3];
          spec.http_port = parts[4];
          spec.sys_proxy = (parts[5] == L"1");
          spec.update_label = parts[6];
          spec.has_update = (parts[7] == L"1");
        } else if (parts[0] == L"ROUTE" && parts.size() >= 4) {
          MenuItem it;
          it.id = parts[1];
          it.label = parts[2];
          it.selected = (parts[3] == L"1");
          spec.routes.push_back(std::move(it));
        } else if (parts[0] == L"XRAY" && parts.size() >= 4) {
          MenuItem it;
          it.id = parts[1];
          it.label = parts[2];
          it.selected = (parts[3] == L"1");
          spec.xrays.push_back(std::move(it));
        }
      }
    }
    if (nl == std::wstring::npos) break;
    start = nl + 1;
  }
  return spec;
}

struct PopupState {
  TraySpec spec;
  Page page = Page::kMain;
  int dpi = 96;
  int width = 296;
  int height = 380;
  int hover_index = -1;
  int scroll_offset = 0;
  int max_scroll = 0;
  POINT anchor_pos{};
  ULONGLONG opened_tick = 0;
  bool done = false;
  std::wstring result_action;
  std::vector<HitRow> rows;
  std::vector<int> dividers_y;
  RECT header_rect{};
  RECT footer_show{};
  RECT footer_quit{};
  int hover_footer = 0;  // 1 = show, 2 = quit

  HFONT f_title = nullptr;
  HFONT f_sub = nullptr;
  HFONT f_item = nullptr;
  HFONT f_item_bold = nullptr;
  HFONT f_badge = nullptr;
  HFONT f_mono = nullptr;

  int Sc(int px) const { return MulDiv(px, dpi, 96); }

  void CreateFonts() {
    EnsureBundledFontsLoaded();
    HDC hdc = ::GetDC(nullptr);

    // Match exact TTF Name Table ID1 values bundled in packages/oryvex_shared/fonts/
    const wchar_t* face_title =
        PickFontFace(hdc, {L"Inter Display", L"Inter", L"Geist"}, L"Segoe UI");
    const wchar_t* face_sub =
        PickFontFace(hdc, {L"Inter", L"Geist"}, L"Segoe UI");
    const wchar_t* face_med =
        PickFontFace(hdc, {L"Inter Medium", L"Inter", L"Geist"}, L"Segoe UI");
    const wchar_t* face_semi =
        PickFontFace(hdc, {L"Inter SemiBold", L"Inter", L"Geist"}, L"Segoe UI");
    const wchar_t* face_mono =
        PickFontFace(hdc, {L"JetBrains Mono Medium", L"JetBrains Mono", L"Geist Mono"}, L"Consolas");

    if (hdc) ::ReleaseDC(nullptr, hdc);

    auto mk = [&](int pt, int weight, const wchar_t* face) -> HFONT {
      return ::CreateFontW(
          -MulDiv(pt, dpi, 72), 0, 0, 0, weight, FALSE, FALSE, FALSE,
          DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS,
          CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, face);
    };

    // Static-weight subfamilies ("Inter Medium", "Inter SemiBold", "JetBrains Mono Medium")
    // have Regular style in their TTF name table, so use FW_NORMAL to avoid faux-bolding.
    const int med_w = (wcscmp(face_med, L"Inter Medium") == 0) ? FW_NORMAL : FW_MEDIUM;
    const int semi_w = (wcscmp(face_semi, L"Inter SemiBold") == 0) ? FW_NORMAL : FW_SEMIBOLD;
    const int mono_w = (wcscmp(face_mono, L"JetBrains Mono Medium") == 0) ? FW_NORMAL : FW_MEDIUM;

    f_title = mk(11, FW_BOLD, face_title);
    f_sub = mk(9, FW_NORMAL, face_sub);
    f_item = mk(10, med_w, face_med);
    f_item_bold = mk(10, semi_w, face_semi);
    f_badge = mk(8, semi_w, face_semi);
    f_mono = mk(8, mono_w, face_mono);
  }

  void DestroyFonts() {
    if (f_title) ::DeleteObject(f_title);
    if (f_sub) ::DeleteObject(f_sub);
    if (f_item) ::DeleteObject(f_item);
    if (f_item_bold) ::DeleteObject(f_item_bold);
    if (f_badge) ::DeleteObject(f_badge);
    if (f_mono) ::DeleteObject(f_mono);
    f_title = f_sub = f_item = f_item_bold = f_badge = f_mono = nullptr;
  }

  void BuildLayout() {
    rows.clear();
    dividers_y.clear();
    hover_index = -1;
    hover_footer = 0;
    footer_show = {};
    footer_quit = {};
    header_rect = {};
    max_scroll = 0;

    const int pad = Sc(12);
    const int w = width;
    const int inner_w = w - pad * 2;
    int y = pad;

    if (page == Page::kMain) {
      // Header status card (contains status + Connect/Disconnect button)
      const int hdr_h = Sc(98);
      header_rect = {pad, y, w - pad, y + hdr_h};

      HitRow btn;
      btn.rect = {pad + Sc(12), y + Sc(54), w - pad - Sc(12), y + Sc(86)};
      btn.action = L"toggle";
      bool active = (spec.state == L"connected" || spec.state == L"busy");
      btn.is_primary = !active;
      btn.is_danger = active;
      btn.label = active ? L"Disconnect" : L"Connect";
      rows.push_back(std::move(btn));

      y += hdr_h + Sc(10);

      // System Proxy toggle row
      {
        HitRow r;
        r.rect = {pad, y, w - pad, y + Sc(36)};
        r.action = L"sysproxy";
        r.is_toggle = true;
        r.toggle_on = spec.sys_proxy;
        r.label = L"System Proxy";
        rows.push_back(std::move(r));
        y += Sc(38);
      }

      // Route Mode row
      {
        HitRow r;
        r.rect = {pad, y, w - pad, y + Sc(36)};
        r.action = L"nav:routes";
        r.is_sub = true;
        r.label = L"Route Mode";
        r.right_text = spec.route_name;
        rows.push_back(std::move(r));
        y += Sc(38);
      }

      // Xray Configs row (if any)
      if (!spec.xrays.empty()) {
        HitRow r;
        r.rect = {pad, y, w - pad, y + Sc(36)};
        r.action = L"nav:xrays";
        r.is_sub = true;
        r.label = L"Xray Configs";
        r.right_text = std::to_wstring(spec.xrays.size() > 0 ? spec.xrays.size() - 1 : 0);
        rows.push_back(std::move(r));
        y += Sc(38);
      }

      y += Sc(4);
      dividers_y.push_back(y);
      y += Sc(9);

      // Copy Proxy row
      {
        HitRow r;
        r.rect = {pad, y, w - pad, y + Sc(34)};
        r.action = L"copy_proxy";
        r.label = L"Copy Proxy";
        r.right_text = L"127.0.0.1:" + spec.http_port;
        rows.push_back(std::move(r));
        y += Sc(36);
      }

      // Check for Updates row
      {
        HitRow r;
        r.rect = {pad, y, w - pad, y + Sc(34)};
        r.action = L"updates";
        r.is_badge = spec.has_update;
        r.label = spec.has_update ? L"Update Available" : L"Check for Updates";
        r.right_text = spec.has_update ? spec.update_label : L"";
        rows.push_back(std::move(r));
        y += Sc(36);
      }

      y += Sc(4);
      dividers_y.push_back(y);
      y += Sc(10);

      // Footer two-button bar (Show App | Quit)
      const int gap = Sc(8);
      const int half = (inner_w - gap) / 2;
      const int f_h = Sc(34);
      footer_show = {pad, y, pad + half, y + f_h};
      footer_quit = {pad + half + gap, y, w - pad, y + f_h};
      y += f_h + pad;
      height = y;
    } else {
      // Sub-page (Route Mode or Xray Configs)
      HitRow back;
      back.rect = {pad, y, w - pad, y + Sc(34)};
      back.action = L"nav:main";
      back.is_back = true;
      back.label = (page == Page::kRoutes) ? L"\u2190  Route Mode" : L"\u2190  Xray Configs";
      rows.push_back(std::move(back));
      y += Sc(38);
      dividers_y.push_back(y);
      y += Sc(8);

      const auto& list = (page == Page::kRoutes) ? spec.routes : spec.xrays;
      const std::wstring prefix = (page == Page::kRoutes) ? L"route:" : L"xray:";
      const int item_h = Sc(34);
      const int max_list_h = Sc(320);
      const int total_list_h = static_cast<int>(list.size()) * (item_h + Sc(2));
      max_scroll = (std::max)(0, total_list_h - max_list_h);
      scroll_offset = (std::min)(scroll_offset, max_scroll);
      if (scroll_offset < 0) scroll_offset = 0;

      int list_top = y;
      int visible_h = (std::min)(total_list_h, max_list_h);
      for (size_t i = 0; i < list.size(); ++i) {
        int ry = list_top + static_cast<int>(i) * (item_h + Sc(2)) - scroll_offset;
        if (ry + item_h < list_top || ry > list_top + visible_h) continue;
        HitRow r;
        r.rect = {pad, ry, w - pad, ry + item_h};
        r.action = prefix + list[i].id;
        r.is_check = true;
        r.checked = list[i].selected;
        r.label = list[i].label;
        rows.push_back(std::move(r));
      }
      height = list_top + visible_h + pad;
    }
  }
};

inline void FillRoundedRect(HDC hdc, const RECT& rc, int radius, COLORREF fill, COLORREF border) {
  HBRUSH br = ::CreateSolidBrush(fill);
  HPEN pen = ::CreatePen(PS_SOLID, 1, border);
  HGDIOBJ old_br = ::SelectObject(hdc, br);
  HGDIOBJ old_pen = ::SelectObject(hdc, pen);
  ::RoundRect(hdc, rc.left, rc.top, rc.right, rc.bottom, radius * 2, radius * 2);
  ::SelectObject(hdc, old_br);
  ::SelectObject(hdc, old_pen);
  ::DeleteObject(br);
  ::DeleteObject(pen);
}

inline void DrawPopup(HWND hwnd, PopupState* st) {
  PAINTSTRUCT ps;
  HDC hdc = ::BeginPaint(hwnd, &ps);

  RECT client{};
  ::GetClientRect(hwnd, &client);
  int cw = client.right - client.left;
  int ch = client.bottom - client.top;

  HDC mem = ::CreateCompatibleDC(hdc);
  HBITMAP bmp = ::CreateCompatibleBitmap(hdc, cw, ch);
  HGDIOBJ old_bmp = ::SelectObject(mem, bmp);
  HGDIOBJ old_font = ::SelectObject(mem, st->f_item);

  // Palette (Oryvex Dark Obsidian + Electric Blue)
  const COLORREF kBg = RGB(7, 12, 22);
  const COLORREF kCard = RGB(12, 20, 36);
  const COLORREF kCardBorder = RGB(28, 43, 72);
  const COLORREF kHover = RGB(18, 30, 54);
  const COLORREF kDivider = RGB(24, 36, 58);
  const COLORREF kBlue = RGB(37, 99, 235);
  const COLORREF kBlueHover = RGB(59, 130, 246);
  const COLORREF kBlueWash = RGB(17, 36, 74);
  const COLORREF kBlueText = RGB(147, 197, 253);
  const COLORREF kDangerBg = RGB(42, 18, 25);
  const COLORREF kDangerHover = RGB(64, 24, 34);
  const COLORREF kDangerBorder = RGB(153, 27, 27);
  const COLORREF kDangerText = RGB(252, 165, 165);
  const COLORREF kText = RGB(241, 245, 249);
  const COLORREF kMuted = RGB(148, 163, 184);
  const COLORREF kGreen = RGB(34, 197, 94);
  const COLORREF kAmber = RGB(245, 158, 11);
  const COLORREF kSlate = RGB(100, 116, 139);

  HBRUSH bg_br = ::CreateSolidBrush(kBg);
  ::FillRect(mem, &client, bg_br);
  ::DeleteObject(bg_br);
  ::SetBkMode(mem, TRANSPARENT);

  // Header card on Main page
  if (st->page == Page::kMain) {
    FillRoundedRect(mem, st->header_rect, st->Sc(12), kCard, kCardBorder);

    // Status dot
    COLORREF dot_col = (st->spec.state == L"connected")
                           ? kGreen
                           : (st->spec.state == L"busy" ? kAmber : kSlate);
    int dx = st->header_rect.left + st->Sc(14);
    int dy = st->header_rect.top + st->Sc(17);
    int dr = st->Sc(4);
    HBRUSH dbr = ::CreateSolidBrush(dot_col);
    HPEN dpen = ::CreatePen(PS_SOLID, 1, dot_col);
    HGDIOBJ ob = ::SelectObject(mem, dbr);
    HGDIOBJ op = ::SelectObject(mem, dpen);
    ::Ellipse(mem, dx - dr, dy - dr, dx + dr, dy + dr);
    ::SelectObject(mem, ob);
    ::SelectObject(mem, op);
    ::DeleteObject(dbr);
    ::DeleteObject(dpen);

    // Brand title
    ::SelectObject(mem, st->f_title);
    ::SetTextColor(mem, kText);
    RECT title_rc = {st->header_rect.left + st->Sc(26), st->header_rect.top + st->Sc(8),
                     st->header_rect.right - st->Sc(96), st->header_rect.top + st->Sc(28)};
    ::DrawTextW(mem, L"OryvexVPN", -1, &title_rc, DT_LEFT | DT_VCENTER | DT_SINGLELINE);

    // Status pill on top-right
    std::wstring pill_txt = (st->spec.state == L"connected")
                                ? L"Connected"
                                : (st->spec.state == L"busy" ? L"Connecting" : L"Offline");
    COLORREF pill_bg = (st->spec.state == L"connected") ? RGB(13, 46, 30) : RGB(22, 32, 50);
    COLORREF pill_bd = (st->spec.state == L"connected") ? RGB(22, 101, 52) : kCardBorder;
    COLORREF pill_fg = (st->spec.state == L"connected") ? RGB(134, 239, 172) : kMuted;
    RECT pill_rc = {st->header_rect.right - st->Sc(88), st->header_rect.top + st->Sc(9),
                    st->header_rect.right - st->Sc(12), st->header_rect.top + st->Sc(27)};
    FillRoundedRect(mem, pill_rc, st->Sc(8), pill_bg, pill_bd);
    ::SelectObject(mem, st->f_badge);
    ::SetTextColor(mem, pill_fg);
    ::DrawTextW(mem, pill_txt.c_str(), -1, &pill_rc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);

    // Subtitle: Route · Location
    std::wstring sub = st->spec.route_name;
    if (!st->spec.location.empty()) {
      sub += L" \u00B7 " + st->spec.location;
    }
    ::SelectObject(mem, st->f_sub);
    ::SetTextColor(mem, kMuted);
    RECT sub_rc = {st->header_rect.left + st->Sc(14), st->header_rect.top + st->Sc(29),
                   st->header_rect.right - st->Sc(14), st->header_rect.top + st->Sc(47)};
    ::DrawTextW(mem, sub.c_str(), -1, &sub_rc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
  }

  // Dividers
  for (int dy : st->dividers_y) {
    RECT drc = {st->Sc(14), dy, cw - st->Sc(14), dy + 1};
    HBRUSH dbr = ::CreateSolidBrush(kDivider);
    ::FillRect(mem, &drc, dbr);
    ::DeleteObject(dbr);
  }

  // Interactive rows
  for (size_t i = 0; i < st->rows.size(); ++i) {
    const auto& r = st->rows[i];
    bool hov = (static_cast<int>(i) == st->hover_index);

    if (r.is_primary) {
      FillRoundedRect(mem, r.rect, st->Sc(9), hov ? kBlueHover : kBlue, hov ? kBlueHover : kBlue);
      ::SelectObject(mem, st->f_item_bold);
      ::SetTextColor(mem, RGB(255, 255, 255));
      ::DrawTextW(mem, r.label.c_str(), -1, const_cast<RECT*>(&r.rect), DT_CENTER | DT_VCENTER | DT_SINGLELINE);
      continue;
    }
    if (r.is_danger) {
      FillRoundedRect(mem, r.rect, st->Sc(9), hov ? kDangerHover : kDangerBg, kDangerBorder);
      ::SelectObject(mem, st->f_item_bold);
      ::SetTextColor(mem, kDangerText);
      ::DrawTextW(mem, r.label.c_str(), -1, const_cast<RECT*>(&r.rect), DT_CENTER | DT_VCENTER | DT_SINGLELINE);
      continue;
    }

    if (r.is_check && r.checked) {
      FillRoundedRect(mem, r.rect, st->Sc(9), kBlueWash, RGB(37, 99, 235));
    } else if (hov) {
      FillRoundedRect(mem, r.rect, st->Sc(9), kHover, kCardBorder);
    }

    // Label
    ::SelectObject(mem, (r.is_back || (r.is_check && r.checked)) ? st->f_item_bold : st->f_item);
    ::SetTextColor(mem, (r.is_check && r.checked) ? kBlueText : kText);
    RECT lrc = {r.rect.left + st->Sc(10), r.rect.top, r.rect.right - st->Sc(86), r.rect.bottom};
    if (r.is_back || r.is_check) lrc.right = r.rect.right - st->Sc(30);
    ::DrawTextW(mem, r.label.c_str(), -1, &lrc, DT_LEFT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);

    if (r.is_toggle) {
      // Pill switch on right
      int tw = st->Sc(34), th = st->Sc(18);
      int tx = r.rect.right - st->Sc(10) - tw;
      int ty = r.rect.top + ((r.rect.bottom - r.rect.top) - th) / 2;
      RECT trc = {tx, ty, tx + tw, ty + th};
      FillRoundedRect(mem, trc, th / 2, r.toggle_on ? kBlue : RGB(30, 41, 59),
                      r.toggle_on ? kBlue : kCardBorder);
      int kr = st->Sc(6);
      int kx = r.toggle_on ? (tx + tw - st->Sc(9)) : (tx + st->Sc(9));
      int ky = ty + th / 2;
      HBRUSH kbr = ::CreateSolidBrush(RGB(255, 255, 255));
      HPEN kpen = ::CreatePen(PS_SOLID, 1, RGB(255, 255, 255));
      HGDIOBJ ob = ::SelectObject(mem, kbr);
      HGDIOBJ op = ::SelectObject(mem, kpen);
      ::Ellipse(mem, kx - kr, ky - kr, kx + kr, ky + kr);
      ::SelectObject(mem, ob);
      ::SelectObject(mem, op);
      ::DeleteObject(kbr);
      ::DeleteObject(kpen);
    } else if (r.is_sub) {
      ::SelectObject(mem, st->f_sub);
      ::SetTextColor(mem, kBlueText);
      std::wstring rt = r.right_text + L"  \u203A";
      RECT rrc = {r.rect.right - st->Sc(110), r.rect.top, r.rect.right - st->Sc(10), r.rect.bottom};
      ::DrawTextW(mem, rt.c_str(), -1, &rrc, DT_RIGHT | DT_VCENTER | DT_SINGLELINE | DT_END_ELLIPSIS);
    } else if (r.is_check && r.checked) {
      ::SelectObject(mem, st->f_item_bold);
      ::SetTextColor(mem, kBlueHover);
      RECT crc = {r.rect.right - st->Sc(26), r.rect.top, r.rect.right - st->Sc(8), r.rect.bottom};
      ::DrawTextW(mem, L"\u2713", -1, &crc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    } else if (!r.right_text.empty()) {
      if (r.is_badge) {
        RECT brc = {r.rect.right - st->Sc(76), r.rect.top + st->Sc(7),
                    r.rect.right - st->Sc(8), r.rect.bottom - st->Sc(7)};
        FillRoundedRect(mem, brc, st->Sc(7), kBlueWash, kBlue);
        ::SelectObject(mem, st->f_badge);
        ::SetTextColor(mem, kBlueText);
        ::DrawTextW(mem, r.right_text.c_str(), -1, &brc, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
      } else {
        ::SelectObject(mem, st->f_mono);
        ::SetTextColor(mem, kMuted);
        RECT rrc = {r.rect.right - st->Sc(120), r.rect.top, r.rect.right - st->Sc(10), r.rect.bottom};
        ::DrawTextW(mem, r.right_text.c_str(), -1, &rrc, DT_RIGHT | DT_VCENTER | DT_SINGLELINE);
      }
    }
  }

  // Footer buttons on Main page
  if (st->page == Page::kMain) {
    FillRoundedRect(mem, st->footer_show, st->Sc(9),
                    st->hover_footer == 1 ? kHover : kCard, kCardBorder);
    ::SelectObject(mem, st->f_item_bold);
    ::SetTextColor(mem, kText);
    ::DrawTextW(mem, L"Show App", -1, &st->footer_show, DT_CENTER | DT_VCENTER | DT_SINGLELINE);

    FillRoundedRect(mem, st->footer_quit, st->Sc(9),
                    st->hover_footer == 2 ? kDangerHover : kDangerBg, kDangerBorder);
    ::SelectObject(mem, st->f_item_bold);
    ::SetTextColor(mem, kDangerText);
    ::DrawTextW(mem, L"Quit", -1, &st->footer_quit, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
  }

  ::BitBlt(hdc, 0, 0, cw, ch, mem, 0, 0, SRCCOPY);
  ::SelectObject(mem, old_font);
  ::SelectObject(mem, old_bmp);
  ::DeleteObject(bmp);
  ::DeleteDC(mem);
  ::EndPaint(hwnd, &ps);
}

inline void RepositionPopup(HWND hwnd, PopupState* st, POINT anchor) {
  HMONITOR mon = ::MonitorFromPoint(anchor, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  ::GetMonitorInfoW(mon, &mi);
  RECT wa = mi.rcWork;

  int x = anchor.x - st->width / 2;
  int y = anchor.y - st->height - st->Sc(10);
  if (y < wa.top + st->Sc(8)) y = anchor.y + st->Sc(10);
  if (x + st->width > wa.right - st->Sc(8)) x = wa.right - st->width - st->Sc(8);
  if (x < wa.left + st->Sc(8)) x = wa.left + st->Sc(8);
  if (y + st->height > wa.bottom - st->Sc(8)) y = wa.bottom - st->height - st->Sc(8);

  ::SetWindowPos(hwnd, HWND_TOPMOST, x, y, st->width, st->height,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

inline void DismissPopup(HWND hwnd, PopupState* st) {
  if (st) st->done = true;
  if (::IsWindow(hwnd)) {
    ::DestroyWindow(hwnd);
  }
}

inline LRESULT CALLBACK PopupWndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
  auto* st = reinterpret_cast<PopupState*>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  switch (msg) {
    case WM_PAINT:
      if (st) {
        DrawPopup(hwnd, st);
        return 0;
      }
      break;
    case WM_ERASEBKGND:
      return 1;
    case WM_MOUSEMOVE:
      if (st) {
        POINT pt{static_cast<short>(LOWORD(lp)), static_cast<short>(HIWORD(lp))};
        int new_hov = -1;
        int new_foot = 0;
        for (size_t i = 0; i < st->rows.size(); ++i) {
          if (::PtInRect(&st->rows[i].rect, pt)) {
            new_hov = static_cast<int>(i);
            break;
          }
        }
        if (st->page == Page::kMain) {
          if (::PtInRect(&st->footer_show, pt)) new_foot = 1;
          else if (::PtInRect(&st->footer_quit, pt)) new_foot = 2;
        }
        if (new_hov != st->hover_index || new_foot != st->hover_footer) {
          st->hover_index = new_hov;
          st->hover_footer = new_foot;
          ::InvalidateRect(hwnd, nullptr, FALSE);
        }
        TRACKMOUSEEVENT tme{sizeof(tme), TME_LEAVE, hwnd, 0};
        ::TrackMouseEvent(&tme);
        return 0;
      }
      break;
    case WM_MOUSELEAVE:
      if (st && (st->hover_index != -1 || st->hover_footer != 0)) {
        st->hover_index = -1;
        st->hover_footer = 0;
        ::InvalidateRect(hwnd, nullptr, FALSE);
      }
      return 0;
    case WM_MOUSEWHEEL:
      if (st && st->max_scroll > 0) {
        int delta = GET_WHEEL_DELTA_WPARAM(wp);
        st->scroll_offset -= (delta > 0 ? st->Sc(36) : -st->Sc(36));
        st->BuildLayout();
        ::InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
      }
      break;
    case WM_LBUTTONUP:
      if (st) {
        POINT pt{static_cast<short>(LOWORD(lp)), static_cast<short>(HIWORD(lp))};
        if (st->page == Page::kMain) {
          if (::PtInRect(&st->footer_show, pt)) {
            st->result_action = L"show";
            DismissPopup(hwnd, st);
            return 0;
          }
          if (::PtInRect(&st->footer_quit, pt)) {
            st->result_action = L"quit";
            DismissPopup(hwnd, st);
            return 0;
          }
        }
        for (const auto& r : st->rows) {
          if (::PtInRect(&r.rect, pt)) {
            if (r.action == L"nav:routes") {
              st->page = Page::kRoutes;
              st->scroll_offset = 0;
              st->BuildLayout();
              RepositionPopup(hwnd, st, st->anchor_pos);
              ::InvalidateRect(hwnd, nullptr, FALSE);
              return 0;
            }
            if (r.action == L"nav:xrays") {
              st->page = Page::kXrays;
              st->scroll_offset = 0;
              st->BuildLayout();
              RepositionPopup(hwnd, st, st->anchor_pos);
              ::InvalidateRect(hwnd, nullptr, FALSE);
              return 0;
            }
            if (r.action == L"nav:main") {
              st->page = Page::kMain;
              st->scroll_offset = 0;
              st->BuildLayout();
              RepositionPopup(hwnd, st, st->anchor_pos);
              ::InvalidateRect(hwnd, nullptr, FALSE);
              return 0;
            }
            st->result_action = r.action;
            DismissPopup(hwnd, st);
            return 0;
          }
        }
      }
      break;
    case WM_KEYDOWN:
      if (wp == VK_ESCAPE && st) {
        if (st->page != Page::kMain) {
          st->page = Page::kMain;
          st->scroll_offset = 0;
          st->BuildLayout();
          RepositionPopup(hwnd, st, st->anchor_pos);
          ::InvalidateRect(hwnd, nullptr, FALSE);
        } else {
          DismissPopup(hwnd, st);
        }
        return 0;
      }
      break;
    case WM_TIMER:
      if (wp == 1 && st && !st->done) {
        // Watchdog: if user clicked another window (including the main Flutter
        // window or taskbar) and Windows suppressed WM_ACTIVATE, dismiss cleanly.
        if (::GetTickCount64() - st->opened_tick > 250 &&
            ::GetForegroundWindow() != hwnd) {
          DismissPopup(hwnd, st);
        }
        return 0;
      }
      break;
    case WM_ACTIVATE:
      if (LOWORD(wp) == WA_INACTIVE && st && !st->done) {
        DismissPopup(hwnd, st);
        return 0;
      }
      break;
    case WM_KILLFOCUS:
    case WM_CANCELMODE:
      if (st && !st->done) {
        DismissPopup(hwnd, st);
        return 0;
      }
      break;
    case WM_CLOSE:
      DismissPopup(hwnd, st);
      return 0;
    case WM_DESTROY: {
      ::KillTimer(hwnd, 1);
      HWND expected = hwnd;
      g_active_popup.compare_exchange_strong(expected, nullptr);
      if (st) st->done = true;
      ::PostQuitMessage(0);
      return 0;
    }
    case WM_NCDESTROY:
      ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
      return 0;
  }
  return ::DefWindowProcW(hwnd, msg, wp, lp);
}

}  // namespace oryvex_tray

extern "C" __declspec(dllexport) void __stdcall OryvexCloseTrayMenu() {
  HWND prev = oryvex_tray::g_active_popup.load();
  if (prev != nullptr && ::IsWindow(prev)) {
    ::PostMessageW(prev, WM_CLOSE, 0, 0);
  }
}

extern "C" __declspec(dllexport) int __stdcall OryvexShowTrayMenu(
    const wchar_t* spec_str,
    wchar_t* out_action,
    int out_capacity) {
  // If a previous tray popup is still open, close it cleanly first so we never
  // stack popups or deadlock on rapid right-clicks.
  HWND existing = oryvex_tray::g_active_popup.load();
  if (existing != nullptr && ::IsWindow(existing)) {
    ::PostMessageW(existing, WM_CLOSE, 0, 0);
    for (int i = 0; i < 25 && oryvex_tray::g_active_popup.load() != nullptr; ++i) {
      ::Sleep(10);
    }
  }

  static const wchar_t* kClassName = L"OryvexCustomTrayPopupClass";
  HINSTANCE hinst = ::GetModuleHandleW(nullptr);
  std::call_once(oryvex_tray::g_class_once, [hinst]() {
    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = oryvex_tray::PopupWndProc;
    wc.hInstance = hinst;
    wc.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kClassName;
    if (::RegisterClassExW(&wc) || ::GetLastError() == ERROR_CLASS_ALREADY_EXISTS) {
      oryvex_tray::g_class_registered = true;
    }
  });
  if (!oryvex_tray::g_class_registered) {
    return 0;
  }

  oryvex_tray::PopupState state;
  state.spec = oryvex_tray::ParseSpec(spec_str);

  POINT anchor{};
  ::GetCursorPos(&anchor);
  state.anchor_pos = anchor;

  HDC screen_dc = ::GetDC(nullptr);
  state.dpi = screen_dc ? ::GetDeviceCaps(screen_dc, LOGPIXELSX) : 96;
  if (screen_dc) ::ReleaseDC(nullptr, screen_dc);
  if (state.dpi < 96) state.dpi = 96;

  state.width = state.Sc(296);
  state.CreateFonts();
  state.BuildLayout();

  HWND hwnd = ::CreateWindowExW(
      WS_EX_TOPMOST | WS_EX_TOOLWINDOW,
      kClassName,
      L"OryvexVPN Tray",
      WS_POPUP | WS_CLIPCHILDREN,
      0, 0, state.width, state.height,
      nullptr, nullptr, hinst, nullptr);
  if (!hwnd) {
    state.DestroyFonts();
    return 0;
  }

  oryvex_tray::g_active_popup.store(hwnd);
  state.opened_tick = ::GetTickCount64();
  ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(&state));

  // Windows 11 native rounded corners + subtle cosmic border + drop shadow
  DWORD corner_pref = 2;  // DWMWCP_ROUND
  ::DwmSetWindowAttribute(hwnd, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */, &corner_pref, sizeof(corner_pref));
  COLORREF border_col = RGB(30, 46, 74);
  ::DwmSetWindowAttribute(hwnd, 34 /* DWMWA_BORDER_COLOR */, &border_col, sizeof(border_col));

  oryvex_tray::RepositionPopup(hwnd, &state, anchor);

  // Attach briefly to the foreground window's input queue so SetForegroundWindow
  // succeeds reliably even when invoked from a background worker thread while
  // the main OryvexVPN window or taskbar owns focus.
  HWND fg = ::GetForegroundWindow();
  DWORD fg_tid = fg ? ::GetWindowThreadProcessId(fg, nullptr) : 0;
  DWORD cur_tid = ::GetCurrentThreadId();
  bool attached = false;
  if (fg_tid != 0 && fg_tid != cur_tid) {
    attached = (::AttachThreadInput(fg_tid, cur_tid, TRUE) != FALSE);
  }
  ::ShowWindow(hwnd, SW_SHOW);
  ::BringWindowToTop(hwnd);
  ::SetForegroundWindow(hwnd);
  ::SetActiveWindow(hwnd);
  ::SetFocus(hwnd);
  if (attached) {
    ::AttachThreadInput(fg_tid, cur_tid, FALSE);
  }

  ::InvalidateRect(hwnd, nullptr, TRUE);
  ::SetTimer(hwnd, 1, 100, nullptr);

  MSG msg{};
  while (!state.done) {
    BOOL gm = ::GetMessageW(&msg, nullptr, 0, 0);
    if (gm <= 0) break;
    ::TranslateMessage(&msg);
    ::DispatchMessageW(&msg);
  }

  if (::IsWindow(hwnd)) {
    ::DestroyWindow(hwnd);
  }
  HWND expected = hwnd;
  oryvex_tray::g_active_popup.compare_exchange_strong(expected, nullptr);

  state.DestroyFonts();

  if (!state.result_action.empty() && out_action && out_capacity > 1) {
    wcsncpy_s(out_action, static_cast<size_t>(out_capacity),
              state.result_action.c_str(), _TRUNCATE);
    return 1;
  }
  return 0;
}

#endif  // ORYVEX_TRAY_POPUP_H_
