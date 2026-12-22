// ============================================================================
//  NOVA - шаблон красивого меню на Dear ImGui
//  Windows, DirectX 11, C++14 и новее
//
//  Что внутри:
//    * окно без рамки со скруглёнными углами, перетаскивание за шапку
//    * вкладки со скользящей плашкой, карточки появляются каскадом
//    * анимированные переключатели, слайдеры, кнопки (ripple), выбор цвета
//    * плавная смена акцентного цвета, частицы на фоне, toast-уведомления
//    * звуки синтезируются прямо в памяти (никаких .wav файлов не нужно)
//    * сохранение / загрузка настроек в nova.ini рядом с .exe
//
//  Виджеты привязаны только к структуре Settings - никакой игровой логики и
//  никаких подключений к процессам здесь нет: это чистая оболочка интерфейса.
//
//  Сборка (Visual Studio 2019+, x64): пустой проект C++, добавить nova.cpp и
//  файлы Dear ImGui: imgui.cpp, imgui_draw.cpp, imgui_tables.cpp, imgui_widgets.cpp,
//  backends/imgui_impl_win32.cpp, backends/imgui_impl_dx11.cpp.
//  Include-пути: папка imgui и imgui/backends. Подсистема Windows или Console - подходит любая.
//  Нужен Dear ImGui 1.90+ (проверено на 1.91.9 и 1.93.1). Файл в UTF-8 с BOM.
//
//  MinGW: g++ -std=c++14 -O2 nova.cpp imgui*.cpp backends/imgui_impl_win32.cpp
//         backends/imgui_impl_dx11.cpp -Iimgui -Iimgui/backends -mwindows -static
//         -ld3d11 -ldxgi -ld3dcompiler_47 -ldwmapi -lwinmm -lgdi32 -limm32
// ============================================================================

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#define IMGUI_DEFINE_MATH_OPERATORS
#include <windows.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <windowsx.h>
#include <d3d11.h>

#include <algorithm>
#include <cfloat>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>
#include <vector>

#include "imgui.h"
#include "imgui_impl_win32.h"
#include "imgui_impl_dx11.h"

#if IMGUI_VERSION_NUM < 19000
#error "NOVA needs Dear ImGui 1.90 or newer"
#endif
#if IMGUI_VERSION_NUM >= 19110
#define NOVA_CHILD_BORDER ImGuiChildFlags_Borders
#else
#define NOVA_CHILD_BORDER ImGuiChildFlags_Border
#endif

#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")

extern IMGUI_IMPL_API LRESULT ImGui_ImplWin32_WndProcHandler(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam);

// ============================================================================
//  1. НАСТРОЙКИ И ОБЩЕЕ СОСТОЯНИЕ
// ============================================================================
static const char* kAppName = "NOVA";
static const char* kVersion = "1.0.0";
static const float kWinW    = 820.0f;   // размер окна при масштабе 100 %
static const float kWinH    = 600.0f;

struct Settings
{
    // --- тема и окно ---
    uint32_t accentRGB   = 0x7C5CFF;    // акцентный цвет
    float    animSpeed   = 1.0f;        // множитель скорости анимаций
    bool     particles   = true;        // частицы на фоне
    float    opacity     = 100.0f;      // прозрачность окна, %
    bool     alwaysOnTop = false;
    bool     autoSave    = false;       // сохранять настройки при выходе
    // --- звук ---
    bool     sounds      = true;
    bool     hoverSounds = true;
    float    volume      = 60.0f;       // громкость, %
    // --- вкладка Aim ---
    bool     aimEnable   = true;
    int      aimMode     = 0;           // 0 Hold, 1 Toggle, 2 Always
    int      aimKey      = 0x02;        // VK_RBUTTON
    int      aimPart     = 0;
    float    aimSmooth   = 35.0f;
    float    aimFov      = 140.0f;
    bool     aimCircle   = true;
    bool     aimPredict  = false;
    float    aimPredictAmt = 0.12f;
    // --- вкладка Trigger ---
    bool     trgEnable   = false;
    int      trgMode     = 0;
    int      trgKey      = 0x05;        // VK_XBUTTON1
    float    trgDelay    = 45.0f;
    float    trgBurst    = 1.0f;
    bool     trgFriends  = true;
    bool     trgDowned   = true;
    bool     trgVisible  = true;
    // --- вкладка Hitbox ---
    bool     hbEnable    = false;
    bool     hbShow      = true;
    int      hbMode      = 0;
    float    hbX = 5.0f, hbY = 5.0f, hbZ = 5.0f;
    float    hbOpacity   = 45.0f;
    // --- вкладка Movement ---
    bool     mvEnable    = false;
    float    mvSpeed     = 16.0f;
    bool     mvJump      = false;
    float    mvJumpPower = 50.0f;
    // --- прочее ---
    char     profile[32] = "Default";
};
static Settings g_set;

static HWND  g_hwnd = nullptr;
static float g_dpi  = 1.0f;
static float S(float v) { return std::floor(v * g_dpi + 0.5f); }   // пиксели с учётом DPI

static ImFont *g_fReg = nullptr, *g_fSmall = nullptr, *g_fBold = nullptr, *g_fHuge = nullptr;
static float   g_szReg = 16.f, g_szSmall = 13.f, g_szBold = 20.f, g_szHuge = 30.f;

static int    g_tab     = 0;       // текущая вкладка
static double g_tabTime = 0.0;     // момент смены вкладки (для анимаций)
static float  g_alpha   = 0.0f;    // общая прозрачность интерфейса (fade-in / fade-out)
static bool   g_closing = false;
static double g_closeT0 = -1.0;
static int    g_clicks  = 0;
static float  g_fps = 60.0f;
static const int kFtCount = 120;
static float  g_ft[kFtCount] = {};
static int    g_ftIdx   = 0;

// ============================================================================
//  2. МАТЕМАТИКА, ЦВЕТА, АНИМАЦИИ
// ============================================================================
static float Saturate(float x)                 { return x < 0.f ? 0.f : (x > 1.f ? 1.f : x); }
static float Lerp(float a, float b, float t)   { return a + (b - a) * t; }
static float EaseOutCubic(float t)             { const float u = 1.f - t; return 1.f - u * u * u; }

static ImVec4 Hex(uint32_t rgb, float a = 1.f)
{
    return ImVec4(((rgb >> 16) & 255) / 255.f, ((rgb >> 8) & 255) / 255.f, (rgb & 255) / 255.f, a);
}
static ImVec4 Alpha(ImVec4 c, float a) { c.w *= a; return c; }
static ImVec4 Mix(const ImVec4& a, const ImVec4& b, float t)
{
    return ImVec4(Lerp(a.x, b.x, t), Lerp(a.y, b.y, t), Lerp(a.z, b.z, t), Lerp(a.w, b.w, t));
}
static ImU32 Col(const ImVec4& c) { return ImGui::GetColorU32(c); }   // учитывает общий alpha
static uint32_t PackRGB(const ImVec4& c)
{
    return ((uint32_t)(Saturate(c.x) * 255.f + 0.5f) << 16) | ((uint32_t)(Saturate(c.y) * 255.f + 0.5f) << 8) |
           (uint32_t)(Saturate(c.z) * 255.f + 0.5f);
}

static const ImVec4 cBg      = Hex(0x0C0D12);
static const ImVec4 cSidebar = Hex(0x101119);
static const ImVec4 cCard    = Hex(0x161826);
static const ImVec4 cFrame   = Hex(0x1C1E2E);
static const ImVec4 cTrack   = Hex(0x2A2D42);
static const ImVec4 cBorder  = Hex(0x25283A);
static const ImVec4 cText    = Hex(0xE9EBF5);
static const ImVec4 cDim     = Hex(0x8D92AE);
static const ImVec4 cWhite   = Hex(0xFFFFFF);
static const ImVec4 cRed     = Hex(0xF43F5E);
static const ImVec4 cGreen   = Hex(0x34D399);
static ImVec4 g_accent  = Hex(0x7C5CFF);   // текущий (плавно меняется)
static ImVec4 g_accentT = Hex(0x7C5CFF);   // целевой

// Плавное приближение значения к цели (не зависит от FPS). ch - номер "канала" у одного виджета.
static std::unordered_map<ImGuiID, float> g_anim;
static float Anim(ImGuiID id, int ch, float target, float speed = 12.f)
{
    const ImGuiID key = id ^ (0x9E3779B1u * (unsigned)(ch + 1));
    std::unordered_map<ImGuiID, float>::iterator it = g_anim.find(key);
    if (it == g_anim.end()) it = g_anim.insert(std::make_pair(key, target)).first;
    float& v = it->second;
    const float dt = std::min(ImGui::GetIO().DeltaTime, 0.1f);
    v += (target - v) * (1.f - std::exp(-speed * g_set.animSpeed * dt));
    if (std::fabs(target - v) < 0.001f) v = target;
    return v;
}
static float TabAge() { return (float)(ImGui::GetTime() - g_tabTime) * g_set.animSpeed; }

// ============================================================================
//  3. ЗВУКИ (синтез в памяти + PlaySound)
// ============================================================================
namespace sfx
{
    enum Id { Click, ToggleOn, ToggleOff, Tab, Hover, Success, Count };
    struct Seg { float f0, f1, dur; };   // нота: частота от f0 до f1 за dur секунд

    static std::vector<uint8_t> g_wav[Count];
    static float g_builtVolume = -1.f;

    static std::vector<uint8_t> Synth(const std::vector<Seg>& segs, float gain)
    {
        const int rate = 44100;
        std::vector<int16_t> pcm;
        float phase = 0.f;
        for (size_t s = 0; s < segs.size(); ++s)
        {
            const int n = (int)(segs[s].dur * rate);
            for (int i = 0; i < n; ++i)
            {
                const float t = (float)i / (float)n;
                const float f = segs[s].f0 + (segs[s].f1 - segs[s].f0) * t;
                phase = std::fmod(phase + 6.2831853f * f / rate, 6.2831853f);
                const float env = std::min(1.f, i / (0.003f * rate)) * std::pow(1.f - t, 2.2f);
                float v = (std::sin(phase) + 0.28f * std::sin(2.f * phase) + 0.08f * std::sin(3.f * phase)) * env * gain;
                v = std::max(-1.f, std::min(1.f, v));
                pcm.push_back((int16_t)(v * 30000.f));
            }
        }
        const uint32_t dataSize = (uint32_t)(pcm.size() * sizeof(int16_t));
        std::vector<uint8_t> wav(44 + dataSize);
        std::memcpy(&wav[0], "RIFF", 4);
        const uint32_t riffSize = 36 + dataSize, fmtSize = 16, sr = rate, br = rate * 2;
        const uint16_t pcmFmt = 1, ch = 1, align = 2, bits = 16;
        std::memcpy(&wav[4], &riffSize, 4);
        std::memcpy(&wav[8], "WAVEfmt ", 8);
        std::memcpy(&wav[16], &fmtSize, 4);
        std::memcpy(&wav[20], &pcmFmt, 2);
        std::memcpy(&wav[22], &ch, 2);
        std::memcpy(&wav[24], &sr, 4);
        std::memcpy(&wav[28], &br, 4);
        std::memcpy(&wav[32], &align, 2);
        std::memcpy(&wav[34], &bits, 2);
        std::memcpy(&wav[36], "data", 4);
        std::memcpy(&wav[40], &dataSize, 4);
        if (dataSize) std::memcpy(&wav[44], pcm.data(), dataSize);
        return wav;
    }

    static void Rebuild(float volumePercent)
    {
        PlaySoundA(nullptr, nullptr, SND_PURGE);   // остановить, т.к. буферы пересоздаются
        const float v = volumePercent / 100.f;
        g_wav[Click]     = Synth({ { 1200.f, 760.f, 0.050f } }, 0.55f * v);
        g_wav[ToggleOn]  = Synth({ { 520.f, 980.f, 0.085f } }, 0.55f * v);
        g_wav[ToggleOff] = Synth({ { 880.f, 440.f, 0.085f } }, 0.55f * v);
        g_wav[Tab]       = Synth({ { 640.f, 820.f, 0.070f } }, 0.45f * v);
        g_wav[Hover]     = Synth({ { 1500.f, 1500.f, 0.018f } }, 0.12f * v);
        g_wav[Success]   = Synth({ { 660.f, 660.f, 0.075f }, { 990.f, 990.f, 0.140f } }, 0.55f * v);
        g_builtVolume = volumePercent;
    }

    static void Play(Id id)
    {
        if (!g_set.sounds) return;
        if (g_builtVolume != g_set.volume) Rebuild(g_set.volume);
        PlaySoundA((LPCSTR)g_wav[id].data(), nullptr, SND_MEMORY | SND_ASYNC | SND_NODEFAULT);
    }
}

// ============================================================================
//  4. УВЕДОМЛЕНИЯ, ЖУРНАЛ, КОНФИГ
// ============================================================================
struct Toast { std::string text; double t0; ImVec4 color; };
static std::vector<Toast> g_toasts;
static void PushToast(const std::string& text, const ImVec4& color)
{
    Toast t; t.text = text; t.t0 = ImGui::GetTime(); t.color = color;
    g_toasts.push_back(t);
    if (g_toasts.size() > 4) g_toasts.erase(g_toasts.begin());
}

static std::vector<std::string> g_log;
static void AddLog(const std::string& msg)
{
    SYSTEMTIME st; GetLocalTime(&st);
    char buf[16];
    std::snprintf(buf, sizeof(buf), "%02d:%02d:%02d", (int)st.wHour, (int)st.wMinute, (int)st.wSecond);
    g_log.push_back(std::string(buf) + "   " + msg);
    if (g_log.size() > 50) g_log.erase(g_log.begin());
}

static std::string ExeDir()
{
    char buf[MAX_PATH] = {};
    GetModuleFileNameA(nullptr, buf, MAX_PATH);
    std::string p(buf);
    const size_t slash = p.find_last_of("\\/");
    return slash == std::string::npos ? std::string() : p.substr(0, slash + 1);
}
static std::string ConfigPath() { return ExeDir() + "nova.ini"; }

struct Cfg   // чтение и запись ini одной и той же функцией
{
    bool save; std::string path;
    void Put(const char* k, const char* v) { WritePrivateProfileStringA("nova", k, v, path.c_str()); }
    bool Get(const char* k, char* out, DWORD n) { GetPrivateProfileStringA("nova", k, "", out, n, path.c_str()); return out[0] != 0; }
    void B(const char* k, bool& v)     { char b[48]; if (save) Put(k, v ? "1" : "0"); else if (Get(k, b, sizeof(b))) v = std::atoi(b) != 0; }
    void I(const char* k, int& v)      { char b[48]; if (save) { std::snprintf(b, sizeof(b), "%d", v); Put(k, b); } else if (Get(k, b, sizeof(b))) v = std::atoi(b); }
    void U(const char* k, uint32_t& v) { char b[48]; if (save) { std::snprintf(b, sizeof(b), "%u", (unsigned)v); Put(k, b); } else if (Get(k, b, sizeof(b))) v = (uint32_t)std::strtoul(b, nullptr, 10); }
    void F(const char* k, float& v)    { char b[48]; if (save) { std::snprintf(b, sizeof(b), "%.3f", (double)v); Put(k, b); } else if (Get(k, b, sizeof(b))) v = (float)std::atof(b); }
    void Str(const char* k, char* v, size_t n) { if (save) Put(k, v); else { char b[128]; if (Get(k, b, sizeof(b))) { std::strncpy(v, b, n - 1); v[n - 1] = 0; } } }
};

static void ConfigIO(Cfg& c)
{
    Settings& s = g_set;
    c.U("accent", s.accentRGB); c.F("animSpeed", s.animSpeed); c.B("particles", s.particles); c.F("opacity", s.opacity);
    c.B("alwaysOnTop", s.alwaysOnTop); c.B("autoSave", s.autoSave);
    c.B("sounds", s.sounds); c.B("hoverSounds", s.hoverSounds); c.F("volume", s.volume);
    c.B("aimEnable", s.aimEnable); c.I("aimMode", s.aimMode); c.I("aimKey", s.aimKey); c.I("aimPart", s.aimPart);
    c.F("aimSmooth", s.aimSmooth); c.F("aimFov", s.aimFov); c.B("aimCircle", s.aimCircle);
    c.B("aimPredict", s.aimPredict); c.F("aimPredictAmt", s.aimPredictAmt);
    c.B("trgEnable", s.trgEnable); c.I("trgMode", s.trgMode); c.I("trgKey", s.trgKey); c.F("trgDelay", s.trgDelay);
    c.F("trgBurst", s.trgBurst); c.B("trgFriends", s.trgFriends); c.B("trgDowned", s.trgDowned); c.B("trgVisible", s.trgVisible);
    c.B("hbEnable", s.hbEnable); c.B("hbShow", s.hbShow); c.I("hbMode", s.hbMode);
    c.F("hbX", s.hbX); c.F("hbY", s.hbY); c.F("hbZ", s.hbZ); c.F("hbOpacity", s.hbOpacity);
    c.B("mvEnable", s.mvEnable); c.F("mvSpeed", s.mvSpeed); c.B("mvJump", s.mvJump); c.F("mvJumpPower", s.mvJumpPower);
    c.Str("profile", s.profile, sizeof(s.profile));
}

static void SaveConfig() { Cfg c; c.save = true; c.path = ConfigPath(); ConfigIO(c); }

static float Cl(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }

static bool LoadConfig()
{
    Cfg c; c.save = false; c.path = ConfigPath();
    if (GetFileAttributesA(c.path.c_str()) == INVALID_FILE_ATTRIBUTES) return false;
    ConfigIO(c);
    Settings& s = g_set;     // защита от мусора в файле
    s.animSpeed = Cl(s.animSpeed, 0.5f, 2.f);  s.volume = Cl(s.volume, 0.f, 100.f);  s.opacity = Cl(s.opacity, 40.f, 100.f);
    s.aimMode = (int)Cl((float)s.aimMode, 0, 2); s.aimPart = (int)Cl((float)s.aimPart, 0, 2);
    s.trgMode = (int)Cl((float)s.trgMode, 0, 2); s.hbMode  = (int)Cl((float)s.hbMode, 0, 2);
    s.aimSmooth = Cl(s.aimSmooth, 1.f, 100.f);  s.aimFov = Cl(s.aimFov, 20.f, 400.f);  s.aimPredictAmt = Cl(s.aimPredictAmt, 0.f, 1.f);
    s.trgDelay = Cl(s.trgDelay, 0.f, 300.f);    s.trgBurst = Cl(s.trgBurst, 1.f, 5.f);
    s.hbX = Cl(s.hbX, 1.f, 20.f); s.hbY = Cl(s.hbY, 1.f, 20.f); s.hbZ = Cl(s.hbZ, 1.f, 20.f); s.hbOpacity = Cl(s.hbOpacity, 0.f, 100.f);
    s.mvSpeed = Cl(s.mvSpeed, 16.f, 150.f);     s.mvJumpPower = Cl(s.mvJumpPower, 50.f, 200.f);
    s.profile[sizeof(s.profile) - 1] = 0;
    return true;
}

// Прозрачность окна = настройка пользователя * плавное появление / исчезновение.
static void UpdateWindowAlpha()
{
    static int last = -1;
    const float k = Cl(g_set.opacity / 100.f * g_alpha, 0.f, 1.f);
    const int a = (int)(255.f * k + 0.5f);
    if (a != last) { SetLayeredWindowAttributes(g_hwnd, 0, (BYTE)a, LWA_ALPHA); last = a; }
}

static void ApplyWindowSettings()
{
    SetWindowPos(g_hwnd, g_set.alwaysOnTop ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    UpdateWindowAlpha();
}

// ============================================================================
//  5. ШРИФТЫ И СТИЛЬ ImGui
// ============================================================================
static ImFont* LoadFontFile(const char* file, float size)
{
    char dir[MAX_PATH] = {};
    GetWindowsDirectoryA(dir, MAX_PATH);
    const std::string path = std::string(dir) + "\\Fonts\\" + file;
    if (GetFileAttributesA(path.c_str()) == INVALID_FILE_ATTRIBUTES) return nullptr;
    ImGuiIO& io = ImGui::GetIO();
    return io.Fonts->AddFontFromFileTTF(path.c_str(), size, nullptr, io.Fonts->GetGlyphRangesCyrillic());
}

static void LoadFonts()
{
    g_szReg = S(16); g_szSmall = S(13); g_szBold = S(20); g_szHuge = S(30);
    g_fReg = LoadFontFile("segoeui.ttf", g_szReg);                 // первый шрифт = шрифт по умолчанию
    if (!g_fReg) g_fReg = ImGui::GetIO().Fonts->AddFontDefault();
    g_fSmall = LoadFontFile("segoeui.ttf", g_szSmall);             if (!g_fSmall) g_fSmall = g_fReg;
    g_fBold  = LoadFontFile("seguisb.ttf", g_szBold);              if (!g_fBold)  g_fBold  = LoadFontFile("segoeuib.ttf", g_szBold);
    if (!g_fBold) g_fBold = g_fReg;
    g_fHuge  = LoadFontFile("seguisb.ttf", g_szHuge);              if (!g_fHuge)  g_fHuge  = LoadFontFile("segoeuib.ttf", g_szHuge);
    if (!g_fHuge) g_fHuge = g_fReg;
}

static void SetupStyleSizes()
{
    ImGuiStyle& st = ImGui::GetStyle();
    st = ImGuiStyle();
    st.WindowPadding    = ImVec2(S(8), S(8));
    st.WindowRounding   = 0.f;
    st.WindowBorderSize = 0.f;
    st.ChildRounding    = S(12);
    st.ChildBorderSize  = 1.f;
    st.FrameRounding    = S(8);
    st.FrameBorderSize  = 1.f;
    st.FramePadding     = ImVec2(S(12), S(7));
    st.PopupRounding    = S(10);
    st.PopupBorderSize  = 1.f;
    st.ItemSpacing      = ImVec2(S(10), S(10));
    st.ItemInnerSpacing = ImVec2(S(8), S(6));
    st.ScrollbarSize    = S(6);
    st.ScrollbarRounding = S(6);
    st.GrabRounding     = S(8);
    st.GrabMinSize      = S(12);
}

static void ApplyColors()
{
    ImVec4* c = ImGui::GetStyle().Colors;
    c[ImGuiCol_Text]                 = cText;
    c[ImGuiCol_TextDisabled]         = cDim;
    c[ImGuiCol_WindowBg]             = cBg;
    c[ImGuiCol_ChildBg]              = ImVec4(0, 0, 0, 0);
    c[ImGuiCol_PopupBg]              = Hex(0x14151F, 0.98f);
    c[ImGuiCol_Border]               = cBorder;
    c[ImGuiCol_BorderShadow]         = ImVec4(0, 0, 0, 0);
    c[ImGuiCol_FrameBg]              = cFrame;
    c[ImGuiCol_FrameBgHovered]       = Hex(0x232638);
    c[ImGuiCol_FrameBgActive]        = Hex(0x2A2D43);
    c[ImGuiCol_ScrollbarBg]          = ImVec4(0, 0, 0, 0);
    c[ImGuiCol_ScrollbarGrab]        = cTrack;
    c[ImGuiCol_ScrollbarGrabHovered] = Hex(0x3A3E5A);
    c[ImGuiCol_ScrollbarGrabActive]  = g_accent;
    c[ImGuiCol_CheckMark]            = g_accent;
    c[ImGuiCol_SliderGrab]           = g_accent;
    c[ImGuiCol_SliderGrabActive]     = g_accent;
    c[ImGuiCol_Button]               = cFrame;
    c[ImGuiCol_ButtonHovered]        = Hex(0x292C42);
    c[ImGuiCol_ButtonActive]         = g_accent;
    c[ImGuiCol_Header]               = Alpha(g_accent, 0.22f);
    c[ImGuiCol_HeaderHovered]        = Alpha(g_accent, 0.35f);
    c[ImGuiCol_HeaderActive]         = Alpha(g_accent, 0.50f);
    c[ImGuiCol_Separator]            = cBorder;
    c[ImGuiCol_TextSelectedBg]       = Alpha(g_accent, 0.35f);
}

// ============================================================================
//  6. ВИДЖЕТЫ
// ============================================================================
enum BtnStyle { BtnSecondary = 0, BtnPrimary, BtnDanger, BtnDangerSolid };

// Наведение + курсор-рука.
static bool Hov()
{
    const bool h = ImGui::IsItemHovered();
    if (h) ImGui::SetMouseCursor(ImGuiMouseCursor_Hand);
    return h;
}

struct Ripple { ImVec2 c; double t0; Ripple() : c(0, 0), t0(-10.0) {} };
static std::unordered_map<ImGuiID, Ripple> g_ripples;

// Переключатель со "стрейчем" ползунка, свечением и звуком.
static bool Toggle(const char* label, bool* v, const char* desc = nullptr)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImGuiID id = ImGui::GetID(label);
    const float w = ImGui::GetContentRegionAvail().x;
    const float h = desc ? S(44) : S(32);
    const ImVec2 p = ImGui::GetCursorScreenPos();

    ImGui::InvisibleButton(label, ImVec2(w, h));
    const bool hovered = Hov();
    bool changed = false;
    if (ImGui::IsItemClicked())
    {
        *v = !*v;
        changed = true;
        sfx::Play(*v ? sfx::ToggleOn : sfx::ToggleOff);
    }

    const float t  = Anim(id, 0, *v ? 1.f : 0.f, 14.f);
    const float hv = Anim(id, 1, hovered ? 1.f : 0.f, 14.f);

    dl->AddRectFilled(p - ImVec2(S(8), S(2)), p + ImVec2(w + S(8), h + S(2)), Col(Alpha(cWhite, 0.04f * hv)), S(8));

    const float ty = desc ? p.y + S(3) : p.y + (h - g_szReg) * 0.5f;
    dl->AddText(g_fReg, g_szReg, ImVec2(p.x, ty), Col(Mix(cText, cWhite, 0.4f * hv)), label);
    if (desc) dl->AddText(g_fSmall, g_szSmall, ImVec2(p.x, ty + g_szReg + S(3)), Col(cDim), desc);

    const ImVec2 tsz(S(42), S(22));
    const ImVec2 tmn(p.x + w - tsz.x, p.y + (h - tsz.y) * 0.5f);
    const ImVec2 tmx = tmn + tsz;
    for (int i = 1; i <= 3; ++i)
    {
        const float o = S(1.5f) * i;
        dl->AddRect(tmn - ImVec2(o, o), tmx + ImVec2(o, o), Col(Alpha(g_accent, 0.16f * t * (1.f - i / 4.f))), tsz.y * 0.5f + o, 0, S(1.5f));
    }
    dl->AddRectFilled(tmn, tmx, Col(Mix(cTrack, g_accent, t)), tsz.y * 0.5f);

    const float r       = tsz.y * 0.5f - S(3);
    const float stretch = 4.f * t * (1.f - t) * S(6);
    const float cx      = Lerp(tmn.x + tsz.y * 0.5f, tmx.x - tsz.y * 0.5f, t);
    const float cy      = tmn.y + tsz.y * 0.5f;
    dl->AddRectFilled(ImVec2(cx - r - stretch * 0.5f, cy - r), ImVec2(cx + r + stretch * 0.5f, cy + r),
                      Col(Mix(Hex(0xB9BDD3), cWhite, t)), r);
    return changed;
}

// Слайдер с плавным ползунком. Формат значения - как в printf.
static bool SliderFloat(const char* label, float* v, float vmin, float vmax, const char* fmt = "%.0f")
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImGuiID id = ImGui::GetID(label);
    const float w = ImGui::GetContentRegionAvail().x;
    const float h = S(44);
    const ImVec2 p = ImGui::GetCursorScreenPos();

    ImGui::InvisibleButton(label, ImVec2(w, h));
    const bool hovered = Hov();
    const bool active  = ImGui::IsItemActive();
    if (ImGui::IsItemDeactivated()) sfx::Play(sfx::Tab);

    const float pad = S(8);
    const float x0 = p.x + pad, x1 = p.x + w - pad, by = p.y + S(31), bh = S(6);

    bool changed = false;
    if (active)
    {
        const float k  = Saturate((ImGui::GetIO().MousePos.x - x0) / (x1 - x0));
        const float nv = vmin + k * (vmax - vmin);
        if (nv != *v) { *v = nv; changed = true; }
    }

    const float target = Saturate((*v - vmin) / (vmax - vmin));
    const float shown  = Anim(id, 0, target, 24.f);
    const float hv     = Anim(id, 1, (hovered || active) ? 1.f : 0.f, 14.f);

    char val[48];
    std::snprintf(val, sizeof(val), fmt, *v);
    const ImVec2 vs = g_fReg->CalcTextSizeA(g_szReg, FLT_MAX, 0.f, val);
    dl->AddText(g_fReg, g_szReg, ImVec2(p.x, p.y + S(1)), Col(cText), label);
    dl->AddText(g_fReg, g_szReg, ImVec2(p.x + w - vs.x, p.y + S(1)), Col(Mix(cDim, g_accent, hv)), val);

    dl->AddRectFilled(ImVec2(x0, by), ImVec2(x1, by + bh), Col(cTrack), bh * 0.5f);
    const float kx = Lerp(x0, x1, shown);
    dl->AddRectFilled(ImVec2(x0, by), ImVec2(kx, by + bh), Col(g_accent), bh * 0.5f);
    const ImVec2 kc(kx, by + bh * 0.5f);
    const float kr = S(7) + S(1.5f) * hv;
    dl->AddCircleFilled(kc, kr + S(6) * hv, Col(Alpha(g_accent, 0.20f * hv)), 28);
    dl->AddCircleFilled(kc, kr, Col(cWhite), 28);
    dl->AddCircleFilled(kc, kr * 0.42f, Col(g_accent), 20);
    return changed;
}

static void LabelAbove(const char* label)
{
    ImGui::GetWindowDrawList()->AddText(g_fReg, g_szReg, ImGui::GetCursorScreenPos(), Col(cText), label);
    ImGui::Dummy(ImVec2(0, g_szReg - S(4)));
}

static bool ComboBox(const char* label, int* cur, const char* const* items, int count)
{
    LabelAbove(label);
    ImGui::SetNextItemWidth(-FLT_MIN);
    ImGui::PushID(label);
    const bool ch = ImGui::Combo("##combo", cur, items, count);
    ImGui::PopID();
    if (ch) sfx::Play(sfx::Click);
    return ch;
}

static bool InputField(const char* label, char* buf, size_t size)
{
    LabelAbove(label);
    ImGui::SetNextItemWidth(-FLT_MIN);
    ImGui::PushID(label);
    const bool ch = ImGui::InputText("##input", buf, size);
    ImGui::PopID();
    return ch;
}

// Кнопка: hover-подсветка, эффект нажатия, ripple-волна, свечение у основной.
static bool Button(const char* text, ImVec2 size = ImVec2(0, 0), int style = BtnSecondary, const char* idStr = nullptr)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const char* sid = idStr ? idStr : text;
    const ImGuiID id = ImGui::GetID(sid);
    const ImVec2 p = ImGui::GetCursorScreenPos();
    if (size.x <= 0.f) size.x = ImGui::GetContentRegionAvail().x;
    if (size.y <= 0.f) size.y = S(38);

    const bool pressed = ImGui::InvisibleButton(sid, size);
    const bool hovered = Hov();
    const bool active  = ImGui::IsItemActive();
    if (ImGui::IsItemActivated())
    {
        Ripple r; r.c = ImGui::GetIO().MousePos; r.t0 = ImGui::GetTime();
        g_ripples[id] = r;
        sfx::Play(sfx::Click);
    }
    const float hv = Anim(id, 0, hovered ? 1.f : 0.f, 16.f);
    const float pr = Anim(id, 1, active ? 1.f : 0.f, 26.f);

    const ImVec2 mn = p + ImVec2(pr * S(1.f), pr * S(1.f));
    const ImVec2 mx = p + size - ImVec2(pr * S(1.f), pr * S(1.f));
    const float rr = S(10);

    ImVec4 fill, border, txt;
    switch (style)
    {
    case BtnPrimary:
        fill = Mix(g_accent, cWhite, 0.10f * hv); border = Alpha(cWhite, 0.10f); txt = cWhite; break;
    case BtnDanger:
        fill = Mix(Hex(0x24151C), Hex(0x3A1823), hv); border = Mix(Hex(0x4A2230), cRed, hv * 0.7f);
        txt = Mix(Hex(0xF59AAA), Hex(0xFFB4C1), hv); break;
    case BtnDangerSolid:
        fill = Mix(cRed, cWhite, 0.08f * hv); border = Alpha(cWhite, 0.10f); txt = cWhite; break;
    default:
        fill = Mix(cFrame, Hex(0x292C42), hv); border = Mix(cBorder, g_accent, hv * 0.55f); txt = cText; break;
    }

    if (style == BtnPrimary || style == BtnDangerSolid)
    {
        const ImVec4 gc = (style == BtnPrimary) ? g_accent : cRed;
        for (int i = 1; i <= 4; ++i)
        {
            const float o = S(1.5f) * i;
            dl->AddRect(mn - ImVec2(o, o), mx + ImVec2(o, o), Col(Alpha(gc, (0.10f + 0.12f * hv) * (1.f - i / 5.f))), rr + o, 0, S(1.5f));
        }
    }
    dl->AddRectFilled(mn, mx, Col(fill), rr);
    dl->AddRect(mn, mx, Col(border), rr, 0, 1.f);

    std::unordered_map<ImGuiID, Ripple>::iterator it = g_ripples.find(id);
    if (it != g_ripples.end())
    {
        const float age = (float)(ImGui::GetTime() - it->second.t0), dur = 0.6f;
        if (age < dur)
        {
            const float k = age / dur;
            dl->PushClipRect(mn, mx, true);
            dl->AddCircleFilled(it->second.c, EaseOutCubic(k) * size.x * 0.9f, Col(Alpha(cWhite, 0.20f * (1.f - k))), 40);
            dl->PopClipRect();
        }
    }

    const ImVec2 ts = g_fReg->CalcTextSizeA(g_szReg, FLT_MAX, 0.f, text);
    dl->AddText(g_fReg, g_szReg, ImVec2(std::floor(p.x + (size.x - ts.x) * 0.5f), std::floor(p.y + (size.y - ts.y) * 0.5f)), Col(txt), text);
    return pressed;
}

// Кнопка с подтверждением: первый клик "заряжает" (3 сек), второй - срабатывает.
static bool ConfirmButton(const char* text, const char* confirmText, ImVec2 size)
{
    static std::unordered_map<ImGuiID, double> armedAt;
    const ImGuiID id = ImGui::GetID(text);
    std::unordered_map<ImGuiID, double>::iterator it = armedAt.find(id);
    const bool armed = it != armedAt.end() && ImGui::GetTime() - it->second < 3.0;
    if (Button(armed ? confirmText : text, size, armed ? BtnDangerSolid : BtnDanger, text))
    {
        if (armed) { armedAt.erase(id); return true; }
        armedAt[id] = ImGui::GetTime();
    }
    return false;
}

// Круглый образец цвета.
static bool Swatch(const char* id, uint32_t rgb, const char* name, bool selected, float size = 30.f)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const float d = S(size);
    const ImVec2 p = ImGui::GetCursorScreenPos();
    ImGui::InvisibleButton(id, ImVec2(d, d));
    const bool hovered = Hov();
    const bool clicked = ImGui::IsItemClicked();
    if (hovered) ImGui::SetTooltip("%s", name);
    const ImGuiID gid = ImGui::GetID(id);
    const float hv = Anim(gid, 0, hovered ? 1.f : 0.f, 16.f);
    const float sv = Anim(gid, 1, selected ? 1.f : 0.f, 14.f);
    const ImVec2 c(p.x + d * 0.5f, p.y + d * 0.5f);
    dl->AddCircleFilled(c, d * 0.36f + hv * S(2.5f), Col(Hex(rgb)), 28);
    if (sv > 0.01f)
    {
        dl->AddCircle(c, d * 0.5f - S(1), Col(Alpha(cWhite, sv)), 32, S(2));
        dl->AddCircleFilled(c, S(3) * sv, Col(Alpha(cWhite, sv)), 12);
    }
    return clicked;
}

static void CardTitle(const char* text)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    dl->AddCircleFilled(ImVec2(p.x + S(3), p.y + g_szSmall * 0.5f + S(1)), S(3), Col(g_accent), 12);
    dl->AddText(g_fSmall, g_szSmall, ImVec2(p.x + S(14), p.y), Col(cDim), text);
    ImGui::Dummy(ImVec2(0, g_szSmall + S(4)));
}

static void InfoRow(const char* key, const char* value)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    const float w = ImGui::GetContentRegionAvail().x;
    const ImVec2 ts = g_fReg->CalcTextSizeA(g_szReg, FLT_MAX, 0.f, value);
    dl->AddText(g_fReg, g_szReg, p, Col(cDim), key);
    dl->AddText(g_fReg, g_szReg, ImVec2(p.x + w - ts.x, p.y), Col(cText), value);
    dl->AddLine(ImVec2(p.x, p.y + g_szReg + S(5)), ImVec2(p.x + w, p.y + g_szReg + S(5)), Col(Alpha(cBorder, 0.7f)));
    ImGui::Dummy(ImVec2(w, g_szReg + S(6)));
}

// Карточка: появляется каскадом (fade + подъём) после смены вкладки.
// size.y <= 0 - высота по содержимому. EndCard() возвращает реальную высоту.
static void BeginCard(const char* id, ImVec2 pos, ImVec2 size, int index)
{
    const float k = EaseOutCubic(Saturate((TabAge() - index * 0.07f) / 0.40f));
    ImGui::SetCursorPos(ImVec2(pos.x, pos.y + (1.f - k) * S(18)));
    ImGui::PushStyleVar(ImGuiStyleVar_Alpha, k);
    ImGui::PushStyleVar(ImGuiStyleVar_ChildRounding, S(12));
    ImGui::PushStyleVar(ImGuiStyleVar_ChildBorderSize, 1.f);
    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(S(18), S(16)));
    ImGui::PushStyleColor(ImGuiCol_ChildBg, Alpha(cCard, 0.86f));
    ImGui::PushStyleColor(ImGuiCol_Border, cBorder);
    int cf = NOVA_CHILD_BORDER;
    if (size.y <= 0.f) cf |= ImGuiChildFlags_AutoResizeY;
    ImGui::BeginChild(id, size, cf, ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoScrollWithMouse);
}
static float EndCard()
{
    ImGui::EndChild();
    const float h = ImGui::GetItemRectSize().y;
    ImGui::PopStyleColor(2);
    ImGui::PopStyleVar(4);
    return h;
}

// ============================================================================
//  7. ИКОНКИ, ЛОГОТИП, ЧАСТИЦЫ, УВЕДОМЛЕНИЯ
// ============================================================================
enum IconId { IconHome, IconSliders, IconPalette, IconGear, IconInfo, IconCrosshair, IconBolt, IconCube, IconMove };

static void DrawIcon(ImDrawList* dl, int icon, ImVec2 c, float r, ImU32 col)
{
    const float th = std::max(1.4f, r * 0.13f);
    switch (icon)
    {
    case IconHome:
        dl->AddLine(ImVec2(c.x - r, c.y - r * 0.05f), ImVec2(c.x, c.y - r), col, th);
        dl->AddLine(ImVec2(c.x, c.y - r), ImVec2(c.x + r, c.y - r * 0.05f), col, th);
        dl->AddRect(ImVec2(c.x - r * 0.68f, c.y - r * 0.12f), ImVec2(c.x + r * 0.68f, c.y + r * 0.9f), col, r * 0.12f, 0, th);
        break;
    case IconSliders:
        for (int i = 0; i < 3; ++i)
        {
            const float y  = c.y + (i - 1) * r * 0.62f;
            const float kx = c.x + ((i == 0) ? -0.35f : (i == 1) ? 0.4f : -0.05f) * r;
            dl->AddLine(ImVec2(c.x - r, y), ImVec2(c.x + r, y), col, th);
            dl->AddCircleFilled(ImVec2(kx, y), r * 0.24f, col, 16);
        }
        break;
    case IconPalette:
        dl->AddCircle(c, r, col, 28, th);
        dl->AddCircleFilled(ImVec2(c.x - r * 0.38f, c.y - r * 0.15f), r * 0.16f, col, 12);
        dl->AddCircleFilled(ImVec2(c.x + r * 0.05f, c.y - r * 0.45f), r * 0.16f, col, 12);
        dl->AddCircleFilled(ImVec2(c.x + r * 0.42f, c.y - r * 0.05f), r * 0.16f, col, 12);
        break;
    case IconGear:
        dl->AddCircle(c, r * 0.48f, col, 24, th);
        for (int i = 0; i < 8; ++i)
        {
            const float a = i * 0.7853982f;
            dl->AddLine(ImVec2(c.x + std::cos(a) * r * 0.72f, c.y + std::sin(a) * r * 0.72f),
                        ImVec2(c.x + std::cos(a) * r * 1.0f,  c.y + std::sin(a) * r * 1.0f), col, th * 1.5f);
        }
        break;
    case IconCrosshair:
        dl->AddCircle(c, r * 0.62f, col, 28, th);
        dl->AddLine(ImVec2(c.x, c.y - r), ImVec2(c.x, c.y - r * 0.34f), col, th);
        dl->AddLine(ImVec2(c.x, c.y + r * 0.34f), ImVec2(c.x, c.y + r), col, th);
        dl->AddLine(ImVec2(c.x - r, c.y), ImVec2(c.x - r * 0.34f, c.y), col, th);
        dl->AddLine(ImVec2(c.x + r * 0.34f, c.y), ImVec2(c.x + r, c.y), col, th);
        dl->AddCircleFilled(c, th * 0.8f, col, 10);
        break;
    case IconBolt:
    {
        const ImVec2 pts[6] = { ImVec2(c.x + r * 0.18f, c.y - r), ImVec2(c.x - r * 0.55f, c.y + r * 0.12f), ImVec2(c.x - r * 0.02f, c.y + r * 0.12f),
                                ImVec2(c.x - r * 0.20f, c.y + r), ImVec2(c.x + r * 0.58f, c.y - r * 0.18f), ImVec2(c.x + r * 0.04f, c.y - r * 0.18f) };
        dl->AddPolyline(pts, 6, col, ImDrawFlags_Closed, th);
        break;
    }
    case IconCube:
    {
        const float k = 0.866f;
        const ImVec2 v[6] = { ImVec2(c.x, c.y - r), ImVec2(c.x + k * r, c.y - r * 0.5f), ImVec2(c.x + k * r, c.y + r * 0.5f),
                              ImVec2(c.x, c.y + r), ImVec2(c.x - k * r, c.y + r * 0.5f), ImVec2(c.x - k * r, c.y - r * 0.5f) };
        dl->AddPolyline(v, 6, col, ImDrawFlags_Closed, th);
        dl->AddLine(c, v[1], col, th); dl->AddLine(c, v[3], col, th); dl->AddLine(c, v[5], col, th);
        break;
    }
    case IconMove:
    {
        const float h = r * 0.34f;
        dl->AddLine(ImVec2(c.x - r, c.y), ImVec2(c.x + r, c.y), col, th);
        dl->AddLine(ImVec2(c.x, c.y - r), ImVec2(c.x, c.y + r), col, th);
        dl->AddLine(ImVec2(c.x - h, c.y - r + h), ImVec2(c.x, c.y - r), col, th); dl->AddLine(ImVec2(c.x + h, c.y - r + h), ImVec2(c.x, c.y - r), col, th);
        dl->AddLine(ImVec2(c.x - h, c.y + r - h), ImVec2(c.x, c.y + r), col, th); dl->AddLine(ImVec2(c.x + h, c.y + r - h), ImVec2(c.x, c.y + r), col, th);
        dl->AddLine(ImVec2(c.x - r + h, c.y - h), ImVec2(c.x - r, c.y), col, th); dl->AddLine(ImVec2(c.x - r + h, c.y + h), ImVec2(c.x - r, c.y), col, th);
        dl->AddLine(ImVec2(c.x + r - h, c.y - h), ImVec2(c.x + r, c.y), col, th); dl->AddLine(ImVec2(c.x + r - h, c.y + h), ImVec2(c.x + r, c.y), col, th);
        break;
    }
    default:
        dl->AddCircle(c, r, col, 28, th);
        dl->AddCircleFilled(ImVec2(c.x, c.y - r * 0.40f), th * 0.8f, col, 10);
        dl->AddLine(ImVec2(c.x, c.y - r * 0.08f), ImVec2(c.x, c.y + r * 0.5f), col, th);
        break;
    }
}

static void DrawLogo(ImDrawList* dl, ImVec2 c, float r)
{
    const float t = (float)ImGui::GetTime();
    const float glow = 0.5f + 0.5f * std::sin(t * 2.0f);
    for (int i = 4; i >= 1; --i)
        dl->AddCircleFilled(c, r + i * r * 0.22f, Col(Alpha(g_accent, (0.030f + 0.030f * glow) * (5 - i))), 40);
    dl->AddCircleFilled(c, r, Col(g_accent), 40);
    dl->AddCircle(c, r - r * 0.18f, Col(Alpha(cWhite, 0.30f)), 40, std::max(1.f, r * 0.07f));
    const float a = t * 1.6f;
    dl->AddCircleFilled(ImVec2(c.x + std::cos(a) * (r - r * 0.18f), c.y + std::sin(a) * (r - r * 0.18f)), r * 0.10f, Col(cWhite), 10);
    const float fs = r * 1.1f;
    const ImVec2 ts = g_fBold->CalcTextSizeA(fs, FLT_MAX, 0.f, "N");
    dl->AddText(g_fBold, fs, ImVec2(c.x - ts.x * 0.5f, c.y - ts.y * 0.5f), Col(cWhite), "N");
}

struct Particle { ImVec2 p, v; float r; };
static std::vector<Particle> g_parts;

static void DrawParticles(ImDrawList* dl, ImVec2 mn, ImVec2 mx)
{
    if (!g_set.particles) return;
    if (g_parts.empty())
    {
        for (int i = 0; i < 46; ++i)
        {
            Particle q;
            q.p = ImVec2(mn.x + (rand() % 1000) / 1000.f * (mx.x - mn.x), mn.y + (rand() % 1000) / 1000.f * (mx.y - mn.y));
            const float a = (rand() % 628) / 100.f, sp = S(8) + (rand() % 100) / 100.f * S(14);
            q.v = ImVec2(std::cos(a) * sp, std::sin(a) * sp);
            q.r = S(1.2f) + (rand() % 100) / 100.f * S(1.6f);
            g_parts.push_back(q);
        }
    }
    const float dt = std::min(ImGui::GetIO().DeltaTime, 0.05f);
    const float W = mx.x - mn.x, H = mx.y - mn.y;
    for (size_t i = 0; i < g_parts.size(); ++i)
    {
        Particle& q = g_parts[i];
        q.p += q.v * dt;
        if (q.p.x < mn.x) q.p.x += W;
        if (q.p.x > mx.x) q.p.x -= W;
        if (q.p.y < mn.y) q.p.y += H;
        if (q.p.y > mx.y) q.p.y -= H;
    }
    dl->PushClipRect(mn, mx, true);
    const float maxD = S(120);
    for (size_t i = 0; i < g_parts.size(); ++i)
        for (size_t j = i + 1; j < g_parts.size(); ++j)
        {
            const ImVec2 d = g_parts[i].p - g_parts[j].p;
            const float d2 = d.x * d.x + d.y * d.y;
            if (d2 < maxD * maxD)
                dl->AddLine(g_parts[i].p, g_parts[j].p, Col(Alpha(g_accent, (1.f - std::sqrt(d2) / maxD) * 0.22f)), 1.f);
        }
    for (size_t i = 0; i < g_parts.size(); ++i)
        dl->AddCircleFilled(g_parts[i].p, g_parts[i].r, Col(Alpha(g_accent, 0.55f)), 8);
    dl->PopClipRect();
}

// Всплывающие уведомления справа снизу: выезжают, висят ~3 сек, исчезают.
static void DrawToasts(float W, float H)
{
    ImDrawList* dl = ImGui::GetForegroundDrawList();
    const double now = ImGui::GetTime();
    const float life = 3.2f, tin = 0.35f, tout = 0.35f;
    float y = H - S(18);
    for (int i = (int)g_toasts.size() - 1; i >= 0; --i)
    {
        const Toast& t = g_toasts[i];
        const float age = (float)(now - t.t0);
        if (age > life) continue;
        const float in  = EaseOutCubic(Saturate(age / tin));
        const float out = Saturate((age - (life - tout)) / tout);
        const float a   = in * (1.f - out);
        const ImVec2 ts = g_fReg->CalcTextSizeA(g_szReg, FLT_MAX, 0.f, t.text.c_str());
        const float w = ts.x + S(58), h = S(44);
        const float x = W - S(18) - w + (1.f - in) * (w + S(30)) + out * S(30);
        const ImVec2 mn(x, y - h), mx(x + w, y);
        dl->AddRectFilled(mn + ImVec2(0, S(4)), mx + ImVec2(0, S(4)), Col(ImVec4(0, 0, 0, 0.30f * a)), S(12));
        dl->AddRectFilled(mn, mx, Col(Alpha(Hex(0x1A1C2B), 0.97f * a)), S(12));
        dl->AddRect(mn, mx, Col(Alpha(cBorder, a)), S(12), 0, 1.f);
        const ImVec2 ic(mn.x + S(24), mn.y + h * 0.5f);
        dl->AddCircleFilled(ic, S(10), Col(Alpha(t.color, 0.22f * a)), 24);
        dl->AddLine(ImVec2(ic.x - S(4), ic.y), ImVec2(ic.x - S(1), ic.y + S(3)), Col(Alpha(t.color, a)), S(1.8f));
        dl->AddLine(ImVec2(ic.x - S(1), ic.y + S(3)), ImVec2(ic.x + S(4.5f), ic.y - S(3)), Col(Alpha(t.color, a)), S(1.8f));
        dl->AddText(g_fReg, g_szReg, ImVec2(mn.x + S(44), mn.y + (h - ts.y) * 0.5f), Col(Alpha(cText, a)), t.text.c_str());
        y -= h + S(10);
    }
    for (int i = (int)g_toasts.size() - 1; i >= 0; --i)
        if (now - g_toasts[i].t0 > life) g_toasts.erase(g_toasts.begin() + i);
}

// ============================================================================
//  8. ВКЛАДКИ: ОПИСАНИЕ И РАСКЛАДКА КАРТОЧЕК
//  Чтобы добавить вкладку: допишите строку в kTabs, напишите функцию PageXxx()
//  и добавьте её в switch внутри RenderUI().
// ============================================================================
struct TabDef { const char* name; const char* title; const char* sub; int icon; };

static const TabDef kTabs[] =
{
    { "Home",     "Dashboard", "Overview and quick actions",         IconHome      },
    { "Aim",      "Aim",       "Camera assist and field of view",    IconCrosshair },
    { "Trigger",  "Trigger",   "Activation timing and filters",      IconBolt      },
    { "Hitbox",   "Hitbox",    "Bounding box size and live preview", IconCube      },
    { "Movement", "Movement",  "Speed and jump tuning",              IconMove      },
    { "Theme",    "Theme",     "Accent color and animation",         IconPalette   },
    { "Settings", "Settings",  "Sound, window and configuration",    IconGear      },
};
static const int kTabCount = (int)(sizeof(kTabs) / sizeof(kTabs[0]));

static const char* const kActivation[] = { "Hold", "Toggle", "Always on" };
static const char* const kTargets[]    = { "Head", "Torso", "Closest" };
static const char* const kTrigModes[]  = { "Auto", "Hold", "Toggle" };
static const char* const kSizeModes[]  = { "Set", "Multiply", "Add" };

struct Preset { const char* name; uint32_t rgb; };
static const Preset kPresets[] =
{
    { "Violet", 0x7C5CFF }, { "Ocean", 0x38BDF8 }, { "Mint",  0x34D399 }, { "Sakura", 0xF472B6 },
    { "Amber",  0xFBBF24 }, { "Coral", 0xFB7185 }, { "Lime",  0xA3E635 }, { "Cyber",  0x22D3EE },
};

// Точка у вкладки в боковой панели, если модуль включён.
static bool TabModuleOn(int i)
{
    switch (i)
    {
    case 1: return g_set.aimEnable;
    case 2: return g_set.trgEnable;
    case 3: return g_set.hbEnable;
    case 4: return g_set.mvEnable;
    default: return false;
    }
}
static int ActiveModules() { return (int)g_set.aimEnable + (int)g_set.trgEnable + (int)g_set.hbEnable + (int)g_set.mvEnable; }

static void ResetAll()
{
    g_set = Settings();
    ApplyWindowSettings();
    g_tabTime = ImGui::GetTime();
    PushToast("Settings reset to defaults", cGreen);
    AddLog("Settings reset to defaults");
}

// Две колонки карточек (или карточка на всю ширину). Высота каждой - по содержимому.
struct Layout { float w, gap; float y[2]; int col; };
static Layout g_lay;

static void PageBegin()
{
    g_lay.gap  = S(14);
    g_lay.w    = std::floor((ImGui::GetWindowWidth() - S(10) - g_lay.gap) * 0.5f);
    g_lay.y[0] = g_lay.y[1] = S(2);
    g_lay.col  = 0;
}

static void PageEnd()
{
    ImGui::SetCursorPos(ImVec2(0, std::max(g_lay.y[0], g_lay.y[1])));
    ImGui::Dummy(ImVec2(1, S(4)));
}

// col: 0 / 1 - колонка, -1 - на всю ширину. index - порядок каскадного появления.
// h > 0 - фиксированная высота (чтобы две карточки в ряду были одинаковыми), иначе по содержимому.
static void CardBegin(int col, const char* title, int index, float h = 0.f)
{
    g_lay.col = col;
    float x, y, w;
    if (col < 0) { x = 0.f; y = std::max(g_lay.y[0], g_lay.y[1]); w = g_lay.w * 2.f + g_lay.gap; }
    else         { x = col * (g_lay.w + g_lay.gap); y = g_lay.y[col]; w = g_lay.w; }
    char id[32];
    std::snprintf(id, sizeof(id), "card_%d_%d", g_tab, index);
    BeginCard(id, ImVec2(x, y), ImVec2(w, h), index);
    if (title) CardTitle(title);
}

static void CardEnd()
{
    const float h = EndCard();
    if (g_lay.col < 0) { const float y = std::max(g_lay.y[0], g_lay.y[1]) + h + g_lay.gap; g_lay.y[0] = g_lay.y[1] = y; }
    else g_lay.y[g_lay.col] += h + g_lay.gap;
}

// Главный переключатель модуля: пишет в журнал.
static void ModuleToggle(const char* module, bool* v, const char* desc)
{
    if (Toggle("Enabled", v, desc)) AddLog(std::string(module) + (*v ? " enabled" : " disabled"));
}

// Слайдер с целыми значениями.
static bool SliderSnap(const char* label, float* v, float vmin, float vmax, const char* fmt)
{
    const bool ch = SliderFloat(label, v, vmin, vmax, fmt);
    *v = std::floor(*v + 0.5f);
    return ch;
}

// ============================================================================
//  9. СПЕЦИАЛЬНЫЕ ВИДЖЕТЫ: график, превью, индикаторы, выбор клавиши
// ============================================================================
static void FrameGraph(float w, float h)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    float mx = 8.f;
    for (int i = 0; i < kFtCount; ++i) mx = std::max(mx, g_ft[i]);
    mx = std::max(mx * 1.15f, 16.7f);
    dl->AddRectFilled(p, p + ImVec2(w, h), Col(Alpha(cFrame, 0.7f)), S(8));
    for (int g = 1; g <= 3; ++g)
    {
        const float y = p.y + h * g / 4.f;
        dl->AddLine(ImVec2(p.x, y), ImVec2(p.x + w, y), Col(Alpha(cBorder, 0.6f)), 1.f);
    }
    dl->PushClipRect(p, p + ImVec2(w, h), true);
    ImVec2 prev(0, 0);
    for (int i = 0; i < kFtCount; ++i)
    {
        const int idx = (g_ftIdx + i) % kFtCount;
        const ImVec2 cur(p.x + w * i / (float)(kFtCount - 1), p.y + h - (g_ft[idx] / mx) * (h - S(8)) - S(4));
        if (i > 0)
        {
            const ImVec2 q[4] = { prev, cur, ImVec2(cur.x, p.y + h), ImVec2(prev.x, p.y + h) };
            dl->AddConvexPolyFilled(q, 4, Col(Alpha(g_accent, 0.12f)));
            dl->AddLine(prev, cur, Col(g_accent), S(1.8f));
        }
        prev = cur;
    }
    dl->PopClipRect();
    dl->AddRect(p, p + ImVec2(w, h), Col(cBorder), S(8), 0, 1.f);
    ImGui::Dummy(ImVec2(w, h));
}

static void StatTile(ImDrawList* dl, ImVec2 mn, ImVec2 sz, const char* value, const char* label, int icon)
{
    const ImVec2 mx = mn + sz;
    dl->AddRectFilled(mn, mx, Col(Alpha(cFrame, 0.85f)), S(10));
    dl->AddRect(mn, mx, Col(cBorder), S(10), 0, 1.f);
    const ImVec2 ic(mn.x + S(28), mn.y + sz.y * 0.5f);
    dl->AddCircleFilled(ic, S(17), Col(Alpha(g_accent, 0.16f)), 28);
    DrawIcon(dl, icon, ic, S(7.5f), Col(g_accent));
    const float ty = mn.y + (sz.y - (g_szBold + g_szSmall + S(1))) * 0.5f;
    dl->AddText(g_fBold, g_szBold, ImVec2(mn.x + S(56), ty), Col(cText), value);
    dl->AddText(g_fSmall, g_szSmall, ImVec2(mn.x + S(56), ty + g_szBold + S(1)), Col(cDim), label);
}

// Превью зоны: окружность меняет радиус вслед за слайдером.
static void FovPreview(float w, float h, float radius, bool circle)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    const ImVec2 mn = p, mx = p + ImVec2(w, h), c = p + ImVec2(w * 0.5f, h * 0.5f);
    const ImGuiID id = ImGui::GetID("fovprev");
    const float shown = Anim(id, 0, radius, 14.f);
    const float cva   = Anim(id, 1, circle ? 1.f : 0.f, 12.f);
    dl->AddRectFilled(mn, mx, Col(Alpha(cFrame, 0.7f)), S(10));
    dl->PushClipRect(mn, mx, true);
    for (float gx = S(20); gx < w; gx += S(20)) dl->AddLine(ImVec2(p.x + gx, p.y), ImVec2(p.x + gx, p.y + h), Col(Alpha(cWhite, 0.035f)), 1.f);
    for (float gy = S(20); gy < h; gy += S(20)) dl->AddLine(ImVec2(p.x, p.y + gy), ImVec2(p.x + w, p.y + gy), Col(Alpha(cWhite, 0.035f)), 1.f);
    const float rr = std::sqrt(shown / 400.f) * (h * 0.5f - S(5));
    if (cva > 0.01f)
    {
        dl->AddCircleFilled(c, rr, Col(Alpha(g_accent, 0.07f * cva)), 64);
        dl->AddCircle(c, rr, Col(Alpha(g_accent, 0.9f * cva)), 64, S(1.6f));
    }
    const ImU32 cr = Col(Alpha(cText, 0.8f));
    dl->AddLine(ImVec2(c.x - S(9), c.y), ImVec2(c.x - S(3), c.y), cr, 1.f);
    dl->AddLine(ImVec2(c.x + S(3), c.y), ImVec2(c.x + S(9), c.y), cr, 1.f);
    dl->AddLine(ImVec2(c.x, c.y - S(9)), ImVec2(c.x, c.y - S(3)), cr, 1.f);
    dl->AddLine(ImVec2(c.x, c.y + S(3)), ImVec2(c.x, c.y + S(9)), cr, 1.f);
    dl->PopClipRect();
    dl->AddRect(mn, mx, Col(cBorder), S(10), 0, 1.f);
    ImGui::Dummy(ImVec2(w, h));
}

// Бегущая точка по дорожке: показывает задержку и количество "вспышек" серии.
static void PulsePreview(float w, float h, float delayMs, int burst)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    dl->AddRectFilled(p, p + ImVec2(w, h), Col(Alpha(cFrame, 0.7f)), S(10));
    dl->AddRect(p, p + ImVec2(w, h), Col(cBorder), S(10), 0, 1.f);
    const float x0 = p.x + S(16), x1 = p.x + w - S(16), y = p.y + h * 0.5f;
    const float T  = 2.4f;
    const float ph = std::fmod((float)ImGui::GetTime() * g_set.animSpeed, T) / T;
    const float delayFrac = Saturate(delayMs / 300.f) * 0.45f;
    const float startX = Lerp(x0, x1, delayFrac);
    dl->AddLine(ImVec2(x0, y), ImVec2(x1, y), Col(cTrack), S(3));
    dl->AddRectFilled(ImVec2(x0, y - S(6)), ImVec2(startX, y + S(6)), Col(Alpha(g_accent, 0.18f)), S(6));
    for (int i = 0; i < burst; ++i)
    {
        const float f  = delayFrac + (0.94f - delayFrac) * ((i + 1.f) / (burst + 1.f));
        const float sx = Lerp(x0, x1, f);
        const float glow = ph > f ? Saturate(1.f - (ph - f) * 5.f) : 0.f;
        dl->AddCircleFilled(ImVec2(sx, y), S(10) * glow, Col(Alpha(g_accent, 0.25f * glow)), 24);
        dl->AddCircleFilled(ImVec2(sx, y), S(4.5f), Col(ph > f ? g_accent : cTrack), 16);
    }
    const float px = Lerp(x0, x1, ph);
    dl->AddLine(ImVec2(px, y - S(10)), ImVec2(px, y + S(10)), Col(Alpha(cWhite, 0.8f)), S(1.5f));
    ImGui::Dummy(ImVec2(w, h));
}

// ---- мини-3D: вращающаяся каркасная фигурка и рамка с выбранными размерами ----
struct Proj
{
    ImVec2 c; float scale, cy_, sy_, cp, sp;
    ImVec2 operator()(float x, float y, float z) const
    {
        const float rx = x * cy_ + z * sy_;
        const float rz = -x * sy_ + z * cy_;
        const float ry = y * cp - rz * sp;
        return ImVec2(c.x + rx * scale, c.y - ry * scale);
    }
};

static void WireBox(ImDrawList* dl, const Proj& P, float cx, float cy, float cz, float sx, float sy, float sz, ImU32 col, float th)
{
    const float x0 = cx - sx * 0.5f, x1 = cx + sx * 0.5f, y0 = cy - sy * 0.5f, y1 = cy + sy * 0.5f, z0 = cz - sz * 0.5f, z1 = cz + sz * 0.5f;
    const ImVec2 v[8] = { P(x0, y0, z0), P(x1, y0, z0), P(x1, y1, z0), P(x0, y1, z0), P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1) };
    static const int e[12][2] = { {0,1},{1,2},{2,3},{3,0},{4,5},{5,6},{6,7},{7,4},{0,4},{1,5},{2,6},{3,7} };
    for (int i = 0; i < 12; ++i) dl->AddLine(v[e[i][0]], v[e[i][1]], col, th);
}

static void FillQuad(ImDrawList* dl, ImVec2 a, ImVec2 b, ImVec2 c, ImVec2 d, ImU32 col)
{
    const float area = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y);   // нужен порядок по часовой стрелке
    if (area < 0.f) dl->AddQuadFilled(a, d, c, b, col); else dl->AddQuadFilled(a, b, c, d, col);
}

static void HitboxPreview(float w, float h, float tx, float ty, float tz, bool showBox, float opacity)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    const ImGuiID id = ImGui::GetID("hbprev");
    const float sx = Anim(id, 0, tx, 12.f), sy = Anim(id, 1, ty, 12.f), sz = Anim(id, 2, tz, 12.f);
    const float vis = Anim(id, 3, showBox ? 1.f : 0.f, 12.f);

    dl->AddRectFilled(p, p + ImVec2(w, h), Col(Alpha(cFrame, 0.7f)), S(10));
    dl->PushClipRect(p, p + ImVec2(w, h), true);

    const float t = (float)ImGui::GetTime() * g_set.animSpeed;
    const float yaw = t * 0.55f, pitch = -0.42f;
    Proj P;
    P.c = ImVec2(p.x + w * 0.5f, p.y + h * 0.52f);
    P.cy_ = std::cos(yaw); P.sy_ = std::sin(yaw); P.cp = std::cos(pitch); P.sp = std::sin(pitch);
    const float ext = std::max(std::max(sx, sy), std::max(sz, 6.f));
    P.scale = std::min(w, h) / (ext * 1.75f);

    const float g = std::ceil(ext * 0.9f);                       // сетка "пола"
    for (int i = -4; i <= 4; ++i)
    {
        const float k = g * i / 4.f;
        dl->AddLine(P(k, -2.5f, -g), P(k, -2.5f, g), Col(Alpha(cWhite, 0.05f)), 1.f);
        dl->AddLine(P(-g, -2.5f, k), P(g, -2.5f, k), Col(Alpha(cWhite, 0.05f)), 1.f);
    }
    const ImU32 dc = Col(Alpha(cDim, 0.85f));                    // фигурка
    WireBox(dl, P,  0.0f,  2.0f, 0, 1.2f, 1.0f, 1.2f, dc, 1.2f);
    WireBox(dl, P,  0.0f,  0.5f, 0, 2.0f, 2.0f, 1.0f, dc, 1.2f);
    WireBox(dl, P, -1.5f,  0.5f, 0, 1.0f, 2.0f, 1.0f, dc, 1.2f);
    WireBox(dl, P,  1.5f,  0.5f, 0, 1.0f, 2.0f, 1.0f, dc, 1.2f);
    WireBox(dl, P, -0.5f, -1.5f, 0, 1.0f, 2.0f, 1.0f, dc, 1.2f);
    WireBox(dl, P,  0.5f, -1.5f, 0, 1.0f, 2.0f, 1.0f, dc, 1.2f);

    if (vis > 0.01f)                                             // рамка с выбранными размерами
    {
        const float x0 = -sx * 0.5f, x1 = sx * 0.5f, y0 = -sy * 0.5f, y1 = sy * 0.5f, z0 = -sz * 0.5f, z1 = sz * 0.5f;
        const ImVec2 v[8] = { P(x0, y0, z0), P(x1, y0, z0), P(x1, y1, z0), P(x0, y1, z0), P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1) };
        const ImU32 fc = Col(Alpha(g_accent, 0.07f * vis * (opacity / 50.f)));
        FillQuad(dl, v[0], v[1], v[2], v[3], fc); FillQuad(dl, v[4], v[5], v[6], v[7], fc);
        FillQuad(dl, v[0], v[3], v[7], v[4], fc); FillQuad(dl, v[1], v[2], v[6], v[5], fc);
        FillQuad(dl, v[0], v[1], v[5], v[4], fc); FillQuad(dl, v[3], v[2], v[6], v[7], fc);
        WireBox(dl, P, 0, 0, 0, sx, sy, sz, Col(Alpha(g_accent, 0.25f * vis)), S(4.f));
        WireBox(dl, P, 0, 0, 0, sx, sy, sz, Col(Alpha(g_accent, vis)), S(1.6f));
    }
    dl->PopClipRect();
    dl->AddRect(p, p + ImVec2(w, h), Col(cBorder), S(10), 0, 1.f);
    ImGui::Dummy(ImVec2(w, h));
}

// Полукруглый индикатор со стрелкой.
static void Gauge(float value, float vmin, float vmax, const char* unit, float h)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImVec2 p = ImGui::GetCursorScreenPos();
    const float w = ImGui::GetContentRegionAvail().x;
    const ImGuiID id = ImGui::GetID("gauge");
    const float t = Anim(id, 0, Saturate((value - vmin) / (vmax - vmin)), 10.f);
    const float PI = 3.14159265f;
    const ImVec2 c(p.x + w * 0.5f, p.y + h - S(14));
    const float r = std::min(w * 0.5f - S(12), h - S(26));

    dl->PathArcTo(c, r, PI, 2.f * PI, 48);
    dl->PathStroke(Col(cTrack), 0, S(9));
    if (t > 0.002f)
    {
        dl->PathArcTo(c, r, PI, PI + PI * t, 48);
        dl->PathStroke(Col(g_accent), 0, S(9));
    }
    for (int i = 0; i <= 10; ++i)
    {
        const float a = PI + PI * i / 10.f, ca = std::cos(a), sa = std::sin(a);
        dl->AddLine(ImVec2(c.x + ca * (r - S(18)), c.y + sa * (r - S(18))), ImVec2(c.x + ca * (r - S(12)), c.y + sa * (r - S(12))),
                    Col(Alpha(cDim, 0.6f)), 1.f);
    }
    const float a = PI + PI * t;
    dl->AddLine(c, ImVec2(c.x + std::cos(a) * (r - S(22)), c.y + std::sin(a) * (r - S(22))), Col(cWhite), S(2.2f));
    dl->AddCircleFilled(c, S(6), Col(cWhite), 20);
    dl->AddCircleFilled(c, S(2.5f), Col(g_accent), 12);

    char val[24];
    std::snprintf(val, sizeof(val), "%.0f", value);
    const ImVec2 vs = g_fBold->CalcTextSizeA(g_szBold, FLT_MAX, 0.f, val);
    const ImVec2 us = g_fSmall->CalcTextSizeA(g_szSmall, FLT_MAX, 0.f, unit);
    dl->AddText(g_fBold, g_szBold, ImVec2(c.x - vs.x * 0.5f, c.y - r * 0.52f - vs.y * 0.5f), Col(cText), val);
    dl->AddText(g_fSmall, g_szSmall, ImVec2(c.x - us.x * 0.5f, c.y - r * 0.52f + vs.y * 0.5f + S(1)), Col(cDim), unit);
    ImGui::Dummy(ImVec2(w, h));
}

// ---- выбор клавиши: клик -> нажмите любую клавишу (Esc - отмена, Backspace - очистить) ----
static void VkName(int vk, char* out, int n)
{
    switch (vk)
    {
    case 0:           std::snprintf(out, n, "None");    return;
    case VK_LBUTTON:  std::snprintf(out, n, "Mouse 1"); return;
    case VK_RBUTTON:  std::snprintf(out, n, "Mouse 2"); return;
    case VK_MBUTTON:  std::snprintf(out, n, "Mouse 3"); return;
    case VK_XBUTTON1: std::snprintf(out, n, "Mouse 4"); return;
    case VK_XBUTTON2: std::snprintf(out, n, "Mouse 5"); return;
    default: break;
    }
    LONG lp = (LONG)(MapVirtualKeyA((UINT)vk, MAPVK_VK_TO_VSC) << 16);
    switch (vk)
    {
    case VK_LEFT: case VK_RIGHT: case VK_UP: case VK_DOWN: case VK_PRIOR: case VK_NEXT: case VK_END: case VK_HOME:
    case VK_INSERT: case VK_DELETE: case VK_DIVIDE: case VK_NUMLOCK: case VK_RCONTROL: case VK_RMENU:
        lp |= (1 << 24); break;
    default: break;
    }
    if (GetKeyNameTextA(lp, out, n) <= 0) std::snprintf(out, n, "Key 0x%02X", vk);
}

static bool KeyBind(const char* label, int* vk)
{
    static ImGuiID listening = 0;
    static double  startT = 0.0;
    ImDrawList* dl = ImGui::GetWindowDrawList();
    const ImGuiID id = ImGui::GetID(label);
    const float w = ImGui::GetContentRegionAvail().x, h = S(34);
    const ImVec2 p = ImGui::GetCursorScreenPos();

    ImGui::InvisibleButton(label, ImVec2(w, h));
    const bool hovered = Hov();
    if (ImGui::IsItemClicked()) { listening = (listening == id) ? 0 : id; startT = ImGui::GetTime(); sfx::Play(sfx::Click); }
    else if (listening == id && ImGui::IsMouseClicked(0) && !hovered) listening = 0;

    bool changed = false;
    if (listening == id && ImGui::GetTime() - startT > 0.15 && GetForegroundWindow() == g_hwnd)
    {
        for (int k = 2; k < 255; ++k)
        {
            if (!(GetAsyncKeyState(k) & 0x8000)) continue;
            if (k == VK_ESCAPE) { listening = 0; break; }
            *vk = (k == VK_BACK || k == VK_DELETE) ? 0 : k;
            listening = 0; changed = true; sfx::Play(sfx::Success);
            break;
        }
    }

    const float on    = Anim(id, 0, listening == id ? 1.f : 0.f, 14.f);
    const float hv    = Anim(id, 1, hovered ? 1.f : 0.f, 14.f);
    const float pulse = 0.5f + 0.5f * std::sin((float)ImGui::GetTime() * 6.f);
    dl->AddText(g_fReg, g_szReg, ImVec2(p.x, p.y + (h - g_szReg) * 0.5f), Col(cText), label);

    const ImVec2 bs(S(128), S(28));
    const ImVec2 bmn(p.x + w - bs.x, p.y + (h - bs.y) * 0.5f), bmx = bmn + bs;
    dl->AddRectFilled(bmn, bmx, Col(Mix(Mix(cFrame, Hex(0x292C42), hv), Mix(cFrame, g_accent, 0.25f), on)), S(8));
    dl->AddRect(bmn, bmx, Col(Mix(Mix(cBorder, g_accent, hv * 0.5f), g_accent, on * (0.6f + 0.4f * pulse))), S(8), 0, 1.f);
    char name[40];
    if (listening == id) std::snprintf(name, sizeof(name), "Press a key...");
    else VkName(*vk, name, sizeof(name));
    const ImVec2 ts = g_fReg->CalcTextSizeA(g_szReg, FLT_MAX, 0.f, name);
    dl->AddText(g_fReg, g_szReg, ImVec2(std::floor(bmn.x + (bs.x - ts.x) * 0.5f), std::floor(bmn.y + (bs.y - ts.y) * 0.5f)),
                Col(Mix(cText, cWhite, on)), name);
    return changed;
}

// Кнопки управления окном в шапке (0 - свернуть, 1 - закрыть).
static bool WinButton(const char* id, ImVec2 mn, float d, int kind)
{
    ImDrawList* dl = ImGui::GetWindowDrawList();
    ImGui::SetCursorScreenPos(mn);
    ImGui::InvisibleButton(id, ImVec2(d, d));
    const bool hovered = Hov();
    const bool clicked = ImGui::IsItemClicked();
    const float hv = Anim(ImGui::GetID(id), 0, hovered ? 1.f : 0.f, 16.f);
    dl->AddRectFilled(mn, mn + ImVec2(d, d), Col(kind == 1 ? Alpha(cRed, 0.9f * hv) : Alpha(cWhite, 0.08f * hv)), S(8));
    const ImVec2 c = mn + ImVec2(d * 0.5f, d * 0.5f);
    const ImU32 col = Col(Mix(cDim, cWhite, hv));
    if (kind == 0) dl->AddLine(ImVec2(c.x - S(5), c.y), ImVec2(c.x + S(5), c.y), col, S(1.6f));
    else
    {
        dl->AddLine(c + ImVec2(-S(4.5f), -S(4.5f)), c + ImVec2(S(4.5f), S(4.5f)), col, S(1.6f));
        dl->AddLine(c + ImVec2(-S(4.5f), S(4.5f)), c + ImVec2(S(4.5f), -S(4.5f)), col, S(1.6f));
    }
    return clicked;
}

// ============================================================================
//  10. СТРАНИЦЫ ВКЛАДОК (виджеты привязаны к g_set, игровой логики нет)
// ============================================================================
static void PageHome()
{
    PageBegin();

    CardBegin(-1, nullptr, 0);
    {
        ImDrawList* dl = ImGui::GetWindowDrawList();
        const ImVec2 p = ImGui::GetCursorScreenPos();
        const float w = ImGui::GetContentRegionAvail().x;
        for (int i = 0; i < 4; ++i)
            dl->AddCircleFilled(ImVec2(p.x + w - S(56), p.y + S(36)), S(26) + i * S(16), Col(Alpha(g_accent, 0.035f)), 48);
        dl->AddText(g_fHuge, g_szHuge, p, Col(cText), "Welcome back");
        dl->AddText(g_fReg, g_szReg, ImVec2(p.x, p.y + g_szHuge + S(3)), Col(cDim), "Pick a module on the left, or tweak the look in Theme.");

        const float ty = p.y + g_szHuge + g_szReg + S(22), gap = S(10), th = S(56);
        const float tw = std::floor((w - gap * 2.f) / 3.f);
        char a[32], b[32], c[32];
        const float am = Anim(ImGui::GetID("am"), 0, (float)ActiveModules(), 10.f);
        std::snprintf(a, sizeof(a), "%d / 4", (int)(am + 0.5f));
        const int secs = (int)ImGui::GetTime();
        if (secs >= 3600) std::snprintf(b, sizeof(b), "%d:%02d:%02d", secs / 3600, (secs / 60) % 60, secs % 60);
        else              std::snprintf(b, sizeof(b), "%02d:%02d", secs / 60, secs % 60);
        std::snprintf(c, sizeof(c), "%d FPS", (int)(g_fps + 0.5f));
        StatTile(dl, ImVec2(p.x, ty),                   ImVec2(tw, th), a, "Active modules", IconBolt);
        StatTile(dl, ImVec2(p.x + tw + gap, ty),        ImVec2(tw, th), b, "Session time",   IconInfo);
        StatTile(dl, ImVec2(p.x + (tw + gap) * 2, ty),  ImVec2(tw, th), c, "Frame rate",     IconSliders);
        ImGui::Dummy(ImVec2(w, (ty - p.y) + th));
    }
    CardEnd();

    CardBegin(0, "PERFORMANCE", 1, S(196));
    {
        FrameGraph(ImGui::GetContentRegionAvail().x, S(72));
        float sum = 0.f, peak = 0.f; int n = 0;
        for (int i = 0; i < kFtCount; ++i) if (g_ft[i] > 0.f) { sum += g_ft[i]; peak = std::max(peak, g_ft[i]); ++n; }
        char a[24], b[24];
        std::snprintf(a, sizeof(a), "%.1f ms", n ? sum / n : 0.f);
        std::snprintf(b, sizeof(b), "%.1f ms", peak);
        InfoRow("Average frame", a);
        InfoRow("Peak frame", b);
    }
    CardEnd();

    CardBegin(1, "QUICK ACTIONS", 2, S(196));
    {
        if (Button("Play test sound", ImVec2(0, 0), BtnPrimary))
        {
            if (g_set.sounds) { sfx::Play(sfx::Success); AddLog("Test sound played"); }
            else PushToast("Interface sounds are off", cDim);
        }
        if (Button("Show notification")) { PushToast("Hello from NOVA", g_accent); AddLog("Notification shown"); }
        if (ConfirmButton("Reset all settings", "Click again to confirm", ImVec2(0, S(38)))) ResetAll();
    }
    CardEnd();

    CardBegin(-1, "ACTIVITY", 3);
    {
        ImGui::PushStyleVar(ImGuiStyleVar_ItemSpacing, ImVec2(S(10), S(5)));
        if (g_log.empty()) ImGui::TextDisabled("Nothing yet - toggle something!");
        for (int i = (int)g_log.size() - 1, n = 0; i >= 0 && n < 3; --i, ++n)
        {
            ImGui::PushStyleColor(ImGuiCol_Text, n == 0 ? cText : cDim);
            ImGui::TextUnformatted(g_log[i].c_str());
            ImGui::PopStyleColor();
        }
        ImGui::PopStyleVar();
    }
    CardEnd();
    PageEnd();
}

static void PageAim()
{
    PageBegin();
    CardBegin(0, "CAMLOCK", 0);
    {
        ModuleToggle("Aim", &g_set.aimEnable, "Master switch for this module");
        ComboBox("Activation", &g_set.aimMode, kActivation, 3);
        KeyBind("Key", &g_set.aimKey);
        ComboBox("Target", &g_set.aimPart, kTargets, 3);
        SliderFloat("Smoothness", &g_set.aimSmooth, 1.f, 100.f, "%.0f%%");
    }
    CardEnd();
    CardBegin(1, "FIELD OF VIEW", 1);
    {
        Toggle("Show circle", &g_set.aimCircle);
        SliderFloat("Radius", &g_set.aimFov, 20.f, 400.f, "%.0f px");
        FovPreview(ImGui::GetContentRegionAvail().x, S(116), g_set.aimFov, g_set.aimCircle);
    }
    CardEnd();
    CardBegin(1, "PREDICTION", 2);
    {
        Toggle("Enabled", &g_set.aimPredict);
        SliderFloat("Amount", &g_set.aimPredictAmt, 0.f, 1.f, "%.2f");
    }
    CardEnd();
    PageEnd();
}

static void PageTrigger()
{
    PageBegin();
    CardBegin(0, "TRIGGER", 0);
    {
        ModuleToggle("Trigger", &g_set.trgEnable, "Master switch for this module");
        ComboBox("Mode", &g_set.trgMode, kTrigModes, 3);
        KeyBind("Key", &g_set.trgKey);
        SliderFloat("Delay", &g_set.trgDelay, 0.f, 300.f, "%.0f ms");
        SliderSnap("Burst", &g_set.trgBurst, 1.f, 5.f, "%.0f");
    }
    CardEnd();
    CardBegin(1, "TIMING", 1);
    {
        PulsePreview(ImGui::GetContentRegionAvail().x, S(86), g_set.trgDelay, (int)g_set.trgBurst);
    }
    CardEnd();
    CardBegin(1, "FILTERS", 2);
    {
        Toggle("Ignore friends", &g_set.trgFriends);
        Toggle("Ignore downed", &g_set.trgDowned);
        Toggle("Visibility check", &g_set.trgVisible);
    }
    CardEnd();
    PageEnd();
}

static void PageHitbox()
{
    PageBegin();
    CardBegin(0, "PREVIEW", 0);
    {
        HitboxPreview(ImGui::GetContentRegionAvail().x, S(250), g_set.hbX, g_set.hbY, g_set.hbZ, g_set.hbShow, g_set.hbOpacity);
        char a[48], b[48];
        std::snprintf(a, sizeof(a), "%.0f x %.0f x %.0f", g_set.hbX, g_set.hbY, g_set.hbZ);
        std::snprintf(b, sizeof(b), "%.0f studs^3", g_set.hbX * g_set.hbY * g_set.hbZ);
        InfoRow("Size", a);
        InfoRow("Volume", b);
    }
    CardEnd();
    CardBegin(1, "DIMENSIONS", 1);
    {
        ModuleToggle("Hitbox", &g_set.hbEnable, "Master switch for this module");
        SliderSnap("Size X", &g_set.hbX, 1.f, 20.f, "%.0f studs");
        SliderSnap("Size Y", &g_set.hbY, 1.f, 20.f, "%.0f studs");
        SliderSnap("Size Z", &g_set.hbZ, 1.f, 20.f, "%.0f studs");
        ComboBox("Mode", &g_set.hbMode, kSizeModes, 3);
        Toggle("Show box", &g_set.hbShow);
        SliderFloat("Box opacity", &g_set.hbOpacity, 0.f, 100.f, "%.0f%%");
    }
    CardEnd();
    PageEnd();
}

static void PageMovement()
{
    PageBegin();
    CardBegin(0, "SPEED", 0);
    {
        ModuleToggle("Speed", &g_set.mvEnable, "Master switch for this module");
        Gauge(g_set.mvSpeed, 16.f, 150.f, "studs / s", S(124));
        SliderSnap("Walk speed", &g_set.mvSpeed, 16.f, 150.f, "%.0f");
    }
    CardEnd();
    CardBegin(1, "JUMP", 1);
    {
        Toggle("Enabled", &g_set.mvJump);
        SliderSnap("Power", &g_set.mvJumpPower, 50.f, 200.f, "%.0f");
    }
    CardEnd();
    PageEnd();
}

static void PageTheme()
{
    PageBegin();
    CardBegin(0, "ACCENT COLOR", 0);
    {
        for (int i = 0; i < 8; ++i)
        {
            if (i % 4 != 0) ImGui::SameLine();
            char sid[16];
            std::snprintf(sid, sizeof(sid), "sw%d", i);
            if (Swatch(sid, kPresets[i].rgb, kPresets[i].name, g_set.accentRGB == kPresets[i].rgb, 40.f))
            {
                g_set.accentRGB = kPresets[i].rgb;
                sfx::Play(sfx::Tab);
                AddLog(std::string("Accent: ") + kPresets[i].name);
            }
        }
        if (Button("Custom color...", ImVec2(0, S(36)), BtnSecondary, "customcolor")) ImGui::OpenPopup("custompick");
        if (ImGui::BeginPopup("custompick"))
        {
            const ImVec4 cur = Hex(g_set.accentRGB);
            float col[3] = { cur.x, cur.y, cur.z };
            if (ImGui::ColorPicker3("##accentpick", col, ImGuiColorEditFlags_NoSidePreview | ImGuiColorEditFlags_NoSmallPreview))
                g_set.accentRGB = PackRGB(ImVec4(col[0], col[1], col[2], 1.f));
            ImGui::EndPopup();
        }
    }
    CardEnd();
    CardBegin(1, "APPEARANCE", 1);
    {
        SliderFloat("Animation speed", &g_set.animSpeed, 0.5f, 2.f, "%.1fx");
        Toggle("Background particles", &g_set.particles);
        SliderFloat("Window opacity", &g_set.opacity, 40.f, 100.f, "%.0f%%");
    }
    CardEnd();
    CardBegin(1, "LIVE PREVIEW", 2);
    {
        static bool pvToggle = true;
        static float pvSlider = 60.f;
        Toggle("Sample toggle", &pvToggle);
        SliderFloat("Sample slider", &pvSlider, 0.f, 100.f, "%.0f");
        Button("Primary button", ImVec2(0, 0), BtnPrimary, "pvbtn");
    }
    CardEnd();
    PageEnd();
}

static void PageSettings()
{
    PageBegin();
    CardBegin(0, "SOUND", 0);
    {
        Toggle("Interface sounds", &g_set.sounds);
        Toggle("Hover ticks", &g_set.hoverSounds);
        SliderFloat("Volume", &g_set.volume, 0.f, 100.f, "%.0f%%");
    }
    CardEnd();
    CardBegin(0, "WINDOW", 1);
    {
        if (Toggle("Always on top", &g_set.alwaysOnTop)) ApplyWindowSettings();
        Toggle("Auto-save on exit", &g_set.autoSave);
        InputField("Profile name", g_set.profile, sizeof(g_set.profile));
    }
    CardEnd();
    CardBegin(1, "CONFIGURATION", 2);
    {
        if (Button("Save config", ImVec2(0, 0), BtnPrimary))
        {
            SaveConfig();
            PushToast("Config saved", cGreen);
            AddLog("Config saved to nova.ini");
        }
        if (Button("Load config"))
        {
            if (LoadConfig()) { PushToast("Config loaded", cGreen); AddLog("Config loaded"); }
            else PushToast("No config file yet", cDim);
        }
        if (ConfirmButton("Reset to defaults", "Click again to confirm", ImVec2(0, S(38)))) ResetAll();
    }
    CardEnd();
    CardBegin(1, "ABOUT", 3);
    {
        char win[32];
        std::snprintf(win, sizeof(win), "%d x %d", (int)ImGui::GetIO().DisplaySize.x, (int)ImGui::GetIO().DisplaySize.y);
        InfoRow("Version", kVersion);
        InfoRow("Renderer", "DirectX 11");
        InfoRow("Dear ImGui", IMGUI_VERSION);
        InfoRow("Window", win);
        InfoRow("Config file", "nova.ini");
    }
    CardEnd();
    PageEnd();
}

// ============================================================================
//  11. ГЛАВНОЕ ОКНО: фон, боковая панель, шапка, страница
// ============================================================================
static RECT g_dragRects[2];     // области шапки, за которые можно тащить окно
static RECT g_noDrag[2];        // кнопки в шапке - из них тащить нельзя

static void SetRectF(RECT& r, float l, float t, float rr, float b)
{
    r.left = (LONG)l; r.top = (LONG)t; r.right = (LONG)rr; r.bottom = (LONG)b;
}

static void RenderUI()
{
    const ImGuiIO& io = ImGui::GetIO();
    const float W = io.DisplaySize.x, H = io.DisplaySize.y;
    const float sbW = S(196), hdrH = S(66);

    ImGui::SetNextWindowPos(ImVec2(0, 0));
    ImGui::SetNextWindowSize(ImVec2(W, H));
    ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(0, 0));
    ImGui::PushStyleVar(ImGuiStyleVar_WindowBorderSize, 0.f);
    ImGui::Begin("##nova", nullptr, ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings |
                 ImGuiWindowFlags_NoBackground | ImGuiWindowFlags_NoBringToFrontOnFocus | ImGuiWindowFlags_NoScrollWithMouse);
    ImGui::PopStyleVar(2);
    ImDrawList* dl = ImGui::GetWindowDrawList();

    // ---------- фон ----------
    dl->AddRectFilled(ImVec2(0, 0), ImVec2(W, H), Col(cBg));
    for (int i = 0; i < 6; ++i)
        dl->AddCircleFilled(ImVec2(W - S(40), -S(30)), S(110) + i * S(36), Col(Alpha(g_accent, 0.017f)), 64);
    dl->AddRectFilled(ImVec2(0, 0), ImVec2(sbW, H), Col(cSidebar));
    dl->AddLine(ImVec2(sbW, 0), ImVec2(sbW, H), Col(cBorder), 1.f);
    DrawParticles(dl, ImVec2(sbW + 1, hdrH), ImVec2(W, H));

    // ---------- боковая панель ----------
    DrawLogo(dl, ImVec2(S(40), S(40)), S(17));
    dl->AddText(g_fBold, g_szBold, ImVec2(S(68), S(26)), Col(cText), kAppName);
    dl->AddText(g_fSmall, g_szSmall, ImVec2(S(68), S(26) + g_szBold), Col(cDim), (std::string("v") + kVersion).c_str());

    const float tabY0 = S(96), tabH = S(40), tabGap = S(6), tabW = sbW - S(24);
    const float pillY = Anim(ImGui::GetID("pill"), 0, tabY0 + g_tab * (tabH + tabGap), 14.f);
    dl->AddRectFilled(ImVec2(S(12), pillY), ImVec2(S(12) + tabW, pillY + tabH), Col(Alpha(g_accent, 0.15f)), S(10));
    dl->AddRect(ImVec2(S(12), pillY), ImVec2(S(12) + tabW, pillY + tabH), Col(Alpha(g_accent, 0.30f)), S(10), 0, 1.f);
    dl->AddRectFilled(ImVec2(S(12), pillY + tabH * 0.5f - S(9)), ImVec2(S(12) + S(3.5f), pillY + tabH * 0.5f + S(9)), Col(g_accent), S(2));

    static int hoverTab = -1;
    for (int i = 0; i < kTabCount; ++i)
    {
        const ImVec2 mn(S(12), tabY0 + i * (tabH + tabGap));
        char id[16];
        std::snprintf(id, sizeof(id), "tab%d", i);
        ImGui::SetCursorScreenPos(mn);
        ImGui::InvisibleButton(id, ImVec2(tabW, tabH));
        const bool hovered = Hov();
        const ImGuiID gid = ImGui::GetID(id);
        const float hv  = Anim(gid, 0, hovered ? 1.f : 0.f, 16.f);
        const float sel = Anim(gid, 1, g_tab == i ? 1.f : 0.f, 14.f);
        if (ImGui::IsItemClicked() && g_tab != i) { g_tab = i; g_tabTime = ImGui::GetTime(); sfx::Play(sfx::Tab); }
        if (hovered && hoverTab != i) { hoverTab = i; if (g_set.hoverSounds) sfx::Play(sfx::Hover); }
        if (!hovered && hoverTab == i) hoverTab = -1;

        dl->AddRectFilled(mn, mn + ImVec2(tabW, tabH), Col(Alpha(cWhite, 0.04f * hv * (1.f - sel))), S(10));
        const ImVec4 icol = Mix(Mix(cDim, cText, hv), Mix(g_accent, cWhite, 0.25f), sel);
        DrawIcon(dl, kTabs[i].icon, ImVec2(mn.x + S(26), mn.y + tabH * 0.5f), S(8.5f), Col(icol));
        dl->AddText(g_fReg, g_szReg, ImVec2(mn.x + S(48) + sel * S(2), mn.y + (tabH - g_szReg) * 0.5f - S(1)),
                    Col(Mix(Mix(cDim, cText, hv), cWhite, sel)), kTabs[i].name);
        if (TabModuleOn(i))
        {
            const ImVec2 dc(mn.x + tabW - S(16), mn.y + tabH * 0.5f);
            const float pulse = 0.5f + 0.5f * std::sin((float)ImGui::GetTime() * 3.f + i);
            dl->AddCircleFilled(dc, S(6), Col(Alpha(cGreen, 0.12f + 0.12f * pulse)), 16);
            dl->AddCircleFilled(dc, S(3.2f), Col(cGreen), 12);
        }
    }

    {   // карточка состояния внизу панели
        const ImVec2 fmn(S(12), H - S(60)), fmx(sbW - S(12), H - S(14));
        dl->AddRectFilled(fmn, fmx, Col(Alpha(cCard, 0.9f)), S(10));
        dl->AddRect(fmn, fmx, Col(cBorder), S(10), 0, 1.f);
        const ImVec2 dc(fmn.x + S(20), (fmn.y + fmx.y) * 0.5f);
        const float pulse = 0.5f + 0.5f * std::sin((float)ImGui::GetTime() * 2.5f);
        dl->AddCircleFilled(dc, S(7), Col(Alpha(cGreen, 0.12f + 0.16f * pulse)), 16);
        dl->AddCircleFilled(dc, S(3.6f), Col(cGreen), 12);
        char fps[24];
        std::snprintf(fps, sizeof(fps), "%d FPS", (int)(g_fps + 0.5f));
        dl->AddText(g_fReg, g_szReg, ImVec2(fmn.x + S(38), fmn.y + S(6)), Col(cText), "Ready");
        dl->AddText(g_fSmall, g_szSmall, ImVec2(fmn.x + S(38), fmn.y + S(6) + g_szReg), Col(cDim), fps);
    }

    // ---------- шапка ----------
    const float hk = EaseOutCubic(Saturate(TabAge() / 0.35f));
    const float hx = sbW + S(24) + (1.f - hk) * S(12);
    dl->AddText(g_fBold, g_szBold, ImVec2(hx, S(14)), Col(Alpha(cText, hk)), kTabs[g_tab].title);
    dl->AddText(g_fSmall, g_szSmall, ImVec2(hx, S(14) + g_szBold + S(2)), Col(Alpha(cDim, hk)), kTabs[g_tab].sub);
    dl->AddLine(ImVec2(sbW, hdrH), ImVec2(W, hdrH), Col(Alpha(cBorder, 0.8f)), 1.f);

    const float bd = S(32), by = S(17);
    const ImVec2 minPos(W - S(92), by), closePos(W - S(52), by);
    if (WinButton("##min", minPos, bd, 0)) ShowWindow(g_hwnd, SW_MINIMIZE);
    if (WinButton("##close", closePos, bd, 1)) g_closing = true;
    SetRectF(g_dragRects[0], sbW, 0, W, hdrH);
    SetRectF(g_dragRects[1], 0, 0, sbW, S(80));
    SetRectF(g_noDrag[0], minPos.x, minPos.y, minPos.x + bd, minPos.y + bd);
    SetRectF(g_noDrag[1], closePos.x, closePos.y, closePos.x + bd, closePos.y + bd);

    // ---------- страница ----------
    ImGui::SetCursorPos(ImVec2(sbW + S(20), hdrH + S(10)));
    char pid[16];
    std::snprintf(pid, sizeof(pid), "##page%d", g_tab);
    ImGui::BeginChild(pid, ImVec2(W - sbW - S(34), H - hdrH - S(22)), 0, ImGuiWindowFlags_NoBackground);
    switch (g_tab)
    {
    case 0: PageHome();     break;
    case 1: PageAim();      break;
    case 2: PageTrigger();  break;
    case 3: PageHitbox();   break;
    case 4: PageMovement(); break;
    case 5: PageTheme();    break;
    case 6: PageSettings(); break;
    }
    ImGui::EndChild();

    ImGui::End();
    DrawToasts(W, H);
}

// ============================================================================
//  12. DirectX 11, оконная процедура, точка входа
// ============================================================================
static ID3D11Device*           g_dev = nullptr;
static ID3D11DeviceContext*    g_ctx = nullptr;
static IDXGISwapChain*         g_sc  = nullptr;
static ID3D11RenderTargetView* g_rtv = nullptr;

static void CreateRT()
{
    ID3D11Texture2D* bb = nullptr;
    g_sc->GetBuffer(0, IID_PPV_ARGS(&bb));
    if (bb) { g_dev->CreateRenderTargetView(bb, nullptr, &g_rtv); bb->Release(); }
}
static void CleanupRT() { if (g_rtv) { g_rtv->Release(); g_rtv = nullptr; } }

static bool CreateDeviceD3D(HWND hwnd)
{
    DXGI_SWAP_CHAIN_DESC sd = {};
    sd.BufferCount = 2;
    sd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    sd.OutputWindow = hwnd;
    sd.SampleDesc.Count = 1;
    sd.Windowed = TRUE;
    sd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;       // bitblt-модель: нужна для WS_EX_LAYERED
    const D3D_FEATURE_LEVEL levels[2] = { D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0 };
    D3D_FEATURE_LEVEL got;
    HRESULT hr = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels, 2, D3D11_SDK_VERSION, &sd, &g_sc, &g_dev, &got, &g_ctx);
    if (hr == DXGI_ERROR_UNSUPPORTED)
        hr = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_WARP, nullptr, 0, levels, 2, D3D11_SDK_VERSION, &sd, &g_sc, &g_dev, &got, &g_ctx);
    if (FAILED(hr)) return false;
    CreateRT();
    return true;
}

static void CleanupDeviceD3D()
{
    CleanupRT();
    if (g_sc)  { g_sc->Release();  g_sc  = nullptr; }
    if (g_ctx) { g_ctx->Release(); g_ctx = nullptr; }
    if (g_dev) { g_dev->Release(); g_dev = nullptr; }
}

// Скругление углов: Windows 11 делает это сама, на Windows 10 - обычный регион.
static void RoundWindowCorners(HWND hwnd, int w, int h)
{
    typedef HRESULT (WINAPI *PFN_DwmSetWindowAttribute)(HWND, DWORD, LPCVOID, DWORD);
    bool ok = false;
    HMODULE dwm = LoadLibraryA("dwmapi.dll");
    if (dwm)
    {
        PFN_DwmSetWindowAttribute fn = (PFN_DwmSetWindowAttribute)(void*)GetProcAddress(dwm, "DwmSetWindowAttribute");
        if (fn)
        {
            const int pref = 2;                                   // DWMWCP_ROUND
            ok = SUCCEEDED(fn(hwnd, 33, &pref, sizeof(pref)));    // DWMWA_WINDOW_CORNER_PREFERENCE
            const COLORREF border = RGB(0x25, 0x28, 0x3A);
            fn(hwnd, 34, &border, sizeof(border));                // DWMWA_BORDER_COLOR
        }
    }
    if (!ok) SetWindowRgn(hwnd, CreateRoundRectRgn(0, 0, w + 1, h + 1, (int)S(16), (int)S(16)), TRUE);
}

static bool PtIn(const RECT& r, const POINT& p) { return p.x >= r.left && p.x < r.right && p.y >= r.top && p.y < r.bottom; }

static LRESULT WINAPI WndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam)
{
    if (ImGui_ImplWin32_WndProcHandler(hWnd, msg, wParam, lParam)) return true;
    switch (msg)
    {
    case WM_NCHITTEST:      // перетаскивание окна за шапку
    {
        const LRESULT hit = DefWindowProcW(hWnd, msg, wParam, lParam);
        if (hit != HTCLIENT) return hit;
        POINT pt = { GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam) };
        ScreenToClient(hWnd, &pt);
        for (int i = 0; i < 2; ++i) if (PtIn(g_noDrag[i], pt)) return HTCLIENT;
        for (int i = 0; i < 2; ++i) if (PtIn(g_dragRects[i], pt)) return HTCAPTION;
        return HTCLIENT;
    }
    case WM_SIZE:
        if (g_dev && g_sc && wParam != SIZE_MINIMIZED)
        {
            CleanupRT();
            g_sc->ResizeBuffers(0, (UINT)LOWORD(lParam), (UINT)HIWORD(lParam), DXGI_FORMAT_UNKNOWN, 0);
            CreateRT();
        }
        return 0;
    case WM_SYSCOMMAND:
        if ((wParam & 0xfff0) == SC_KEYMENU) return 0;      // не открывать системное меню по Alt
        break;
    case WM_CLOSE:          // Alt+F4 тоже закрывает плавно
        g_closing = true;
        return 0;
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

int APIENTRY WinMain(HINSTANCE hInst, HINSTANCE, LPSTR, int)
{
    ImGui_ImplWin32_EnableDpiAwareness();
    g_dpi = ImGui_ImplWin32_GetDpiScaleForMonitor(MonitorFromPoint(POINT{ 0, 0 }, MONITOR_DEFAULTTOPRIMARY));
    LoadConfig();
    g_accent = g_accentT = Hex(g_set.accentRGB);

    WNDCLASSEXW wc = {};
    wc.cbSize = sizeof(wc);
    wc.style = CS_CLASSDC;
    wc.lpfnWndProc = WndProc;
    wc.hInstance = hInst;
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    wc.lpszClassName = L"NovaWindow";
    RegisterClassExW(&wc);

    RECT wa = {};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &wa, 0);
    const int w = (int)S(kWinW), h = (int)S(kWinH);
    const int x = wa.left + ((wa.right - wa.left) - w) / 2;
    const int y = wa.top + ((wa.bottom - wa.top) - h) / 2;
    g_hwnd = CreateWindowExW(WS_EX_LAYERED | WS_EX_APPWINDOW, wc.lpszClassName, L"NOVA", WS_POPUP | WS_MINIMIZEBOX, x, y, w, h,
                             nullptr, nullptr, hInst, nullptr);
    RoundWindowCorners(g_hwnd, w, h);
    ApplyWindowSettings();                       // прозрачность 0 до первого кадра

    if (!CreateDeviceD3D(g_hwnd))
    {
        CleanupDeviceD3D();
        DestroyWindow(g_hwnd);
        UnregisterClassW(wc.lpszClassName, hInst);
        return 1;
    }
    ShowWindow(g_hwnd, SW_SHOWDEFAULT);
    UpdateWindow(g_hwnd);

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGuiIO& io = ImGui::GetIO();
    io.IniFilename = nullptr;
    io.LogFilename = nullptr;
    LoadFonts();
    SetupStyleSizes();
    ImGui_ImplWin32_Init(g_hwnd);
    ImGui_ImplDX11_Init(g_dev, g_ctx);

    double t0 = -1.0;
    bool done = false;
    while (!done)
    {
        MSG msg;
        while (PeekMessageW(&msg, nullptr, 0U, 0U, PM_REMOVE))
        {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
            if (msg.message == WM_QUIT) done = true;
        }
        if (done) break;
        if (IsIconic(g_hwnd)) { Sleep(30); continue; }
        if (g_closeT0 >= 0.0 && ImGui::GetTime() - g_closeT0 > 0.25) break;

        ImGui_ImplDX11_NewFrame();
        ImGui_ImplWin32_NewFrame();
        ImGui::NewFrame();

        const double now = ImGui::GetTime();
        const float  dt  = std::max(io.DeltaTime, 0.0001f);
        if (t0 < 0.0) { t0 = now; g_tabTime = now; AddLog("NOVA started"); }
        if (g_closing && g_closeT0 < 0.0) g_closeT0 = now;

        // плавное появление при запуске и исчезновение при закрытии
        float fade = EaseOutCubic(Saturate((float)(now - t0) / 0.35f));
        if (g_closeT0 >= 0.0) fade = std::min(fade, 1.f - Saturate((float)(now - g_closeT0) / 0.22f));
        g_alpha = fade;
        UpdateWindowAlpha();

        g_ft[g_ftIdx] = dt * 1000.f;
        g_ftIdx = (g_ftIdx + 1) % kFtCount;
        g_fps = Lerp(g_fps, 1.f / dt, 0.05f);

        g_accentT = Hex(g_set.accentRGB);                 // плавная смена акцентного цвета
        g_accent  = Mix(g_accent, g_accentT, 1.f - std::exp(-9.f * dt));
        ApplyColors();

        RenderUI();
        ImGui::Render();

        const float clear[4] = { cBg.x, cBg.y, cBg.z, 1.f };
        g_ctx->OMSetRenderTargets(1, &g_rtv, nullptr);
        g_ctx->ClearRenderTargetView(g_rtv, clear);
        ImGui_ImplDX11_RenderDrawData(ImGui::GetDrawData());
        g_sc->Present(1, 0);
    }

    if (g_set.autoSave) SaveConfig();
    ImGui_ImplDX11_Shutdown();
    ImGui_ImplWin32_Shutdown();
    ImGui::DestroyContext();
    CleanupDeviceD3D();
    DestroyWindow(g_hwnd);
    UnregisterClassW(wc.lpszClassName, hInst);
    return 0;
}

// Чтобы собиралось и как консольный проект (подсистема Console).
int main() { return WinMain(GetModuleHandle(nullptr), nullptr, nullptr, SW_SHOWDEFAULT); }
