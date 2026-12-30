// What a reply shows of a file beyond a picture (reply_files.blood, native_view.blood): what a file is
// (final_show_probe), Quick Look's thumbnail of it off the main thread (final_show_thumb_start),
// its icon, and the native view the viewer shows it large in (PDFKit's, or Quick Look's preview),
// hosted in the window at a ui surface's placement and kept in step with it each frame.
// Nothing here runs a file, loads from the network or plays a sound before the person's press: a PDF's
// links do nothing, and a page is never handed to Quick Look (lib/kinds.blood). What leaves is silent
// at once and freed (show_drop_box), and what no one can see rests (show_away).
// A page runs in a web view the person's press opens (final_show_web), and for a few seconds unseen
// to be drawn once into its still (final_show_still_start), in the one sandbox native_view.blood describes:
// served from its folder by a scheme of Final's, the network cut by a rule list and a
// Content-Security-Policy, no way out of it, nothing kept and nothing of Final reachable.
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <PDFKit/PDFKit.h>
#import <Quartz/Quartz.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <WebKit/WebKit.h>
#import <AVKit/AVKit.h>
#import <SceneKit/SceneKit.h>
#import <ModelIO/ModelIO.h>
#import <objc/message.h>
#include <fcntl.h>
#include <libproc.h>
#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

static NSString *show_string(const uint8_t *s, uint64_t len) {
    return [[NSString alloc] initWithBytes:s length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

static NSWindow *show_window(void) {
    for (NSWindow *w in NSApp.windows) if ((w.styleMask & NSWindowStyleMaskTitled) && w.contentView) return w;
    return nil;
}

// Copies UTF-8 text into out when it fits; gives its length either way.
static int64_t show_put(NSString *s, uint8_t *out, uint64_t cap) {
    const char *u = s.UTF8String;
    uint64_t n = u ? strlen(u) : 0;
    if (out && n <= cap && n > 0) memcpy(out, u, n);
    return (int64_t)n;
}

// Draws cg into a new w by h RGBA buffer, fitted whole; NULL when it could not.
static uint8_t *show_rgba(CGImageRef cg, int64_t w, int64_t h) {
    uint8_t *buf = calloc((size_t)(w * h * 4), 1);
    if (!buf) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buf, (size_t)w, (size_t)h, 8, (size_t)w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) { free(buf); return NULL; }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);
    return buf;
}

// What the file at path is, as one line of tab-separated fields: whether it is there (0 ends the
// line), whether it is a folder (a package such as an app is not), its bytes, its type's
// identifier and its name in words, its natural size in points (a PDF's first page as it shows,
// a video's frame turned as it plays; 0 0 else), a PDF's pages, a folder's items (its hidden
// ones aside), and its first 16 bytes in hex. Gives the line's length; it is written to out
// when cap holds it.
int64_t final_show_probe(const uint8_t *path, uint64_t len, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *p = show_string(path, len);
        NSFileManager *fm = NSFileManager.defaultManager;
        BOOL dir = NO;
        if (!p || ![fm fileExistsAtPath:p isDirectory:&dir]) return show_put(@"0", out, cap);
        NSURL *u = [NSURL fileURLWithPath:p];
        BOOL folder = dir && ![NSWorkspace.sharedWorkspace isFilePackageAtPath:p];
        unsigned long long bytes = 0;
        NSDictionary *at = [fm attributesOfItemAtPath:p error:nil];
        if (!dir) bytes = at.fileSize;
        UTType *ty = nil;
        [u getResourceValue:&ty forKey:NSURLContentTypeKey error:nil];
        NSString *uti = ty.identifier ?: @"";
        NSString *what = ty.localizedDescription ?: @"";
        uint8_t head[16] = {0};
        NSUInteger got = 0;
        if (!dir) {
            NSFileHandle *f = [NSFileHandle fileHandleForReadingAtPath:p];
            NSData *d = [f readDataOfLength:16];
            [f closeFile];
            got = MIN((NSUInteger)16, d.length);
            memcpy(head, d.bytes, got);
        }
        NSMutableString *hex = [NSMutableString string];
        for (NSUInteger i = 0; i < got; i++) [hex appendFormat:@"%02x", head[i]];
        double w = 0, h = 0;
        long pages = 0, items = 0;
        if (folder) {
            for (NSString *n in [fm contentsOfDirectoryAtPath:p error:nil]) if (![n hasPrefix:@"."]) items++;
        } else if ((got >= 4 && memcmp(head, "%PDF", 4) == 0) || [ty conformsToType:UTTypePDF]) {
            CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)u);
            if (doc) {
                pages = (long)CGPDFDocumentGetNumberOfPages(doc);
                CGPDFPageRef pg = pages > 0 ? CGPDFDocumentGetPage(doc, 1) : NULL;
                if (pg) {
                    CGRect b = CGPDFPageGetBoxRect(pg, kCGPDFCropBox);
                    int turn = CGPDFPageGetRotationAngle(pg) % 180;
                    w = turn ? b.size.height : b.size.width;
                    h = turn ? b.size.width : b.size.height;
                }
                CGPDFDocumentRelease(doc);
            }
        } else if ([ty conformsToType:UTTypeImage]) {
            // An animated picture's frames, as a document's pages are counted.
            CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)u, NULL);
            if (src) {
                size_t n = CGImageSourceGetCount(src);
                if (n > 1 && ![ty conformsToType:UTTypeTIFF] && ![ty conformsToType:UTTypeICO]) pages = (long)n;
                CFRelease(src);
            }
        } else if ([ty conformsToType:UTTypeMovie]) {
            AVURLAsset *a = [AVURLAsset URLAssetWithURL:u options:nil];
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            __block CGSize size = CGSizeZero;
            [a loadTracksWithMediaType:AVMediaTypeVideo completionHandler:^(NSArray<AVAssetTrack *> *tracks, NSError *e) {
                AVAssetTrack *t = tracks.firstObject;
                if (t) {
                    dispatch_semaphore_t more = dispatch_semaphore_create(0);
                    __block CGSize s = CGSizeZero;
                    __block CGAffineTransform turn = CGAffineTransformIdentity;
                    [t loadValuesAsynchronouslyForKeys:@[@"naturalSize", @"preferredTransform"] completionHandler:^{
                        s = t.naturalSize;
                        turn = t.preferredTransform;
                        dispatch_semaphore_signal(more);
                    }];
                    if (dispatch_semaphore_wait(more, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0) {
                        CGSize r = CGSizeApplyAffineTransform(s, turn);
                        size = CGSizeMake(fabs(r.width), fabs(r.height));
                    }
                }
                dispatch_semaphore_signal(done);
            }];
            dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * 2));
            w = size.width;
            h = size.height;
        }
        // A video's or a sound's length.
        double secs = 0;
        if ([ty conformsToType:UTTypeAudiovisualContent]) {
            AVURLAsset *a = [AVURLAsset URLAssetWithURL:u options:nil];
            dispatch_semaphore_t done = dispatch_semaphore_create(0);
            __block double got_secs = 0;
            [a loadValuesAsynchronouslyForKeys:@[@"duration"] completionHandler:^{
                CMTime d = a.duration;
                if (CMTIME_IS_NUMERIC(d)) got_secs = CMTimeGetSeconds(d);
                dispatch_semaphore_signal(done);
            }];
            if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0 && isfinite(got_secs)) secs = got_secs;
        }
        NSString *line = [NSString stringWithFormat:@"1\t%d\t%llu\t%@\t%@\t%ld\t%ld\t%ld\t%ld\t%@\t%.3f",
            folder ? 1 : 0, bytes, uti, [what stringByReplacingOccurrencesOfString:@"\t" withString:@" "],
            lround(w), lround(h), pages, items, hex, secs];
        return show_put(line, out, cap);
    }
}

// Quick Look's thumbnails asked for, by ticket: each one's RGBA pixels and w << 16 | h once made,
// -2 when Quick Look had only an icon or none.
static NSLock *g_thumbs_lock = nil;
static NSMutableDictionary<NSNumber *, NSArray *> *g_thumbs = nil;
static int64_t g_thumb_ticket = 0;

// Whether a 3D model moves or sounds: its time runs on, or its package holds a sound (a usdz is a
// zip that packs nothing, so its files' names read as they are).
static BOOL show_plays(NSString *p) {
    NSData *d = [NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil];
    for (NSString *ext in @[@".m4a", @".mp3", @".wav"]) if ([p.pathExtension.lowercaseString isEqualToString:@"usdz"] && [d rangeOfData:[ext dataUsingEncoding:NSUTF8StringEncoding] options:NSDataSearchBackwards range:NSMakeRange(0, d.length)].location != NSNotFound) return YES;
    MDLAsset *a = [[MDLAsset alloc] initWithURL:[NSURL fileURLWithPath:p]];
    return a.endTime > a.startTime;
}

// A 3D model's still for one Quick Look has no thumbnail of (an OBJ, an STL): SceneKit's, whole in
// frame from a little above and beside, with nothing behind it.
static CGImageRef show_model_still(NSString *p, int32_t w_px, int32_t h_px) {
    SCNScene *s = [SCNScene sceneWithURL:[NSURL fileURLWithPath:p] options:nil error:nil];
    SCNVector3 lo, hi;
    if (!s || ![s.rootNode getBoundingBoxMin:&lo max:&hi]) return NULL;
    double r = sqrt(pow(hi.x - lo.x, 2) + pow(hi.y - lo.y, 2) + pow(hi.z - lo.z, 2)) / 2;
    SCNVector3 mid = SCNVector3Make((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2);
    if (!(r > 0)) return NULL;
    SCNNode *eye = [SCNNode node];
    eye.camera = [SCNCamera camera];
    eye.camera.fieldOfView = 30;
    eye.camera.zNear = r / 100;
    eye.camera.zFar = r * 20;
    double far = r / sin(15 * M_PI / 180);
    eye.position = SCNVector3Make(mid.x + far * 0.5, mid.y + far * 0.35, mid.z + far * 0.79);
    [eye lookAt:mid];
    [s.rootNode addChildNode:eye];
    s.background.contents = NSColor.clearColor;
    SCNRenderer *rr = [SCNRenderer rendererWithDevice:nil options:nil];
    rr.scene = s;
    rr.pointOfView = eye;
    rr.autoenablesDefaultLighting = YES;
    NSImage *img = [rr snapshotAtTime:0 withSize:CGSizeMake(MAX(1, w_px), MAX(1, h_px)) antialiasingMode:SCNAntialiasingModeMultisampling4X];
    return CGImageRetain([img CGImageForProposedRect:NULL context:nil hints:nil]);
}

// 1 when the model whose thumbnail was ticket's moves or sounds.
static NSMutableSet<NSNumber *> *g_thumb_plays = nil;
int32_t final_show_plays(int64_t ticket) {
    [g_thumbs_lock lock];
    int32_t on = [g_thumb_plays containsObject:@(ticket)] ? 1 : 0;
    [g_thumb_plays removeObject:@(ticket)];
    [g_thumbs_lock unlock];
    return on;
}

// Asks Quick Look for the thumbnail of the file at path, at most w_px by h_px pixels, off the main
// thread (Quick Look's generators run in their own sandboxed processes); gives its ticket.
int64_t final_show_thumb_start(const uint8_t *path, uint64_t len, int32_t w_px, int32_t h_px, int32_t model) {
    if (!g_thumbs_lock) { g_thumbs_lock = [NSLock new]; g_thumbs = [NSMutableDictionary dictionary]; g_thumb_plays = [NSMutableSet set]; }
    NSString *p = show_string(path, len);
    [g_thumbs_lock lock];
    int64_t ticket = ++g_thumb_ticket;
    [g_thumbs_lock unlock];
    if (!p) return ticket;
    // A PDF is drawn here, its first page, whatever its name says (Quick Look goes by the name).
    NSFileHandle *f = [NSFileHandle fileHandleForReadingAtPath:p];
    NSData *head = [f readDataOfLength:4];
    [f closeFile];
    if (head.length == 4 && memcmp(head.bytes, "%PDF", 4) == 0) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSValue *buf = nil;
                int64_t code = -2;
                CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:p]);
                CGPDFPageRef pg = doc && CGPDFDocumentGetNumberOfPages(doc) > 0 ? CGPDFDocumentGetPage(doc, 1) : NULL;
                if (pg) {
                    CGRect b = CGPDFPageGetBoxRect(pg, kCGPDFCropBox);
                    BOOL turn = CGPDFPageGetRotationAngle(pg) % 180 != 0;
                    double pw = turn ? b.size.height : b.size.width, ph = turn ? b.size.width : b.size.height;
                    double k = pw > 0 && ph > 0 ? MIN(MAX(1, w_px) / pw, MAX(1, h_px) / ph) : 0;
                    int64_t tw = MAX(1, (int64_t)lround(pw * k)), th = MAX(1, (int64_t)lround(ph * k));
                    uint8_t *px = k > 0 ? calloc((size_t)(tw * th * 4), 1) : NULL;
                    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                    CGContextRef ctx = px ? CGBitmapContextCreate(px, (size_t)tw, (size_t)th, 8, (size_t)tw * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast) : NULL;
                    CGColorSpaceRelease(cs);
                    if (ctx) {
                        // A page is paper: white under it, as Preview shows it.
                        CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
                        CGContextFillRect(ctx, CGRectMake(0, 0, tw, th));
                        CGContextConcatCTM(ctx, CGPDFPageGetDrawingTransform(pg, kCGPDFCropBox, CGRectMake(0, 0, tw, th), 0, true));
                        CGContextDrawPDFPage(ctx, pg);
                        CGContextRelease(ctx);
                        buf = [NSValue valueWithPointer:px];
                        code = (tw << 16) | th;
                    } else free(px);
                }
                if (doc) CGPDFDocumentRelease(doc);
                [g_thumbs_lock lock];
                g_thumbs[@(ticket)] = buf ? @[@(code), buf] : @[@(code)];
                [g_thumbs_lock unlock];
            }
        });
        return ticket;
    }
    QLThumbnailGenerationRequest *rq = [[QLThumbnailGenerationRequest alloc] initWithFileAtURL:[NSURL fileURLWithPath:p]
        size:CGSizeMake(MAX(1, w_px) / 2.0, MAX(1, h_px) / 2.0) scale:2.0 representationTypes:QLThumbnailGenerationRequestRepresentationTypeThumbnail];
    [QLThumbnailGenerator.sharedGenerator generateBestRepresentationForRequest:rq completionHandler:^(QLThumbnailRepresentation *th, NSError *e) {
        @autoreleasepool {
            NSValue *buf = nil;
            int64_t code = -2;
            CGImageRef cg = th && th.type == QLThumbnailRepresentationTypeThumbnail ? CGImageRetain(th.CGImage) : NULL;
            if (!cg && model == 1) cg = show_model_still(p, w_px, h_px);
            BOOL plays = model == 1 && show_plays(p);
            if (cg) {
                double iw = (double)CGImageGetWidth(cg), ih = (double)CGImageGetHeight(cg);
                double k = MIN(1.0, MIN(MAX(1, w_px) / iw, MAX(1, h_px) / ih));
                int64_t tw = MAX(1, (int64_t)lround(iw * k)), tx = MAX(1, (int64_t)lround(ih * k));
                uint8_t *px = show_rgba(cg, tw, tx);
                if (px) { buf = [NSValue valueWithPointer:px]; code = (tw << 16) | tx; }
                CGImageRelease(cg);
            }
            [g_thumbs_lock lock];
            if (plays) [g_thumb_plays addObject:@(ticket)];
            g_thumbs[@(ticket)] = buf ? @[@(code), buf] : @[@(code)];
            [g_thumbs_lock unlock];
        }
    }];
    return ticket;
}

// Thumbnail ticket's state: 0 while Quick Look works, -1 for a ticket it does not have, -2 for
// none, -3 for a page let go before it was drawn; else w << 16 | h, its pixels copied into out and let go when cap holds them.
int64_t final_show_thumb_ready(int64_t ticket, uint8_t *out, uint64_t cap) {
    if (!g_thumbs_lock) return -1;
    [g_thumbs_lock lock];
    NSArray *t = g_thumbs[@(ticket)];
    int64_t code = t ? [t[0] longLongValue] : (ticket > g_thumb_ticket || ticket <= 0 ? -1 : 0);
    if (code > 0 && out && cap >= (uint64_t)((code >> 16) * (code & 65535) * 4)) {
        uint8_t *px = [t[1] pointerValue];
        memcpy(out, px, (size_t)((code >> 16) * (code & 65535) * 4));
        free(px);
        [g_thumbs removeObjectForKey:@(ticket)];
    } else if (code < -1 && out) [g_thumbs removeObjectForKey:@(ticket)];
    [g_thumbs_lock unlock];
    return code;
}

// The icon Finder shows for the file at path, side points square (twice that in pixels), as
// RGBA rows in out (cap side * side * 16 bytes); gives w << 16 | h, 0 when it could not.
int64_t final_show_icon(const uint8_t *path, uint64_t len, int32_t side, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *p = show_string(path, len);
        int64_t px = MAX(1, side * 2);
        if (!p || !out || cap < (uint64_t)(px * px * 4)) return 0;
        NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:p];
        NSRect r = NSMakeRect(0, 0, px, px);
        CGImageRef cg = [icon CGImageForProposedRect:&r context:nil hints:nil];
        if (!cg) return 0;
        uint8_t *buf = show_rgba(cg, px, px);
        if (!buf) return 0;
        memcpy(out, buf, (size_t)(px * px * 4));
        free(buf);
        return (px << 16) | px;
    }
}

// Puts the file at path on the clipboard as Finder's Copy does; 1 when it did.
int32_t final_clip_put_file(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSString *p = show_string(path, len);
        if (!p) return 0;
        NSPasteboard *pb = NSPasteboard.generalPasteboard;
        [pb clearContents];
        return [pb writeObjects:@[[NSURL fileURLWithPath:p]]] ? 1 : 0;
    }
}

// Each slot's view, in a clipping box of its own laid in the window's content view over the Metal
// view, so ui routes the pointer to it as a hosted sibling.
static NSMutableDictionary<NSNumber *, NSView *> *g_show_boxes = nil;
// A page's slot's state (final_show_web), beside its view.
@class FinalShowPage;
static NSMutableDictionary<NSNumber *, FinalShowPage *> *g_show_pages = nil;
static NSView *show_box(int32_t slot) { return g_show_boxes ? g_show_boxes[@(slot)] : nil; }

// Escape pressed in a hosted view, which has the keys once it is clicked: for the window to close it (1);
// or Left (2) or Right (3) in one that has no use for them itself, for the window to step.
static int32_t g_show_escape = 0;
static BOOL show_step(NSEvent *e) {
    if ((e.keyCode != 123 && e.keyCode != 124) || (e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagControl))) return NO;
    g_show_escape = e.keyCode == 123 ? 2 : 3;
    return YES;
}

// A PDF's view, where Escape is the window's, and its delegate, which opens none of its links.
@interface FinalShowPDF : PDFView
@end
@implementation FinalShowPDF
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else if (!show_step(e)) [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

@interface FinalShowLinks : NSObject <PDFViewDelegate>
@end
@implementation FinalShowLinks
- (void)PDFViewWillClickOnLink:(PDFView *)sender withURL:(NSURL *)url {}
@end
static FinalShowLinks *g_show_links = nil;

static int show_testing(void);

// AVKit's player: its own controls, paused until the person presses play, never full screen or
// picture in picture; Escape is the window's.
@interface FinalShowPlayer : AVPlayerView
@end
@implementation FinalShowPlayer
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

// An animated picture, playing as it is drawn, scaled to fit; Escape is the window's.
@interface FinalShowMoving : NSImageView
@end
@implementation FinalShowMoving
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else if (!show_step(e)) [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

// Quick Look's preview: nothing starts before a press, and Escape is the window's.
@interface FinalShowLook : QLPreviewView
@end
@implementation FinalShowLook
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else if (!show_step(e)) [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

// What a hosted view, or the audio player, was doing when it went to rest, to go on with after.
static BOOL g_show_away = NO, g_show_was = NO;
static NSURL *g_show_look = nil;
static AVPlayer *g_audio = nil;
static NSString *g_audio_path = nil;
static BOOL g_audio_out = NO, g_audio_was = NO;
static __weak NSView *g_show_last = nil;

// A player rests, or goes on if it played when it went to rest.
static void show_rest_player(AVPlayer *p, BOOL rest, BOOL *was) {
    if (rest) { *was = p.rate != 0; [p pause]; } else if (*was) { *was = NO; [p play]; }
}

// A slot's box while no one can see the window: what it plays and draws stops, and goes on from
// there once it is seen again. Quick Look's preview has no pause (a 3D model plays in a process of
// its own), so it is let go and shown again from its start.
static void show_rest_box(NSView *box, BOOL rest) {
    NSView *v = box.subviews.firstObject;
    if ([v isKindOfClass:AVPlayerView.class]) show_rest_player(((AVPlayerView *)v).player, rest, &g_show_was);
    else if ([v isKindOfClass:NSImageView.class]) ((NSImageView *)v).animates = !rest;
    else if ([v isKindOfClass:WKWebView.class]) { [(WKWebView *)v setAllMediaPlaybackSuspended:rest completionHandler:nil]; v.hidden = rest; }
    else if ([v isKindOfClass:QLPreviewView.class]) ((QLPreviewView *)v).previewItem = rest ? nil : g_show_look;
}

// A slot's view let go: silent at once, and nothing of it left. Quick Look's preview has to be closed:
// only taken out of the window, a model's music goes on in Quick Look's process.
static void show_drop_box(int32_t slot) {
    NSView *box = show_box(slot);
    if (!box) return;
    NSView *v = box.subviews.firstObject;
    if ([v isKindOfClass:AVPlayerView.class]) {
        [((AVPlayerView *)v).player pause];
        [((AVPlayerView *)v).player replaceCurrentItemWithPlayerItem:nil];
        ((AVPlayerView *)v).player = nil;
    } else if ([v isKindOfClass:NSImageView.class]) ((NSImageView *)v).animates = NO;
    else if ([v isKindOfClass:QLPreviewView.class]) { [(QLPreviewView *)v close]; g_show_look = nil; }
    else if ([v isKindOfClass:WKWebView.class]) {
        WKWebView *web = (WKWebView *)v;
        [web stopLoading];
        [web setAllMediaPlaybackSuspended:YES completionHandler:nil];
        [web.configuration.userContentController removeAllScriptMessageHandlers];
        web.navigationDelegate = nil;
        web.UIDelegate = nil;
    }
    [v removeFromSuperview];
    [box removeFromSuperview];
    [g_show_pages removeObjectForKey:@(slot)];
    [g_show_boxes removeObjectForKey:@(slot)];
}

static void show_still_end(int64_t code);

static void show_audio_end(void) {
    [g_audio pause];
    [g_audio replaceCurrentItemWithPlayerItem:nil];
    g_audio = nil;
    g_audio_path = nil;
    g_audio_out = g_audio_was = NO;
}

// The window seen by no one (hidden, covered whole, minimised, on another Space), or seen again.
static void show_away(BOOL away) {
    @autoreleasepool {
        if (away == g_show_away) return;
        g_show_away = away;
        if (away) show_still_end(-3);
        for (NSView *box in g_show_boxes.allValues) show_rest_box(box, away);
        if (!g_audio_out) show_rest_player(g_audio, away, &g_audio_was);
    }
}

// Watches the window from the first thing that can play in it: whether it is seen, and its end, with
// which all it plays ends. A test window kept out of sight is seen by no one, so only
// final_show_cover says it is covered.
static void show_watch(NSWindow *w) {
    static BOOL on = NO;
    if (on || !w) return;
    on = YES;
    NSNotificationCenter *c = NSNotificationCenter.defaultCenter;
    [c addObserverForName:NSWindowDidChangeOcclusionStateNotification object:w queue:nil usingBlock:^(NSNotification *n) {
        if (!show_testing()) show_away((((NSWindow *)n.object).occlusionState & NSWindowOcclusionStateVisible) == 0);
    }];
    [c addObserverForName:NSWindowWillCloseNotification object:w queue:nil usingBlock:^(NSNotification *n) {
        for (NSNumber *k in g_show_boxes.allKeys) show_drop_box(k.intValue);
        show_still_end(-3);
        show_audio_end();
    }];
}

// Whether no one can see the window (as a test says it with to 1 or 0; -1 only asks).
int32_t final_show_cover(int32_t to) {
    @autoreleasepool {
        if (to >= 0) show_away(to == 1);
        if (g_show_away) return 1;
        NSWindow *w = show_window();
        return w && !show_testing() && (w.occlusionState & NSWindowOcclusionStateVisible) == 0 ? 1 : 0;
    }
}

// Shows the file at path in slot slot: how 3 a PDF in PDFKit's view, 4 a video in AVKit's player
// (paused; muted in a test window), 5 Quick Look's preview, 6 an animated picture playing, hidden
// until it is placed; 1 when made. A slot's view before is let go.
int32_t final_show_open(int32_t slot, int32_t how, const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSWindow *w = show_window();
        NSString *p = show_string(path, len);
        if (!w || !p) return 0;
        if (!g_show_boxes) g_show_boxes = [NSMutableDictionary dictionary];
        show_drop_box(slot);
        show_watch(w);
        g_show_was = NO;
        NSURL *u = [NSURL fileURLWithPath:p];
        NSView *inner = nil;
        if (how == 3) {
            PDFDocument *doc = [[PDFDocument alloc] initWithURL:u];
            if (!doc) return 0;
            FinalShowPDF *v = [[FinalShowPDF alloc] initWithFrame:NSZeroRect];
            if (!g_show_links) g_show_links = [FinalShowLinks new];
            v.delegate = g_show_links;
            v.document = doc;
            v.autoScales = YES;
            v.displayMode = kPDFDisplaySinglePageContinuous;
            v.displaysPageBreaks = YES;
            v.backgroundColor = NSColor.clearColor;
            inner = v;
        } else if (how == 4) {
            AVPlayer *pl = [AVPlayer playerWithURL:u];
            pl.actionAtItemEnd = AVPlayerActionAtItemEndPause;
            pl.muted = show_testing() ? YES : NO;
            pl.allowsExternalPlayback = NO;
            FinalShowPlayer *v = [[FinalShowPlayer alloc] initWithFrame:NSZeroRect];
            v.controlsStyle = AVPlayerViewControlsStyleInline;
            v.showsFullScreenToggleButton = NO;
            v.allowsPictureInPicturePlayback = NO;
            v.showsSharingServiceButton = NO;
            v.player = pl;
            inner = v;
        } else if (how == 6) {
            NSImage *img = [[NSImage alloc] initWithContentsOfURL:u];
            if (!img) return 0;
            FinalShowMoving *v = [[FinalShowMoving alloc] initWithFrame:NSZeroRect];
            v.image = img;
            v.animates = YES;
            v.imageScaling = NSImageScaleProportionallyUpOrDown;
            v.imageAlignment = NSImageAlignCenter;
            v.editable = NO;
            inner = v;
        } else if (how == 5) {
            FinalShowLook *v = [[FinalShowLook alloc] initWithFrame:NSZeroRect style:QLPreviewViewStyleNormal];
            v.autostarts = NO;
            v.shouldCloseWithWindow = NO;
            v.previewItem = u;
            g_show_look = u;
            inner = v;
        } else return 0;
        NSView *box = [[NSView alloc] initWithFrame:NSZeroRect];
        box.wantsLayer = YES;
        box.layer.masksToBounds = YES;
        box.hidden = YES;
        inner.wantsLayer = YES;
        [box addSubview:inner];
        [w.contentView addSubview:box];
        g_show_boxes[@(slot)] = box;
        g_show_last = box.subviews.firstObject;
        g_show_escape = 0;
        return 1;
    }
}

// A PDF's page in slot slot, after stepping step pages (0 none): its number << 16 | its pages, 0
// for a slot with no PDF.
int32_t final_show_page(int32_t slot, int32_t step) {
    @autoreleasepool {
        PDFView *v = (PDFView *)show_box(slot).subviews.firstObject;
        if (![v isKindOfClass:PDFView.class] || !v.document) return 0;
        if (step > 0 && v.canGoToNextPage) [v goToNextPage:nil];
        if (step < 0 && v.canGoToPreviousPage) [v goToPreviousPage:nil];
        NSInteger n = v.currentPage ? [v.document indexForPage:v.currentPage] + 1 : 1;
        return (int32_t)((MIN(n, 32767) << 16) | MIN(v.document.pageCount, 65535));
    }
}

// The video in slot slot played or paused (play 1 plays, 0 pauses, -1 toggles), and how it stands
// in out: "at\tof\tplaying\n" in seconds; 0 bytes for a slot with no video.
int64_t final_show_play(int32_t slot, int32_t play, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        AVPlayerView *v = (AVPlayerView *)show_box(slot).subviews.firstObject;
        if (![v isKindOfClass:AVPlayerView.class] || !v.player) return 0;
        AVPlayer *pl = v.player;
        BOOL on = pl.rate != 0;
        if (play == 1 || (play == -1 && !on)) {
            if (pl.currentItem && CMTimeCompare(pl.currentTime, pl.currentItem.duration) >= 0) [pl seekToTime:kCMTimeZero];
            [pl play];
        } else if (play == 0 || (play == -1 && on)) [pl pause];
        double at = CMTimeGetSeconds(pl.currentTime), of = pl.currentItem ? CMTimeGetSeconds(pl.currentItem.duration) : 0;
        return show_put([NSString stringWithFormat:@"%.3f\t%.3f\t%d\n", isfinite(at) ? at : 0, isfinite(of) ? of : 0, pl.rate != 0 ? 1 : 0], out, cap);
    }
}

// ---- A formula: math.tex's layout drawn with the font's own glyphs, by their ids ----

// Draws lines of "g x y size id", "r x y w h", "l x0 y0 x1 y1 t" and "t x y size words" (points, y
// up from the baseline, which is base up from the foot) in the font file font, w by h points at
// twice their size, into out (RGBA, premultiplied). 1 when drawn.
int64_t final_show_math(const uint8_t *font, uint64_t font_len, const uint8_t *lines, uint64_t lines_len, float w, float h, float base, float r, float g, float b, float a, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        static CGFontRef cg = NULL;
        static NSString *cg_path = nil;
        NSString *fp = show_string(font, font_len), *ls = show_string(lines, lines_len);
        if (!fp || !ls) return 0;
        if (!cg || ![cg_path isEqualToString:fp]) {
            if (cg) CGFontRelease(cg);
            CGDataProviderRef dp = CGDataProviderCreateWithFilename(fp.fileSystemRepresentation);
            cg = dp ? CGFontCreateWithDataProvider(dp) : NULL;
            if (dp) CGDataProviderRelease(dp);
            cg_path = fp;
        }
        if (!cg) return 0;
        size_t pw = (size_t)ceil(w * 2), ph = (size_t)ceil(h * 2);
        if (pw == 0 || ph == 0 || pw * ph * 4 > cap) return 0;
        memset(out, 0, pw * ph * 4);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(out, pw, ph, 8, pw * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(cs);
        if (!ctx) return 0;
        CGContextScaleCTM(ctx, 2, 2);
        CGContextTranslateCTM(ctx, 0, base);
        CGContextSetRGBFillColor(ctx, r, g, b, a);
        CGContextSetRGBStrokeColor(ctx, r, g, b, a);
        CGColorRef ink = CGColorCreateSRGB(r, g, b, a);
        NSMutableDictionary *sized = [NSMutableDictionary dictionary];
        for (NSString *line in [ls componentsSeparatedByString:@"\n"]) {
            NSArray *f = [line componentsSeparatedByString:@"\t"];
            if (f.count < 5) continue;
            NSString *k = f[0];
            if ([k isEqualToString:@"g"] || [k isEqualToString:@"t"]) {
                CGFloat size = [f[3] doubleValue];
                NSNumber *key = @(size);
                CTFontRef ft = (__bridge CTFontRef)sized[key];
                if (!ft) { ft = CTFontCreateWithGraphicsFont(cg, size, NULL, NULL); sized[key] = (__bridge_transfer id)ft; }
                CGPoint at = CGPointMake([f[1] doubleValue], [f[2] doubleValue]);
                if ([k isEqualToString:@"g"]) {
                    CGGlyph gid = (CGGlyph)[f[4] intValue];
                    CTFontDrawGlyphs(ft, &gid, &at, 1, ctx);
                } else {
                    NSAttributedString *s = [[NSAttributedString alloc] initWithString:f[4] attributes:@{ (__bridge id)kCTFontAttributeName: (__bridge id)ft, (__bridge id)kCTForegroundColorAttributeName: (__bridge id)ink }];
                    CTLineRef tl = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)s);
                    CGContextSetTextPosition(ctx, at.x, at.y);
                    CTLineDraw(tl, ctx);
                    CFRelease(tl);
                }
            } else if ([k isEqualToString:@"r"]) {
                CGContextFillRect(ctx, CGRectMake([f[1] doubleValue], [f[2] doubleValue], [f[3] doubleValue], [f[4] doubleValue]));
            } else if ([k isEqualToString:@"l"] && f.count >= 6) {
                CGContextSetLineWidth(ctx, [f[5] doubleValue]);
                CGContextMoveToPoint(ctx, [f[1] doubleValue], [f[2] doubleValue]);
                CGContextAddLineToPoint(ctx, [f[3] doubleValue], [f[4] doubleValue]);
                CGContextStrokePath(ctx);
            }
        }
        CGColorRelease(ink);
        CGContextRelease(ctx);
        return 1;
    }
}

// ---- The one audio player: a file's row plays it, with no view ----
// The audio player: what 1 plays path (from where it was, or from its start once it ended), 2
// pauses, 3 seeks path to at seconds, 0 stops, 4 rests as its row leaves the window's sight and 5
// goes on as it is back, if it played then; muted in a test window. 1 when done.
int32_t final_show_audio(const uint8_t *path, uint64_t len, int32_t what, float at) {
    @autoreleasepool {
        if (what == 0) { show_audio_end(); return 1; }
        if (what == 4 || what == 5) {
            if (!g_show_away) show_rest_player(g_audio, what == 4, &g_audio_was);
            g_audio_out = what == 4;
            return 1;
        }
        NSString *p = show_string(path, len);
        if (!p) return 0;
        if (what == 2) { if ([p isEqualToString:g_audio_path]) { [g_audio pause]; g_audio_was = NO; } return 1; }
        if (![p isEqualToString:g_audio_path]) {
            show_audio_end();
            show_watch(show_window());
            g_audio = [AVPlayer playerWithURL:[NSURL fileURLWithPath:p]];
            g_audio.actionAtItemEnd = AVPlayerActionAtItemEndPause;
            g_audio.muted = show_testing() ? YES : NO;
            g_audio_path = p;
        }
        if (what == 3) { [g_audio seekToTime:CMTimeMakeWithSeconds(MAX(0, at), 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero]; return 1; }
        AVPlayerItem *it = g_audio.currentItem;
        if (it && CMTIME_IS_NUMERIC(it.duration) && CMTimeCompare(g_audio.currentTime, it.duration) >= 0) [g_audio seekToTime:kCMTimeZero];
        g_audio_out = g_audio_was = NO;
        [g_audio play];
        return 1;
    }
}

// How the audio player stands: "path\tat\tof\tplaying\n" (seconds), "" when it holds nothing.
int64_t final_show_audio_state(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        if (!g_audio || !g_audio_path) return show_put(@"", out, cap);
        double at = CMTimeGetSeconds(g_audio.currentTime);
        double of = g_audio.currentItem ? CMTimeGetSeconds(g_audio.currentItem.duration) : 0;
        return show_put([NSString stringWithFormat:@"%@\t%.3f\t%.3f\t%d\n", g_audio_path, isfinite(at) ? at : 0, isfinite(of) ? of : 0, g_audio.rate != 0 ? 1 : 0], out, cap);
    }
}

// What of the hosted views is left, for a test: how many boxes there are, and whether the last view
// opened, or the page last drawn into a still, is still held by anything.
static __weak NSView *g_still_last = nil;
int32_t final_show_left(void) {
    @autoreleasepool { return (int32_t)(g_show_boxes.count * 2) + (g_show_last ? 1 : 0) + (g_still_last ? 1 : 0); }
}

// 1 while a hosted view, or a view in it, has the keyboard.
int32_t final_show_has_keys(void) {
    @autoreleasepool {
        for (NSView *box in g_show_boxes.allValues) {
            NSResponder *r = box.window.firstResponder;
            if (!box.hidden && [r isKindOfClass:NSView.class] && [(NSView *)r isDescendantOf:box]) return 1;
        }
        return 0;
    }
}

// 1 once after Escape was pressed in a hosted view, 2 after Left and 3 after Right.
int32_t final_show_escaped(void) {
    int32_t e = g_show_escape;
    g_show_escape = 0;
    return e;
}

// Puts slot slot at its placement in window points from the top left: its rect x y w h, the
// clip it is cut to (cx cy cw ch) and its corners' radius, or hides it. One CA transaction,
// with no animation.
void final_show_place(int32_t slot, float x, float y, float w, float h, float cx, float cy, float cw, float ch, float radius, int32_t hidden) {
    @autoreleasepool {
        NSView *box = show_box(slot);
        NSView *win = box.superview;
        NSView *inner = box.subviews.firstObject;
        if (!box || !win || !inner) return;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        NSRect clip = NSIntersectionRect(NSMakeRect(x, y, w, h), NSMakeRect(cx, cy, cw, ch));
        if (hidden || NSIsEmptyRect(clip)) box.hidden = YES;
        else {
            double H = win.bounds.size.height;
            BOOL flipped = win.isFlipped;
            box.frame = NSMakeRect(clip.origin.x, flipped ? clip.origin.y : H - clip.origin.y - clip.size.height, clip.size.width, clip.size.height);
            // The view keeps its whole rect inside the box, which cuts it.
            double ix = x - clip.origin.x, iy = y - clip.origin.y;
            inner.frame = NSMakeRect(ix, flipped ? iy : clip.size.height - iy - h, w, h);
            box.layer.cornerRadius = radius;
            box.hidden = NO;
        }
        [CATransaction commit];
    }
}

// Lets slot slot's view go; the keys go back to the window's own view if they were in it.
void final_show_close(int32_t slot) {
    @autoreleasepool {
        NSView *box = show_box(slot);
        if (!box) return;
        NSWindow *w = box.window;
        NSResponder *r = w.firstResponder;
        BOOL inside = [r isKindOfClass:NSView.class] && [(NSView *)r isDescendantOf:box];
        show_drop_box(slot);
        if (inside && w) {
            for (NSView *v in w.contentView.subviews) if (v.acceptsFirstResponder) { [w makeFirstResponder:v]; break; }
        }
    }
}

// ---- A page, run (native_view.blood's sandbox) ----

// What a page's slot knows: where its files may come from (root, and only that file when only is
// set), the origin it may load (a file's own scheme, or a local server's), whether the person
// allowed the network, the rules and the policy that cut it, and what it did: loaded, failed, the
// hosts its policy blocked, the last address it wanted to leave for. One run unseen for its still
// (still) goes nowhere at all, tells when it is loaded or gone (told), and says whether what it was
// served speaks of the theme (follows).
@interface FinalShowPage : NSObject <WKURLSchemeHandler, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler>
@property (copy) NSString *root;
@property (copy) NSString *only;
@property (copy) NSURL *start;
@property (copy) NSString *rules;
@property (copy) NSString *csp;
@property BOOL net;
@property BOOL first;
@property BOOL loaded;
@property (copy) NSString *failed;
@property (strong) NSMutableOrderedSet<NSString *> *blocked;
@property (copy) NSString *wants;
@property BOOL still;
@property BOOL follows;
@property int asked;
@property (copy) void (^told)(BOOL loaded);
@property (strong) NSMutableSet *tasks;
@end

static NSString *const SHOW_SCHEME = @"final-show";

static NSString *show_origin(NSURL *u) {
    if (!u.scheme) return @"";
    if ([u.scheme isEqualToString:SHOW_SCHEME]) return SHOW_SCHEME;
    return [NSString stringWithFormat:@"%@://%@:%@", u.scheme.lowercaseString, u.host.lowercaseString ?: @"", u.port ?: @""];
}

// How many files a page drawn unseen is served.
static const int STILL_FILES = 500;

// The file rel of a page's folder root (that file alone when only is set), read whole, and its type;
// nil for anything else. What is opened is what is checked, whatever is put in its place meanwhile: a
// plain file inside the folder, not past 64 MB.
static NSData *show_read(NSString *root, NSString *only, NSString *rel, NSString **type) {
    if (rel.length < 2 || !root.length) return nil;
    int fd = open([root stringByAppendingPathComponent:[rel substringFromIndex:1]].fileSystemRepresentation, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return nil;
    NSMutableData *data = nil;
    char real[PATH_MAX];
    struct stat st;
    if (fcntl(fd, F_GETPATH, real) == 0 && fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= 64ll * 1024 * 1024) {
        NSString *rp = [NSString stringWithUTF8String:real];
        if (only.length ? [rp isEqualToString:only] : [rp hasPrefix:[root stringByAppendingString:@"/"]]) {
            data = [NSMutableData dataWithLength:(NSUInteger)st.st_size];
            size_t got = 0;
            ssize_t n;
            while (got < data.length && (n = read(fd, (char *)data.mutableBytes + got, data.length - got)) > 0) got += (size_t)n;
            data.length = got;
            *type = [UTType typeWithFilenameExtension:rp.pathExtension].preferredMIMEType ?: @"application/octet-stream";
        }
    }
    close(fd);
    return data;
}

@implementation FinalShowPage
- (void)want:(NSURL *)u {
    NSString *s = u.absoluteString;
    if (([u.scheme isEqualToString:@"http"] || [u.scheme isEqualToString:@"https"]) && s.length) self.wants = s;
}
// A file of the page's root, served with the page's policy; anything outside it is not there. It is
// read off the main thread, one at a time, so a large one never holds the window's frames.
- (void)webView:(WKWebView *)wv startURLSchemeTask:(id<WKURLSchemeTask>)task {
    static dispatch_queue_t reads = nil;
    if (!reads) reads = dispatch_queue_create("final.show.files", DISPATCH_QUEUE_SERIAL);
    if (!self.tasks) self.tasks = [NSMutableSet set];
    [self.tasks addObject:task];
    NSURL *u = task.request.URL;
    NSString *rel = [u.host isEqualToString:@"page"] ? u.path : nil, *root = self.root, *only = self.only;
    // A page drawn unseen is no server's client: past so many files it is told there are no more.
    if (self.still && ++self.asked > STILL_FILES) rel = nil;
    __weak FinalShowPage *me = self;
    dispatch_async(reads, ^{
        @autoreleasepool {
            NSString *type = nil;
            NSData *data = me ? show_read(root, only, rel, &type) : nil;
            BOOL follows = data && [data rangeOfData:[@"color-scheme" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, data.length)].location != NSNotFound;
            dispatch_async(dispatch_get_main_queue(), ^{ if (follows) me.follows = YES; [me serve:task with:data type:type]; });
        }
    });
}
- (void)serve:(id<WKURLSchemeTask>)task with:(NSData *)data type:(NSString *)type {
    if (![self.tasks containsObject:task]) return;
    [self.tasks removeObject:task];
    NSMutableDictionary *h = [@{ @"Content-Type": data ? type : @"text/plain", @"Cache-Control": @"no-store" } mutableCopy];
    if (!self.net) h[@"Content-Security-Policy"] = self.csp;
    NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:task.request.URL statusCode:data ? 200 : 404 HTTPVersion:@"HTTP/1.1" headerFields:h];
    [task didReceiveResponse:r];
    [task didReceiveData:data ?: [@"Not here." dataUsingEncoding:NSUTF8StringEncoding]];
    [task didFinish];
}
- (void)webView:(WKWebView *)wv stopURLSchemeTask:(id<WKURLSchemeTask>)task { [self.tasks removeObject:task]; }
// Only the first load, a move within the page and its own origin: the rest is cancelled, and an
// address of the web is kept for the bar to offer, by the person's press, in their browser.
- (void)webView:(WKWebView *)wv decidePolicyForNavigationAction:(WKNavigationAction *)na decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    NSURL *u = na.request.URL;
    if (na.shouldPerformDownload) { decide(WKNavigationActionPolicyCancel); return; }
    BOOL main = na.targetFrame.isMainFrame;
    if (!na.targetFrame) { [self want:u]; decide(WKNavigationActionPolicyCancel); return; }
    if (main && !self.first) { self.first = YES; decide(WKNavigationActionPolicyAllow); return; }
    // Unseen, a page stays the page it is: only a move to a place in it.
    if (main && self.still) {
        BOOL within = u.fragment && na.navigationType != WKNavigationTypeReload && [[u.absoluteString componentsSeparatedByString:@"#"].firstObject isEqualToString:[self.start.absoluteString componentsSeparatedByString:@"#"].firstObject];
        decide(within ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
        return;
    }
    BOOL own = [show_origin(u) isEqualToString:show_origin(self.start)];
    BOOL blank = [u.scheme isEqualToString:@"about"];
    if (own || (blank && !main)) { decide(WKNavigationActionPolicyAllow); return; }
    if (main) [self want:u];
    decide(WKNavigationActionPolicyCancel);
}
// Nothing downloads: what the view cannot show is not taken.
- (void)webView:(WKWebView *)wv decidePolicyForNavigationResponse:(WKNavigationResponse *)nr decisionHandler:(void (^)(WKNavigationResponsePolicy))decide {
    decide(nr.canShowMIMEType ? WKNavigationResponsePolicyAllow : WKNavigationResponsePolicyCancel);
}
- (void)webView:(WKWebView *)wv navigationAction:(WKNavigationAction *)na didBecomeDownload:(WKDownload *)d { [d cancel:nil]; }
- (void)webView:(WKWebView *)wv navigationResponse:(WKNavigationResponse *)nr didBecomeDownload:(WKDownload *)d { [d cancel:nil]; }
- (void)webView:(WKWebView *)wv didFinishNavigation:(WKNavigation *)n { self.loaded = YES; self.failed = nil; wv.hidden = NO; if (self.told) self.told(YES); }
// A page that could not be read leaves the viewer's paper showing, and its line says why.
- (void)webView:(WKWebView *)wv didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
    if (e.code == NSURLErrorCancelled) return;
    if (self.told) { self.told(NO); return; }
    wv.hidden = YES;
    self.failed = [self.start.scheme isEqualToString:SHOW_SCHEME] ? @"The page could not be read." : [NSString stringWithFormat:@"Nothing is answering at %@%@", self.start.host ?: @"", self.start.port ? [NSString stringWithFormat:@":%@", self.start.port] : @""];
}
- (void)webView:(WKWebView *)wv didFailNavigation:(WKNavigation *)n withError:(NSError *)e { if (e.code == NSURLErrorCancelled) return; self.failed = @"The page stopped loading."; if (self.told) self.told(NO); }
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)wv { self.failed = @"The page stopped."; if (self.told) self.told(NO); }
// No popups, no panels, no camera, microphone or place.
- (WKWebView *)webView:(WKWebView *)wv createWebViewWithConfiguration:(WKWebViewConfiguration *)c forNavigationAction:(WKNavigationAction *)na windowFeatures:(WKWindowFeatures *)f { [self want:na.request.URL]; return nil; }
- (void)webView:(WKWebView *)wv runJavaScriptAlertPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(void))done { done(); }
- (void)webView:(WKWebView *)wv runJavaScriptConfirmPanelWithMessage:(NSString *)m initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(BOOL))done { done(NO); }
- (void)webView:(WKWebView *)wv runJavaScriptTextInputPanelWithPrompt:(NSString *)p defaultText:(NSString *)d initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(NSString *))done { done(nil); }
- (void)webView:(WKWebView *)wv runOpenPanelWithParameters:(WKOpenPanelParameters *)p initiatedByFrame:(WKFrameInfo *)f completionHandler:(void (^)(NSArray<NSURL *> *))done { done(nil); }
- (void)webView:(WKWebView *)wv requestMediaCapturePermissionForOrigin:(WKSecurityOrigin *)o initiatedByFrame:(WKFrameInfo *)f type:(WKMediaCaptureType)t decisionHandler:(void (^)(WKPermissionDecision))decide API_AVAILABLE(macos(12.0)) { decide(WKPermissionDecisionDeny); }
// A host the page's policy blocked, told by Final's own script in a world of its own, which the
// page cannot see or reach.
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    if (![m.body isKindOfClass:NSString.class]) return;
    NSURL *u = [NSURL URLWithString:m.body];
    NSString *host = u.host.length ? (u.port ? [NSString stringWithFormat:@"%@:%@", u.host, u.port] : u.host) : nil;
    if (host && self.blocked.count < 8) [self.blocked addObject:host];
}
@end

// The page's view: no menu of WebKit's own (Final's is on the item), and Escape is the window's.
@interface FinalShowWeb : WKWebView
@end
@implementation FinalShowWeb
- (void)willOpenMenu:(NSMenu *)menu withEvent:(NSEvent *)e { [menu removeAllItems]; }
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

static FinalShowPage *show_page_of(int32_t slot) { return g_show_pages ? g_show_pages[@(slot)] : nil; }
static WKWebView *show_web_of(int32_t slot) {
    WKWebView *v = (WKWebView *)show_box(slot).subviews.firstObject;
    return [v isKindOfClass:WKWebView.class] ? v : nil;
}

// Where compiled rule lists are kept: the temporary folder, not WebKit's own store.
static WKContentRuleListStore *show_rule_store(void) {
    static WKContentRuleListStore *store = nil;
    if (!store) {
        NSURL *d = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"final-show-rules"] isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:d withIntermediateDirectories:YES attributes:nil error:nil];
        store = [WKContentRuleListStore storeWithURL:d];
    }
    return store;
}

// Loads the slot's page: with its rules first, unless the person allowed the network.
static void show_web_load(int32_t slot) {
    WKWebView *v = show_web_of(slot);
    FinalShowPage *p = show_page_of(slot);
    if (!v || !p) return;
    [v.configuration.userContentController removeAllContentRuleLists];
    p.first = NO;
    p.loaded = NO;
    p.failed = nil;
    p.wants = nil;
    [p.blocked removeAllObjects];
    if (p.net) { [v loadRequest:[NSURLRequest requestWithURL:p.start]]; return; }
    NSString *ident = [NSString stringWithFormat:@"final-show-%d", slot];
    [show_rule_store() compileContentRuleListForIdentifier:ident encodedContentRuleList:p.rules completionHandler:^(WKContentRuleList *list, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            WKWebView *now = show_web_of(slot);
            if (now != v) return;
            if (!list) { p.failed = @"The page's sandbox could not be set up, so it was not run."; return; }
            [v.configuration.userContentController addContentRuleList:list];
            [v loadRequest:[NSURLRequest requestWithURL:p.start]];
        });
    }];
}

static int show_testing(void) {
    const char *d = getenv("FINAL_DEBUG"), *h = getenv("FINAL_HIDE");
    return d && h && strcmp(d, "1") == 0 && strcmp(h, "1") == 0;
}

// What a page is run with: the file f served from the folder r (that file alone when only), or the
// local address u, its rules and policy; nil when it is neither.
static FinalShowPage *show_page_make(NSString *f, NSString *r, BOOL only, NSString *u, NSString *rules, NSString *csp) {
    FinalShowPage *p = [FinalShowPage new];
    p.blocked = [NSMutableOrderedSet orderedSet];
    p.rules = rules;
    p.csp = csp;
    if (f.length) {
        char real[PATH_MAX];
        if (!realpath(r.fileSystemRepresentation, real)) return nil;
        p.root = [NSString stringWithUTF8String:real];
        if (!realpath(f.fileSystemRepresentation, real)) return nil;
        NSString *rf = [NSString stringWithUTF8String:real];
        if (only) p.only = rf;
        if (![rf hasPrefix:[p.root stringByAppendingString:@"/"]]) return nil;
        NSString *rel = [rf substringFromIndex:p.root.length + 1];
        NSString *path = [rel stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
        p.start = [NSURL URLWithString:[NSString stringWithFormat:@"%@://page/%@", SHOW_SCHEME, path]];
    } else {
        p.start = [NSURL URLWithString:u];
        if (!([p.start.scheme isEqualToString:@"http"] || [p.start.scheme isEqualToString:@"https"])) return nil;
    }
    return p.start && p.rules && p.csp ? p : nil;
}

// What neither WebKit's switches nor the page's policy cut, taken out of every frame before a script
// of the page runs, for good: peer connections, which would reach the network past both, and speech,
// which would sound with no press.
static NSString *const SHOW_CUT = @"for (const n of ['RTCPeerConnection', 'webkitRTCPeerConnection']) try { Object.defineProperty(window, n, { value: undefined, writable: false, configurable: false }) } catch (e) {}"
    "try { const p = SpeechSynthesis.prototype, speak = p.speak; Object.defineProperty(p, 'speak', { value: function (u) { if (navigator.userActivation.hasBeenActive) speak.call(this, u) }, writable: false, configurable: false }) } catch (e) {}";
// And of a page no one sees: speech whole, and what asks something of a person.
static NSString *const SHOW_CUT_STILL = @"for (const n of ['speechSynthesis', 'SpeechSynthesisUtterance']) try { Object.defineProperty(window, n, { value: undefined, writable: false, configurable: false }) } catch (e) {}"
    "for (const [n, r] of [['alert', undefined], ['confirm', false], ['prompt', null], ['print', undefined], ['open', null]]) try { Object.defineProperty(window, n, { value: function () { return r }, writable: false, configurable: false }) } catch (e) {}";

// The one web view a page runs in, seen or not, in its sandbox.
static FinalShowWeb *show_web_make(FinalShowPage *p, Class kind, NSRect frame) {
    WKWebViewConfiguration *c = [WKWebViewConfiguration new];
    // One pool for every page: though WebKit says the choice does nothing now, one anew holds the main
    // thread for some 40 ms more. Each page keeps a store and a process of its own all the same.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    static WKProcessPool *pool = nil;
    if (!pool) pool = [WKProcessPool new];
    c.processPool = pool;
#pragma clang diagnostic pop
    c.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
    c.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
    c.preferences.javaScriptCanOpenWindowsAutomatically = NO;
    c.suppressesIncrementalRendering = NO;
    if (p.root.length) [c setURLSchemeHandler:p forURLScheme:SHOW_SCHEME];
    NSString *cut = p.still ? [SHOW_CUT stringByAppendingString:SHOW_CUT_STILL] : SHOW_CUT;
    [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:cut injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO]];
    FinalShowWeb *v = [[kind alloc] initWithFrame:frame configuration:c];
    v.navigationDelegate = p;
    v.UIDelegate = p;
    v.allowsBackForwardNavigationGestures = NO;
    v.allowsLinkPreview = NO;
    [v unregisterDraggedTypes];
    // A test window kept out of sight (FINAL_DEBUG with FINAL_HIDE) is occluded, where WebKit
    // holds a page back; only there is it told to go on as if it were seen.
    // The private selector is put together and looked up only there, so nothing else of the
    // build names it (a Mac App Store build strips this block).
    if (show_testing()) {
        SEL occl = NSSelectorFromString([@[@"_setWindow", @"Occlusion", @"DetectionEnabled:"] componentsJoinedByString:@""]);
        if ([v respondsToSelector:occl]) ((void (*)(id, SEL, BOOL))objc_msgSend)(v, occl, NO);
    }
    return v;
}

// Runs a page in slot slot, hidden until it is placed: the file at file served from root (that file
// alone when only is 1), or the local address url; rules and csp cut the network unless net is
// 1; inspect lets Web Inspector in (FINAL_DEBUG). 1 when made.
int32_t final_show_web(int32_t slot, const uint8_t *file, uint64_t file_len, const uint8_t *root, uint64_t root_len, int32_t only, const uint8_t *url, uint64_t url_len, const uint8_t *rules, uint64_t rules_len, const uint8_t *csp, uint64_t csp_len, int32_t net, int32_t inspect) {
    @autoreleasepool {
        NSWindow *w = show_window();
        if (!w) return 0;
        final_show_close(slot);
        show_watch(w);
        FinalShowPage *p = show_page_make(show_string(file, file_len), show_string(root, root_len), only == 1, show_string(url, url_len), show_string(rules, rules_len), show_string(csp, csp_len));
        if (!p) return 0;
        p.net = net == 1;
        FinalShowWeb *v = show_web_make(p, FinalShowWeb.class, NSZeroRect);
        WKUserContentController *uc = v.configuration.userContentController;
        WKContentWorld *world = [WKContentWorld worldWithName:@"final-show"];
        NSString *js = @"document.addEventListener('securitypolicyviolation', function (e) { try { window.webkit.messageHandlers.blocked.postMessage(String(e.blockedURI)); } catch (x) {} }, true);";
        [uc addUserScript:[[WKUserScript alloc] initWithSource:js injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO inContentWorld:world]];
        [uc addScriptMessageHandler:p contentWorld:world name:@"blocked"];
        v.allowsMagnification = YES;
        if (@available(macOS 13.3, *)) v.inspectable = inspect == 1;
        NSView *box = [[NSView alloc] initWithFrame:NSZeroRect];
        box.wantsLayer = YES;
        box.layer.masksToBounds = YES;
        box.hidden = YES;
        v.wantsLayer = YES;
        [box addSubview:v];
        [w.contentView addSubview:box];
        if (!g_show_boxes) g_show_boxes = [NSMutableDictionary dictionary];
        if (!g_show_pages) g_show_pages = [NSMutableDictionary dictionary];
        g_show_boxes[@(slot)] = box;
        g_show_last = box.subviews.firstObject;
        g_show_pages[@(slot)] = p;
        g_show_escape = 0;
        show_web_load(slot);
        return 1;
    }
}

// The slot's page as lines: loaded 0 or 1, failed and why, the hosts its policy blocked, the
// address it last wanted to leave for; its length (copied when it fits), 0 with no page.
int64_t final_show_web_state(int32_t slot, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        FinalShowPage *p = show_page_of(slot);
        if (!p || !show_web_of(slot)) return 0;
        NSString *s = [NSString stringWithFormat:@"loaded\t%d\nfailed\t%@\nblocked\t%@\nwants\t%@\nnet\t%d\n", p.loaded ? 1 : 0, p.failed ?: @"", [p.blocked.array componentsJoinedByString:@","], p.wants ?: @"", p.net ? 1 : 0];
        return show_put(s, out, cap);
    }
}

// Loads the slot's page again; with net 1 the person allowed the network: without its rules and
// its policy from then on. 1 when there was a page.
int32_t final_show_web_reload(int32_t slot, int32_t net) {
    @autoreleasepool {
        FinalShowPage *p = show_page_of(slot);
        if (!p || !show_web_of(slot)) return 0;
        if (net == 1) p.net = YES;
        show_web_load(slot);
        return 1;
    }
}

// Writes what the slot's page shows to a PNG at path (a test's check that it draws); 1 when asked.
int32_t final_show_web_snap(int32_t slot, const uint8_t *path, uint64_t len) {
    WKWebView *v = show_web_of(slot);
    NSString *to = show_string(path, len);
    if (!v || !to) return 0;
    WKSnapshotConfiguration *c = [WKSnapshotConfiguration new];
    [v takeSnapshotWithConfiguration:c completionHandler:^(NSImage *img, NSError *e) {
        CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
        if (!cg) { [[NSString stringWithFormat:@"failed %@\n", e.localizedDescription ?: @""] writeToFile:[to stringByAppendingString:@".err"] atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cg];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:to atomically:YES];
    }];
    return 1;
}

// The slot's sandbox as it is set, a fact a line, for a test to check; its length, 0 with no page.
int64_t final_show_web_facts(int32_t slot, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        WKWebView *v = show_web_of(slot);
        FinalShowPage *p = show_page_of(slot);
        if (!v || !p) return 0;
        WKWebViewConfiguration *c = v.configuration;
        int inspectable = 0;
        if (@available(macOS 13.3, *)) inspectable = v.inspectable ? 1 : 0;
        NSString *s = [NSString stringWithFormat:@"persistent\t%d\nwindows\t%d\nmedia_user\t%d\ngestures\t%d\nlink_preview\t%d\ndrags\t%lu\ninspectable\t%d\nnavigation\t%d\nui\t%d\nscheme\t%d\nstart\t%@\nroot\t%@\nonly\t%@\n",
            c.websiteDataStore.isPersistent ? 1 : 0, c.preferences.javaScriptCanOpenWindowsAutomatically ? 1 : 0,
            c.mediaTypesRequiringUserActionForPlayback == WKAudiovisualMediaTypeAll ? 1 : 0, v.allowsBackForwardNavigationGestures ? 1 : 0,
            v.allowsLinkPreview ? 1 : 0, (unsigned long)v.registeredDraggedTypes.count, inspectable, v.navigationDelegate == p ? 1 : 0, v.UIDelegate == p ? 1 : 0,
            [c urlSchemeHandlerForURLScheme:SHOW_SCHEME] == p ? 1 : 0, p.start.absoluteString, p.root ?: @"", p.only ?: @""];
        return show_put(s, out, cap);
    }
}

// ---- A page's still: run unseen, drawn once, let go ----

// A page moving still, or with nothing drawn yet, is looked at again every STILL_LOOK seconds until
// STILL_MOVING since its start, when it is taken as it is; STILL_MOST, and STILL_MEMORY more than the
// web's processes held before, end it.
static const double STILL_LOOK = 0.15, STILL_MOVING = 3.0, STILL_MOST = 5.0;
static const uint64_t STILL_MEMORY = 1024ull * 1024 * 1024;

// The view of a page no one sees: out of the pointer's, the keyboard's and VoiceOver's reach.
@interface FinalShowUnseen : FinalShowWeb
@end
@implementation FinalShowUnseen
- (BOOL)acceptsFirstResponder { return NO; }
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (BOOL)isAccessibilityElement { return NO; }
- (NSArray *)accessibilityChildren { return @[]; }
@end

// The one on its way: its ticket (a thumbnail's), view and page, the pixels it is drawn at, where it is
// kept (any theme, this theme, or that it has none) and what its file was as it began.
@interface FinalShowStill : NSObject
@property int64_t ticket;
@property (strong) FinalShowUnseen *view;
@property (strong) FinalShowPage *page;
@property int w, h;
@property (copy) NSString *file, *any, *themed, *none;
@property struct stat was;
@property double began, over;
@property (strong) NSData *last;
@property (strong) dispatch_source_t watch;
@end
@implementation FinalShowStill
@end
static FinalShowStill *g_still = nil;
// What the last ones did, for a test: how many ran, the last's code, the milliseconds it held the main
// thread as it was made and loaded, those it took in all, and the megabytes the web's processes grew by at most.
static int g_still_ran = 0;
static int64_t g_still_code = 0;
static double g_still_held = 0, g_still_took = 0, g_still_peak = 0;

static double show_secs(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e9; }

// How much memory each process that runs web content holds. Which of them is this page's no public
// call says, so any that grows too far ends the page (its view let go): nothing is ever killed by its id.
static NSDictionary<NSNumber *, NSNumber *> *show_web_memory(void) {
    static pid_t pids[16384];
    int n = proc_listpids(PROC_ALL_PIDS, 0, pids, sizeof pids) / (int)sizeof(pid_t);
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (int i = 0; i < n; i++) {
        char name[2 * MAXCOMLEN + 1] = {0};
        if (pids[i] <= 0 || proc_name(pids[i], name, sizeof name) <= 0 || strcmp(name, "com.apple.WebKit.WebContent") != 0) continue;
        struct rusage_info_v2 r;
        if (proc_pid_rusage(pids[i], RUSAGE_INFO_V2, (rusage_info_t *)&r) == 0) d[@(pids[i])] = @(r.ri_phys_footprint);
    }
    return d;
}

static BOOL show_same_file(NSString *p, struct stat was) {
    struct stat st;
    return stat(p.fileSystemRepresentation, &st) == 0 && st.st_size == was.st_size && st.st_mtimespec.tv_sec == was.st_mtimespec.tv_sec && st.st_mtimespec.tv_nsec == was.st_mtimespec.tv_nsec && st.st_ino == was.st_ino;
}

static void show_ticket_put(int64_t ticket, NSArray *what) {
    [g_thumbs_lock lock];
    g_thumbs[@(ticket)] = what;
    [g_thumbs_lock unlock];
}

// Lets the page go, whose process ends with its view however busy it is. code 0 leaves its ticket to
// what draws it; -2 says it has no still (noted, while its file is what it was, so that it is not run
// again), -3 that it was only let go.
static void show_still_end(int64_t code) {
    @autoreleasepool {
        FinalShowStill *s = g_still;
        if (!s) return;
        g_still = nil;
        g_still_code = code;
        g_still_took = (show_secs() - s.began) * 1000;
        dispatch_source_cancel(s.watch);
        s.page.told = nil;
        WKWebView *v = s.view;
        s.view = nil;
        [v stopLoading];
        [v setAllMediaPlaybackSuspended:YES completionHandler:nil];
        [v.configuration.userContentController removeAllUserScripts];
        [v.configuration.userContentController removeAllContentRuleLists];
        v.navigationDelegate = nil;
        v.UIDelegate = nil;
        [v removeFromSuperview];
        if (code == -2 && s.none.length && show_same_file(s.file, s.was)) [NSFileManager.defaultManager createFileAtPath:s.none contents:nil attributes:nil];
        if (code != 0) show_ticket_put(s.ticket, @[@(code)]);
    }
}

// Whether every pixel of an RGBA picture is the first's: a page with nothing drawn.
static BOOL show_blank(const uint8_t *px, size_t bytes) { return bytes < 8 || memcmp(px, px + 4, bytes - 4) == 0; }

// Premultiplied RGBA as ui takes a picture, whose colours are whole whatever shows through them.
static void show_straight(uint8_t *px, size_t bytes) {
    for (size_t i = 0; i < bytes; i += 4) {
        int a = px[i + 3];
        if (a > 0 && a < 255) for (int c = 0; c < 3; c++) px[i + c] = (uint8_t)MIN(255, px[i + c] * 255 / a);
    }
}

// The page's last picture, off the main thread: its pixels, its foot faded where the page goes on below
// (more), kept as a PNG, then its ticket's.
static void show_still_draw(FinalShowStill *s, CGImageRef cg, BOOL more) {
    int w = s.w, h = s.h;
    int64_t ticket = s.ticket;
    NSString *to = s.page.follows ? s.themed : s.any, *file = s.file;
    struct stat was = s.was;
    CGImageRetain(cg);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            uint8_t *px = show_rgba(cg, w, h);
            CGImageRelease(cg);
            if (!px) { show_ticket_put(ticket, @[@-2]); return; }
            int fade = more ? h / 8 : 0;
            for (int y = h - fade; y < h; y++) {
                int k = (h - 1 - y) * 256 / fade;
                for (int x = 0; x < w * 4; x++) px[(size_t)y * w * 4 + x] = (uint8_t)(px[(size_t)y * w * 4 + x] * k / 256);
            }
            // Kept only as what the file still is: one written over meanwhile is drawn anew the next time.
            if (to.length && show_same_file(file, was)) {
                CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(px, (size_t)w, (size_t)h, 8, (size_t)w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
                CGColorSpaceRelease(cs);
                CGImageRef made = ctx ? CGBitmapContextCreateImage(ctx) : NULL;
                if (made) [[[[NSBitmapImageRep alloc] initWithCGImage:made] representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:to atomically:YES];
                CGImageRelease(made);
                CGContextRelease(ctx);
            }
            show_straight(px, (size_t)w * h * 4);
            show_ticket_put(ticket, @[@(((int64_t)w << 16) | h), [NSValue valueWithPointer:px]]);
        }
    });
}

// Looks at the page as it is, small: the same as the look before with something drawn, or out of
// time, it is taken whole; else looked at again.
static void show_still_look(int64_t ticket) {
    FinalShowStill *s = g_still;
    if (!s || s.ticket != ticket) return;
    double scale = MAX(1, s.view.window.backingScaleFactor);
    WKSnapshotConfiguration *small = [WKSnapshotConfiguration new];
    small.snapshotWidth = @(s.w / 8 / scale);
    [s.view takeSnapshotWithConfiguration:small completionHandler:^(NSImage *img, NSError *e) {
        FinalShowStill *s = g_still;
        if (!s || s.ticket != ticket) return;
        CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
        int w = s.w / 8, h = s.h / 8;
        uint8_t *px = cg ? show_rgba(cg, w, h) : NULL;
        NSData *now = px ? [NSData dataWithBytesNoCopy:px length:(NSUInteger)(w * h * 4) freeWhenDone:YES] : nil;
        BOOL blank = !now || show_blank(now.bytes, now.length), quiet = !blank && [now isEqualToData:s.last], late = show_secs() >= s.over;
        s.last = now;
        if (!quiet && !late) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(STILL_LOOK * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ show_still_look(ticket); });
            return;
        }
        if (blank) { show_still_end(-2); return; }
        [s.view callAsyncJavaScript:@"const d = document.scrollingElement || document.documentElement; return d ? d.scrollHeight - innerHeight : 0" arguments:nil inFrame:nil inContentWorld:[WKContentWorld worldWithName:@"final-show"] completionHandler:^(id left, NSError *e) {
            FinalShowStill *s = g_still;
            if (!s || s.ticket != ticket) return;
            BOOL more = [left isKindOfClass:NSNumber.class] && [left doubleValue] > 8;
            WKSnapshotConfiguration *whole = [WKSnapshotConfiguration new];
            whole.snapshotWidth = @(s.w / scale);
            [s.view takeSnapshotWithConfiguration:whole completionHandler:^(NSImage *img, NSError *e) {
                FinalShowStill *s = g_still;
                if (!s || s.ticket != ticket) return;
                CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
                if (!cg) { show_still_end(-2); return; }
                show_still_draw(s, cg, more);
                show_still_end(0);
            }];
        }];
    }];
}

// Runs the page at file unseen to draw its still, w by h pixels of a view css_w by css_h points, as
// final_show_web would run it (root, only, rules, csp) and with less: in the window, where WebKit draws,
// but out of its bounds, and only while someone can see that window, which WebKit asks too. dark is the
// theme it is told; any, themed and none are where the still is kept, for every theme or, when what the
// page is served speaks of one, for this, and the mark of a page with none. One at a time: gives its
// thumbnail ticket, 0 when it cannot run now.
int64_t final_show_still_start(const uint8_t *file, uint64_t file_len, const uint8_t *root, uint64_t root_len, int32_t only, const uint8_t *rules, uint64_t rules_len, const uint8_t *csp, uint64_t csp_len, int32_t css_w, int32_t css_h, int32_t w, int32_t h, int32_t dark, const uint8_t *any, uint64_t any_len, const uint8_t *themed, uint64_t themed_len, const uint8_t *none, uint64_t none_len) {
    @autoreleasepool {
        NSWindow *win = show_window();
        if (g_still || !win || final_show_cover(-1) == 1) return 0;
        double t0 = show_secs();
        show_watch(win);
        FinalShowPage *p = show_page_make(show_string(file, file_len), show_string(root, root_len), only == 1, nil, show_string(rules, rules_len), show_string(csp, csp_len));
        FinalShowStill *s = [FinalShowStill new];
        s.file = show_string(file, file_len);
        struct stat st;
        if (!p || stat(s.file.fileSystemRepresentation, &st) != 0) return 0;
        p.still = YES;
        s.was = st;
        s.page = p;
        s.w = w;
        s.h = h;
        s.any = show_string(any, any_len);
        s.themed = show_string(themed, themed_len);
        s.none = show_string(none, none_len);
        s.began = t0;
        s.over = t0 + STILL_MOVING;
        if (!g_thumbs_lock) { g_thumbs_lock = [NSLock new]; g_thumbs = [NSMutableDictionary dictionary]; g_thumb_plays = [NSMutableSet set]; }
        [g_thumbs_lock lock];
        int64_t ticket = s.ticket = ++g_thumb_ticket;
        [g_thumbs_lock unlock];
        s.view = (FinalShowUnseen *)show_web_make(p, FinalShowUnseen.class, NSMakeRect(-css_w - 4000, -css_h - 4000, css_w, css_h));
        s.view.appearance = [NSAppearance appearanceNamed:dark == 1 ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        [win.contentView addSubview:s.view positioned:NSWindowBelow relativeTo:nil];
        g_still_last = s.view;
        g_still = s;
        g_still_ran++;
        g_still_peak = 0;
        p.told = ^(BOOL loaded) {
            FinalShowStill *s = g_still;
            if (!s || s.ticket != ticket) return;
            // Its delegate's own call ends before the view goes.
            if (!loaded) { dispatch_async(dispatch_get_main_queue(), ^{ if (g_still.ticket == ticket) show_still_end(-2); }); return; }
            NSString *js = @"await document.fonts.ready; await new Promise(function (r) { requestAnimationFrame(function () { requestAnimationFrame(r) }) })";
            [s.view callAsyncJavaScript:js arguments:nil inFrame:nil inContentWorld:[WKContentWorld worldWithName:@"final-show"] completionHandler:^(id r, NSError *e) { show_still_look(ticket); }];
        };
        // Its time and its memory, looked at off the main thread.
        __block NSDictionary *was = nil;
        s.watch = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
        dispatch_source_set_timer(s.watch, DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC, 5 * NSEC_PER_MSEC);
        dispatch_source_set_event_handler(s.watch, ^{
            @autoreleasepool {
                NSDictionary<NSNumber *, NSNumber *> *now = show_web_memory();
                if (!was) was = now;
                uint64_t most = 0;
                for (NSNumber *k in now) {
                    uint64_t b = now[k].unsignedLongLongValue, a = [was[k] unsignedLongLongValue];
                    if (b > a) most = MAX(most, b - a);
                }
                BOOL out = most > STILL_MEMORY || show_secs() - t0 > STILL_MOST;
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!g_still || g_still.ticket != ticket) return;
                    g_still_peak = MAX(g_still_peak, most / 1048576.0);
                    if (out) show_still_end(-2);
                });
            }
        });
        dispatch_resume(s.watch);
        __weak WKWebView *v = s.view;
        [show_rule_store() compileContentRuleListForIdentifier:@"final-show-still" encodedContentRuleList:p.rules completionHandler:^(WKContentRuleList *list, NSError *e) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!g_still || g_still.ticket != ticket) return;
                if (!list) { g_still.none = nil; show_still_end(-2); return; }
                double t = show_secs();
                [v.configuration.userContentController addContentRuleList:list];
                [v loadRequest:[NSURLRequest requestWithURL:p.start]];
                g_still_held += (show_secs() - t) * 1000;
            });
        }];
        g_still_held = (show_secs() - t0) * 1000;
        return ticket;
    }
}

// A page's kept still, w by h pixels, into out as ui takes it; 1 when it was read.
int32_t final_show_still_kept(const uint8_t *path, uint64_t len, int32_t w, int32_t h, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        uint64_t bytes = (uint64_t)w * (uint64_t)h * 4;
        CGImageSourceRef src = cap >= bytes ? CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:show_string(path, len)], NULL) : NULL;
        CGImageRef cg = src ? CGImageSourceCreateImageAtIndex(src, 0, NULL) : NULL;
        if (src) CFRelease(src);
        uint8_t *px = cg ? show_rgba(cg, w, h) : NULL;
        CGImageRelease(cg);
        if (!px) return 0;
        show_straight(px, bytes);
        memcpy(out, px, bytes);
        free(px);
        return 1;
    }
}

// What the last still did, as one line for a test: how many ran, whether one runs, the last's code, the
// milliseconds it held the main thread as it was made and loaded, those it took in all, and the megabytes it grew to.
int64_t final_show_still_state(uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        return show_put([NSString stringWithFormat:@"ran\t%d\nnow\t%d\ncode\t%lld\nheld\t%.1f\ntook\t%.0f\npeak\t%.0f\n", g_still_ran, g_still ? 1 : 0, g_still_code, g_still_held, g_still_took, g_still_peak], out, cap);
    }
}
