// Voice input for the window: the microphone (or a sound file played as if it were it, for
// tests) through Apple's on-device speech recognizer, with the input's level for the waveform.
// Its frameworks are loaded the first time the window listens, never by --serve or --attach.
// The window polls final_voice_state, final_voice_level and final_voice_text.
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>
#include <dlfcn.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

// The executable's Info.plist, which a bare executable carries in this section: macOS reads why it
// may use the microphone and speech recognition from it, and without these the frameworks stop
// the process when they are asked. (No bundle identifier: the preferences stay where they are.)
#define INFO_PLIST "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" \
    "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n" \
    "<plist version=\"1.0\"><dict>\n" \
    "<key>NSMicrophoneUsageDescription</key><string>Final uses the microphone only while you dictate a message.</string>\n" \
    "<key>NSSpeechRecognitionUsageDescription</key><string>Final turns what you dictate into the text of your message.</string>\n" \
    "</dict></plist>\n"
__attribute__((used, section("__TEXT,__info_plist"))) static const char info_plist[sizeof(INFO_PLIST) - 1] = INFO_PLIST;

// What the window reads back: 0 idle, 1 asking for the microphone, 2 listening, 3 finishing
// (the audio has ended, the last words are being recognised), 4 done (the text is final),
// 5 denied (the text names what), 6 no input device, 7 failed (the text says why).
enum { V_IDLE, V_ASKING, V_LISTENING, V_FINISHING, V_DONE, V_DENIED, V_NO_INPUT, V_FAILED };

static NSObject *g_lock = nil;
int32_t final_voice_state(void);
static int32_t g_state = V_IDLE;
static NSString *g_text = @"";
static float g_peak = 0, g_last = 0;
static int g_fresh = 0;
// Bumped by every start and cancel, so callbacks of a session that is over change nothing.
static uint64_t g_session = 0;
static AVAudioEngine *g_engine = nil;
static SFSpeechRecognizer *g_rec = nil;
static SFSpeechAudioBufferRecognitionRequest *g_req = nil;
static SFSpeechRecognitionTask *g_task = nil;
static dispatch_source_t g_timer = nil;
static AVAudioFile *g_file = nil;

static void set_state(uint64_t session, int32_t state, NSString *text) {
    @synchronized (g_lock) {
        if (session != g_session) return;
        g_state = state;
        if (text) g_text = [text copy];
    }
}

static void heard(AVAudioPCMBuffer *buf) {
    if (!buf.floatChannelData || buf.frameLength == 0) return;
    const float *s = buf.floatChannelData[0];
    double sum = 0;
    for (AVAudioFrameCount i = 0; i < buf.frameLength; i++) sum += (double)s[i] * s[i];
    float rms = (float)sqrt(sum / buf.frameLength);
    @synchronized (g_lock) {
        g_peak = g_fresh ? MAX(g_peak, rms) : rms;
        g_fresh = 1;
    }
    [g_req appendAudioPCMBuffer:buf];
}

static int frameworks(void) {
    static int ok = -1;
    if (ok < 0) {
        ok = dlopen("/System/Library/Frameworks/AVFoundation.framework/AVFoundation", RTLD_LAZY) &&
             dlopen("/System/Library/Frameworks/Speech.framework/Speech", RTLD_LAZY) ? 1 : 0;
    }
    return ok;
}

// A recognizer that works on this Mac without the network: the system's language, else the
// first of the preferred languages that has one.
static SFSpeechRecognizer *recognizer(void) {
    Class R = NSClassFromString(@"SFSpeechRecognizer");
    NSMutableArray<NSString *> *tried = [NSMutableArray arrayWithObject:NSLocale.currentLocale.localeIdentifier];
    [tried addObjectsFromArray:NSLocale.preferredLanguages];
    for (NSString *l in tried) {
        SFSpeechRecognizer *r = [[R alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:l]];
        if (r && r.supportsOnDeviceRecognition) return r;
    }
    return nil;
}

static void stop_audio(void) {
    if (g_timer) { dispatch_source_cancel(g_timer); g_timer = nil; }
    g_file = nil;
    if (g_engine) {
        [g_engine.inputNode removeTapOnBus:0];
        [g_engine stop];
        g_engine = nil;
    }
}

static void begin(uint64_t session, NSString *path) {
    g_rec = recognizer();
    if (!g_rec) {
        NSString *lang = [NSLocale.currentLocale localizedStringForLanguageCode:NSLocale.currentLocale.languageCode] ?: @"this language";
        set_state(session, V_FAILED, [NSString stringWithFormat:@"Speech in %@ is not recognised on this Mac.", lang]);
        return;
    }
    g_req = [[NSClassFromString(@"SFSpeechAudioBufferRecognitionRequest") alloc] init];
    g_req.shouldReportPartialResults = YES;
    g_req.requiresOnDeviceRecognition = YES;
    g_req.addsPunctuation = YES;
    g_rec.queue = [[NSOperationQueue alloc] init];
    g_task = [g_rec recognitionTaskWithRequest:g_req resultHandler:^(SFSpeechRecognitionResult *res, NSError *err) {
        if (res) set_state(session, res.isFinal ? V_DONE : (g_state == V_FINISHING ? V_FINISHING : V_LISTENING), res.bestTranscription.formattedString);
        if (err && !res.isFinal) {
            @synchronized (g_lock) {
                if (session != g_session) return;
                // Ending with words heard (or none at all) is the end, not a failure.
                if (g_state == V_FINISHING || err.code == 1110 || err.code == 216 || err.code == 301) g_state = V_DONE;
                else { g_state = V_FAILED; g_text = err.localizedDescription ?: @"Dictation stopped."; }
            }
            dispatch_async(dispatch_get_main_queue(), ^{ stop_audio(); });
        }
    }];
    NSError *err = nil;
    if (path.length) {
        // A file plays into the recognizer in real time, as the microphone would.
        g_file = [[NSClassFromString(@"AVAudioFile") alloc] initForReading:[NSURL fileURLWithPath:path] error:&err];
        if (!g_file) { set_state(session, V_FAILED, err.localizedDescription ?: @"The file is no sound."); return; }
        AVAudioFormat *f = g_file.processingFormat;
        AVAudioFrameCount n = (AVAudioFrameCount)(f.sampleRate / 50);
        // The main queue runs when the window's loop lets it, so each tick reads what the clock
        // says is due since the start, a fiftieth of a second a buffer, and the file keeps time.
        uint64_t began = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
        g_timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(g_timer, dispatch_time(DISPATCH_TIME_NOW, 0), NSEC_PER_SEC / 50, NSEC_PER_MSEC);
        dispatch_source_set_event_handler(g_timer, ^{
            double due = (double)(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - began) / NSEC_PER_SEC * f.sampleRate;
            while (g_file && (double)g_file.framePosition < due) {
                AVAudioPCMBuffer *buf = [[NSClassFromString(@"AVAudioPCMBuffer") alloc] initWithPCMFormat:f frameCapacity:n];
                if (![g_file readIntoBuffer:buf error:nil] || buf.frameLength == 0) {
                    stop_audio();
                    [g_req endAudio];
                    set_state(session, V_FINISHING, nil);
                    return;
                }
                heard(buf);
            }
        });
        set_state(session, V_LISTENING, @"");
        dispatch_resume(g_timer);
        return;
    }
    g_engine = [[NSClassFromString(@"AVAudioEngine") alloc] init];
    AVAudioInputNode *input = g_engine.inputNode;
    AVAudioFormat *f = [input outputFormatForBus:0];
    if (f.channelCount == 0 || f.sampleRate == 0) { g_engine = nil; set_state(session, V_NO_INPUT, @""); return; }
    AVAudioNodeTapBlock tap = ^(AVAudioPCMBuffer *buf, AVAudioTime *when) { (void)when; heard(buf); };
    BOOL tapped = YES;
    if (@available(macOS 27.0, *)) tapped = [input installTapOnBus:0 bufferSize:1024 format:f error:&err block:tap];
    else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [input installTapOnBus:0 bufferSize:1024 format:f block:tap];
#pragma clang diagnostic pop
    }
    [g_engine prepare];
    if (!tapped || ![g_engine startAndReturnError:&err]) {
        stop_audio();
        set_state(session, V_FAILED, err.localizedDescription ?: @"The microphone did not start.");
        return;
    }
    set_state(session, V_LISTENING, @"");
}

static void cancel_all(void) {
    stop_audio();
    [g_task cancel];
    g_task = nil;
    g_req = nil;
}

// Starts listening to the microphone, or with a path to that sound file as if it were it; asks
// for the microphone first when macOS has not been told. Gives the state it is in.
int32_t final_voice_start(const uint8_t *path, uint64_t len) {
    @autoreleasepool {
        if (!g_lock) g_lock = [[NSObject alloc] init];
        cancel_all();
        uint64_t session;
        @synchronized (g_lock) {
            session = ++g_session;
            g_state = V_ASKING;
            g_text = @"";
            g_peak = g_last = 0;
            g_fresh = 0;
        }
        NSString *file = [[NSString alloc] initWithBytes:path length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
        if (!frameworks()) { set_state(session, V_FAILED, @"Speech recognition is not on this Mac."); return final_voice_state(); }
        Class R = NSClassFromString(@"SFSpeechRecognizer");
        NSInteger speech = (NSInteger)[R authorizationStatus];
        if (speech == SFSpeechRecognizerAuthorizationStatusDenied || speech == SFSpeechRecognizerAuthorizationStatusRestricted) {
            set_state(session, V_DENIED, @"speech");
            return final_voice_state();
        }
        if (file.length) { begin(session, file); return final_voice_state(); }
        Class D = NSClassFromString(@"AVCaptureDevice");
        NSString *audio = *(NSString *__strong *)dlsym(RTLD_DEFAULT, "AVMediaTypeAudio");
        if (![D defaultDeviceWithMediaType:audio]) { set_state(session, V_NO_INPUT, @""); return final_voice_state(); }
        NSInteger st = (NSInteger)[D authorizationStatusForMediaType:audio];
        if (st == AVAuthorizationStatusAuthorized) { begin(session, @""); return final_voice_state(); }
        if (st != AVAuthorizationStatusNotDetermined) { set_state(session, V_DENIED, @"microphone"); return final_voice_state(); }
        [D requestAccessForMediaType:audio completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                @synchronized (g_lock) { if (session != g_session) return; }
                if (granted) begin(session, @""); else set_state(session, V_DENIED, @"microphone");
            });
        }];
        return final_voice_state();
    }
}

// Stops the audio; the recognizer finishes with what it heard (state 3, then 4).
void final_voice_stop(void) {
    @autoreleasepool {
        if (!g_lock) return;
        stop_audio();
        [g_req endAudio];
        @synchronized (g_lock) { if (g_state == V_LISTENING) g_state = V_FINISHING; else if (g_state == V_ASKING) { g_session++; g_state = V_IDLE; } }
    }
}

// Stops everything and forgets what was heard.
void final_voice_cancel(void) {
    @autoreleasepool {
        if (!g_lock) return;
        @synchronized (g_lock) { g_session++; g_state = V_IDLE; g_text = @""; }
        cancel_all();
    }
}

int32_t final_voice_state(void) {
    if (!g_lock) return V_IDLE;
    @synchronized (g_lock) { return g_state; }
}

// The input's loudest RMS (0..1) since the last call; the last one again when no sound came since.
float final_voice_level(void) {
    if (!g_lock) return 0;
    @synchronized (g_lock) {
        if (g_fresh) { g_last = g_peak; g_peak = 0; g_fresh = 0; }
        return g_last;
    }
}

// The words heard so far (final in state 4), or what failed, as UTF-8 copied into out when cap
// is enough; gives its length either way.
int64_t final_voice_text(uint8_t *out, uint64_t cap) {
    if (!g_lock) return 0;
    @synchronized (g_lock) {
        NSData *d = [g_text dataUsingEncoding:NSUTF8StringEncoding];
        if (out && cap >= d.length) memcpy(out, d.bytes, d.length);
        return (int64_t)d.length;
    }
}
