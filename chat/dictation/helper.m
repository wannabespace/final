// final-dictation: the words of the microphone, a program of its own beside Final's in the bundle,
// so that a crash, the model's memory and the open microphone are never the window's. It owns all
// three and lives only while the person dictates: the window starts it as they do, and its end
// closes the microphone. The sound stays in this process's memory: it is never written, sent or kept.
//
//   final-dictation <model.tzf> <silero_vad.onnx> <language> [<file.wav>]
//
// With a file (16 kHz mono 16-bit), its sound is heard in the microphone's place, at the pace it
// was spoken: what the tests give it. Then no microphone is asked for or opened.
//
// It prints a line a fact, its fields apart by tabs:
//   ready                     the model is in and the microphone open: speak
//   words <final> <open>      final: words that no longer change, once each. open: what the sentence
//                             being spoken reads as now, in place of the open before it.
//   whole <text>              after a stop, all of it heard a second time and better, in place of every
//                             final before it; left out when that heard less, or ran past SOUND_MOST
//   end <loud> <dead>         nothing more comes. loud: the milliseconds louder than a quiet room; dead: 1
//                             when the microphone gave nothing but zeros. They say why no words came.
//   fail <why>                no more comes: model, denied (macOS keeps the microphone from Final),
//                             microphone (none, or it would not open), lost (it went, or changed), slept
// It reads one on its stdin: `stop` ends the last sentence, says it and ends. Its stdin's end (the
// window closed, or died) ends it at once.
//
//   final-dictation --microphone
//
// prints `<yes|no|>` and a name, apart by a tab: whether macOS lets Final have it (nothing before it was asked) and the name of
// the one it would open. It asks for nothing and opens nothing.
#import <AVFoundation/AVFoundation.h>
#import <IOKit/IOMessage.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#include <fcntl.h>
#include <signal.h>
#include <stdatomic.h>
#include <sys/time.h>
#include "tinyasr.h"

static tinyasr_models *models;
static tinyasr_session *session;
static dispatch_queue_t work; // the model's: every call of the session
static AVAudioEngine *engine;
static NSString *shown = @""; // the open words last said
static NSMutableData *sound; // all that was heard, 16-bit, for the second hearing
static NSUInteger said; // how many words were final
static atomic_long waiting; // samples heard and not yet given to the model
static long loud; // milliseconds louder than a quiet room
static BOOL dead = YES; // nothing but zeros so far

// The most sound that waits for the model (a minute): past it the Mac cannot keep up, and what comes is let go.
#define WAIT_MOST (60 * 16000)
// Louder than this, over a tenth of a second or so, is no quiet room: about -40 dBFS.
#define LOUD 0.01f
// The longest dictation heard a second time: 10 minutes, 19 MB, and a dozen seconds' work.
#define SOUND_MOST (600 * 16000 * sizeof(int16_t))

static void say(NSArray<NSString *> *fields) {
    NSMutableArray *clean = [NSMutableArray array];
    for (NSString *f in fields) [clean addObject:[[f componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "]];
    NSData *line = [[[clean componentsJoinedByString:@"\t"] stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    const char *p = line.bytes;
    size_t left = line.length;
    while (left) {
        ssize_t n = write(STDOUT_FILENO, p, left);
        if (n <= 0) _exit(0); // no one reads
        p += n;
        left -= (size_t)n;
    }
}

static void fail(NSString *why) {
    say(@[@"fail", why]);
    _exit(1);
}

// The words of one list as text: each after a space, but one its script joins to the word before.
static NSString *text_of(NSArray *lists) {
    NSMutableString *out = [NSMutableString string];
    for (NSArray *words in lists)
        for (NSDictionary *w in words) {
            if (out.length && ![w[@"join"] boolValue]) [out appendString:@" "];
            [out appendString:w[@"text"]];
        }
    return out;
}

// What the model says of the sound it was given: the words now final, and those still open.
static void tell(const char *json) {
    if (!json) return;
    NSArray *events = [NSJSONSerialization JSONObjectWithData:[NSData dataWithBytesNoCopy:(void *)json length:strlen(json) freeWhenDone:NO] options:0 error:nil];
    NSMutableArray *done = [NSMutableArray array];
    NSString *open = shown;
    for (NSDictionary *e in events) {
        NSString *type = e[@"type"];
        if ([type isEqual:@"commit"]) {
            [done addObject:e[@"words"]];
            said += [e[@"words"] count];
            open = @"";
        } else if ([type isEqual:@"partial"]) open = text_of(@[e[@"open"], e[@"tail"]]);
    }
    NSString *final_words = text_of(done);
    if (!final_words.length && [open isEqual:shown]) return;
    shown = open;
    say(@[@"words", final_words, open]);
}

static void hear(NSData *part) {
    long n = (long)(part.length / sizeof(float));
    if (atomic_fetch_add(&waiting, n) > WAIT_MOST) {
        atomic_fetch_sub(&waiting, n);
        return;
    }
    dispatch_async(work, ^{
        const float *x = part.bytes;
        float power = 0;
        for (long i = 0; i < n; i++) power += x[i] * x[i];
        if (power > 0) dead = NO;
        if (power > LOUD * LOUD * n) loud += n / 16;
        if (sound.length < SOUND_MOST)
            for (long i = 0; i < n; i++) {
                int16_t v = (int16_t)(fmaxf(-1, fminf(1, x[i])) * 32767);
                [sound appendBytes:&v length:sizeof v];
            }
        tell(tinyasr_session_push(session, x, (size_t)n));
        atomic_fetch_sub(&waiting, n);
    });
}

// The end of what was said. Silence first, longer than the 3 seconds after which the model closes a
// sentence whatever it makes of it: `finish` alone drops the last words it had only heard once.
static void close_session(void) {
    static float silence[52800];
    tell(tinyasr_session_push(session, silence, sizeof silence / sizeof *silence));
    tell(tinyasr_session_finish(session));
}

// All of it once more, each word with the sound on both sides of it. It can go blank on a sentence the
// first hearing had, so it counts only when it has nine tenths of the words.
static void hear_again(void) {
    size_t n = sound.length / sizeof(int16_t);
    if (sound.length >= SOUND_MOST || !said) return;
    tinyasr_file *file = tinyasr_file_new(models, tinyasr_session_lang(session), 0, NULL, 0);
    const int16_t *v = sound.bytes;
    float x[16000];
    for (size_t i = 0; i < n; i += 16000) {
        size_t k = MIN((size_t)16000, n - i);
        for (size_t j = 0; j < k; j++) x[j] = v[i + j] / 32768.0f;
        tinyasr_file_push(file, x, k);
    }
    tinyasr_file_finish(file);
    NSMutableArray *words = [NSMutableArray array];
    for (const char *json; (json = tinyasr_file_next(file));)
        [words addObjectsFromArray:[NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:json length:strlen(json)] options:0 error:nil]];
    if (words.count * 10 >= said * 9) say(@[@"whole", text_of(@[words])]);
}

static void finish(void) {
    [engine.inputNode removeTapOnBus:0];
    [engine stop];
    dispatch_async(work, ^{
        close_session();
        hear_again();
        say(@[@"end", @(loud).stringValue, dead ? @"1" : @"0"]);
        _exit(0);
    });
}

// The Mac goes to sleep: the microphone is closed first, what was said is said, and dictation is over, so
// it never listens as the lid opens again.
static io_connect_t power;
static void on_power(void *context, io_service_t service, natural_t kind, void *what) {
    if (kind == kIOMessageCanSystemSleep) IOAllowPowerChange(power, (long)what);
    if (kind != kIOMessageSystemWillSleep) return;
    [engine stop];
    dispatch_async(work, ^{
        close_session();
        say(@[@"fail", @"slept"]);
        IOAllowPowerChange(power, (long)what);
        _exit(1);
    });
}

static void listen_to_microphone(void) {
    IONotificationPortRef port;
    io_object_t note;
    power = IORegisterForSystemPower(NULL, &port, on_power, &note);
    if (power) IONotificationPortSetDispatchQueue(port, dispatch_get_main_queue());
    engine = [AVAudioEngine new];
    AVAudioFormat *from = [engine.inputNode outputFormatForBus:0];
    AVAudioFormat *to = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:16000 channels:1 interleaved:NO];
    if (from.sampleRate <= 0 || from.channelCount == 0) fail(@"microphone");
    AVAudioConverter *turn = [[AVAudioConverter alloc] initFromFormat:from toFormat:to];
    if (!turn) fail(@"microphone");
    [engine.inputNode installTapOnBus:0 bufferSize:(AVAudioFrameCount)(from.sampleRate / 10) format:from block:^(AVAudioPCMBuffer *in, AVAudioTime *when) {
        AVAudioFrameCount room = (AVAudioFrameCount)(in.frameLength * 16000.0 / from.sampleRate) + 64;
        AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:to frameCapacity:room];
        __block BOOL given = NO;
        [turn convertToBuffer:out error:nil withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount n, AVAudioConverterInputStatus *status) {
            *status = given ? AVAudioConverterInputStatus_NoDataNow : AVAudioConverterInputStatus_HaveData;
            if (given) return nil;
            given = YES;
            return in;
        }];
        if (out.frameLength) hear([NSData dataWithBytes:out.floatChannelData[0] length:out.frameLength * sizeof(float)]);
    }];
    // The device went, or another took its place or its rate: what was open is closed, and the window says so.
    [NSNotificationCenter.defaultCenter addObserverForName:AVAudioEngineConfigurationChangeNotification object:engine queue:nil usingBlock:^(NSNotification *n) {
        [engine stop];
        dispatch_async(work, ^{
            close_session();
            fail(@"lost");
        });
    }];
    if (![engine startAndReturnError:nil]) fail(@"microphone");
    say(@[@"ready"]);
}

// The microphone's place taken by a file, a tenth of a second at a time.
static void listen_to_file(const char *path) {
    NSData *file = [NSData dataWithContentsOfFile:@(path)];
    const uint8_t *b = file.bytes;
    NSUInteger at = 12;
    uint32_t size = 0;
    while (at + 8 <= file.length) {
        memcpy(&size, b + at + 4, 4);
        if (!memcmp(b + at, "data", 4)) break;
        at += 8 + size;
    }
    if (at + 8 > file.length) fail(@"microphone");
    NSUInteger samples = MIN((NSUInteger)size, file.length - at - 8) / 2;
    say(@[@"ready"]);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        for (NSUInteger i = 0; i < samples; i += 1600) {
            NSUInteger n = MIN((NSUInteger)1600, samples - i);
            NSMutableData *part = [NSMutableData dataWithLength:n * sizeof(float)];
            float *x = part.mutableBytes;
            for (NSUInteger k = 0; k < n; k++) {
                int16_t v;
                memcpy(&v, b + at + 8 + (i + k) * 2, 2);
                x[k] = v / 32768.0f;
            }
            usleep((useconds_t)(n * 1000000 / 16000));
            hear(part);
        }
        (void)file.length; // held until its last sample is read
    });
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--microphone")) {
            AVAuthorizationStatus is = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
            NSString *name = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio].localizedName;
            say(@[is == AVAuthorizationStatusAuthorized ? @"yes" : is == AVAuthorizationStatusNotDetermined ? @"" : @"no", name ?: @"None"]);
            return 0;
        }
        if (argc < 4) return 2;
        signal(SIGPIPE, SIG_IGN);
        // Its stdin: `stop`, or its end. Read first, so a window that goes while the model loads ends this too.
        dispatch_semaphore_t in = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            char line[64];
            while (fgets(line, sizeof line, stdin))
                if (!strcmp(line, "stop\n")) {
                    dispatch_semaphore_wait(in, DISPATCH_TIME_FOREVER);
                    finish();
                    pause();
                }
            _exit(0);
        });
        char why[256] = "";
        models = tinyasr_load_file(argv[1], argv[2], why, sizeof why);
        session = tinyasr_session_new(models, argv[3], NULL, 0, 0, why, sizeof why);
        if (!session) fail(@"model");
        utimes(argv[1], NULL); // used now: the model used longest ago is the one let go (dictation.blood)
        sound = [NSMutableData data];
        work = dispatch_queue_create("words", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        if (argc > 4) {
            listen_to_file(argv[4]);
            dispatch_semaphore_signal(in);
        } else {
            // macOS asks the person the first time, in Final's name; after that it answers at once.
            [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL yes) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!yes) fail(@"denied");
                    listen_to_microphone();
                    dispatch_semaphore_signal(in);
                });
            }];
        }
        dispatch_main();
    }
}
