// What a reply shows of a file beyond a picture (shown.blood, show.blood): what a file is
// (final_show_probe), Quick Look's thumbnail of it off the main thread (final_show_thumb_start),
// its icon, and the native view the viewer shows it large in (PDFKit's, or Quick Look's preview),
// hosted in the window at a ui surface's placement and kept in step with it each frame.
// Nothing here runs a file, loads from the network or plays a sound: a PDF's links do nothing,
// Quick Look's previews do not start, and a page is never handed to Quick Look (lib/kinds.blood).
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <PDFKit/PDFKit.h>
#import <Quartz/Quartz.h>
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <AVFoundation/AVFoundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <stdint.h>
#include <string.h>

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
        NSString *line = [NSString stringWithFormat:@"1\t%d\t%llu\t%@\t%@\t%ld\t%ld\t%ld\t%ld\t%@",
            folder ? 1 : 0, bytes, uti, [what stringByReplacingOccurrencesOfString:@"\t" withString:@" "],
            lround(w), lround(h), pages, items, hex];
        return show_put(line, out, cap);
    }
}

// Quick Look's thumbnails asked for, by ticket: each one's RGBA pixels and w << 16 | h once made,
// -2 when Quick Look had only an icon or none.
static NSLock *g_thumbs_lock = nil;
static NSMutableDictionary<NSNumber *, NSArray *> *g_thumbs = nil;
static int64_t g_thumb_ticket = 0;

// Asks Quick Look for the thumbnail of the file at path, at most w_px by h_px pixels, off the main
// thread (Quick Look's generators run in their own sandboxed processes); gives its ticket.
int64_t final_show_thumb_start(const uint8_t *path, uint64_t len, int32_t w_px, int32_t h_px) {
    if (!g_thumbs_lock) { g_thumbs_lock = [NSLock new]; g_thumbs = [NSMutableDictionary dictionary]; }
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
            CGImageRef cg = th && th.type == QLThumbnailRepresentationTypeThumbnail ? th.CGImage : NULL;
            if (cg) {
                double iw = (double)CGImageGetWidth(cg), ih = (double)CGImageGetHeight(cg);
                double k = MIN(1.0, MIN(MAX(1, w_px) / iw, MAX(1, h_px) / ih));
                int64_t tw = MAX(1, (int64_t)lround(iw * k)), tx = MAX(1, (int64_t)lround(ih * k));
                uint8_t *px = show_rgba(cg, tw, tx);
                if (px) { buf = [NSValue valueWithPointer:px]; code = (tw << 16) | tx; }
            }
            [g_thumbs_lock lock];
            g_thumbs[@(ticket)] = buf ? @[@(code), buf] : @[@(code)];
            [g_thumbs_lock unlock];
        }
    }];
    return ticket;
}

// Thumbnail ticket's state: 0 while Quick Look works, -1 for a ticket it does not have, -2 for
// none; else w << 16 | h, its pixels copied into out and let go when cap holds them.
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
    } else if (code == -2 && out) [g_thumbs removeObjectForKey:@(ticket)];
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
static NSView *show_box(int32_t slot) { return g_show_boxes ? g_show_boxes[@(slot)] : nil; }

// Escape pressed in a hosted view, which has the keys once it is clicked: for the window to close it.
static int32_t g_show_escape = 0;

// A PDF's view, where Escape is the window's, and its delegate, which opens none of its links.
@interface FinalShowPDF : PDFView
@end
@implementation FinalShowPDF
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

@interface FinalShowLinks : NSObject <PDFViewDelegate>
@end
@implementation FinalShowLinks
- (void)PDFViewWillClickOnLink:(PDFView *)sender withURL:(NSURL *)url {}
@end
static FinalShowLinks *g_show_links = nil;

// Quick Look's preview: nothing starts before a press, and Escape is the window's.
@interface FinalShowLook : QLPreviewView
@end
@implementation FinalShowLook
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53) g_show_escape = 1; else [super keyDown:e]; }
- (void)cancelOperation:(id)s { g_show_escape = 1; }
@end

// Shows the file at path in slot slot: how 3 a PDF in PDFKit's view, 5 Quick Look's preview,
// hidden until it is placed; 1 when made. A slot's view before is let go.
int32_t final_show_open(int32_t slot, int32_t how, const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        NSWindow *w = show_window();
        NSString *p = show_string(path, len);
        if (!w || !p) return 0;
        if (!g_show_boxes) g_show_boxes = [NSMutableDictionary dictionary];
        [show_box(slot) removeFromSuperview];
        [g_show_boxes removeObjectForKey:@(slot)];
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
        } else if (how == 5) {
            FinalShowLook *v = [[FinalShowLook alloc] initWithFrame:NSZeroRect style:QLPreviewViewStyleNormal];
            v.autostarts = NO;
            v.shouldCloseWithWindow = NO;
            v.previewItem = u;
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
        g_show_escape = 0;
        return 1;
    }
}

// A PDF's page in slot slot, after stepping step pages (0 none): its number << 16 | its pages, 0
// for a slot with no PDF.
int32_t final_show_page(int32_t slot, int32_t step) {
    PDFView *v = (PDFView *)show_box(slot).subviews.firstObject;
    if (![v isKindOfClass:PDFView.class] || !v.document) return 0;
    if (step > 0 && v.canGoToNextPage) [v goToNextPage:nil];
    if (step < 0 && v.canGoToPreviousPage) [v goToPreviousPage:nil];
    NSInteger n = v.currentPage ? [v.document indexForPage:v.currentPage] + 1 : 1;
    return (int32_t)((MIN(n, 32767) << 16) | MIN(v.document.pageCount, 65535));
}

// 1 once after Escape was pressed in a hosted view.
int32_t final_show_escaped(void) {
    int32_t e = g_show_escape;
    g_show_escape = 0;
    return e;
}

// Puts slot slot at its placement in window points from the top left: its rect x y w h, the
// clip it is cut to (cx cy cw ch) and its corners' radius, or hides it. One CA transaction,
// with no animation.
void final_show_place(int32_t slot, float x, float y, float w, float h, float cx, float cy, float cw, float ch, float radius, int32_t hidden) {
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

// Lets slot slot's view go; the keys go back to the window's own view if they were in it.
void final_show_close(int32_t slot) {
    NSView *box = show_box(slot);
    if (!box) return;
    NSWindow *w = box.window;
    NSResponder *r = w.firstResponder;
    BOOL inside = [r isKindOfClass:NSView.class] && [(NSView *)r isDescendantOf:box];
    [box removeFromSuperview];
    [g_show_boxes removeObjectForKey:@(slot)];
    if (inside && w) {
        for (NSView *v in w.contentView.subviews) if (v.acceptsFirstResponder) { [w makeFirstResponder:v]; break; }
    }
}
