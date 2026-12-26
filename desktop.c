// The thin layer between the cat and Linux or Windows: two see-through windows, the pointer, the keyboard counter
// and sound. Everything the cat decides is in the .blood files.
#ifdef _WIN32
#define _CRT_SECURE_NO_WARNINGS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#define GLFW_EXPOSE_NATIVE_WIN32
#else
#define _GNU_SOURCE
#include <X11/Xlib.h>
#include <X11/XKBlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/Xfixes.h>
#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>
#endif
#define GLFW_INCLUDE_GLCOREARB
#define GL_GLEXT_PROTOTYPES
#include <GLFW/glfw3.h>
#ifdef _WIN32
#include <GLFW/glfw3native.h>
#else
// Declared here because GLFW's own header also wants the XRandR headers.
Display *glfwGetX11Display(void);
Window glfwGetX11Window(GLFWwindow *w);
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
// Windows only exports OpenGL 1.1, so newer calls are looked up at start.
#define CALLS(X) X(PFNGLCREATESHADERPROC, glCreateShader) X(PFNGLSHADERSOURCEPROC, glShaderSource) X(PFNGLCOMPILESHADERPROC, glCompileShader) \
    X(PFNGLGETSHADERIVPROC, glGetShaderiv) X(PFNGLGETSHADERINFOLOGPROC, glGetShaderInfoLog) X(PFNGLCREATEPROGRAMPROC, glCreateProgram) \
    X(PFNGLATTACHSHADERPROC, glAttachShader) X(PFNGLLINKPROGRAMPROC, glLinkProgram) X(PFNGLGETPROGRAMIVPROC, glGetProgramiv) \
    X(PFNGLUSEPROGRAMPROC, glUseProgram) X(PFNGLGETUNIFORMLOCATIONPROC, glGetUniformLocation) X(PFNGLUNIFORM4FVPROC, glUniform4fv) \
    X(PFNGLUNIFORM1IPROC, glUniform1i) X(PFNGLGENVERTEXARRAYSPROC, glGenVertexArrays) X(PFNGLBINDVERTEXARRAYPROC, glBindVertexArray)
#define DECLARE(type, name) static type p_##name;
CALLS(DECLARE)
#define glCreateShader p_glCreateShader
#define glShaderSource p_glShaderSource
#define glCompileShader p_glCompileShader
#define glGetShaderiv p_glGetShaderiv
#define glGetShaderInfoLog p_glGetShaderInfoLog
#define glCreateProgram p_glCreateProgram
#define glAttachShader p_glAttachShader
#define glLinkProgram p_glLinkProgram
#define glGetProgramiv p_glGetProgramiv
#define glUseProgram p_glUseProgram
#define glGetUniformLocation p_glGetUniformLocation
#define glUniform4fv p_glUniform4fv
#define glUniform1i p_glUniform1i
#define glGenVertexArrays p_glGenVertexArrays
#define glBindVertexArray p_glBindVertexArray
#endif

static GLFWwindow *win[2];   // the toy, then the cat on top of it
static int uniforms[2], toys[2], side[2], grabbing[2];
static double wheel;
static int tapped;   // buttons pressed on our own windows, in case a click is over before the next look
static char home[1024], prefs[1024];

static void turned(GLFWwindow *w, double x, double y) { (void)w; (void)x; wheel += y; }
static void tap(GLFWwindow *w, int b, int action, int mods) { (void)w; (void)mods; if (action == GLFW_PRESS && b < 3) tapped |= 1 << b; }
static void complain(int code, const char *why) { fprintf(stderr, "pawparazzi: %s (%d)\n", why, code); }

#ifndef _WIN32
// The window in front can close while it is being measured. That must not end the program.
static int shrug(Display *d, XErrorEvent *e) { (void)d; (void)e; return 0; }
#endif

static void find_home(void) {
#ifdef _WIN32
    DWORD n = GetModuleFileNameA(NULL, home, sizeof home - 1);
    home[n] = 0;
    char *cut = strrchr(home, '\\');
    const char *base = getenv("APPDATA");
    snprintf(prefs, sizeof prefs, "%s\\pawparazzi.txt", base ? base : ".");
#else
    ssize_t n = readlink("/proc/self/exe", home, sizeof home - 1);
    home[n > 0 ? n : 0] = 0;
    char *cut = strrchr(home, '/');
    const char *base = getenv("XDG_CONFIG_HOME"), *user = getenv("HOME");
    char dir[900];
    if (base && *base) snprintf(dir, sizeof dir, "%s", base); else snprintf(dir, sizeof dir, "%s/.config", user ? user : ".");
    mkdir(dir, 0700);
    snprintf(prefs, sizeof prefs, "%s/pawparazzi.txt", dir);
#endif
    if (cut) *cut = 0; else strcpy(home, ".");
}

static GLuint shader(GLenum kind, const char *text) {
    GLuint s = glCreateShader(kind);
    GLint ok = 0;
    glShaderSource(s, 1, &text, NULL);
    glCompileShader(s);
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) { char log[2000]; glGetShaderInfoLog(s, sizeof log, NULL, log); fprintf(stderr, "pawparazzi: %s\n", log); return 0; }
    return s;
}
static const char *corner =
    "#version 330 core\nuniform vec4 u[64]; out vec2 spot;\n"
    "void main() { vec2 c = vec2(gl_VertexID & 1, gl_VertexID >> 1);\n"
    "gl_Position = vec4(u[0].xy + (c * 2.0 - 1.0) * u[0].zw, 0, 1); spot = mix(u[1].xy, u[1].zw, c); }\n";

// 0 means ready. Anything else has already been explained on stderr.
int32_t paw_start(void) {
    find_home();
    char path[1100];
    snprintf(path, sizeof path, "%s/assets/cat.glsl", home);
    FILE *f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "pawparazzi: cannot open %s\n", path); return 1; }
    static char text[200000];
    text[fread(text, 1, sizeof text - 1, f)] = 0;
    fclose(f);

    glfwSetErrorCallback(complain);
#ifndef _WIN32
    signal(SIGCHLD, SIG_IGN);
#ifdef GLFW_PLATFORM
    glfwInitHint(GLFW_PLATFORM, GLFW_PLATFORM_X11);
#endif
#endif
    if (!glfwInit()) return 2;
    glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR, 3);
    glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR, 3);
    glfwWindowHint(GLFW_OPENGL_PROFILE, GLFW_OPENGL_CORE_PROFILE);
    glfwWindowHint(GLFW_DECORATED, 0);
    glfwWindowHint(GLFW_RESIZABLE, 0);
    glfwWindowHint(GLFW_FLOATING, 1);
    glfwWindowHint(GLFW_FOCUSED, 0);
    glfwWindowHint(GLFW_FOCUS_ON_SHOW, 0);
    glfwWindowHint(GLFW_VISIBLE, 0);
    glfwWindowHint(GLFW_TRANSPARENT_FRAMEBUFFER, 1);
    for (int i = 0; i < 2; i++) {
        win[i] = glfwCreateWindow(64, 64, "Pawparazzi", NULL, NULL);
        if (!win[i]) return 3;
        glfwMakeContextCurrent(win[i]);
        glfwSwapInterval(0);
        glfwSetScrollCallback(win[i], turned);
        glfwSetMouseButtonCallback(win[i], tap);
#ifdef _WIN32
#define FIND(type, name) if (!(p_##name = (type)glfwGetProcAddress(#name))) return 4;
        CALLS(FIND)
        HWND h = glfwGetWin32Window(win[i]);
        SetWindowLongPtrW(h, GWL_EXSTYLE, (GetWindowLongPtrW(h, GWL_EXSTYLE) & ~WS_EX_APPWINDOW) | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
#else
        // Not a normal window: no taskbar entry, no focus, and free to hang over the edge of the screen.
        XSetWindowAttributes a = {.override_redirect = True};
        XChangeWindowAttributes(glfwGetX11Display(), glfwGetX11Window(win[i]), CWOverrideRedirect, &a);
#endif
        GLuint v = shader(GL_VERTEX_SHADER, corner), p = shader(GL_FRAGMENT_SHADER, text), all = glCreateProgram(), vao;
        GLint ok = 0;
        if (!v || !p) return 5;
        glAttachShader(all, v);
        glAttachShader(all, p);
        glLinkProgram(all);
        glGetProgramiv(all, GL_LINK_STATUS, &ok);
        if (!ok) { fprintf(stderr, "pawparazzi: the shader did not link\n"); return 6; }
        glUseProgram(all);
        glGenVertexArrays(1, &vao);
        glBindVertexArray(vao);
        uniforms[i] = glGetUniformLocation(all, "u");
        toys[i] = glGetUniformLocation(all, "toys");
        grabbing[i] = 1;
    }
    if (!glfwGetWindowAttrib(win[1], GLFW_TRANSPARENT_FRAMEBUFFER))
        fprintf(stderr, "pawparazzi: this desktop has no compositor, so the cat gets a solid box. Start one, such as picom.\n");
#ifdef _WIN32
    // Opened from Explorer, the program gets an empty console of its own. Started from a terminal, it leaves that alone.
    DWORD ids[2];
    if (GetConsoleProcessList(ids, 2) == 1) FreeConsole();
#endif
    return 0;
}

static void grab(int i, int on) {
    if (grabbing[i] == on) return;
    grabbing[i] = on;
#ifdef _WIN32
    glfwSetWindowAttrib(win[i], GLFW_MOUSE_PASSTHROUGH, !on);
#else
    Display *d = glfwGetX11Display();
    XserverRegion none = on ? None : XFixesCreateRegion(d, NULL, 0);
    XFixesSetWindowShapeRegion(d, glfwGetX11Window(win[i]), 2 /* ShapeInput */, 0, 0, none);
    if (none) XFixesDestroyRegion(d, none);
#endif
}

// Draws one window centred on x, y. The y axis points up, as it does everywhere in the Blood code.
void paw_draw(int32_t i, const float *u, size_t n, double x, double y, double wide, int32_t takes_clicks) {
    if (n < 256) return;
    int w = (int)wide;
    if (side[i] != w) { side[i] = w; glfwSetWindowSize(win[i], w, w); }
    glfwSetWindowPos(win[i], (int)(x - w * 0.5), (int)(-y - w * 0.5));
    glfwMakeContextCurrent(win[i]);
    int fw, fh;
    glfwGetFramebufferSize(win[i], &fw, &fh);
    glViewport(0, 0, fw, fh);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    glUniform1i(toys[i], i == 0);
    glUniform4fv(uniforms[i], 64, u);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    glfwSwapBuffers(win[i]);
    grab(i, takes_clicks);
    if (!glfwGetWindowAttrib(win[i], GLFW_VISIBLE)) glfwShowWindow(win[i]);
#ifndef _WIN32
    // Window managers do not look after this window, so it climbs back on top by itself.
    static int frames[2];
    if (++frames[i] % 60 == 0) XRaiseWindow(glfwGetX11Display(), glfwGetX11Window(win[i]));
#endif
}
void paw_hide(int32_t i) { if (glfwGetWindowAttrib(win[i], GLFW_VISIBLE)) glfwHideWindow(win[i]); }

// out: pointer x, y, buttons (1 left, 2 right, 4 middle), keys struck, wheel, escape held.
void paw_sense(double *out, size_t n) {
    if (n < 6) return;
    static uint8_t was[256];
    int mask = 0, keys = 0, escape = 0;
    glfwPollEvents();
#ifdef _WIN32
    POINT p = {0};
    GetCursorPos(&p);
    out[0] = p.x; out[1] = -p.y;
    int flip = GetSystemMetrics(SM_SWAPBUTTON);
    if (GetAsyncKeyState(flip ? VK_RBUTTON : VK_LBUTTON) & 0x8000) mask |= 1;
    if (GetAsyncKeyState(flip ? VK_LBUTTON : VK_RBUTTON) & 0x8000) mask |= 2;
    if (GetAsyncKeyState(VK_MBUTTON) & 0x8000) mask |= 4;
    escape = (GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0;
    // Only counts strokes. Which key it was is never kept.
    for (int k = 8; k < 255; k++) {
        if ((k >= VK_SHIFT && k <= VK_MENU) || (k >= VK_LSHIFT && k <= VK_RMENU) || k == VK_LWIN || k == VK_RWIN) continue;
        uint8_t down = (GetAsyncKeyState(k) & 0x8000) != 0;
        keys += down && !was[k];
        was[k] = down;
    }
#else
    Display *d = glfwGetX11Display();
    Window root, child;
    int x, y, wx, wy;
    unsigned int b = 0;
    if (XQueryPointer(d, DefaultRootWindow(d), &root, &child, &x, &y, &wx, &wy, &b)) { out[0] = x; out[1] = -y; }
    mask = ((b & Button1Mask) != 0) | ((b & Button3Mask) != 0) << 1 | ((b & Button2Mask) != 0) << 2;
    char map[32];
    XQueryKeymap(d, map);
    // Only counts strokes. Which key it was is never kept.
    for (int k = 8; k < 256; k++) {
        uint8_t down = (map[k >> 3] >> (k & 7)) & 1;
        if (down) {
            KeySym s = XkbKeycodeToKeysym(d, (KeyCode)k, 0, 0);
            if (s == XK_Escape) escape = 1;
            keys += !was[k] && !IsModifierKey(s);
        }
        was[k] = down;
    }
#endif
    out[2] = mask | tapped; out[3] = keys; out[4] = wheel; out[5] = escape;
    wheel = 0;
    tapped = 0;
}

// The usable part of the screen that holds x, y, and how much that screen is magnified.
void paw_room(double x, double y, double *out, size_t n) {
    int count = 0;
    GLFWmonitor **all = glfwGetMonitors(&count);
    if (n < 5) return;
    for (int i = 0; i < count; i++) {
        int mx, my, ax, ay, aw, ah;
        float sx = 1, sy = 1;
        const GLFWvidmode *m = glfwGetVideoMode(all[i]);
        glfwGetMonitorPos(all[i], &mx, &my);
        glfwGetMonitorWorkarea(all[i], &ax, &ay, &aw, &ah);
        glfwGetMonitorContentScale(all[i], &sx, &sy);
        int here = m && x >= mx && x < mx + m->width && -y >= my && -y < my + m->height;
        if (i && !here) continue;
        out[0] = ax; out[1] = -(ay + ah); out[2] = aw; out[3] = ah; out[4] = sx;
        if (here) break;
    }
}

// Where the typing happens. Returns 0 if nobody knows. Windows can often name the text cursor; otherwise the cat
// sits on the top edge of the window in front, as on a Mac without the Accessibility permission.
int32_t paw_caret(double size, double *out, size_t n) {
    if (n < 2) return 0;
#ifdef _WIN32
    GUITHREADINFO g = {.cbSize = sizeof g};
    if (GetGUIThreadInfo(0, &g) && g.hwndCaret && g.rcCaret.bottom > g.rcCaret.top) {
        POINT p = {g.rcCaret.right, g.rcCaret.bottom};
        ClientToScreen(g.hwndCaret, &p);
        out[0] = p.x; out[1] = -p.y;
        return 1;
    }
    RECT r;
    HWND h = GetForegroundWindow();
    if (!h || !GetWindowRect(h, &r) || r.right - r.left < 200) return 0;
    out[0] = r.right - size * 1.95; out[1] = -r.top;
    return 1;
#else
    Display *d = glfwGetX11Display();
    Atom kind;
    int format;
    unsigned long items = 0, left;
    unsigned char *data = NULL;
    Window w = 0, child;
    if (XGetWindowProperty(d, DefaultRootWindow(d), XInternAtom(d, "_NET_ACTIVE_WINDOW", False), 0, 1, False, 33 /* XA_WINDOW */, &kind, &format, &items, &left, &data) == Success && data) {
        if (items) w = (Window)*(unsigned long *)data;
        XFree(data);
    }
    if (!w) return 0;
    XWindowAttributes a;
    int x = 0, y = 0;
    XErrorHandler before = XSetErrorHandler(shrug);
    int known = XGetWindowAttributes(d, w, &a) && a.width >= 200 && XTranslateCoordinates(d, w, DefaultRootWindow(d), 0, 0, &x, &y, &child);
    XSync(d, False);
    XSetErrorHandler(before);
    if (!known) return 0;
    out[0] = x + a.width - size * 1.95; out[1] = -y;
    return 1;
#endif
}

void paw_sound(int32_t i) {
    static const char *names[] = {"Meow", "PawTap", "Purr", "Dizzy"};
    char path[1100];
    snprintf(path, sizeof path, "%s/assets/%s.wav", home, names[i & 3]);
#ifdef _WIN32
    PlaySoundA(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);
#else
    if (fork() == 0) {
        if (!freopen("/dev/null", "w", stderr)) _exit(1);
        execlp("paplay", "paplay", path, (char *)NULL);
        execlp("aplay", "aplay", "-q", path, (char *)NULL);
        _exit(1);
    }
#endif
}

// Settings are five small numbers in a text file: coat, size, toy, sound, agent.
void paw_load(double *v, size_t n) {
    FILE *f = fopen(prefs, "r");
    if (!f) return;
    for (size_t i = 0; i < n; i++) { double x; if (fscanf(f, "%lf", &x) != 1) break; if (x >= 0 && x < 9) v[i] = x; }
    fclose(f);
}
void paw_save(const double *v, size_t n) {
    FILE *f = fopen(prefs, "w");
    if (!f) return;
    for (size_t i = 0; i < n; i++) fprintf(f, "%d ", (int)v[i]);
    fclose(f);
}

double paw_time(void) { return glfwGetTime(); }
uint32_t paw_rand(uint32_t n) {
    static int seeded;
    if (!seeded) { seeded = 1; srand((unsigned)time(NULL)); }
    return n ? (uint32_t)rand() % n : 0;
}
void paw_rest(double until) {
    double left = until - glfwGetTime();
    if (left <= 0) return;
#ifdef _WIN32
    static int fine;
    if (!fine) { fine = 1; timeBeginPeriod(1); }
    Sleep((DWORD)(left * 1000));
#else
    struct timespec t = {0, (long)(left * 1e9)};
    nanosleep(&t, NULL);
#endif
}
