/* Every system but macOS. What only the Mac has (menu.m, native_view.m) is said to be absent: no picture read, no view
   shown. What the loop reads there of AppKit (`said`) is here what desk.blood told `final_desk_say` last, so the loop is
   the same on every system. All of it is the loop's thread's. */
#include <stddef.h>
#include <stdint.h>

#pragma clang diagnostic ignored "-Wunused-parameter"

/* What desk.blood says, by the numbers it has for them (`Here`). */
enum { ACTIVE, HELD, X, Y, W, H, DISPLAY, KIND, CMD, SAIDS };
static double said[SAIDS];
/* A press as the loop takes it, once: left, right, middle. */
static int64_t press[3] = { -1, -1, -1 };
static int64_t pressed(int k) { int64_t p = press[k]; press[k] = -1; return p; }

void final_desk_say(int32_t what, double v) { if (what >= 0 && what < SAIDS) said[what] = v; }
void final_desk_press(int32_t button, float x, float y, int32_t clicks, int32_t shift) {
    if (button < 0 || button > 2) return;
    press[button] = ((int64_t)x << 32) | ((int64_t)y & 0xffffffff);
    if (button == 0) said[KIND] = (clicks & 255) + (shift ? 256 : 0);
}

int32_t final_menu_as_app(void) { return 1; }
int32_t final_menu_install(void) { return 0; }
int32_t final_menu_take(void) { return 0; }
int32_t final_memory_short(void) { return 0; }
void final_memory_give(void) { }
int32_t final_window_setup(void) { return 1; }
void final_window_chrome(float h, float a0, float a1) { }
void final_window_hole(int32_t k, float a0, float a1) { }
int32_t final_window_png(const uint8_t *src, size_t src_len, const uint8_t *dst, size_t dst_len, int32_t side) { return 0; }
int32_t final_clip_image(void) { return 0; }
int64_t final_thumb(const uint8_t *path, size_t path_len, int32_t side, uint8_t *out, size_t out_len) { return 0; }
int64_t final_thumb_points(const uint8_t *path, size_t path_len) { return 0; }
int64_t final_thumb_start(const uint8_t *path, size_t path_len, int32_t most, int64_t area, int32_t least) { return 0; }
int64_t final_thumb_ready(uint8_t *out, size_t out_len) { return 0; }
int64_t final_thumb_source(void) { return 0; }
int64_t final_window_magnify(void) { return 0; }
int32_t final_clip_put_image(const uint8_t *path, size_t path_len) { return 0; }
int32_t final_window_choose_folder(const uint8_t *path, size_t path_len) { return 0; }
int32_t final_window_choose_files(const uint8_t *path, size_t path_len) { return 0; }
void final_window_grow(float w, float h) { }
void final_window_debug_size(float w, float h) { }
void final_window_debug_drag(float w, float h, int32_t steps, int32_t ms, int32_t shots) { }
void final_window_debug_zoom(float w, float h) { }
float final_window_saved_w(void) { return (float)said[W]; }
float final_window_saved_h(void) { return (float)said[H]; }
int64_t final_window_about(int32_t which, uint8_t *out, size_t out_len) { return 0; }
int32_t final_window_active(void) { return (int32_t)said[ACTIVE]; }
int64_t final_menu_context_take(void) { return pressed(1); }
int32_t final_menu_context_show(const uint8_t *items, size_t items_len) { return -1; }
void final_menu_debug_click(double x, double y, double secs) { }
int64_t final_menu_middle_take(void) { return pressed(2); }
int64_t final_menu_down_take(void) { return pressed(0); }
int32_t final_menu_down_kind(void) { return (int32_t)said[KIND]; }
int32_t final_menu_mouse_held(void) { return (int32_t)said[HELD]; }
int32_t final_menu_press_ours(int32_t came, int32_t down) { return 0; }
void final_menu_post_key(const uint8_t *key, size_t key_len) { }
void final_menu_debug_key(int32_t code, int32_t mods, const uint8_t *text, size_t text_len) { }
void final_window_debug_mouse(float x, float y, int32_t press, float slip) { }
int32_t final_menu_debug_item(const uint8_t *title, size_t title_len) { return -1; }
int32_t final_menu_cmd_held(void) { return (int32_t)said[CMD]; }
void final_menu_open_path(const uint8_t *path, size_t path_len, int32_t line, int32_t col, int32_t reveal) { }
int32_t final_menu_path_show(const uint8_t *path, size_t path_len, int32_t line, int32_t col, int32_t far) { return 0; }
void final_menu_keys(const uint8_t *spec, size_t spec_len) { }
int32_t final_menu_key_command(void) { return 0; }
int32_t final_window_cmd_held(void) { return -1; }
void final_window_type_home(int32_t on, const uint8_t *keep, size_t keep_len) { }
int32_t final_window_typed(void) { return -1; }
float final_window_frame(int32_t part) { return part < 0 || part > 4 ? 0 : (float)said[X + part]; }
int32_t final_window_put(float x, float y, float w, float h, int32_t display, int32_t how, float min_w, float min_h) { return 0; }
int32_t final_key_open(const uint8_t *font, size_t font_len, float size, const uint8_t *name, size_t name_len, const uint8_t *hint, size_t hint_len) { return 0; }
void final_key_place(float x, float y, float w, float h, uint32_t fg, uint32_t muted, uint32_t caret, int32_t still) { }
int32_t final_key_focus(int32_t on, uint32_t caret) { return 0; }
int32_t final_key_pressed(void) { return 0; }
void final_key_close(void) { }
int32_t final_key_use(const uint8_t *where, size_t where_len, const uint8_t *cli, size_t cli_len, const uint8_t *label, size_t label_len) { return 0; }
int32_t final_key_send(int32_t fd) { return 0; }
int64_t final_show_probe(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { return 0; }
int64_t final_show_thumb_start(const uint8_t *path, size_t path_len, int32_t w, int32_t h, int32_t model) { return 0; }
int64_t final_show_thumb_ready(int64_t ticket, uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_plays(int64_t ticket) { return 0; }
int64_t final_show_icon(const uint8_t *path, size_t path_len, int32_t side, uint8_t *out, size_t out_len) { return 0; }
int64_t final_show_math(const uint8_t *font, size_t font_len, const uint8_t *lines, size_t lines_len, float w, float h, float base, float r, float g, float b, float a, uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_open(int32_t slot, int32_t how, const uint8_t *path, size_t path_len) { return 0; }
int32_t final_show_page(int32_t slot, int32_t step) { return 0; }
int32_t final_show_escaped(void) { return 0; }
void final_show_place(int32_t slot, float x, float y, float w, float h, float cx, float cy, float cw, float ch, float corner, int32_t hidden) { }
void final_show_close(int32_t slot) { }
int32_t final_show_web(int32_t slot, const uint8_t *file, size_t file_len, const uint8_t *root, size_t root_len, int32_t only, const uint8_t *url, size_t url_len, const uint8_t *rules, size_t rules_len, const uint8_t *csp, size_t csp_len, int32_t net, int32_t inspect) { return 0; }
int64_t final_show_web_state(int32_t slot, uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_web_reload(int32_t slot, int32_t net) { return 0; }
int64_t final_show_still_start(const uint8_t *file, size_t file_len, const uint8_t *root, size_t root_len, int32_t only, const uint8_t *rules, size_t rules_len, const uint8_t *csp, size_t csp_len, int32_t css_w, int32_t css_h, int32_t w, int32_t h, int32_t dark, const uint8_t *any, size_t any_len, const uint8_t *themed, size_t themed_len, const uint8_t *none, size_t none_len) { return 0; }
int32_t final_show_still_kept(const uint8_t *path, size_t path_len, int32_t w, int32_t h, uint8_t *out, size_t out_len) { return 0; }
int64_t final_show_still_state(uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_web_snap(int32_t slot, const uint8_t *path, size_t path_len) { return 0; }
int64_t final_show_web_facts(int32_t slot, uint8_t *out, size_t out_len) { return 0; }
int64_t final_show_play(int32_t slot, int32_t play, uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_audio(const uint8_t *path, size_t path_len, int32_t what, float at) { return 0; }
int64_t final_show_audio_state(uint8_t *out, size_t out_len) { return 0; }
int32_t final_show_cover(int32_t to) { return 0; }
int32_t final_show_left(void) { return 0; }
int32_t final_login_state(void) { return -1; }
int32_t final_login_register(void) { return 0; }
int64_t final_ocr(const uint8_t *path, size_t path_len, uint8_t *out, size_t out_len) { return 0; }
