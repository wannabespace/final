// The native pieces `ui` does not have: shortcuts on non-Latin keyboard layouts, the app menu's "Restart Server" item (polled with
// `final_menu_take`), right-click context menus, the window's chrome (title-strip drag, frame autosave, Dock badge,
// dropped files), the clipboard's images and text, thumbnails, preferences, and banners.
#import <AppKit/AppKit.h>
#import <malloc/malloc.h>
#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#import <ServiceManagement/ServiceManagement.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#include <crt_externs.h>
#include <libproc.h>
#include <pwd.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>

static NSString *utf8_string(const uint8_t *s, uint64_t len) {
    return [[NSString alloc] initWithBytes:s length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

// Writes `s` as UTF-8 to the file at `path` (UTF-8, `len` bytes); whether it did.
static BOOL write_to(NSString *s, const uint8_t *path, uint64_t len) {
    NSString *p = utf8_string(path, len);
    return p && [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// The image file at `path` (UTF-8, `len` bytes), nil when it is none.
static NSImage *image_at(const uint8_t *path, uint64_t len) {
    NSString *p = utf8_string(path, len);
    return p ? [[NSImage alloc] initWithContentsOfFile:p] : nil;
}

static int g_restart = 0;
static id g_target = nil;

@interface FinalMenuTarget : NSObject
- (void)restartServer:(id)sender;
@end

@implementation FinalMenuTarget
- (void)restartServer:(id)sender { (void)sender; g_restart = 1; }
@end

// Adds the item above the app menu's Quit once the menu exists; 1 once it is there.
// 1 when this process was started as the application rather than by a shell, which is what `final`
// alone goes by: by the system (the Dock, Finder, `open`, a login item, an update's restart), when
// launchd is its parent and named its service for this bundle, a name no shell's child has under
// that parent; by Final itself (an update's work, which a test has start the program alone, in a
// session of its own, and which may be gone by now: launchd is then its parent too); or by `blood run`.
int32_t final_menu_as_app(void) {
    pid_t up = getppid();
    if (up == 1) {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        const char *service = getenv("XPC_SERVICE_NAME");
        if (!bundle) return 0;
        return getsid(0) == getpid() || (service && [@(service) hasPrefix:[NSString stringWithFormat:@"application.%@.", bundle]]);
    }
    char path[PROC_PIDPATHINFO_MAXSIZE];
    if (proc_pidpath(up, path, sizeof path) <= 0) return 0;
    NSString *by = @(path).lastPathComponent;
    return [by isEqualToString:@"blood"] || [by isEqualToString:NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath.lastPathComponent];
}

int32_t final_menu_install(void) {
    if (g_target) return 1;
    NSMenu *app = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (!app || app.numberOfItems < 2) return 0;
    g_target = [[FinalMenuTarget alloc] init];
    NSInteger at = app.numberOfItems - 1;
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Restart Server" action:@selector(restartServer:) keyEquivalent:@""];
    item.target = g_target;
    [app insertItem:item atIndex:at];
    [app insertItem:[NSMenuItem separatorItem] atIndex:at + 1];
    // About Final, first, with the icon and the version the bundle names, where the menu has none.
    if ([app indexOfItemWithTarget:nil andAction:@selector(orderFrontStandardAboutPanel:)] < 0) {
        [app insertItem:[[NSMenuItem alloc] initWithTitle:@"About Final" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""] atIndex:0];
        [app insertItem:[NSMenuItem separatorItem] atIndex:1];
    }
    return 1;
}

// 1 while macOS says it is short of memory.
int32_t final_memory_short(void) {
    static dispatch_source_t source;
    static int32_t level;
    if (!source) {
        source = dispatch_source_create(DISPATCH_SOURCE_TYPE_MEMORYPRESSURE, 0, DISPATCH_MEMORYPRESSURE_NORMAL | DISPATCH_MEMORYPRESSURE_WARN | DISPATCH_MEMORYPRESSURE_CRITICAL, dispatch_get_main_queue());
        dispatch_source_t s = source;
        dispatch_source_set_event_handler(s, ^{ level = dispatch_source_get_data(s) & DISPATCH_MEMORYPRESSURE_NORMAL ? 0 : 1; });
        dispatch_resume(s);
    }
    return level;
}

// What was freed and malloc keeps for later goes back to macOS.
void final_memory_give(void) { malloc_zone_pressure_relief(NULL, 0); }

// 1 when the item was picked since the last call.
int32_t final_menu_take(void) {
    int32_t picked = g_restart;
    g_restart = 0;
    return picked;
}

// The keyboard (keys.blood). The menu bar's items for the window's shortcuts, built from the
// spec the window sends when it changes: a line each, "menu\ttitle\tkey\tmodifiers\ton\tgap", the
// line's number its tag, an empty line a key with no item. An item shows its key and runs on a
// click, but leaves a key press to the window, whose bindings take it where the keyboard is:
// while a key goes down the items are off, so the menu never takes the key first.
static int g_key_command = 0;
static id g_key_target = nil;
static NSString *g_key_spec = nil;
// The keyboard's items built, one a line of the spec (NSNull for a line with none), and each
// line's menu and separator, to tell them what changed while those stay.
static NSMutableArray *g_key_items = nil;
static NSArray *g_key_shape = nil;

@interface FinalKeyTarget : NSObject
- (void)keyCommand:(NSMenuItem *)sender;
@end

@implementation FinalKeyTarget
- (void)keyCommand:(NSMenuItem *)sender { g_key_command = (int)sender.tag; }
- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action != @selector(keyCommand:)) return YES;
    NSEvent *e = NSApp.currentEvent;
    if (e && e.type == NSEventTypeKeyDown) return NO;
    return [item.representedObject boolValue];
}
@end

// A key as `menu_spec` and `menu_lines` write it (`shift+cmd+n`), "" for none: the character AppKit knows it by, and its modifiers.
static NSString *key_equivalent(NSString *text, NSEventModifierFlags *mods) {
    NSDictionary *held = @{@"cmd+": @(NSEventModifierFlagCommand), @"shift+": @(NSEventModifierFlagShift), @"alt+": @(NSEventModifierFlagOption), @"ctrl+": @(NSEventModifierFlagControl)};
    NSDictionary *named = @{@"tab": @'\t', @"enter": @'\r', @"escape": @0x1b, @"left": @(NSLeftArrowFunctionKey), @"right": @(NSRightArrowFunctionKey), @"up": @(NSUpArrowFunctionKey), @"down": @(NSDownArrowFunctionKey), @"f6": @(NSF6FunctionKey)};
    *mods = 0;
    for (NSString *name in @[@"ctrl+", @"alt+", @"shift+", @"cmd+"]) {
        if (![text hasPrefix:name]) continue;
        *mods |= [held[name] unsignedIntegerValue];
        text = [text substringFromIndex:name.length];
    }
    if (!named[text]) return text;
    unichar c = [named[text] unsignedShortValue];
    return [NSString stringWithCharacters:&c length:1];
}

// The menu named `title`: macOS's own (Edit, View) or one of the app's, made where the Mac puts
// it (File after the app's menu, Go after View, Chat before Window).
static NSMenu *key_menu(NSString *title) {
    NSMenu *bar = NSApp.mainMenu;
    // The app's own menu, where macOS puts Settings…: its first.
    if ([title isEqualToString:@"App"]) return bar.itemArray.firstObject.submenu;
    for (NSMenuItem *top in bar.itemArray) if ([top.title isEqualToString:title] && top.submenu) return top.submenu;
    NSInteger at = bar.numberOfItems;
    NSString *after = [title isEqualToString:@"Go"] ? @"View" : nil;
    NSString *before = [title isEqualToString:@"Chat"] ? @"Window" : [title isEqualToString:@"Edit"] ? @"View" : [title isEqualToString:@"View"] ? @"Window" : nil;
    if ([title isEqualToString:@"File"]) at = 1;
    for (NSInteger i = 0; i < bar.numberOfItems; i++) {
        NSString *t = [bar itemAtIndex:i].title;
        if (after && [t isEqualToString:after]) { at = i + 1; break; }
        if (before && [t isEqualToString:before]) { at = i; break; }
    }
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
    NSMenuItem *top = [[NSMenuItem alloc] initWithTitle:title action:NULL keyEquivalent:@""];
    top.submenu = menu;
    [bar insertItem:top atIndex:MIN(at, bar.numberOfItems)];
    return menu;
}

void final_menu_keys(const uint8_t *spec, uint64_t len) {
    @autoreleasepool {
        NSString *s = utf8_string(spec, len);
        if (!s || !NSApp.mainMenu || [s isEqualToString:g_key_spec]) return;
        g_key_spec = s;
        if (!g_key_target) g_key_target = [[FinalKeyTarget alloc] init];
        NSArray *lines = [s componentsSeparatedByString:@"\n"];
        // Each line's menu and whether a separator leads it: while those are as before, the items
        // built are only told what changed (a title, a key, whether it acts), as AppKit takes a
        // whole rebuild slowly.
        NSMutableArray *shape = [NSMutableArray arrayWithCapacity:lines.count];
        for (NSString *line in lines) {
            NSArray *f = [line componentsSeparatedByString:@"\t"];
            [shape addObject:f.count < 5 ? @"" : [NSString stringWithFormat:@"%@\t%@", f[0], f[4]]];
        }
        if (g_key_items && [shape isEqualToArray:g_key_shape]) {
            for (NSUInteger i = 0; i < lines.count; i++) {
                NSArray *f = [lines[i] componentsSeparatedByString:@"\t"];
                if (f.count < 5 || ![g_key_items[i] isKindOfClass:[NSMenuItem class]]) continue;
                NSMenuItem *item = g_key_items[i];
                if (![item.title isEqualToString:f[1]]) item.title = f[1];
                NSEventModifierFlags mask;
                NSString *key = key_equivalent(f[2], &mask);
                if (![item.keyEquivalent isEqualToString:key]) item.keyEquivalent = key;
                if (item.keyEquivalentModifierMask != mask) item.keyEquivalentModifierMask = mask;
                BOOL on = [f[3] isEqualToString:@"1"];
                if ([item.representedObject boolValue] != on) item.representedObject = @(on);
            }
            return;
        }
        g_key_shape = shape;
        g_key_items = [NSMutableArray arrayWithCapacity:lines.count];
        // Out with the items built before, and the separator each menu had before them.
        for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
            for (NSMenuItem *item in [top.submenu.itemArray copy]) {
                if (item.action == @selector(keyCommand:) || item.tag == -77) [top.submenu removeItem:item];
            }
        }
        NSMutableSet *opened = [NSMutableSet set];
        for (NSUInteger i = 0; i < lines.count; i++) {
            NSArray *f = [lines[i] componentsSeparatedByString:@"\t"];
            [g_key_items addObject:[NSNull null]];
            if (f.count < 5) continue;
            NSMenu *menu = key_menu(f[0]);
            // The app's items after macOS's own in a menu that has them, behind a separator, and one
            // before an item that asks for it.
            BOOL first = ![opened containsObject:f[0]];
            [opened addObject:f[0]];
            if ((first || [f[4] isEqualToString:@"1"]) && menu.numberOfItems > 0 && ![f[0] isEqualToString:@"App"]) {
                NSMenuItem *sep = [NSMenuItem separatorItem];
                sep.tag = -77;
                [menu addItem:sep];
            }
            NSEventModifierFlags mask;
            NSString *key = key_equivalent(f[2], &mask);
            NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:f[1] action:@selector(keyCommand:) keyEquivalent:key];
            item.keyEquivalentModifierMask = mask;
            item.target = g_key_target;
            item.tag = (NSInteger)i + 1;
            item.representedObject = @([f[3] isEqualToString:@"1"]);
            // In the app's menu, after About and its separator, with one of its own after it.
            if ([f[0] isEqualToString:@"App"]) {
                NSInteger at = MIN((NSInteger)2, menu.numberOfItems);
                [menu insertItem:item atIndex:at];
                NSMenuItem *sep = [NSMenuItem separatorItem];
                sep.tag = -77;
                [menu insertItem:sep atIndex:at + 1];
                continue;
            }
            [menu addItem:item];
            g_key_items[i] = item;
        }
        // Help, last, holding nothing of ours: macOS gives it the search field that finds every
        // command of the menus above, and points to it.
        if (!NSApp.helpMenu) {
            NSMenu *help = [[NSMenu alloc] initWithTitle:@"Help"];
            NSMenuItem *top = [[NSMenuItem alloc] initWithTitle:@"Help" action:NULL keyEquivalent:@""];
            top.submenu = help;
            [NSApp.mainMenu addItem:top];
            NSApp.helpMenu = help;
        }
    }
}

// The keyboard's item clicked since the last call (its tag), 0 when none was.
int32_t final_menu_key_command(void) {
    int32_t picked = g_key_command;
    g_key_command = 0;
    return picked;
}

// ⌘ held alone: when it went down (0 while it is up), and whether anything came with it since
// (another key, another modifier, a click, a scroll: the hold is then a chord or a gesture, and
// shows nothing until ⌘ is let go).
static double g_cmd_at = 0;
static bool g_cmd_used = false;
// Typing with no field to take it: on, the characters a region keeps for itself, and those kept
// for the composer.
static bool g_home = false;
static NSString *g_keep = @"";
static NSMutableArray *g_typed = nil;
static id g_key_monitor = nil;
// The secret dialog's field while it is up (final_key_open, below), and what a key does to it.
static NSView *g_key_box = nil;

// Whether a hosted view (a page) has the keyboard (files/native_view.m).
int32_t final_show_has_keys(void);

static void key_monitor(void) {
    if (g_key_monitor) return;
    g_typed = [NSMutableArray array];
    NSEventMask mask = NSEventMaskFlagsChanged | NSEventMaskKeyDown | NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown | NSEventMaskScrollWheel;
    g_key_monitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *e) {
        NSEventModifierFlags all = NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl;
        NSEventModifierFlags m = e.modifierFlags & all;
        // While the secret dialog is up its field has the keys (`key_next`), and ⌘ held shows no hints.
        if (g_key_box && e.window == g_key_box.window) { g_cmd_at = 0; g_cmd_used = true; return e; }
        if (e.type == NSEventTypeFlagsChanged) {
            if (m == NSEventModifierFlagCommand) {
                if (g_cmd_at == 0 && !g_cmd_used && NSEvent.pressedMouseButtons == 0) g_cmd_at = CFAbsoluteTimeGetCurrent();
            } else if (m & NSEventModifierFlagCommand) { g_cmd_at = 0; g_cmd_used = true; }
            else { g_cmd_at = 0; g_cmd_used = false; }
            return e;
        }
        if (m & NSEventModifierFlagCommand) { g_cmd_at = 0; g_cmd_used = true; }
        if (e.type == NSEventTypeKeyDown && g_home && !final_show_has_keys() && !(m & (NSEventModifierFlagCommand | NSEventModifierFlagControl)) && e.characters.length > 0) {
            unichar c = [e.characters characterAtIndex:0];
            bool text = c >= 32 && c != 127 && !(c >= 0xF700 && c <= 0xF8FF);
            if (text && [g_keep rangeOfString:[e.characters substringToIndex:1]].location == NSNotFound) {
                [e.characters enumerateSubstringsInRange:NSMakeRange(0, e.characters.length) options:NSStringEnumerationByComposedCharacterSequences usingBlock:^(NSString *sub, NSRange r, NSRange er, BOOL *stop) {
                    (void)r; (void)er; (void)stop;
                    UTF32Char u = 0;
                    if ([sub getBytes:&u maxLength:4 usedLength:NULL encoding:NSUTF32LittleEndianStringEncoding options:0 range:NSMakeRange(0, sub.length) remainingRange:NULL]) [g_typed addObject:@(u)];
                }];
                return nil;
            }
        }
        return e;
    }];
    // Switching apps (⌘Tab) takes the hold with it.
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        (void)n;
        g_cmd_at = 0;
        g_cmd_used = true;
    }];
}

int32_t final_window_cmd_held(void) {
    key_monitor();
    if (g_cmd_at == 0 || !NSApp.isActive || !NSApp.keyWindow) return -1;
    return (int32_t)((CFAbsoluteTimeGetCurrent() - g_cmd_at) * 1000.0);
}

void final_window_type_home(int32_t on, const uint8_t *keep, uint64_t len) {
    key_monitor();
    g_home = on != 0;
    g_keep = utf8_string(keep, len) ?: @"";
    if (!g_home) [g_typed removeAllObjects];
}

int32_t final_window_typed(void) {
    if (g_typed.count == 0) return -1;
    int32_t c = [g_typed.firstObject intValue];
    [g_typed removeObjectAtIndex:0];
    return c;
}

// The window's chrome: its frame remembered across launches, and its title strip (the top
// `g_strip` points, but for the traffic lights and the clickable parts) dragging the window
// and zooming it on a double click, as a native title bar does.
static float g_strip = 44.0f, g_mid = 22.0f, g_lead = 18.0f, g_a0 = 0, g_a1 = 0;
// More x ranges of the strip that stay clickable: the title strips' own controls.
#define HOLES 24
static float g_holes[HOLES][2];
static id g_monitor = nil;
int32_t final_menu_press_ours(int32_t came, int32_t down);

static NSWindow *g_win = nil;

// The window: the one set up (`final_window_setup`), else the first one shown.
static NSWindow *main_window(void) {
    if (g_win) return g_win;
    for (NSWindow *w in NSApp.windows) if (w.isVisible && w.contentView) return w;
    return nil;
}

// The traffic lights on the line `g_mid` points down, the title strips' middle one: AppKit puts
// them on its own title bar's, higher, so their bar is made the strip's height and each is set on
// it, the first `g_lead` points in, clear of a card's edge under them. AppKit lays
// that bar out again as the window resizes, leaves full screen or changes key, so this runs then
// too. In full screen the bar is AppKit's, and the lights stay where it puts them.
static void place_lights(NSWindow *w) {
    NSButton *close = [w standardWindowButton:NSWindowCloseButton];
    NSView *bar = close.superview.superview;
    if (!close || !bar || (w.styleMask & NSWindowStyleMaskFullScreen)) return;
    CGFloat h = round(g_strip);
    NSRect f = bar.frame;
    if (f.size.height != h || f.origin.y != w.frame.size.height - h) {
        f.size.height = h;
        f.origin.y = w.frame.size.height - h;
        bar.frame = f;
    }
    CGFloat dx = round(g_lead) - close.frame.origin.x;
    for (NSWindowButton k = NSWindowCloseButton; k <= NSWindowZoomButton; k++) {
        NSButton *b = [w standardWindowButton:k];
        if (!b) continue;
        NSView *row = b.superview;
        if (row.frame.size.height != h) row.frame = NSMakeRect(row.frame.origin.x, 0, row.frame.size.width, h);
        CGFloat y = round(h - g_mid - b.frame.size.height / 2);
        if (b.frame.origin.y != y || dx != 0) [b setFrameOrigin:NSMakePoint(b.frame.origin.x + dx, y)];
    }
}

// The strip's height, the line its lights stand on and where the first is, and an x range in it that stays clickable.
void final_window_chrome(float h, float mid, float lead, float a0, float a1) {
    bool moved = h != g_strip || mid != g_mid || lead != g_lead;
    g_strip = h; g_mid = mid; g_lead = lead; g_a0 = a0; g_a1 = a1;
    if (moved && g_win) place_lights(g_win);
}

void final_window_hole(int32_t k, float a0, float a1) {
    if (k >= 0 && k < HOLES) { g_holes[k][0] = a0; g_holes[k][1] = a1; }
}

// Where the lights are, in the window's coordinates: a press there is theirs, not the strip's.
static NSRect lights_rect(NSWindow *win) {
    NSRect all = NSZeroRect;
    for (NSWindowButton k = NSWindowCloseButton; k <= NSWindowZoomButton; k++) {
        NSButton *b = [win standardWindowButton:k];
        if (b && !b.hidden) all = NSUnionRect(all, [b convertRect:b.bounds toView:nil]);
    }
    return NSInsetRect(all, -4, -4);
}

static bool in_strip(NSWindow *win, NSEvent *e) {
    NSView *content = win.contentView;
    if (!content) return false;
    NSPoint p = e.locationInWindow;
    CGFloat top = content.bounds.size.height - p.y;
    if (top < 0 || top > g_strip) return false;
    if ((win.styleMask & NSWindowStyleMaskFullScreen) == 0 && NSPointInRect(p, lights_rect(win))) return false;
    if (p.x >= g_a0 && p.x <= g_a1) return false;
    for (int k = 0; k < HOLES; k++) if (g_holes[k][1] > g_holes[k][0] && p.x >= g_holes[k][0] && p.x <= g_holes[k][1]) return false;
    return true;
}

// The Dock's and the app switcher's icon: a bare executable has no bundle to carry one, so it is
// `assets/brand/Final.icns` beside the executable, else under the current directory, as the
// fonts are found. Only the window sets it; the servers never load an image.
static void set_icon(void) {
    NSString *rel = @"assets/brand/Final.icns";
    NSString *dir = NSBundle.mainBundle.executablePath.stringByResolvingSymlinksInPath.stringByDeletingLastPathComponent;
    NSImage *icon = [[NSImage alloc] initWithContentsOfFile:[dir stringByAppendingPathComponent:rel]] ?: [[NSImage alloc] initWithContentsOfFile:rel];
    if (icon) NSApp.applicationIconImage = icon;
}

// With FINAL_DEBUG=1 (a window run to test, on another HOME) the window keeps its frame and its
// preferences apart from those of the window people use: a bare executable's defaults are one
// domain whatever HOME says.
static bool debugging(void) { const char *d = getenv("FINAL_DEBUG"); return d && strcmp(d, "1") == 0; }
// A test window that stays out of sight (FINAL_DEBUG=1 with FINAL_HIDE=1).
static bool hidden(void) { const char *h = getenv("FINAL_HIDE"); return debugging() && h && strcmp(h, "1") == 0; }
static NSString *frame_name(void) { return debugging() ? @"FinalMainDebug" : @"FinalMain"; }
// A test window (FINAL_HIDE) never takes the keyboard, not even for a frame. `ui` shows a
// window by making it key and activating the app, before the first frame's setup could put it
// out of sight, so keys typed in another app went to it as it opened. So from the process's
// start, before `ui` makes the app or its window: its policy is an accessory's (no Dock icon)
// whatever it asks, it never becomes the active app, no window of it can become key, and one
// ordered to the front goes under the desktop instead. Were it to become active or a window key
// all the same, a line of `$HOME/.final/focus` says so.
static IMP g_policy_imp = NULL;
static BOOL hidden_policy(id self, SEL cmd, NSApplicationActivationPolicy p) {
    (void)p;
    return ((BOOL (*)(id, SEL, NSApplicationActivationPolicy))g_policy_imp)(self, cmd, NSApplicationActivationPolicyAccessory);
}
static void hidden_activate(id self, SEL cmd, BOOL others) { (void)self; (void)cmd; (void)others; }
static void hidden_activate_plain(id self, SEL cmd) { (void)self; (void)cmd; }
static BOOL hidden_no_key(id self, SEL cmd) { (void)self; (void)cmd; return NO; }
// Right under the desktop is where macOS 27 has the window over the wallpaper.
static void under_desktop(NSWindow *w) {
    [w setLevel:CGWindowLevelForKey(kCGMinimumWindowLevelKey)];
    [w orderBack:nil];
}
static void hidden_front(id self, SEL cmd, id sender) { (void)cmd; (void)sender; under_desktop(self); }
static void hidden_front_plain(id self, SEL cmd) { (void)cmd; under_desktop(self); }
static void hidden_noted(NSString *what) {
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@".final/focus"];
    FILE *f = fopen(path.fileSystemRepresentation, "a");
    if (!f) return;
    fprintf(f, "%s\n", what.UTF8String);
    fclose(f);
}
static void hidden_swap(Class c, SEL sel, IMP imp) {
    Method m = class_getInstanceMethod(c, sel);
    if (m) method_setImplementation(m, imp);
}
__attribute__((constructor)) static void hide_from_start(void) {
    if (!hidden()) return;
    Method policy = class_getInstanceMethod(NSApplication.class, @selector(setActivationPolicy:));
    if (policy) g_policy_imp = method_setImplementation(policy, (IMP)hidden_policy);
    hidden_swap(NSApplication.class, @selector(activateIgnoringOtherApps:), (IMP)hidden_activate);
    hidden_swap(NSApplication.class, @selector(activate), (IMP)hidden_activate_plain);
    hidden_swap(NSWindow.class, @selector(canBecomeKeyWindow), (IMP)hidden_no_key);
    hidden_swap(NSWindow.class, @selector(makeKeyAndOrderFront:), (IMP)hidden_front);
    hidden_swap(NSWindow.class, @selector(orderFront:), (IMP)hidden_front);
    hidden_swap(NSWindow.class, @selector(orderFrontRegardless), (IMP)hidden_front_plain);
    for (NSNotificationName n in @[NSApplicationDidBecomeActiveNotification, NSWindowDidBecomeKeyNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *note) { hidden_noted(note.name); }];
    }
}

// Restarted into an update with nobody asking (MarrowKit's `update` says so by MARROW_BEHIND): `ui` brings the app
// to the front with its window, so until that window has stood two seconds, or the person comes to it, nothing does.
static IMP g_ahead = NULL, g_ahead_plain = NULL;
static void ahead_again(void) {
    if (!g_ahead) return;
    hidden_swap(NSApplication.class, @selector(activateIgnoringOtherApps:), g_ahead);
    hidden_swap(NSApplication.class, @selector(activate), g_ahead_plain);
    g_ahead = NULL;
}
__attribute__((constructor)) static void behind_from_start(void) {
    if (!getenv("MARROW_BEHIND")) return;
    unsetenv("MARROW_BEHIND");
    if (hidden()) return;
    g_ahead = class_getMethodImplementation(NSApplication.class, @selector(activateIgnoringOtherApps:));
    g_ahead_plain = class_getMethodImplementation(NSApplication.class, @selector(activate));
    hidden_swap(NSApplication.class, @selector(activateIgnoringOtherApps:), (IMP)hidden_activate);
    hidden_swap(NSApplication.class, @selector(activate), (IMP)hidden_activate_plain);
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *note) { (void)note; ahead_again(); }];
}

static NSUserDefaults *prefs(void) {
    static NSUserDefaults *debug = nil;
    if (!debugging()) return NSUserDefaults.standardUserDefaults;
    if (!debug) debug = [[NSUserDefaults alloc] initWithSuiteName:@"final.debug"];
    return debug;
}

int32_t final_window_setup(void) {
    if (g_monitor) return 1;
    NSWindow *win = nil;
    for (NSWindow *w in NSApp.windows) {
        if ((w.styleMask & NSWindowStyleMaskTitled) && w.isVisible) { win = w; break; }
    }
    if (!win) return 0;
    set_icon();
    // One opened for a chat dragged out of another (shell_commands.blood's TORN) keeps no frame: where it is
    // is not where the next window opens.
    if (![NSProcessInfo.processInfo.arguments containsObject:@"--torn"]) [win setFrameAutosaveName:frame_name()];
    g_win = win;
    place_lights(win);
    for (NSNotificationName n in @[NSWindowDidResizeNotification, NSWindowDidEndLiveResizeNotification, NSWindowDidExitFullScreenNotification, NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification, NSWindowDidChangeBackingPropertiesNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:n object:win queue:nil usingBlock:^(NSNotification *note) { place_lights(note.object); }];
    }

    // Opened from a terminal, the window comes to the front, ready to type in. A test window
    // (FINAL_DEBUG=1 with FINAL_HIDE=1) stays where no one sees it instead: under the desktop,
    // never in front, with no Dock icon, so it takes neither the screen nor the keys from the
    // person at this Mac (`hide_from_start` holds it so from the first event on); the inject
    // lines still drive it and screencapture -l still shoots it.
    if (hidden()) {
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        under_desktop(win);
    } else if (g_ahead) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ ahead_again(); });
    } else {
        [NSApp activateIgnoringOtherApps:YES];
        [win makeKeyAndOrderFront:nil];
    }
    g_monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *e) {
        final_menu_press_ours(1, 1);
        NSWindow *w = e.window;
        if (e.modifierFlags & NSEventModifierFlagControl) return e;
        if (!w || !(w.styleMask & NSWindowStyleMaskTitled) || !in_strip(w, e)) return e;
        if (e.clickCount == 2) {
            NSString *action = [NSUserDefaults.standardUserDefaults stringForKey:@"AppleActionOnDoubleClick"];
            if ([action isEqualToString:@"Minimize"]) [w performMiniaturize:nil];
            else if (![action isEqualToString:@"None"]) [w performZoom:nil];
            return nil;
        }
        [w performWindowDragWithEvent:e];
        return nil;
    }];
    return 1;
}

// Context menus: a right click (or a Control-click) in the window is held back from `ui`, which
// has none, and kept until the window asks what lies under it and shows a menu there.
static NSEvent *g_click = nil;
static NSEvent *g_middle = nil;
static NSEvent *g_down = nil;
static NSInteger g_picked = -1;
static id g_clicks = nil;

@interface FinalContextTarget : NSObject
- (void)pick:(NSMenuItem *)sender;
@end

@implementation FinalContextTarget
- (void)pick:(NSMenuItem *)sender { g_picked = sender.tag; }
@end

static id g_context_target = nil;

// A context menu's item, said as `tag` once picked.
static NSMenuItem *pick_item(NSString *title, NSInteger tag, NSString *key) {
    if (!g_context_target) g_context_target = [[FinalContextTarget alloc] init];
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(pick:) keyEquivalent:key];
    item.target = g_context_target;
    item.tag = tag;
    return item;
}

// Where `e` fell, `x << 32 | y` in points from its window's content's top left.
static int64_t click_point(NSEvent *e) {
    NSPoint p = e.locationInWindow;
    return (MAX(0, (int64_t)lround(p.x)) << 32) | MAX(0, (int64_t)lround(e.window.contentView.bounds.size.height - p.y));
}

// Where the last right click fell, `x << 32 | y` in points from the content's top left; -1 when
// there was none since the last call.
int64_t final_menu_context_take(void) {
    if (!g_clicks) {
        g_clicks = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskRightMouseDown | NSEventMaskLeftMouseDown | NSEventMaskOtherMouseDown handler:^NSEvent *(NSEvent *e) {
            NSWindow *w = e.window;
            if (!w || !(w.styleMask & NSWindowStyleMaskTitled) || !w.contentView) return e;
            // A middle click is kept for the window to read (a tab it closes, a row it opens in one).
            if (e.type == NSEventTypeOtherMouseDown) {
                if (e.buttonNumber == 2) g_middle = e;
                return e;
            }
            // A left press is kept too, for the window to give one in a transcript's margin to
            // the text at its edge (`margin_press`).
            if (e.type == NSEventTypeLeftMouseDown && !(e.modifierFlags & NSEventModifierFlagControl)) {
                g_down = e;
                return e;
            }
            g_click = e;
            return nil;
        }];
    }
    if (!g_click) return -1;
    if (!g_click.window.isVisible) { g_click = nil; return -1; }
    return click_point(g_click);
}

// Where the last middle click fell, as `final_menu_context_take` gives a right click's; -1 when
// there was none since the last call.
int64_t final_menu_middle_take(void) {
    NSEvent *e = g_middle;
    g_middle = nil;
    if (!e || !e.window.contentView || !e.window.isVisible) return -1;
    return click_point(e);
}

// Where the last left press fell, as `final_menu_context_take` gives a right click's; -1 when
// there was none since the last call.
static int32_t g_down_kind = 0;
int64_t final_menu_down_take(void) {
    NSEvent *e = g_down;
    g_down = nil;
    if (e) g_down_kind = (int32_t)MAX(1, MIN(255, e.clickCount)) | (e.modifierFlags & NSEventModifierFlagShift ? 256 : 0);
    if (!e || !e.window.contentView || !e.window.isVisible) return -1;
    return click_point(e);
}

// The press `final_menu_down_take` gave last: its click count, and 256 with Shift held.
int32_t final_menu_down_kind(void) { return g_down_kind; }

// Whether the left button, which is `down` or not, is held by a press of this app's: one that `came` to it and
// has not been let go. AppKit says only whether it is down, for a press in any app on the Mac, and taken for
// this window's that one would close what is open here.
int32_t final_menu_press_ours(int32_t came, int32_t down) {
    static bool ours = false;
    ours = down && (ours || came);
    return ours ? 1 : 0;
}

// 1 while the left mouse button is down on a press of this app's.
static bool g_debug_held = false;
int32_t final_menu_mouse_held(void) {
    int32_t ours = final_menu_press_ours(0, ([NSEvent pressedMouseButtons] & 1) ? 1 : 0);
    return g_debug_held || ours ? 1 : 0;
}

// Debugging only (`menushow`): a right click at `x`, `y` (points from the content's top left) as
// the window would take one, its menu closing by itself after `secs`, so it can be captured.
static double g_menu_debug_close = 0;
void final_menu_debug_click(double x, double y, double secs) {
    NSWindow *w = main_window();
    if (!w) return;
    NSPoint at = NSMakePoint(x, w.contentView.bounds.size.height - y);
    g_click = [NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:at modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime
        windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1.0];
    g_menu_debug_close = secs;
}

// Shows a context menu at the last right click: `items` are its lines (UTF-8, `len` bytes), "-" a
// separator, else a title and after it, apart by tabs, an SF Symbol's name, "off" for an item that
// cannot be done now, its key (as the menu bar's) and "1" for a check (`menu_lines` in context_menu.blood). Gives the line picked, or -1 when the menu
// closed without a pick.
int32_t final_menu_context_show(const uint8_t *items, uint64_t len) {
    NSEvent *e = g_click;
    g_click = nil;
    if (!e || !e.window.contentView) return -1;
    @autoreleasepool {
        NSString *all = utf8_string(items, len);
        if (!all.length) return -1;
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
        menu.autoenablesItems = NO;
        NSInteger tag = 0;
        for (NSString *title in [all componentsSeparatedByString:@"\n"]) {
            if ([title isEqualToString:@"-"]) [menu addItem:[NSMenuItem separatorItem]];
            else {
                NSArray<NSString *> *parts = [title componentsSeparatedByString:@"\t"];
                NSEventModifierFlags mask = 0;
                NSString *key = parts.count > 3 ? key_equivalent(parts[3], &mask) : @"";
                NSMenuItem *item = pick_item(parts[0], tag, key);
                if (parts.count > 1 && parts[1].length) item.image = [NSImage imageWithSystemSymbolName:parts[1] accessibilityDescription:nil];
                if (parts.count > 2 && [parts[2] isEqualToString:@"off"]) item.enabled = NO;
                if (key.length) item.keyEquivalentModifierMask = mask;
                if (parts.count > 4 && [parts[4] isEqualToString:@"1"]) item.state = NSControlStateValueOn;
                [menu addItem:item];
            }
            tag += 1;
        }
        g_picked = -1;
        if (g_menu_debug_close > 0) {
            [menu performSelector:@selector(cancelTracking) withObject:nil afterDelay:g_menu_debug_close inModes:@[NSEventTrackingRunLoopMode, NSDefaultRunLoopMode]];
            g_menu_debug_close = 0;
        }
        [NSMenu popUpContextMenu:menu withEvent:e forView:e.window.contentView];
        return (int32_t)g_picked;
    }
}

// Presses ⌘ and a letter (`key`, UTF-8, `len` bytes: c, x, v or a; a capital adds ⇧) in the key
// window, as the keyboard would: a context menu's Copy, Quote, Cut, Paste and Select All do what
// their keys do.
void final_menu_post_key(const uint8_t *key, uint64_t len) {
    // A window kept out of sight (FINAL_HIDE) is never key nor main: its own, all the same.
    NSWindow *w = NSApp.keyWindow ?: NSApp.mainWindow ?: main_window();
    if (!w || len != 1) return;
    char k = (char)key[0];
    BOOL shift = k >= 'A' && k <= 'Z';
    char low = shift ? (char)(k - 'A' + 'a') : k;
    unsigned short code = low == 'c' ? 8 : low == 'x' ? 7 : low == 'v' ? 9 : low == 'a' ? 0 : 0xFFFF;
    if (code == 0xFFFF) return;
    NSEventModifierFlags mods = NSEventModifierFlagCommand | (shift ? NSEventModifierFlagShift : 0);
    NSString *ch = [NSString stringWithFormat:@"%c", k];
    NSString *bare = [NSString stringWithFormat:@"%c", low];
    NSEventType types[2] = {NSEventTypeKeyDown, NSEventTypeKeyUp};
    for (int i = 0; i < 2; i++) {
        NSEvent *e = [NSEvent keyEventWithType:types[i] location:NSZeroPoint modifierFlags:mods timestamp:NSProcessInfo.processInfo.systemUptime
            windowNumber:w.windowNumber context:nil characters:ch charactersIgnoringModifiers:bare isARepeat:NO keyCode:code];
        if (e) [NSApp postEvent:e atStart:NO];
    }
}

// Debugging only: a key as the keyboard gives it, an NSEvent in the app's own queue: `code` its
// virtual key, `mods` 1 ⌘, 2 ⇧, 4 ⌥, 8 ⌃, `text` what it types.
void final_menu_debug_key(int32_t code, int32_t mods, const uint8_t *text, uint64_t len) {
    @autoreleasepool {
        NSWindow *w = main_window();
        NSString *s = [[NSString alloc] initWithBytes:text length:(NSUInteger)len encoding:NSUTF8StringEncoding];
        if (!w || !s) return;
        NSEventModifierFlags m = (mods & 1 ? NSEventModifierFlagCommand : 0) | (mods & 2 ? NSEventModifierFlagShift : 0) | (mods & 4 ? NSEventModifierFlagOption : 0) | (mods & 8 ? NSEventModifierFlagControl : 0);
        // A test window out of sight is never key, where NSApp gives a key to no one: a hosted view that has
        // the keyboard is given it here as NSApp would, the menu bar and the views asked for a ⌘ key first.
        bool alone = hidden() && final_show_has_keys();
        NSEventType types[2] = {NSEventTypeKeyDown, NSEventTypeKeyUp};
        for (int i = 0; i < 2; i++) {
            NSEvent *e = [NSEvent keyEventWithType:types[i] location:NSZeroPoint modifierFlags:m timestamp:NSProcessInfo.processInfo.systemUptime
                windowNumber:w.windowNumber context:nil characters:s charactersIgnoringModifiers:s isARepeat:NO keyCode:(unsigned short)code];
            if (!e) continue;
            if (!alone) [NSApp postEvent:e atStart:NO];
            else if (i == 0 && (mods & 1) && ([NSApp.mainMenu performKeyEquivalent:e] || [w performKeyEquivalent:e])) return;
            else [w sendEvent:e];
        }
    }
}

// Debugging only: chooses the menu bar's item titled `title` (Edit ▸ Copy, Select All…) as a
// click in the menu would: asked of its target (an item with none: the first that takes its action
// from the window's first responder up, else the app) whether it is on, then its action sent there.
// 1 when it was on and done, 0 when off, -1 when there is no such item.
int32_t final_menu_debug_item(const uint8_t *title, uint64_t len) {
    NSString *want = [[NSString alloc] initWithBytes:title length:(NSUInteger)len encoding:NSUTF8StringEncoding];
    NSWindow *w = main_window();
    if (!want || !w) return -1;
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        for (NSMenuItem *item in top.submenu.itemArray) {
            if (![item.title isEqualToString:want] || !item.action) continue;
            id to = item.target;
            for (NSResponder *r = w.firstResponder; !to && r; r = r.nextResponder) if ([r respondsToSelector:item.action]) to = r;
            if (!to) to = NSApp;
            BOOL on = [to respondsToSelector:item.action];
            if (on && [to respondsToSelector:@selector(validateMenuItem:)]) on = [(id<NSMenuItemValidation>)to validateMenuItem:item];
            else if (on && [to respondsToSelector:@selector(validateUserInterfaceItem:)]) on = [(id<NSUserInterfaceValidations>)to validateUserInterfaceItem:item];
            return on && [NSApp sendAction:item.action to:to from:item] ? 1 : 0;
        }
    }
    return -1;
}

// Paths a reply names, opened as macOS would: a file in its default app, a folder in Finder.

// The URL that opens `path` at a line in the app `app` (its bundle at that URL), for the
// editors whose own URL scheme takes one, and only when that scheme is theirs on this Mac; nil
// for any other app.
static NSURL *line_url(NSURL *app, NSString *path, int32_t line, int32_t col) {
    NSString *bundle = [NSBundle bundleWithURL:app].bundleIdentifier ?: @"";
    int32_t c = col > 0 ? col : 1;
    NSDictionary<NSString *, NSString *> *file_schemes = @{
        @"com.microsoft.VSCode": @"vscode", @"com.microsoft.VSCodeInsiders": @"vscode-insiders", @"com.vscodium": @"vscodium",
        @"com.todesktop.230313mzl4w4u92": @"cursor", @"com.exafunction.windsurf": @"windsurf", @"dev.zed.Zed": @"zed",
    };
    NSURLComponents *u = [[NSURLComponents alloc] init];
    NSString *scheme = file_schemes[bundle];
    if (scheme) {
        // vscode://file/<path>:<line>:<column>, and the same for its kin and Zed.
        u.scheme = scheme;
        u.host = @"file";
        u.path = [NSString stringWithFormat:@"%@:%d:%d", path, line, c];
    } else {
        NSString *q = nil;
        if ([bundle hasPrefix:@"com.sublimetext."]) q = @"subl";
        else if ([bundle isEqualToString:@"com.macromates.TextMate"]) q = @"txmt";
        else if ([bundle isEqualToString:@"com.barebones.bbedit"]) q = @"x-bbedit";
        if (!q) return nil;
        u.scheme = q;
        u.host = @"open";
        u.queryItems = @[
            [NSURLQueryItem queryItemWithName:@"url" value:[NSURL fileURLWithPath:path].absoluteString],
            [NSURLQueryItem queryItemWithName:@"line" value:[NSString stringWithFormat:@"%d", line]],
            [NSURLQueryItem queryItemWithName:@"column" value:[NSString stringWithFormat:@"%d", c]],
        ];
    }
    NSURL *url = u.URL;
    if (!url) return nil;
    NSURL *handler = [NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:url];
    if (!handler || ![handler isEqual:app]) return nil;
    return url;
}

// Whether the file at `path` reads as text: UTF-8 with no zero byte in its first 8 KB (a character
// cut at their end allowed for). An empty file is text.
static BOOL reads_as_text(NSString *path) {
    NSData *d = [[NSFileHandle fileHandleForReadingAtPath:path] readDataUpToLength:8192 error:nil];
    if (!d) return NO;
    if (d.length && memchr(d.bytes, 0, d.length)) return NO;
    for (NSUInteger cut = 0; cut < 4 && cut <= d.length; cut++) {
        if ([[NSString alloc] initWithBytes:d.bytes length:d.length - cut encoding:NSUTF8StringEncoding]) return YES;
        if (d.length < 8192) return NO;
    }
    return NO;
}

// The editors a text file no app claims opens in: the ones `line_url` knows that are on this Mac,
// those running first, then the apps macOS opens source code and plain text with.
static NSArray<NSURL *> *text_apps(void) {
    NSWorkspace *ws = NSWorkspace.sharedWorkspace;
    NSMutableArray<NSURL *> *out = [NSMutableArray array];
    NSUInteger running = 0;
    for (NSString *b in @[@"com.microsoft.VSCode", @"com.todesktop.230313mzl4w4u92", @"dev.zed.Zed", @"com.exafunction.windsurf", @"com.sublimetext.4",
                          @"com.vscodium", @"com.microsoft.VSCodeInsiders", @"com.sublimetext.3", @"com.macromates.TextMate", @"com.barebones.bbedit"]) {
        NSURL *app = [ws URLForApplicationWithBundleIdentifier:b];
        if (!app || [out containsObject:app]) continue;
        if ([NSRunningApplication runningApplicationsWithBundleIdentifier:b].count) [out insertObject:app atIndex:running++]; else [out addObject:app];
    }
    for (UTType *t in @[UTTypeSourceCode, UTTypePlainText]) {
        NSURL *app = [ws URLForApplicationToOpenContentType:t];
        if (app && ![out containsObject:app]) [out addObject:app];
    }
    return out;
}

// The app `file` opens in: its default one, else, for a file that reads as text (a source file of a
// language macOS does not know), an editor; nil where there is none.
static NSURL *app_for(NSURL *file) {
    return [NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:file] ?: (reads_as_text(file.path) ? text_apps().firstObject : nil);
}

// Opens `path` in its app; a file no app opens shows in Finder, rather than macOS's question.
static void open_file(NSString *path, int32_t line, int32_t col) {
    NSWorkspace *ws = NSWorkspace.sharedWorkspace;
    NSURL *file = [NSURL fileURLWithPath:path];
    NSURL *app = app_for(file);
    if (!app) { [ws activateFileViewerSelectingURLs:@[file]]; return; }
    NSURL *at = line > 0 ? line_url(app, path, line, col) : nil;
    if (at) [ws openURL:at];
    else [ws openURLs:@[file] withApplicationAtURL:app configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
}

static void reveal_file(NSString *path) {
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:path]]];
}

// 1 while Command is held.
int32_t final_menu_cmd_held(void) {
    return (NSEvent.modifierFlags & NSEventModifierFlagCommand) ? 1 : 0;
}

// Opens the file or folder at `path` (UTF-8, `len` bytes) as Finder would, at `line` and
// `col` in the editors that take one; with `reveal`, shows it selected in Finder instead.
void final_menu_open_path(const uint8_t *path, uint64_t len, int32_t line, int32_t col, int32_t reveal) {
    @autoreleasepool {
        NSString *p = utf8_string(path, len);
        if (!p.length) return;
        if (reveal) reveal_file(p); else open_file(p, line, col);
    }
}

// A path's menu, at the last right click or else at the pointer: Open, Reveal in Finder, Open
// With and its apps, and Copy Path; for `far` (a path on another machine) Copy Path alone. What
// is picked is done here, and said: 1 Open, 2 Reveal, 3 Copy Path, 4 Open With, 0 nothing.
int32_t final_menu_path_show(const uint8_t *path, uint64_t len, int32_t line, int32_t col, int32_t far) {
    @autoreleasepool {
        NSString *p = utf8_string(path, len);
        if (!p.length) return 0;
        NSEvent *e = g_click;
        g_click = nil;
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
        menu.autoenablesItems = NO;
        NSArray<NSURL *> *apps = @[];
        BOOL folder = NO;
        if (!far) {
            [NSFileManager.defaultManager fileExistsAtPath:p isDirectory:&folder];
            [menu addItem:pick_item(@"Open", 1, @"")];
            NSMenuItem *reveal = pick_item(@"Reveal in Finder", 2, @"");
            reveal.image = [NSImage imageWithSystemSymbolName:@"folder" accessibilityDescription:nil];
            [menu addItem:reveal];
            if (!folder) {
                NSURL *file = [NSURL fileURLWithPath:p];
                NSURL *main = app_for(file);
                if (@available(macOS 12.0, *)) apps = [NSWorkspace.sharedWorkspace URLsForApplicationsToOpenURL:file];
                if (!apps.count && reads_as_text(p)) apps = text_apps();
                if (apps.count) {
                    NSMenu *with = [[NSMenu alloc] initWithTitle:@"Open With"];
                    with.autoenablesItems = NO;
                    for (NSUInteger k = 0; k < apps.count && k < 40; k++) {
                        NSString *name = [NSFileManager.defaultManager displayNameAtPath:apps[k].path];
                        if ([apps[k] isEqual:main]) name = [name stringByAppendingString:@" (default)"];
                        NSMenuItem *i = pick_item(name, 100 + (NSInteger)k, @"");
                        NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:apps[k].path];
                        icon.size = NSMakeSize(16, 16);
                        i.image = icon;
                        [with addItem:i];
                    }
                    NSMenuItem *holder = [[NSMenuItem alloc] initWithTitle:@"Open With" action:nil keyEquivalent:@""];
                    holder.submenu = with;
                    [menu addItem:holder];
                }
            }
            [menu addItem:[NSMenuItem separatorItem]];
        }
        NSMenuItem *copy = pick_item(@"Copy Path", 3, @"");
        copy.image = [NSImage imageWithSystemSymbolName:@"doc.on.doc" accessibilityDescription:nil];
        [menu addItem:copy];
        g_picked = -1;
        NSWindow *w = e.window ?: (NSApp.keyWindow ?: NSApp.mainWindow);
        if (e && e.window.contentView) [NSMenu popUpContextMenu:menu withEvent:e forView:e.window.contentView];
        else if (w.contentView) [menu popUpMenuPositioningItem:nil atLocation:[w.contentView convertPoint:w.mouseLocationOutsideOfEventStream fromView:nil] inView:w.contentView];
        NSInteger k = g_picked;
        if (k == 1) open_file(p, line, col);
        else if (k == 2) reveal_file(p);
        else if (k == 3) {
            [NSPasteboard.generalPasteboard clearContents];
            [NSPasteboard.generalPasteboard setString:p forType:NSPasteboardTypeString];
        } else if (k >= 100 && (NSUInteger)(k - 100) < apps.count) {
            [NSWorkspace.sharedWorkspace openURLs:@[[NSURL fileURLWithPath:p]] withApplicationAtURL:apps[(NSUInteger)(k - 100)]
                configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
            return 4;
        } else return 0;
        return (int32_t)k;
    }
}

static NSString *pref_key(int32_t key) { return [NSString stringWithFormat:@"final.pref.%d", key]; }

float final_pref_get(int32_t key) {
    return [prefs() floatForKey:pref_key(key)];
}

void final_pref_set(int32_t key, float value) {
    [prefs() setFloat:value forKey:pref_key(key)];
}

// Draws `img`, `w` by `h` pixels, as a PNG at `path`, scaled down so neither side passes `side`;
// 1 on success.
static int32_t write_png(NSImage *img, double w, double h, int32_t side, NSString *path) {
    if (!img || !path || w <= 0 || h <= 0) return 0;
    double k = (w > side || h > side) ? (double)side / MAX(w, h) : 1.0;
    NSInteger tw = MAX(1, (NSInteger)lround(w * k)), th = MAX(1, (NSInteger)lround(h * k));
    NSBitmapImageRep *out = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:tw pixelsHigh:th
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    if (!out) return 0;
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:out];
    NSGraphicsContext.currentContext.imageInterpolation = NSImageInterpolationHigh;
    [img drawInRect:NSMakeRect(0, 0, tw, th) fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1.0];
    [NSGraphicsContext restoreGraphicsState];
    NSData *png = [out representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [png writeToFile:path atomically:YES] ? 1 : 0;
}

// 1 when the clipboard holds an image and no text, so ⌘V attaches the image.
int32_t final_clip_image(void) {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    if ([pb availableTypeFromArray:@[NSPasteboardTypeString]]) return 0;
    return [pb availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF]] ? 1 : 0;
}

// Writes the clipboard's image as a PNG at `path` (UTF-8, `len` bytes), scaled down so neither
// side passes `side` pixels; 1 on success.
int32_t final_clip_png(const uint8_t *path, uint64_t len, int32_t side) {
    @autoreleasepool {
        NSImage *img = [[NSImage alloc] initWithPasteboard:NSPasteboard.generalPasteboard];
        NSBitmapImageRep *rep = nil;
        for (NSImageRep *r in img.representations) {
            if ([r isKindOfClass:[NSBitmapImageRep class]]) { rep = (NSBitmapImageRep *)r; break; }
        }
        NSInteger w = rep ? rep.pixelsWide : (NSInteger)img.size.width;
        NSInteger h = rep ? rep.pixelsHigh : (NSInteger)img.size.height;
        return write_png(img, w, h, side, utf8_string(path, len));
    }
}

// The clipboard's text written as UTF-8 to `path`, 1 on success.
int32_t final_clip_save(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSString *s = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
        return s && write_to(s, path, len) ? 1 : 0;
    }
}

// The files copied in Finder (file URLs on the clipboard) written as paths, one a line, to
// `path`; gives how many, 0 when it holds none.
int32_t final_clip_files(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSArray<NSURL *> *urls = [NSPasteboard.generalPasteboard readObjectsForClasses:@[[NSURL class]] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        for (NSURL *u in urls) if (u.path) [paths addObject:u.path];
        return paths.count && write_to([paths componentsJoinedByString:@"\n"], path, len) ? (int32_t)paths.count : 0;
    }
}

// The Dock icon: a badge with `unread` (none at 0), and a bounce when `bounce` is set while
// the app is in the background.
void final_window_dock(int32_t unread, int32_t bounce) {
    NSApp.dockTile.badgeLabel = unread > 0 ? [NSString stringWithFormat:@"%d", unread] : nil;
    if (bounce && !NSApp.isActive) [NSApp requestUserAttention:NSInformationalRequest];
}

// The size the window was last left at (its autosaved frame: the content fills it), so that it
// opens at that size and its first frame is laid out for it; 0 when none is saved.
static NSSize saved_size(void) {
    NSArray<NSString *> *f = [[NSUserDefaults.standardUserDefaults stringForKey:[@"NSWindow Frame " stringByAppendingString:frame_name()]] componentsSeparatedByString:@" "];
    return f.count < 4 ? NSZeroSize : NSMakeSize(f[2].doubleValue, f[3].doubleValue);
}
float final_window_saved_w(void) { return saved_size().width; }
float final_window_saved_h(void) { return saved_size().height; }

// 1 while macOS shows the dark appearance, 0 for the light one.
int32_t final_window_dark(void) {
    NSAppearanceName n = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [n isEqualToString:NSAppearanceNameDarkAqua] ? 1 : 0;
}

// 1 while Final is the app in front.
int32_t final_window_active(void) {
    return NSApp.isActive ? 1 : 0;
}

// 1 while Reduce Motion is on in System Settings › Accessibility › Display.
int32_t final_window_still(void) {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion ? 1 : 0;
}

// What usage events say of the app and this Mac (usage/usage.blood's Common), written to `out` (its
// length given back, 0 for none): 0 the app's version and 1 its build (Final.app's Info.plist;
// none run bare), 2 macOS's major and 3 minor version, 4 the CPU's architecture, 5 the first
// language the person prefers (its code alone: "en", "uk"); and
// for dictation alone, never an event, 7: every language they prefer, in their order, a line each.
int64_t final_window_about(int32_t which, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *s = nil;
        NSOperatingSystemVersion os = NSProcessInfo.processInfo.operatingSystemVersion;
        if (which == 0) s = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"];
        else if (which == 1) s = NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"];
        else if (which == 2) s = [NSString stringWithFormat:@"%ld", (long)os.majorVersion];
        else if (which == 3) s = [NSString stringWithFormat:@"%ld", (long)os.minorVersion];
#if defined(__arm64__)
        else if (which == 4) s = @"arm64";
#else
        else if (which == 4) s = @"x86_64";
#endif
        else if (which == 5) {
            NSString *l = NSLocale.preferredLanguages.firstObject;
            s = l ? [[l componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-_"]] firstObject].lowercaseString : nil;
        }
        else if (which == 6) s = NSBundle.mainBundle.infoDictionary[@"MarrowUpdates"];
        else if (which == 7) s = [NSLocale.preferredLanguages componentsJoinedByString:@"\n"];
        if (![s isKindOfClass:NSString.class]) return 0;
        const char *u = s.UTF8String;
        uint64_t n = u ? strlen(u) : 0;
        if (n > cap) n = cap;
        if (n > 0) memcpy(out, u, n);
        return (int64_t)n;
    }
}

// The login item (login_item.blood): the agent of this bundle, for a copy that is installed, signed by a team, and
// run in the person's own home.
static SMAppService *login_item(void) API_AVAILABLE(macos(13.0)) {
    return [SMAppService agentServiceWithPlistName:@"com.wannabespace.final.login.plist"];
}

static bool login_ours(void) {
    NSString *path = NSBundle.mainBundle.bundlePath;
    if (![path hasSuffix:@".app"] || [path hasPrefix:@"/Volumes/"] || [path containsString:@"/AppTranslocation/"]) return false;
    const char *home = getenv("HOME");
    struct passwd *me = getpwuid(getuid());
    if (!home || !me || strcmp(home, me->pw_dir) != 0 || getenv("FINAL_DEBUG")) return false;
    SecCodeRef code = NULL;
    SecStaticCodeRef still = NULL;
    CFDictionaryRef info = NULL;
    bool team = false;
    if (SecCodeCopySelf(kSecCSDefaultFlags, &code) == errSecSuccess && SecCodeCopyStaticCode(code, kSecCSDefaultFlags, &still) == errSecSuccess && SecCodeCopySigningInformation(still, kSecCSSigningInformation, &info) == errSecSuccess) team = CFDictionaryGetValue(info, kSecCodeInfoTeamIdentifier) != NULL;
    if (info) CFRelease(info);
    if (still) CFRelease(still);
    if (code) CFRelease(code);
    return team;
}

int32_t final_login_state(void) {
    @autoreleasepool {
        if (@available(macOS 13.0, *)) return login_ours() ? (int32_t)login_item().status : -1;
        return -1;
    }
}

int32_t final_login_register(void) {
    @autoreleasepool {
        if (@available(macOS 13.0, *)) return login_ours() && [login_item() registerAndReturnError:nil] ? 1 : 0;
        return 0;
    }
}

// Draws `cg` into `buf` as `tw` by `th` RGBA rows with `q`'s interpolation; whether it could.
static bool draw_rgba(CGImageRef cg, int64_t tw, int64_t th, uint8_t *buf, CGInterpolationQuality q) {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buf, (size_t)tw, (size_t)th, 8, (size_t)tw * 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return false;
    CGContextSetInterpolationQuality(ctx, q);
    CGContextDrawImage(ctx, CGRectMake(0, 0, tw, th), cg);
    CGContextRelease(ctx);
    return true;
}

// A thumbnail of the image file at `path`: scaled to fit `side` points square (twice that in
// pixels), as RGBA rows in `out`. Gives `w << 16 | h` in pixels, or 0 when the file is no
// image; with `cap` too small it writes nothing and only gives the size.
int64_t final_thumb(const uint8_t *path, uint64_t len, int32_t side, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSImage *img = image_at(path, len);
        CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
        if (!cg) return 0;
        double w = (double)CGImageGetWidth(cg), h = (double)CGImageGetHeight(cg);
        if (w <= 0 || h <= 0) return 0;
        double k = MIN(1.0, side * 2.0 / MAX(w, h));
        int64_t tw = MAX(1, (int64_t)lround(w * k)), th = MAX(1, (int64_t)lround(h * k));
        int64_t code = (tw << 16) | th;
        if (!out || cap < (uint64_t)(tw * th * 4)) return code;
        return draw_rgba(cg, tw, th, out, kCGInterpolationHigh) ? code : 0;
    }
}

// The size in points of the image file at `path`, as Preview shows it at actual size (its
// pixels over its resolution: a Retina screenshot's are half its pixels): `w << 16 | h`, or 0.
int64_t final_thumb_points(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSImage *img = image_at(path, len);
        if (!img || img.size.width <= 0 || img.size.height <= 0) return 0;
        int64_t w = MIN(65535, MAX(1, (int64_t)lround(img.size.width))), h = MIN(65535, MAX(1, (int64_t)lround(img.size.height)));
        return (w << 16) | h;
    }
}

// The image viewer's full image, decoded off the main thread (`final_thumb_start`): the newest
// asked for wins, an older one's pixels are let go as they land.
static NSLock *g_full_lock = nil;
static uint8_t *g_full = NULL;
static int64_t g_full_code = 0, g_full_source = 0, g_full_gen = 0, g_full_done = 0;

// Starts decoding the image file at `path` for the viewer: at most `most` pixels on its long
// side and `area` pixels in all; one smaller than `least` on its long side is enlarged by a
// whole factor with no smoothing, so its pixels stay square however far it is zoomed. Gives the
// decode's number.
int64_t final_thumb_start(const uint8_t *path, uint64_t len, int32_t most, int64_t area, int32_t least) {
    if (!g_full_lock) g_full_lock = [NSLock new];
    NSString *p = utf8_string(path, len);
    [g_full_lock lock];
    int64_t gen = ++g_full_gen;
    [g_full_lock unlock];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            uint8_t *buf = NULL;
            int64_t code = -1, source = 0;
            NSImage *img = p ? [[NSImage alloc] initWithContentsOfFile:p] : nil;
            CGImageRef cg = img ? [img CGImageForProposedRect:NULL context:nil hints:nil] : NULL;
            double w = cg ? (double)CGImageGetWidth(cg) : 0, h = cg ? (double)CGImageGetHeight(cg) : 0;
            if (w > 0 && h > 0) {
                source = ((int64_t)MIN(65535.0, w) << 16) | (int64_t)MIN(65535.0, h);
                double k = MIN(1.0, MIN(most / MAX(w, h), sqrt((double)area / (w * h))));
                if (k >= 1.0 && MAX(w, h) < least) k = floor(least / MAX(w, h));
                int64_t tw = MAX(1, (int64_t)lround(w * k)), th = MAX(1, (int64_t)lround(h * k));
                buf = calloc((size_t)(tw * th * 4), 1);
                if (buf && draw_rgba(cg, tw, th, buf, k > 1.0 ? kCGInterpolationNone : kCGInterpolationHigh)) code = (tw << 16) | th;
                else { free(buf); buf = NULL; }
            }
            [g_full_lock lock];
            if (gen == g_full_gen) {
                free(g_full);
                g_full = buf; g_full_code = code; g_full_source = source; g_full_done = gen;
            } else free(buf);
            [g_full_lock unlock];
        }
    });
    return gen;
}

// The newest decode: 0 while it runs, -1 when the file was no image (or is gone); else its
// `w << 16 | h`, its pixels copied into `out` and let go when `cap` holds them.
int64_t final_thumb_ready(uint8_t *out, uint64_t cap) {
    if (!g_full_lock) return 0;
    [g_full_lock lock];
    int64_t code = g_full_done == g_full_gen ? g_full_code : 0;
    if (code > 0 && out && cap >= (uint64_t)((code >> 16) * (code & 65535) * 4)) {
        memcpy(out, g_full, (size_t)((code >> 16) * (code & 65535) * 4));
        free(g_full); g_full = NULL; g_full_code = 0; g_full_done = 0;
    } else if (code < 0 && out) { g_full_code = 0; g_full_done = 0; }
    [g_full_lock unlock];
    return code;
}

// The pixel size of the newest decode's file (`w << 16 | h`), 0 until it is known.
int64_t final_thumb_source(void) {
    if (!g_full_lock) return 0;
    [g_full_lock lock];
    int64_t s = g_full_source;
    [g_full_lock unlock];
    return s;
}

// The pinches on the window since it was last asked, as their magnifications' sum times a
// million (`ui` has no pinch of its own); its watch is set up on the first call.
static double g_magnified = 0;
static id g_magnify_watch = nil;
int64_t final_window_magnify(void) {
    if (!g_magnify_watch) {
        g_magnify_watch = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskMagnify handler:^NSEvent *(NSEvent *e) {
            g_magnified += e.magnification;
            return e;
        }];
    }
    int64_t m = (int64_t)llround(g_magnified * 1000000.0);
    g_magnified = 0;
    return m;
}

// Puts the image file at `path` on the clipboard, as Copy Image does in Preview; 1 on success.
int32_t final_clip_put_image(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSImage *img = image_at(path, len);
        if (!img) return 0;
        NSPasteboard *pb = NSPasteboard.generalPasteboard;
        [pb clearContents];
        return [pb writeObjects:@[img]] ? 1 : 0;
    }
}

// Files dropped on the window, newest last, until the window takes them.
static NSMutableArray<NSString *> *g_drops = nil;

static NSDragOperation final_drag_entered(id self, SEL _cmd, id<NSDraggingInfo> info) {
    (void)self; (void)_cmd;
    return [info.draggingPasteboard canReadObjectForClasses:@[[NSURL class]] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}]
        ? NSDragOperationCopy : NSDragOperationNone;
}

static BOOL final_drag_perform(id self, SEL _cmd, id<NSDraggingInfo> info) {
    (void)self; (void)_cmd;
    NSArray<NSURL *> *urls = [info.draggingPasteboard readObjectsForClasses:@[[NSURL class]] options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    if (!urls.count) return NO;
    if (!g_drops) g_drops = [NSMutableArray array];
    for (NSURL *u in urls) if (u.path) [g_drops addObject:u.path];
    return YES;
}

// Lets the window take dropped files: the window passes drags its views decline to its
// delegate, which learns the two dragging methods here. 1 once set up.
int32_t final_window_drops(void) {
    NSWindow *win = g_win;
    if (!win || !win.delegate) return 0;
    Class c = [(NSObject *)win.delegate class];
    class_addMethod(c, @selector(draggingEntered:), (IMP)final_drag_entered, "Q@:@");
    class_addMethod(c, @selector(draggingUpdated:), (IMP)final_drag_entered, "Q@:@");
    class_addMethod(c, @selector(performDragOperation:), (IMP)final_drag_perform, "c@:@");
    [win registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    return 1;
}

// Writes the dropped files' paths, one a line, to `path` and forgets them; gives how many.
int32_t final_window_take_drops(const uint8_t *path, uint64_t len) {
    if (!g_drops.count) return 0;
    @autoreleasepool {
        NSString *all = [g_drops componentsJoinedByString:@"\n"];
        int32_t n = (int32_t)g_drops.count;
        [g_drops removeAllObjects];
        return write_to(all, path, len) ? n : 0;
    }
}

// Converts the image file at `src` to a PNG at `dst`, sides at most `side` pixels; 1 on success.
int32_t final_window_png(const uint8_t *src, uint64_t slen, const uint8_t *dst, uint64_t dlen, int32_t side) {
    @autoreleasepool {
        NSImage *img = image_at(src, slen);
        CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
        if (!cg) return 0;
        return write_png(img, (double)CGImageGetWidth(cg), (double)CGImageGetHeight(cg), side, utf8_string(dst, dlen));
    }
}

// Debugging only: sets the window's content to `w` by `h` points, as a drag of its corner would.
void final_window_debug_size(float w, float h) {
    [main_window() setContentSize:NSMakeSize(w, h)];
}

// Debugging only: drags the window's bottom-right corner until its content is w by h points, in
// `steps` steps `ms` apart, through AppKit's own live-resize loop, as a hand on the mouse
// would. The mouse events are posted to this app's own queue, never to the system, so the
// pointer never moves and no other window sees them. With `shots` 1 the window as the window
// server shows it after each step is saved as ~/.final/shots/drag-<n>.png, a line of
// ~/.final/drag noting each: its number, the window's content size then, and whether AppKit was
// in a live resize.
static NSTimer *g_drag = nil;
static int g_drag_shot = 0;

static void drag_note(NSWindow *win, int step, int shots) {
    NSString *home = NSProcessInfo.processInfo.environment[@"HOME"];
    NSSize s = win.contentView.frame.size;
    NSString *line = [NSString stringWithFormat:@"%d step %d content %.0f %.0f live %d\n", ++g_drag_shot, step, s.width, s.height, win.inLiveResize ? 1 : 0];
    NSString *log = [home stringByAppendingPathComponent:@".final/drag"];
    NSFileHandle *f = [NSFileHandle fileHandleForWritingAtPath:log];
    if (!f) { [[NSFileManager defaultManager] createFileAtPath:log contents:nil attributes:nil]; f = [NSFileHandle fileHandleForWritingAtPath:log]; }
    [f seekToEndOfFile];
    [f writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [f closeFile];
    if (!shots) return;
    NSString *png = [home stringByAppendingPathComponent:[NSString stringWithFormat:@".final/shots/drag-%d.png", g_drag_shot]];
    // Waited on without turning the run loop, which would take the drag's next events in here.
    char wid[32];
    snprintf(wid, sizeof wid, "-l%ld", (long)win.windowNumber);
    char *argv[] = { "screencapture", wid, "-o", "-x", (char *)png.fileSystemRepresentation, NULL };
    pid_t pid;
    if (posix_spawn(&pid, "/usr/sbin/screencapture", NULL, NULL, argv, *_NSGetEnviron()) == 0) waitpid(pid, NULL, 0);
}

static NSEvent *drag_event(NSEventType type, NSWindow *win, NSPoint at) {
    return [NSEvent mouseEventWithType:type location:at modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:win.windowNumber context:nil eventNumber:0 clickCount:1 pressure:type == NSEventTypeLeftMouseUp ? 0.0 : 1.0];
}

// Debugging only (`nsmove`, `nsclick`): the pointer as a hand moves it, real NSEvents in the app's own
// queue, so they go the way a mouse's do (the monitors, the view, the shell) with the person's
// pointer left alone. A move glides there from where the last ended, an event every 8 ms; with
// `press` it then presses for that many ms and lets go `slip` points away.
//
// AppKit holds a press in the title strip of a window that is not key for half a second (it may be a
// drag of a window behind), and a test window out of sight never is key: from the first such event on
// it answers that it is, so a press there goes as it does in the window a person works in.
static BOOL answers_key(id self, SEL s) { (void)self; (void)s; return YES; }
void final_window_debug_mouse(float x, float y, int32_t press, float slip) {
    static NSPoint last = {0, 0};
    static bool said = false;
    NSWindow *win = main_window();
    if (!win) return;
    if (hidden() && !said) {
        said = true;
        class_replaceMethod(object_getClass(win), @selector(isKeyWindow), (IMP)answers_key, "c@:");
    }
    CGFloat h = win.contentView.frame.size.height;
    NSPoint from = last, to = NSMakePoint(x, h - y), let = NSMakePoint(to.x + slip, to.y - slip);
    last = press > 0 ? let : to;
    int steps = 12;
    double at = 0;
    for (int k = 1; k <= steps; k++, at += 0.008) {
        NSPoint p = NSMakePoint(from.x + (to.x - from.x) * k / steps, from.y + (to.y - from.y) * k / steps);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(at * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [NSApp postEvent:drag_event(NSEventTypeMouseMoved, win, p) atStart:NO]; });
    }
    if (press <= 0) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(at * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        g_debug_held = true;
        [NSApp postEvent:drag_event(NSEventTypeLeftMouseDown, win, to) atStart:NO];
    });
    if (slip != 0) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((at + press / 2000.0) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [NSApp postEvent:drag_event(NSEventTypeLeftMouseDragged, win, let) atStart:NO]; });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((at + press / 1000.0) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        g_debug_held = false;
        [NSApp postEvent:drag_event(NSEventTypeLeftMouseUp, win, let) atStart:NO];
    });
}

void final_window_debug_drag(float w, float h, int32_t steps, int32_t ms, int32_t shots) {
    NSWindow *win = main_window();
    if (!win || g_drag) return;
    if (steps < 1) steps = 1;
    NSSize from = win.contentView.frame.size;
    // The corner's resize area, just inside the window's bottom-right corner (window points, from the bottom left).
    NSPoint start = NSMakePoint(from.width - 2.0, 2.0);
    CGFloat dx = w - from.width, dy = h - from.height;
    [NSApp postEvent:drag_event(NSEventTypeLeftMouseDown, win, start) atStart:NO];
    __block int k = 0;
    g_drag = [NSTimer timerWithTimeInterval:(ms > 0 ? ms : 16) / 1000.0 repeats:YES block:^(NSTimer *timer) {
        drag_note(win, k, shots);
        if (k == steps) {
            [timer invalidate];
            g_drag = nil;
            [NSApp postEvent:drag_event(NSEventTypeLeftMouseUp, win, NSMakePoint(start.x + dx, start.y - dy)) atStart:NO];
            return;
        }
        k++;
        NSPoint at = NSMakePoint(start.x + dx * k / steps, start.y - dy * k / steps);
        [NSApp postEvent:drag_event(NSEventTypeLeftMouseDragged, win, at) atStart:NO];
    }];
    [NSRunLoop.mainRunLoop addTimer:g_drag forMode:NSRunLoopCommonModes];
}

// Debugging only: the window's frame animated to a content size of w by h, as the green button's
// zoom animates it (AppKit's own live resize, without the mouse).
void final_window_debug_zoom(float w, float h) {
    NSWindow *win = main_window();
    if (!win) return;
    NSRect f = win.frame;
    NSRect c = [win contentRectForFrameRect:f];
    NSRect to = [win frameRectForContentRect:NSMakeRect(c.origin.x, c.origin.y + c.size.height - h, w, h)];
    // From the event loop, as the button's click is handled, not from the frame loop.
    dispatch_async(dispatch_get_main_queue(), ^{ [win setFrame:to display:YES animate:YES]; });
}

// A hidden test window (FINAL_HIDE) shows no Open panel: `$HOME/.final/pick` holds what the
// person would pick in it (a folder, or files a line each), taken once; none is a Cancel.
static int32_t hidden_pick(const uint8_t *path, uint64_t len) {
    NSString *pick = [@(getenv("HOME") ?: "") stringByAppendingPathComponent:@".final/pick"];
    NSString *chosen = [[NSString stringWithContentsOfFile:pick encoding:NSUTF8StringEncoding error:nil] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [NSFileManager.defaultManager removeItemAtPath:pick error:nil];
    if (chosen.length == 0) return 0;
    return write_to(chosen, path, len) ? 1 : 0;
}

// Shows the Open panel for files to attach and writes the ones chosen to `path`, a line
// each; 1 when any were.
int32_t final_window_choose_files(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        if (hidden()) return hidden_pick(path, len);
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.canChooseFiles = YES;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = YES;
        panel.prompt = @"Attach";
        panel.message = @"Images attach to the message; any other file goes in as its path";
        if ([panel runModal] != NSModalResponseOK || panel.URLs.count == 0) return 0;
        NSMutableArray *lines = [NSMutableArray array];
        for (NSURL *u in panel.URLs) [lines addObject:u.path];
        return write_to([lines componentsJoinedByString:@"\n"], path, len) ? 1 : 0;
    }
}

// Shows the Open Folder panel and writes the folder chosen to `path`; 1 when one was.
int32_t final_window_choose_folder(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = NO;
        panel.canCreateDirectories = YES;
        panel.prompt = @"Open";
        panel.message = @"Choose the project's folder";
        if (hidden()) return hidden_pick(path, len);
        if ([panel runModal] != NSModalResponseOK || !panel.URL) return 0;
        return write_to(panel.URL.path, path, len) ? 1 : 0;
    }
}

// Banners for turns that end while Final is behind another app. macOS keeps them for a bundle
// only: run bare (`blood run`), there is no bundle identifier and these do nothing and give 0.
// A click keeps the chat's id for `final_notify_take` and brings Final forward; one that comes
// while Final is in front shows nothing.
@interface FinalBanners : NSObject <UNUserNotificationCenterDelegate>
@end

static NSString *g_banner_chat = nil;

@implementation FinalBanners
- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)n
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
    done(UNNotificationPresentationOptionNone);
}
- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)r
         withCompletionHandler:(void (^)(void))done {
    NSString *chat = r.notification.request.content.userInfo[@"chat"];
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([chat isKindOfClass:NSString.class]) g_banner_chat = chat;
        [NSApp activateIgnoringOtherApps:YES];
    });
    done();
}
@end

static FinalBanners *g_banners = nil;

static UNUserNotificationCenter *final_banner_center(void) {
    if (!NSBundle.mainBundle.bundleIdentifier) return nil;
    UNUserNotificationCenter *c = UNUserNotificationCenter.currentNotificationCenter;
    if (!g_banners) { g_banners = [FinalBanners new]; c.delegate = g_banners; }
    return c;
}

// Asks macOS once for banners with their sound; 1 when it was asked.
int32_t final_notify_ask(void) {
    UNUserNotificationCenter *c = final_banner_center();
    if (!c) return 0;
    [c requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionSound completionHandler:^(BOOL ok, NSError *e) {}];
    return 1;
}

// Shows a banner with `title` and `body` for `chat`, one per `key` (a turn of it); 1 when posted.
int32_t final_notify_post(const uint8_t *title, uint64_t tlen, const uint8_t *body, uint64_t blen,
                          const uint8_t *chat, uint64_t clen, const uint8_t *key, uint64_t klen) {
    UNUserNotificationCenter *c = final_banner_center();
    if (!c) return 0;
    @autoreleasepool {
        UNMutableNotificationContent *n = [UNMutableNotificationContent new];
        n.title = utf8_string(title, tlen) ?: @"";
        n.body = utf8_string(body, blen) ?: @"";
        n.sound = UNNotificationSound.defaultSound;
        NSString *id = utf8_string(chat, clen) ?: @"";
        n.threadIdentifier = id;
        n.userInfo = @{ @"chat": id };
        [c addNotificationRequest:[UNNotificationRequest requestWithIdentifier:utf8_string(key, klen) ?: @"" content:n trigger:nil] withCompletionHandler:nil];
        return 1;
    }
}

// Writes the id of the chat whose banner was clicked to `path` and forgets it; 1 when there was one.
int32_t final_notify_take(const uint8_t *path, uint64_t len) {
    if (!final_banner_center() || !g_banner_chat) return 0;
    @autoreleasepool {
        NSString *id = g_banner_chat;
        g_banner_chat = nil;
        return write_to(id, path, len) ? 1 : 0;
    }
}

// Grows the window, its top left kept, until its content is at least w by h points, as much of
// it as the screen holds: a split's groups each keep their least, so the window grows rather
// than squeeze them (`least_window` in groups.blood). Never shrinks it.
void final_window_grow(float w, float h) {
    NSWindow *win = main_window();
    if (!win || (win.styleMask & NSWindowStyleMaskFullScreen)) return;
    NSRect fr = win.frame;
    NSSize now = [win contentRectForFrameRect:fr].size;
    if (now.width >= w && now.height >= h) return;
    NSRect want = [win frameRectForContentRect:NSMakeRect(0, 0, MAX(now.width, w), MAX(now.height, h))];
    NSRect vis = win.screen ? win.screen.visibleFrame : NSScreen.mainScreen.visibleFrame;
    want.size.width = MIN(want.size.width, vis.size.width);
    want.size.height = MIN(want.size.height, vis.size.height);
    want.origin.x = MAX(vis.origin.x, MIN(fr.origin.x, NSMaxX(vis) - want.size.width));
    want.origin.y = MAX(vis.origin.y, NSMaxY(fr) - want.size.height);
    if (NSEqualRects(NSIntegralRect(want), NSIntegralRect(fr))) return;
    [win setFrame:want display:YES animate:NO];
}

// For `final window` (shell_commands.blood): the window's frame, its top left from the top left of its
// display's usable area (under the menu bar, beside the Dock) and its size, in points, and its
// display (1 the main one); `part` 0 to 4 for x, y, width, height and display.
// The window's frame as last read, which only AppKit's word that it moved, resized, changed
// display or that the displays changed makes stale (and two seconds, should a display's usable
// area change with no word): reading it asks the window server for its display each time.
static float g_frame[5];
static __weak NSWindow *g_frame_of = nil;
static CFAbsoluteTime g_frame_at = 0;
static BOOL g_frame_watched = NO;

float final_window_frame(int32_t part) {
    NSWindow *win = main_window();
    if (!win) return part == 4 ? 1 : 0;
    if (!g_frame_watched) {
        g_frame_watched = YES;
        for (NSNotificationName n in @[NSWindowDidMoveNotification, NSWindowDidResizeNotification, NSWindowDidChangeScreenNotification, NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification, NSWindowDidDeminiaturizeNotification, NSApplicationDidChangeScreenParametersNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *note) { (void)note; g_frame_of = nil; }];
        }
    }
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (g_frame_of != win || now - g_frame_at > 2.0) {
        NSScreen *s = win.screen ?: NSScreen.mainScreen;
        NSRect v = s.visibleFrame, f = win.frame;
        NSUInteger i = [NSScreen.screens indexOfObject:s];
        g_frame[0] = f.origin.x - v.origin.x;
        g_frame[1] = NSMaxY(v) - NSMaxY(f);
        g_frame[2] = f.size.width;
        g_frame[3] = f.size.height;
        g_frame[4] = i == NSNotFound ? 1 : (float)(i + 1);
        g_frame_of = win;
        g_frame_at = now;
    }
    return g_frame[part < 0 || part > 4 ? 4 : part];
}

// Puts the window on display `display` (1 the main one, 0 the one it is on): with `how` 0 at x, y
// (points from the top left of its usable area) and w by h; 1 its left half, 2 its right half, 3
// all of it; 4 w by h with its title under the point x, y, on whichever display has that point;
// 5 its top half, 6 its bottom half; 7 in its middle at the size it has;
// never smaller than min_w by min_h, nor off the display. Out of full screen first. 0 when there is no such
// display or no window.
int32_t final_window_put(float x, float y, float w, float h, int32_t display, int32_t how, float min_w, float min_h) {
    NSWindow *win = main_window();
    NSArray<NSScreen *> *screens = NSScreen.screens;
    if (!win || display < 0 || display > (int32_t)screens.count) return 0;
    NSScreen *s = display == 0 ? (win.screen ?: NSScreen.mainScreen) : screens[display - 1];
    if (win.styleMask & NSWindowStyleMaskFullScreen) [win toggleFullScreen:nil];
    if (win.isMiniaturized) [win deminiaturize:nil];
    NSRect v = s.visibleFrame;
    if (how == 4) {
        NSPoint p = NSMakePoint(v.origin.x + x, NSMaxY(v) - y);
        for (NSScreen *o in screens) if (NSPointInRect(p, o.frame)) v = o.visibleFrame;
        x = p.x - v.origin.x - w / 2;
        y = NSMaxY(v) - p.y - 20;
    }
    if (how == 1 || how == 2) { w = floor(v.size.width / 2); h = v.size.height; y = 0; x = how == 1 ? 0 : v.size.width - w; }
    if (how == 3) { x = 0; y = 0; w = v.size.width; h = v.size.height; }
    if (how == 5 || how == 6) { w = v.size.width; h = floor(v.size.height / 2); x = 0; y = how == 5 ? 0 : v.size.height - h; }
    if (how == 7) { w = win.frame.size.width; h = win.frame.size.height; x = floor((v.size.width - w) / 2); y = floor((v.size.height - h) / 2); }
    // At least its least size, at most the display's, and all of it on the display.
    w = MIN(MAX(w, min_w), MAX(v.size.width, min_w));
    h = MIN(MAX(h, min_h), MAX(v.size.height, min_h));
    x = MAX(0, MIN(x, v.size.width - w));
    y = MAX(0, MIN(y, v.size.height - h));
    [win setFrame:NSMakeRect(v.origin.x + x, NSMaxY(v) - y - h, w, h) display:YES animate:NO];
    return 1;
}

// Brings the window to the front, ready to type in, as a click on it would.
void final_window_front(void) {
    NSWindow *win = main_window();
    if (!win) return;
    if (win.isMiniaturized) [win deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [win makeKeyAndOrderFront:nil];
}

// Closes the window as its close button does.
void final_window_close(void) {
    NSWindow *win = main_window();
    if (win) dispatch_async(dispatch_get_main_queue(), ^{ [win performClose:nil]; });
}


// The secret dialog's field (settings/secret_dialog.blood, settings/secret_dialog_view.blood). The dialog is the window's own, but
// what is typed in it (an API key, a sign-in's code) is only ever in an NSSecureTextField laid over
// the room the dialog keeps for it: never Final's text (not the editor, a draft, an undo, a frame log
// or an inject line), and it never crosses into Blood. final_key_use checks a key (final_secret_check)
// and keeps it where keys are kept (final_secret_put_with, the Keychain allowed to ask, in front of
// the person); final_key_send writes a code into the login's terminal. Both clear the bytes they
// copied and answer a number, which the dialog says in words.
int32_t final_secret_check(const uint8_t *cli, size_t cn, const uint8_t *key, size_t n);
int32_t final_secret_put_with(const char *where, const char *cli, const char *label, const uint8_t *key, size_t n);
void final_secret_asking(int32_t on);

static NSSecureTextField *g_key_field = nil;
// A press in the field, for the window to move its own focus there (final_key_pressed).
static BOOL g_key_pressed = NO;

static void key_clear(uint8_t *p, size_t n) { volatile uint8_t *v = p; while (n--) *v++ = 0; }

static BOOL key_copy(char *to, size_t cap, const uint8_t *s, uint64_t len) {
    if (len + 1 > cap) return NO;
    memcpy(to, s, (size_t)len);
    to[len] = 0;
    return YES;
}

// Whether the field has the keyboard, and what types in it then.
static BOOL key_has(void) { return g_key_field && g_key_field.currentEditor != nil; }
// AppKit selects all of a field that takes the keyboard, and the next letter would replace it.
static void key_take(void) {
    if (key_has()) return;
    [g_key_box.window makeFirstResponder:g_key_field];
    g_key_field.currentEditor.selectedRange = NSMakeRange(g_key_field.stringValue.length, 0);
}

// An event of the window while the field is up: those that move about the dialog (Tab, Escape, ⌘.,
// Enter, and on a button Space and the arrows) and the app's own ⌘Q, ⌘H and ⌘M go on to it; ⌘V and
// ⌘A do what they do in the field, and any other key is typed there, whatever has the keyboard, so
// none reaches the window. A press in the field is the field's.
static NSEvent *key_event(NSEvent *e) {
    if (e.type == NSEventTypeLeftMouseDown || e.type == NSEventTypeRightMouseDown) {
        if (g_key_box.hidden || !NSPointInRect([g_key_box convertPoint:e.locationInWindow fromView:nil], g_key_box.bounds)) return e;
        g_key_pressed = YES;
        key_take();
        if (e.type == NSEventTypeLeftMouseDown) [g_key_field.currentEditor mouseDown:e]; else [g_key_field.currentEditor rightMouseDown:e];
        return nil;
    }
    if (e.type != NSEventTypeKeyDown) return e;
    unsigned short k = e.keyCode;
    NSString *plain = e.charactersIgnoringModifiers.lowercaseString;
    unichar c = plain.length ? [plain characterAtIndex:0] : 0;
    if (k == 48 || k == 53 || k == 36 || k == 76) return e;
    BOOL cmd = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
    if (cmd && (c == '.' || c == 'q' || c == 'h' || c == 'm')) return e;
    if (!key_has() && !cmd && (k == 49 || (k >= 123 && k <= 126))) return e;
    if (cmd && c == 'v') { key_take(); [g_key_field.currentEditor paste:nil]; g_key_pressed = YES; return nil; }
    if (cmd && c == 'a') { key_take(); [g_key_field.currentEditor selectAll:nil]; g_key_pressed = YES; return nil; }
    // ⌘ with an arrow or Backspace moves and deletes in the field; with anything else it is nothing here.
    if (cmd && k != 51 && !(k >= 123 && k <= 126)) return nil;
    key_take();
    g_key_pressed = YES;
    [g_key_field.currentEditor keyDown:e];
    return nil;
}

// Every event as the app takes it from its queue, before anything else reads it: while the field is up
// those of its window go through `key_event` first. (`ui` reads the keys of a window under a scrim
// itself, so no event monitor hears them.)
typedef NSEvent *(*NextImp)(id, SEL, NSEventMask, NSDate *, NSRunLoopMode, BOOL);
static NextImp g_next = NULL;
static NSEvent *key_next(id app, SEL sel, NSEventMask mask, NSDate *until, NSRunLoopMode mode, BOOL take) {
    NSEvent *e = g_next(app, sel, mask, until, mode, take);
    while (take && e && g_key_box && e.window == g_key_box.window && !key_event(e)) e = g_next(app, sel, mask, NSDate.distantPast, mode, take);
    return e;
}

// Puts the field up, hidden until it is placed: its font (a file, a size), what a screen reader calls
// it and what it shows while empty. 1 when it did.
int32_t final_key_open(const uint8_t *font, uint64_t fn, float size, const uint8_t *name, uint64_t nn, const uint8_t *hint, uint64_t hn) {
    @autoreleasepool {
        NSWindow *w = main_window();
        if (!w || g_key_box) return 0;
        key_monitor();
        if (!g_next) g_next = (NextImp)method_setImplementation(class_getInstanceMethod(NSApplication.class, @selector(nextEventMatchingMask:untilDate:inMode:dequeue:)), (IMP)key_next);
        NSFont *face = nil;
        NSString *file = utf8_string(font, fn);
        if (file) {
            NSArray *all = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[NSURL fileURLWithPath:file]));
            if (all.count) face = CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)all.firstObject, size, NULL));
        }
        NSSecureTextField *f = [[NSSecureTextField alloc] initWithFrame:NSZeroRect];
        f.font = face ?: [NSFont systemFontOfSize:size];
        f.bordered = NO;
        f.bezeled = NO;
        f.drawsBackground = NO;
        f.focusRingType = NSFocusRingTypeNone;
        f.usesSingleLineMode = YES;
        f.cell.scrollable = YES;
        f.automaticTextCompletionEnabled = NO;
        f.accessibilityLabel = utf8_string(name, nn);
        f.placeholderString = utf8_string(hint, hn);
        NSView *box = [[NSView alloc] initWithFrame:NSZeroRect];
        box.wantsLayer = YES;
        box.layer.masksToBounds = YES;
        // Over `ui`'s own overlay layer, which draws the dialog and which `ui` keeps the last of the views.
        box.layer.zPosition = 1;
        // Between two frames (AppKit holds the loop in a live resize) it stays in the middle, as the dialog does.
        box.autoresizingMask = NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin;
        box.hidden = YES;
        [box addSubview:f];
        [w.contentView addSubview:box];
        g_key_box = box;
        g_key_field = f;
        g_key_pressed = NO;
        return 1;
    }
}

// The field's room in the window (points from its top left) and its inks as sRGB bytes 0xRRGGBB: the
// words', the empty field's and the caret's. The first time it fades in with the dialog, unless still.
void final_key_place(float x, float y, float w, float h, uint32_t fg, uint32_t muted, uint32_t caret, int32_t still) {
    @autoreleasepool {
        NSView *root = g_key_box.superview;
        if (!root) return;
        NSColor *(^ink)(uint32_t) = ^(uint32_t c) { return [NSColor colorWithSRGBRed:((c >> 16) & 255) / 255.0 green:((c >> 8) & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1.0]; };
        CGFloat line = ceil(g_key_field.cell.cellSize.height);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        g_key_box.frame = NSMakeRect(x, root.isFlipped ? y : root.bounds.size.height - y - h, w, h);
        // The cell sets its words 2 points in; the field's own start at its edge.
        g_key_field.frame = NSMakeRect(-2, floor((h - line) / 2), w + 4, line);
        g_key_field.textColor = ink(fg);
        g_key_field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:g_key_field.placeholderString ?: g_key_field.placeholderAttributedString.string ?: @"" attributes:@{ NSForegroundColorAttributeName: ink(muted), NSFontAttributeName: g_key_field.font }];
        [CATransaction commit];
        NSText *ed = g_key_field.currentEditor;
        if ([ed isKindOfClass:NSTextView.class]) ((NSTextView *)ed).insertionPointColor = ink(caret);
        if (!g_key_box.hidden) return;
        g_key_box.hidden = NO;
        if (still) return;
        g_key_box.alphaValue = 0;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.12; g_key_box.animator.alphaValue = 1; }];
    }
}

// Gives the field the keyboard (1) or the window (0) as the dialog's own focus moves; whether the
// field has it.
int32_t final_key_focus(int32_t on, uint32_t caret) {
    @autoreleasepool {
        NSWindow *w = g_key_box.window;
        if (!w || g_key_box.hidden) return 0;
        if (on && !key_has()) {
            key_take();
            NSText *ed = g_key_field.currentEditor;
            if ([ed isKindOfClass:NSTextView.class]) ((NSTextView *)ed).insertionPointColor = [NSColor colorWithSRGBRed:((caret >> 16) & 255) / 255.0 green:((caret >> 8) & 255) / 255.0 blue:(caret & 255) / 255.0 alpha:1.0];
        } else if (!on && key_has()) {
            for (NSView *v in w.contentView.subviews) if (v != g_key_box && v.acceptsFirstResponder) { [w makeFirstResponder:v]; break; }
        }
        return key_has() ? 1 : 0;
    }
}

// Whether the person pressed or typed in the field since asked, so the dialog's focus goes there.
int32_t final_key_pressed(void) { BOOL p = g_key_pressed; g_key_pressed = NO; return p ? 1 : 0; }

// The field emptied and gone, the keyboard the window's again.
void final_key_close(void) {
    @autoreleasepool {
        if (!g_key_box) return;
        final_key_focus(0, 0);
        [g_key_field abortEditing];
        g_key_field.stringValue = @"";
        [g_key_box removeFromSuperview];
        g_key_field = nil;
        g_key_box = nil;
        g_key_pressed = NO;
    }
}

// What the field holds, its ends trimmed, in bytes of the caller's to clear (key_clear) and free, with
// one to spare after them.
static uint8_t *key_bytes(NSUInteger *n, NSUInteger *cap) {
    NSString *typed = [g_key_field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    *cap = [typed maximumLengthOfBytesUsingEncoding:NSUTF8StringEncoding] + 1;
    uint8_t *buf = calloc(*cap, 1);
    *n = 0;
    if (buf) [typed getBytes:buf maxLength:*cap - 1 usedLength:n encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0, typed.length) remainingRange:NULL];
    return buf;
}

// Keeps the key typed for a CLI: 0 kept, 1 to 13 what final_secret_check found wrong, 20 the Keychain
// refused it, 21 it could not be kept.
int32_t final_key_use(const uint8_t *where, uint64_t wn, const uint8_t *cli, uint64_t cn, const uint8_t *label, uint64_t ln) {
    @autoreleasepool {
        char w[1024], c[160], l[160];
        if (!g_key_field || !key_copy(w, sizeof w, where, wn) || !key_copy(c, sizeof c, cli, cn) || !key_copy(l, sizeof l, label, ln)) return 21;
        NSUInteger n = 0, cap = 0;
        uint8_t *buf = key_bytes(&n, &cap);
        if (!buf) return 21;
        int32_t code = final_secret_check((const uint8_t *)c, strlen(c), buf, n);
        if (code == 0) {
            final_secret_asking(1);
            int32_t kept = final_secret_put_with(w, c, l, buf, n);
            final_secret_asking(0);
            code = kept == 0 ? 0 : kept == 2 ? 20 : 21;
        }
        key_clear(buf, cap);
        free(buf);
        return code;
    }
}

// Writes the code typed into the login's terminal fd, whole, then Enter: 0 written, 1 none typed, 2 a
// space inside it, 21 it could not be written.
int32_t final_key_send(int32_t fd) {
    @autoreleasepool {
        if (!g_key_field) return 21;
        NSUInteger n = 0, cap = 0;
        uint8_t *buf = key_bytes(&n, &cap);
        if (!buf) return 21;
        int32_t code = n == 0 ? 1 : 0;
        for (NSUInteger i = 0; i < n; i++) if (buf[i] <= ' ' || buf[i] == 127) code = 2;
        buf[n] = '\r';
        if (code == 0 && write(fd, buf, n + 1) != (ssize_t)(n + 1)) code = 21;
        key_clear(buf, cap);
        free(buf);
        return code;
    }
}
