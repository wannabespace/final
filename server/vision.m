// Reading text off images with Vision, for a server on a Mac (`vision.blood`); a server elsewhere
// gets `headless/vision.c`.
#import <Foundation/Foundation.h>
#import <Vision/Vision.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

// Text read off images, by path: an NSNull while Vision still reads it on its queue.
static NSMutableDictionary<NSString *, id> *g_ocr = nil;

static NSData *final_ocr_read(NSString *p) {
    VNRecognizeTextRequest *req = [[VNRecognizeTextRequest alloc] init];
    req.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    req.usesLanguageCorrection = YES;
    if (@available(macOS 13.0, *)) req.automaticallyDetectsLanguage = YES;
    VNImageRequestHandler *h = [[VNImageRequestHandler alloc] initWithURL:[NSURL fileURLWithPath:p] options:@{}];
    NSMutableString *text = [NSMutableString string];
    if ([h performRequests:@[req] error:nil]) {
        NSArray<VNRecognizedTextObservation *> *obs = [req.results sortedArrayUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a, VNRecognizedTextObservation *b) {
            CGFloat ya = a.boundingBox.origin.y + a.boundingBox.size.height, yb = b.boundingBox.origin.y + b.boundingBox.size.height;
            if (fabs(ya - yb) > 0.01) return ya > yb ? NSOrderedAscending : NSOrderedDescending;
            return a.boundingBox.origin.x < b.boundingBox.origin.x ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (VNRecognizedTextObservation *o in obs) {
            VNRecognizedText *t = [o topCandidates:1].firstObject;
            if (t) [text appendFormat:@"%@\n", t.string];
        }
    }
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

// The text in the image at a path as UTF-8 (one recognized line a line, top to bottom, in any
// language Vision reads), copied into out when cap is enough; gives its length either way.
// Vision can take long (most of a minute when its models are cold), so the first call starts
// the reading on a background queue and gives -1, as does every call until it is done. The
// call that copies the text forgets it.
int64_t final_ocr(const uint8_t *path, uint64_t len, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        NSString *p = [[NSString alloc] initWithBytes:path length:(NSUInteger)len encoding:NSUTF8StringEncoding];
        if (!p) return 0;
        static dispatch_queue_t queue;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            g_ocr = [NSMutableDictionary dictionary];
            queue = dispatch_queue_create("final.ocr", DISPATCH_QUEUE_SERIAL);
        });
        id got;
        @synchronized (g_ocr) {
            got = g_ocr[p];
            if (!got) g_ocr[p] = [NSNull null];
        }
        if (!got) {
            dispatch_async(queue, ^{
                @autoreleasepool {
                    NSData *text = final_ocr_read(p);
                    @synchronized (g_ocr) { g_ocr[p] = text; }
                }
            });
            return -1;
        }
        if (got == [NSNull null]) return -1;
        NSData *text = got;
        uint64_t n = (uint64_t)text.length;
        if (out && cap >= n) {
            memcpy(out, text.bytes, (size_t)n);
            @synchronized (g_ocr) { [g_ocr removeObjectForKey:p]; }
        }
        return (int64_t)n;
    }
}
