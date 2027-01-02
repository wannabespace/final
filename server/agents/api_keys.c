// The API keys Final keeps for the CLIs (api_keys.blood): the macOS Keychain, or a folder of files
// only the user can read (a Linux server, and a test window on a Mac), on Windows encrypted for that user (DPAPI). A key is read here and put
// in this process's environment for one launch, or copied out once for Codex's sign-in; it is
// never an argument, never printed, and every buffer that held it is cleared.
//
// "where" names the store: "" the login Keychain, a path ending in ".keychain-db" or ".keychain"
// that keychain file (tests), anything else a folder of files.
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dpapi.h>
#else
#include <unistd.h>
#endif
#ifdef __APPLE__
#include <Security/Security.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#endif

// The most a key may be, and the most anything kept here may: an MCP server's sign-in holds two tokens.
#define CLI_KEY_MAX 4096
#define KEY_MAX 32768
// The longest name: an MCP server's value has the server's and its own in it.
#define NAME_MAX_ 160
#define PATH_MAX_ 4096

// A key's bytes, cleared so the compiler cannot drop the clearing.
static void clear(void *p, size_t n) {
    volatile unsigned char *b = (volatile unsigned char *)p;
    while (n--) *b++ = 0;
}

static int copy_str(char *out, size_t cap, const uint8_t *s, size_t n) {
    if (n + 1 > cap) return 0;
    if (n) memcpy(out, s, n);
    out[n] = 0;
    return 1;
}

// Whether a name is one of an MCP server's (server/agents/mcp_list.blood) and no CLI's.
static int is_mcp(const char *cli) { return strncmp(cli, "mcp.", 4) == 0; }

// A CLI's name is its command: lower-case letters and digits, so it is a safe file name and account; an
// MCP server's has its value's name in it too.
static int cli_ok(const char *cli) {
    if (!cli[0]) return 0;
    if (is_mcp(cli)) {
        for (const char *p = cli; *p; p++) if (!((*p >= 'a' && *p <= 'z') || (*p >= 'A' && *p <= 'Z') || (*p >= '0' && *p <= '9') || *p == '-' || *p == '_' || *p == '.')) return 0;
        return 1;
    }
    for (const char *p = cli; *p; p++) if (!((*p >= 'a' && *p <= 'z') || (*p >= '0' && *p <= '9'))) return 0;
    return 1;
}

static int is_keychain(const char *where) {
    size_t n = strlen(where);
    if (n == 0) return 1;
    return (n > 12 && strcmp(where + n - 12, ".keychain-db") == 0) || (n > 9 && strcmp(where + n - 9, ".keychain") == 0);
}

#ifdef _WIN32
// The file store: each key as DPAPI gives it, which only this person's account on this computer reads back.
static int wide(wchar_t *out, const char *dir, const char *name) {
    char path[PATH_MAX_];
    if ((size_t)snprintf(path, sizeof path, "%s/%s", dir, name) >= sizeof path) return 0;
    return MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, out, PATH_MAX_) > 0;
}

static int file_load(const char *dir, const char *cli, char *buf, size_t cap, size_t *len) {
    wchar_t path[PATH_MAX_];
    static BYTE kept[KEY_MAX + 4096];
    DWORD got = 0;
    if (!wide(path, dir, cli)) return -EINVAL;
    HANDLE f = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, NULL, OPEN_EXISTING, 0, NULL);
    if (f == INVALID_HANDLE_VALUE) { DWORD e = GetLastError(); return e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND ? 1 : -EIO; }
    BOOL ok = ReadFile(f, kept, sizeof kept, &got, NULL);
    CloseHandle(f);
    if (!ok || got == 0 || got == sizeof kept) return -EIO;
    DATA_BLOB in = { got, kept }, out = { 0, NULL };
    if (!CryptUnprotectData(&in, NULL, NULL, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &out)) return 2;
    int r = out.cbData == 0 ? 1 : out.cbData >= cap ? -EFBIG : 0;
    if (r == 0) { memcpy(buf, out.pbData, out.cbData); *len = out.cbData; }
    clear(out.pbData, out.cbData);
    LocalFree(out.pbData);
    return r;
}

static int file_put(const char *dir, const char *cli, const uint8_t *key, size_t n) {
    wchar_t path[PATH_MAX_], part[PATH_MAX_], folder[PATH_MAX_];
    char name[NAME_MAX_ + 8];
    DWORD put = 0;
    snprintf(name, sizeof name, "%s.part", cli);
    if (!wide(path, dir, cli) || !wide(part, dir, name) || !wide(folder, dir, "")) return -EINVAL;
    CreateDirectoryW(folder, NULL);
    DATA_BLOB in = { (DWORD)n, (BYTE *)key }, out = { 0, NULL };
    if (!CryptProtectData(&in, L"Final", NULL, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &out)) return 2;
    HANDLE f = CreateFileW(part, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL);
    BOOL ok = f != INVALID_HANDLE_VALUE && WriteFile(f, out.pbData, out.cbData, &put, NULL) && put == out.cbData && FlushFileBuffers(f);
    if (f != INVALID_HANDLE_VALUE) CloseHandle(f);
    LocalFree(out.pbData);
    if (ok && MoveFileExW(part, path, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) return 0;
    DeleteFileW(part);
    return -EIO;
}

static int file_drop(const char *dir, const char *cli) {
    wchar_t path[PATH_MAX_];
    if (!wide(path, dir, cli)) return -EINVAL;
    if (DeleteFileW(path)) return 0;
    DWORD e = GetLastError();
    return e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND ? 0 : -EIO;
}

// The environment a child is given, which is Windows' own and not the C library's.
static char *env_was(const char *name) {
    DWORD n = GetEnvironmentVariableA(name, NULL, 0);
    char *b = n ? malloc(n) : NULL;
    if (b) GetEnvironmentVariableA(name, b, n);
    return b;
}
static int setenv(const char *name, const char *value, int over) { (void)over; return SetEnvironmentVariableA(name, value) ? 0 : -1; }
static void unsetenv(const char *name) { SetEnvironmentVariableA(name, NULL); }
#else
// The file store. The folder is 0700 and the file 0600, both the user's, or nothing is read.
static int loose(const struct stat *st, mode_t want) {
    return st->st_uid != getuid() || (st->st_mode & 0077) != 0 || (st->st_mode & want) != want;
}

static int file_load(const char *dir, const char *cli, char *buf, size_t cap, size_t *len) {
    char path[PATH_MAX_];
    struct stat st;
    if (lstat(dir, &st) != 0) return errno == ENOENT ? 1 : -errno;
    if (!S_ISDIR(st.st_mode) || loose(&st, 0700)) return -EPERM;
    if ((size_t)snprintf(path, sizeof path, "%s/%s", dir, cli) >= sizeof path) return -ENAMETOOLONG;
    int fd = open(path, O_RDONLY | O_NOFOLLOW);
    if (fd < 0) return errno == ENOENT ? 1 : -errno;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || loose(&st, 0600)) { close(fd); return -EPERM; }
    size_t n = 0;
    while (n < cap) {
        ssize_t r = read(fd, buf + n, cap - n);
        if (r < 0) { if (errno == EINTR) continue; int e = errno; close(fd); clear(buf, cap); return -e; }
        if (r == 0) break;
        n += (size_t)r;
    }
    close(fd);
    if (n == cap) { clear(buf, cap); return -EFBIG; }
    while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r')) n--;
    if (n == 0) return 1;
    *len = n;
    return 0;
}

static int file_put(const char *dir, const char *cli, const uint8_t *key, size_t n) {
    char path[PATH_MAX_], part[PATH_MAX_];
    struct stat st;
    if (lstat(dir, &st) != 0) {
        if (errno != ENOENT || mkdir(dir, 0700) != 0) return -errno;
    } else if (!S_ISDIR(st.st_mode) || st.st_uid != getuid()) return -EPERM;
    else if ((st.st_mode & 0777) != 0700 && chmod(dir, 0700) != 0) return -errno;
    if ((size_t)snprintf(path, sizeof path, "%s/%s", dir, cli) >= sizeof path) return -ENAMETOOLONG;
    if ((size_t)snprintf(part, sizeof part, "%s/%s.part", dir, cli) >= sizeof part) return -ENAMETOOLONG;
    unlink(part);
    int fd = open(part, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
    if (fd < 0) return -errno;
    size_t done = 0;
    while (done < n) {
        ssize_t w = write(fd, key + done, n - done);
        if (w < 0) { if (errno == EINTR) continue; int e = errno; close(fd); unlink(part); return -e; }
        done += (size_t)w;
    }
    if (fsync(fd) != 0 || close(fd) != 0) { int e = errno; unlink(part); return -e; }
    if (rename(part, path) != 0) { int e = errno; unlink(part); return -e; }
    int d = open(dir, O_RDONLY);
    if (d >= 0) { fsync(d); close(d); }
    return 0;
}

static int file_drop(const char *dir, const char *cli) {
    char path[PATH_MAX_];
    if ((size_t)snprintf(path, sizeof path, "%s/%s", dir, cli) >= sizeof path) return -ENAMETOOLONG;
    if (unlink(path) != 0 && errno != ENOENT) return -errno;
    return 0;
}

static char *env_was(const char *name) { const char *v = getenv(name); return v ? strdup(v) : NULL; }
#endif

#ifdef __APPLE__
static const char *SERVICE = "app.final.key";

static CFStringRef cf(const char *s) { return CFStringCreateWithCString(NULL, s, kCFStringEncodingUTF8); }

// The query for a CLI's item: one generic password of Final's service, never iCloud's.
static CFMutableDictionaryRef query(const char *where, const char *cli, int adding) {
    CFMutableDictionaryRef q = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFStringRef service = cf(SERVICE), account = cf(cli);
    CFDictionarySetValue(q, kSecClass, kSecClassGenericPassword);
    CFDictionarySetValue(q, kSecAttrService, service);
    CFDictionarySetValue(q, kSecAttrAccount, account);
    CFDictionarySetValue(q, kSecAttrSynchronizable, kCFBooleanFalse);
    CFRelease(service);
    CFRelease(account);
    if (where[0]) {
        SecKeychainRef kc = NULL;
        if (SecKeychainOpen(where, &kc) == errSecSuccess && kc) {
            if (adding) CFDictionarySetValue(q, kSecUseKeychain, kc);
            else {
                CFArrayRef list = CFArrayCreate(NULL, (const void **)&kc, 1, &kCFTypeArrayCallBacks);
                CFDictionarySetValue(q, kSecMatchSearchList, list);
                CFRelease(list);
            }
            CFRelease(kc);
        }
    }
    return q;
}

// Whether the Keychain may ask the person anything in this call: only the window, on a press.
static int g_ask = 0;

static OSStatus run_quiet(OSStatus (^f)(void)) {
    Boolean was = true;
    SecKeychainGetUserInteractionAllowed(&was);
    SecKeychainSetUserInteractionAllowed(g_ask ? true : false);
    OSStatus st = f();
    SecKeychainSetUserInteractionAllowed(was);
    return st;
}

static int refused(OSStatus st) {
    return st == errSecInteractionNotAllowed || st == errSecAuthFailed || st == errSecUserCanceled || st == errSecNoAccessForItem;
}

static int kc_load(const char *where, const char *cli, char *buf, size_t cap, size_t *len) {
    CFMutableDictionaryRef q = query(where, cli, 0);
    CFDictionarySetValue(q, kSecReturnData, kCFBooleanTrue);
    CFDictionarySetValue(q, kSecMatchLimit, kSecMatchLimitOne);
    if (!g_ask) CFDictionarySetValue(q, kSecUseAuthenticationUI, kSecUseAuthenticationUIFail);
    __block CFTypeRef out = NULL;
    OSStatus st = run_quiet(^OSStatus { return SecItemCopyMatching(q, &out); });
    CFRelease(q);
    if (st == errSecItemNotFound) return 1;
    if (refused(st)) return 2;
    if (st != errSecSuccess || !out || CFGetTypeID(out) != CFDataGetTypeID()) { if (out) CFRelease(out); return st != errSecSuccess ? (int)st : -EINVAL; }
    CFIndex n = CFDataGetLength((CFDataRef)out);
    int r = 0;
    if (n <= 0) r = 1;
    else if ((size_t)n >= cap) r = -EFBIG;
    else { memcpy(buf, CFDataGetBytePtr((CFDataRef)out), (size_t)n); *len = (size_t)n; }
    // The Keychain's own copy cannot be cleared from here; it goes now.
    CFRelease(out);
    return r;
}

// The last four characters, kept as the item's comment, readable without the key.
static int kc_last4(const char *where, const char *cli, char *last4) {
    CFMutableDictionaryRef q = query(where, cli, 0);
    CFDictionarySetValue(q, kSecReturnAttributes, kCFBooleanTrue);
    CFDictionarySetValue(q, kSecMatchLimit, kSecMatchLimitOne);
    if (!g_ask) CFDictionarySetValue(q, kSecUseAuthenticationUI, kSecUseAuthenticationUIFail);
    __block CFTypeRef out = NULL;
    OSStatus st = run_quiet(^OSStatus { return SecItemCopyMatching(q, &out); });
    CFRelease(q);
    if (st == errSecItemNotFound) return 1;
    if (refused(st)) return 2;
    if (st != errSecSuccess || !out) return (int)st;
    last4[0] = 0;
    CFStringRef c = CFDictionaryGetValue((CFDictionaryRef)out, kSecAttrComment);
    if (c && CFGetTypeID(c) == CFStringGetTypeID()) CFStringGetCString(c, last4, 8, kCFStringEncodingUTF8);
    CFRelease(out);
    return 0;
}

static int kc_put(const char *where, const char *cli, const char *label, const uint8_t *key, size_t n, const char *last4) {
    CFDataRef data = CFDataCreate(NULL, key, (CFIndex)n);
    CFStringRef comment = cf(last4), lab = cf(label);
    CFMutableDictionaryRef add = query(where, cli, 1);
    CFDictionarySetValue(add, kSecValueData, data);
    CFDictionarySetValue(add, kSecAttrComment, comment);
    CFDictionarySetValue(add, kSecAttrLabel, lab);
    OSStatus st = run_quiet(^OSStatus { return SecItemAdd(add, NULL); });
    CFRelease(add);
    if (st == errSecDuplicateItem) {
        CFMutableDictionaryRef q = query(where, cli, 0);
        CFMutableDictionaryRef set = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFDictionarySetValue(set, kSecValueData, data);
        CFDictionarySetValue(set, kSecAttrComment, comment);
        CFDictionarySetValue(set, kSecAttrLabel, lab);
        st = run_quiet(^OSStatus { return SecItemUpdate(q, set); });
        CFRelease(q);
        CFRelease(set);
    }
    CFRelease(data);
    CFRelease(comment);
    CFRelease(lab);
    if (st == errSecSuccess) return 0;
    return refused(st) ? 2 : (int)st;
}

static int kc_drop(const char *where, const char *cli) {
    CFMutableDictionaryRef q = query(where, cli, 0);
    OSStatus st = run_quiet(^OSStatus { return SecItemDelete(q); });
    CFRelease(q);
    if (st == errSecSuccess || st == errSecItemNotFound) return 0;
    return refused(st) ? 2 : (int)st;
}
#endif

// Reads a CLI's key into buf: 0 read, 1 none, 2 the Keychain refused (locked, or this build not
// trusted yet), below 0 an error.
static int load(const char *where, const char *cli, char *buf, size_t cap, size_t *len) {
    if (!cli_ok(cli)) return -EINVAL;
#ifdef __APPLE__
    if (is_keychain(where)) return kc_load(where, cli, buf, cap, len);
#else
    if (!where[0]) return -ENOTSUP;
#endif
    return file_load(where, cli, buf, cap, len);
}

static void last4_of(const char *buf, size_t n, char *out) {
    size_t from = n > 4 ? n - 4 : 0;
    memcpy(out, buf + from, n - from);
    out[n - from] = 0;
}

// How a CLI's key stands: 0 none, 1 set, 2 there but refused, below 0 an error; its last four
// characters into out (at least 8 bytes, NUL-ended), "" when they cannot be read.
int64_t final_secret_state(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn, uint8_t *out, size_t on) {
    char w[PATH_MAX_], c[NAME_MAX_], buf[KEY_MAX];
    if (on < 8 || !copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn) || !cli_ok(c)) return -EINVAL;
    memset(out, 0, 8);
    size_t len = 0;
#ifdef __APPLE__
    if (is_keychain(w)) {
        char l4[8] = {0};
        int a = kc_last4(w, c, l4);
        if (a == 1) return 0;
        if (a != 0 && a != 2) return a < 0 ? a : -EIO;
        if (a == 0) memcpy(out, l4, 8);
        int r = kc_load(w, c, buf, sizeof buf, &len);
        clear(buf, sizeof buf);
        return r == 0 ? 1 : r == 1 ? 0 : r;
    }
#endif
    int r = load(w, c, buf, sizeof buf, &len);
    if (r == 0) last4_of(buf, len, (char *)out);
    clear(buf, sizeof buf);
    return r == 0 ? 1 : r == 1 ? 0 : r;
}

// What final_secret_unexport puts back: the variable's name and what it held before, if anything.
static char g_var[64];
static char *g_was = NULL;
static int g_had = 0, g_set = 0;

// Puts a CLI's key in this process's environment as the variable named, for the one launch about
// to start: 1 when it did, 0 when there is none to put (or it cannot be read), below 0 an error.
int32_t final_secret_export(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn, const uint8_t *var, size_t vn) {
    char w[PATH_MAX_], c[NAME_MAX_], buf[KEY_MAX + 1];
    if (g_set || !copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn) || !copy_str(g_var, sizeof g_var, var, vn) || !g_var[0]) return -EINVAL;
    size_t len = 0;
    int r = load(w, c, buf, KEY_MAX, &len);
    if (r != 0) { clear(buf, sizeof buf); return r > 0 ? 0 : r; }
    buf[len] = 0;
    g_was = env_was(g_var);
    g_had = g_was != NULL;
    int e = setenv(g_var, buf, 1);
    clear(buf, sizeof buf);
    if (e != 0) { free(g_was); g_was = NULL; return -errno; }
    g_set = 1;
    return 1;
}

// Puts back what the variable held before final_secret_export, or takes it away.
void final_secret_unexport(void) {
    if (!g_set) return;
#ifndef _WIN32
    char *now = getenv(g_var);
    if (now) clear(now, strlen(now));
#endif
    if (g_had) setenv(g_var, g_was, 1); else unsetenv(g_var);
    free(g_was);
    g_was = NULL;
    g_set = 0;
}

// Copies a CLI's key into out for the one line that carries it (Codex's sign-in): its length,
// 0 when there is none, below 0 an error. The caller clears out after.
int64_t final_secret_get(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn, uint8_t *out, size_t on) {
    char w[PATH_MAX_], c[NAME_MAX_], buf[KEY_MAX];
    if (!copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn)) return -EINVAL;
    size_t len = 0;
    int r = load(w, c, buf, sizeof buf, &len);
    if (r != 0) { clear(buf, sizeof buf); return r > 0 ? 0 : r; }
    if (len > on) { clear(buf, sizeof buf); return (int64_t)len; }
    memcpy(out, buf, len);
    clear(buf, sizeof buf);
    return (int64_t)len;
}

// Keeps a key for a CLI (already checked: final_secret_check) under a label the Keychain shows:
// 0 kept, 2 the Keychain refused, another number its error.
int32_t final_secret_put_with(const char *where, const char *cli, const char *label, const uint8_t *key, size_t n) {
    if (!cli_ok(cli) || n == 0 || n >= (is_mcp(cli) ? KEY_MAX : CLI_KEY_MAX)) return -EINVAL;
#ifdef __APPLE__
    if (is_keychain(where)) {
        char l4[8] = {0};
        // Nothing of an MCP server's is shown, so nothing of it is in the open.
        if (!is_mcp(cli)) last4_of((const char *)key, n, l4);
        return kc_put(where, cli, label, key, n, l4);
    }
#else
    (void)label;
    if (!where[0]) return -ENOTSUP;
#endif
    return file_put(where, cli, key, n);
}

int32_t final_secret_put(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn, const uint8_t *key, size_t kn) {
    char w[PATH_MAX_], c[NAME_MAX_];
    if (!copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn)) return -EINVAL;
    return final_secret_put_with(w, c, is_mcp(c) ? "Final: MCP server" : "Final: API key", key, kn);
}

// Forgets a CLI's key on this machine: 0 done (or none was there), 2 refused, else an error.
int32_t final_secret_drop(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn) {
    char w[PATH_MAX_], c[NAME_MAX_];
    if (!copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn) || !cli_ok(c)) return -EINVAL;
#ifdef __APPLE__
    if (is_keychain(w)) return kc_drop(w, c);
#else
    if (!w[0]) return -ENOTSUP;
#endif
    return file_drop(w, c);
}

// Lets the calls after it ask the person (1) or not (0): only the window, on the person's press,
// so macOS can ask once to trust this build.
void final_secret_asking(int32_t on) {
#ifdef __APPLE__
    g_ask = on ? 1 : 0;
#else
    (void)on;
#endif
}

// Reads a CLI's key with the Keychain allowed to ask the person: 0 read, 1 none, 2 still refused.
int32_t final_secret_unlock(const uint8_t *where, size_t wn, const uint8_t *cli, size_t cn) {
    char w[PATH_MAX_], c[NAME_MAX_], buf[KEY_MAX];
    if (!copy_str(w, sizeof w, where, wn) || !copy_str(c, sizeof c, cli, cn)) return -EINVAL;
    size_t len = 0;
    final_secret_asking(1);
    int r = load(w, c, buf, sizeof buf, &len);
    final_secret_asking(0);
    clear(buf, sizeof buf);
    return r;
}

// What is wrong with a key typed for a CLI, before it is kept: 0 nothing, 1 empty, 2 spaces or
// line breaks inside it, 10 + a maker (0 Anthropic, 1 OpenAI, 2 Google, 3 xAI) when it looks like
// that maker's key and the CLI is another's. The key is given with its ends trimmed. An MCP server's
// value may hold spaces ("Bearer …").
int32_t final_secret_check(const uint8_t *cli, size_t cn, const uint8_t *key, size_t n) {
    int mcp = cn > 4 && memcmp(cli, "mcp.", 4) == 0;
    if (n == 0) return 1;
    for (size_t i = 0; i < n; i++) if (key[i] < ' ' || key[i] == 127 || (key[i] == ' ' && !mcp)) return 2;
    if (mcp) return 0;
    int maker = -1;
    if (n >= 7 && memcmp(key, "sk-ant-", 7) == 0) maker = 0;
    else if (n >= 4 && memcmp(key, "AIza", 4) == 0) maker = 2;
    else if (n >= 4 && memcmp(key, "xai-", 4) == 0) maker = 3;
    else if (n >= 3 && memcmp(key, "sk-", 3) == 0) maker = 1;
    int own = -1;
    if (cn == 6 && memcmp(cli, "claude", 6) == 0) own = 0;
    else if (cn == 5 && memcmp(cli, "codex", 5) == 0) own = 1;
    else if (cn == 3 && memcmp(cli, "agy", 3) == 0) own = 2;
    else if (cn == 4 && memcmp(cli, "grok", 4) == 0) own = 3;
    if (maker >= 0 && own >= 0 && maker != own) return 10 + maker;
    return 0;
}
