// What Windows has in place of a Unix system's calls, for the server and all that talk to it: its local socket
// (AF_UNIX, which Blood's own sockets do not reach there), the home folder's name, and the recycle bin. A SOCKET is
// kept as a 32-bit number: Windows hands out no longer handles.
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <afunix.h>
#include <windows.h>
#include <shellapi.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static int started(void) {
    static int ok = -1;
    WSADATA d;
    if (ok < 0) ok = WSAStartup(MAKEWORD(2, 2), &d) == 0;
    return ok;
}

static int named(struct sockaddr_un *a, const uint8_t *path, size_t n) {
    memset(a, 0, sizeof *a);
    a->sun_family = AF_UNIX;
    if (n == 0 || n >= sizeof a->sun_path) return 0;
    memcpy(a->sun_path, path, n);
    return 1;
}

static int32_t given(SOCKET s) {
    int room = 4194304;
    // No child holds it: one that did would keep the server's place taken after its end.
    SetHandleInformation((HANDLE)s, HANDLE_FLAG_INHERIT, 0);
    setsockopt(s, SOL_SOCKET, SO_SNDBUF, (const char *)&room, sizeof room);
    setsockopt(s, SOL_SOCKET, SO_RCVBUF, (const char *)&room, sizeof room);
    if (s > 0x7fffffff) { closesocket(s); return -1; }
    return (int32_t)s;
}

// 1 once calls on it never wait.
int32_t final_win_unblock(int32_t s) { u_long on = 1; return ioctlsocket((SOCKET)s, FIONBIO, &on) == 0; }

// Each gives a socket, or -1.
int32_t final_win_listen(const uint8_t *path, size_t n) {
    struct sockaddr_un a;
    if (!started() || !named(&a, path, n)) return -1;
    SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s == INVALID_SOCKET) return -1;
    if (bind(s, (struct sockaddr *)&a, sizeof a) != 0 || listen(s, 16) != 0) { closesocket(s); return -1; }
    return given(s);
}

int32_t final_win_connect(const uint8_t *path, size_t n) {
    struct sockaddr_un a;
    if (!started() || !named(&a, path, n)) return -1;
    SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0);
    if (s == INVALID_SOCKET) return -1;
    if (connect(s, (struct sockaddr *)&a, sizeof a) != 0) { closesocket(s); return -1; }
    return given(s);
}

int32_t final_win_accept(int32_t listener) {
    SOCKET s = accept((SOCKET)listener, NULL, NULL);
    return s == INVALID_SOCKET ? -1 : given(s);
}

// How many bytes moved; -1 when none can now, 0 once the other end is gone.
static int64_t moved(int n) { return n > 0 ? n : n < 0 && WSAGetLastError() == WSAEWOULDBLOCK ? -1 : 0; }
int64_t final_win_recv(int32_t s, uint8_t *out, size_t n) { return moved(recv((SOCKET)s, (char *)out, n > 1 << 20 ? 1 << 20 : (int)n, 0)); }
int64_t final_win_send(int32_t s, const uint8_t *b, size_t n) { return moved(send((SOCKET)s, (const char *)b, n > 1 << 20 ? 1 << 20 : (int)n, 0)); }
void final_win_close(int32_t s) { closesocket((SOCKET)s); }

// HOME is the person's own folder, with the slashes Final writes every path with. Another that a shell set stands only
// for a test (FINAL_DEBUG): the agents' CLIs keep their files in the profile's, whatever HOME says.
// A terminal of Windows has no TERM to say what it can: every one takes what this one does.
void final_win_home(void) {
    wchar_t w[32768], one[4];
    int test = GetEnvironmentVariableW(L"FINAL_DEBUG", one, 4) == 1 && one[0] == L'1';
    DWORD n = test ? GetEnvironmentVariableW(L"HOME", w, 32768) : 0;
    if (n == 0) n = GetEnvironmentVariableW(L"USERPROFILE", w, 32768);
    if (n == 0 || n >= 32768) return;
    for (wchar_t *p = w; *p; p++) if (*p == L'\\') *p = L'/';
    SetEnvironmentVariableW(L"HOME", w);
    if (GetEnvironmentVariableW(L"TERM", one, 4) == 0) SetEnvironmentVariableW(L"TERM", L"xterm-256color");
}

// When Windows started, unix seconds.
int64_t final_win_boot(void) {
    FILETIME t;
    GetSystemTimeAsFileTime(&t);
    int64_t now = (int64_t)((((uint64_t)t.dwHighDateTime << 32) | t.dwLowDateTime) / 10000000) - 11644473600LL;
    return now - (int64_t)(GetTickCount64() / 1000);
}

// Moves a file or folder to the recycle bin; 1 when it went there.
int32_t final_win_recycle(const uint8_t *path, size_t n) {
    wchar_t w[32768];
    int k = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, (const char *)path, (int)n, w, 32766);
    if (k <= 0) return 0;
    for (int i = 0; i < k; i++) if (w[i] == L'/') w[i] = L'\\';
    w[k] = w[k + 1] = 0;
    // Without FOF_WANTNUKEWARNING a folder the bin cannot hold would be deleted for good; with it and no window, it stays.
    SHFILEOPSTRUCTW op = { 0 };
    op.wFunc = FO_DELETE;
    op.pFrom = w;
    op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_NOERRORUI | FOF_SILENT | FOF_WANTNUKEWARNING;
    return SHFileOperationW(&op) == 0 && !op.fAnyOperationsAborted && GetFileAttributesW(w) == INVALID_FILE_ATTRIBUTES;
}
