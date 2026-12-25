/* PROOF ONLY (branch xplat-proof, never to merge): neutral stand-ins, off macOS, for the native
 * functions menu.m gives Final on a Mac, so the window links on Linux and Windows. Each returns
 * what menu.m returns when the thing is absent. This list is the inventory a platform package
 * must fill. */
typedef unsigned char u8;
typedef unsigned long long u64;
typedef int i32;
typedef long long i64;

i32 final_menu_install(void) { return 0; }                  /* no menu bar */
i32 final_menu_take(void) { return 0; }                     /* no "Restart Server" item picked */
void final_menu_keys(const u8 *spec, u64 len) { (void)spec; (void)len; }
i32 final_menu_key_command(void) { return 0; }              /* no menu item clicked */
i32 final_window_cmd_held(void) { return -1; }              /* the command key is up */
void final_window_type_home(i32 on, const u8 *keep, u64 len) { (void)on; (void)keep; (void)len; }
i32 final_window_typed(void) { return -1; }                 /* nothing typed for the composer */
void final_window_chrome(float h, float a0, float a1, float w) { (void)h; (void)a0; (void)a1; (void)w; }
i32 final_window_setup(void) { return 0; }                  /* no own title strip, no saved frame */
i64 final_menu_context_take(void) { return -1; }            /* no right click */
i32 final_menu_context_show(const u8 *items, u64 len) { (void)items; (void)len; return -1; }
void final_menu_post_key(i32 shift) { (void)shift; }
float final_pref_get(i32 key) { (void)key; return 0.0f; }   /* nothing saved */
void final_pref_set(i32 key, float value) { (void)key; (void)value; }
i32 final_clip_image(void) { return 0; }
i32 final_clip_png(const u8 *path, u64 len, i32 side) { (void)path; (void)len; (void)side; return 0; }
i32 final_clip_save(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
i32 final_clip_files(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
void final_window_dock(i32 unread, i32 bounce) { (void)unread; (void)bounce; }
float final_window_saved_w(void) { return 0.0f; }
float final_window_saved_h(void) { return 0.0f; }
i32 final_window_dark(void) { return 1; }                   /* dark, unless FINAL_THEME says */
i32 final_window_active(void) { return 1; }                 /* taken as the app in front */
i32 final_window_still(void) { return 0; }                  /* full motion */
i64 final_thumb(const u8 *path, u64 len, i32 side, u8 *out, u64 cap) { (void)path; (void)len; (void)side; (void)out; (void)cap; return 0; }
i32 final_window_drops(void) { return 0; }
i32 final_window_take_drops(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
i32 final_window_png(const u8 *src, u64 slen, const u8 *dst, u64 dlen, i32 side) { (void)src; (void)slen; (void)dst; (void)dlen; (void)side; return 0; }
void final_window_debug_size(float w, float h) { (void)w; (void)h; }
i32 final_window_choose_files(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
i32 final_window_choose_folder(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
i32 final_notify_ask(void) { return 0; }
i32 final_notify_post(const u8 *title, u64 tlen, const u8 *body, u64 blen, const u8 *chat, u64 clen, const u8 *key, u64 klen) {
    (void)title; (void)tlen; (void)body; (void)blen; (void)chat; (void)clen; (void)key; (void)klen;
    return 0;
}
i32 final_notify_take(const u8 *path, u64 len) { (void)path; (void)len; return 0; }
/* server/vision.m's, as headless/vision.c answers it on the Linux servers: an image reads as no text. */
i64 final_ocr(const u8 *path, u64 len, u8 *out, u64 cap) { (void)path; (void)len; (void)out; (void)cap; return 0; }
