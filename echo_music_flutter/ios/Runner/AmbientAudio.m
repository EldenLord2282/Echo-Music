#import "AmbientAudio.h"

#import <AVFoundation/AVFoundation.h>
#import <MediaToolbox/MediaToolbox.h>
#import <math.h>
#import <os/lock.h>

static NSString *const PlayerCreated = @"EchoAmbientPlayerCreated";
static void *const CurrentItemContext = (void *)&CurrentItemContext;
enum { PulseCapacity = 64 };

typedef struct {
    double time;
    float strength;
} BeatPulse;

@interface EchoBeatMeter : NSObject {
@public
    AudioStreamBasicDescription format;
    int stride;
    int windowSize;
    float smoothing;
@private
    float lowSample;
    double lowPower, totalPower;
    float referenceLow, referenceTotal, previousLow, previousTotal;
    int samples, windowsSinceBeat;
    double nextAudioTime;
    os_unfair_lock pulseLock;
    BeatPulse pulses[PulseCapacity];
    size_t readIndex, count;
}
- (void)reset;
- (void)consume:(const AudioBufferList *)buffers frames:(CMItemCount)frames range:(CMTimeRange)range;
- (float)strengthAtTime:(double)time;
- (void)clearPulses;
@end

@implementation EchoBeatMeter
- (instancetype)init {
    self = [super init];
    if (self) {
        pulseLock = OS_UNFAIR_LOCK_INIT;
        [self reset];
    }
    return self;
}

// Only the tap thread updates the detector. The main thread drains its bounded pulse queue.
- (void)reset {
    lowSample = 0;
    lowPower = totalPower = 0;
    referenceLow = referenceTotal = previousLow = previousTotal = 0;
    samples = 0;
    windowsSinceBeat = 10;
    nextAudioTime = NAN;
    if (os_unfair_lock_trylock(&pulseLock)) {
        readIndex = count = 0;
        os_unfair_lock_unlock(&pulseLock);
    }
}

- (void)clearPulses {
    os_unfair_lock_lock(&pulseLock);
    readIndex = count = 0;
    os_unfair_lock_unlock(&pulseLock);
}

- (void)pushStrength:(float)strength time:(double)time {
    // The audio callback must never wait on the main thread.
    if (!os_unfair_lock_trylock(&pulseLock)) return;
    if (count == PulseCapacity) {
        readIndex = (readIndex + 1) % PulseCapacity;
        count--;
    }
    pulses[(readIndex + count) % PulseCapacity] = (BeatPulse){time, strength};
    count++;
    os_unfair_lock_unlock(&pulseLock);
}

- (float)strengthAtTime:(double)time {
    float strength = 0;
    os_unfair_lock_lock(&pulseLock);
    while (count > 0) {
        BeatPulse pulse = pulses[readIndex];
        if (isfinite(time) && isfinite(pulse.time) && pulse.time > time + 0.035) break;
        readIndex = (readIndex + 1) % PulseCapacity;
        count--;
        if (!isfinite(pulse.time) || !isfinite(time) || pulse.time >= time - 0.2) {
            strength = fmaxf(strength, pulse.strength);
        }
    }
    os_unfair_lock_unlock(&pulseLock);
    return strength;
}

- (void)consume:(const AudioBufferList *)buffers frames:(CMItemCount)frames range:(CMTimeRange)range {
    if (frames <= 0 || buffers->mNumberBuffers == 0 || windowSize <= 0) return;
    const AudioBuffer *buffer = &buffers->mBuffers[0];
    if (buffer->mData == NULL || buffer->mNumberChannels == 0) return;
    BOOL floating = (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0;
    BOOL int16 = format.mBitsPerChannel == 16 &&
                 (format.mFormatFlags & kAudioFormatFlagIsSignedInteger) != 0;
    if (format.mFormatID != kAudioFormatLinearPCM ||
        (format.mFormatFlags & kAudioFormatFlagIsBigEndian) ||
        !(floating ? format.mBitsPerChannel == 32 : int16)) return;

    size_t channels = buffer->mNumberChannels;
    size_t size = floating ? sizeof(float) : sizeof(int16_t);
    if (format.mBytesPerFrame != channels * size) return;
    size_t limit = MIN((size_t)frames, buffer->mDataByteSize / (channels * size));
    double start = CMTimeGetSeconds(range.start);
    double duration = CMTimeGetSeconds(range.duration);
    if (!(duration > 0 && isfinite(duration))) duration = frames / format.mSampleRate;
    if (isfinite(nextAudioTime) && isfinite(start) && fabs(start - nextAudioTime) > 0.12) {
        [self reset];
    }
    nextAudioTime = isfinite(start) ? start + duration : NAN;

    for (size_t frame = 0; frame < limit; frame += stride) {
        const float *floats = buffer->mData;
        const int16_t *ints = buffer->mData;
        float sample = 0;
        for (size_t channel = 0; channel < channels; channel++) {
            size_t index = frame * channels + channel;
            sample += floating ? floats[index] : ints[index] / 32768.0f;
        }
        sample /= channels;
        if (!isfinite(sample)) continue;
        lowSample += smoothing * (sample - lowSample);
        lowPower += lowSample * lowSample;
        totalPower += sample * sample;
        if (++samples < windowSize) continue;

        float bass = sqrt(lowPower / samples);
        float level = sqrt(totalPower / samples);
        lowPower = totalPower = 0;
        samples = 0;
        windowsSinceBeat = MIN(windowsSinceBeat + 1, 16);

        BOOL bassOnset = bass > fmaxf(0.010f, referenceLow * 1.55f) &&
                         bass > previousLow * 1.15f;
        BOOL wideOnset = level > fmaxf(0.025f, referenceTotal * 1.9f) &&
                         level > previousTotal * 1.23f;
        if (windowsSinceBeat >= 9 && (bassOnset || wideOnset)) {
            float ratio = bassOnset ? bass / fmaxf(referenceLow, 0.006f)
                                    : level / fmaxf(referenceTotal, 0.015f);
            float strength = fminf(1, fmaxf(0.28f, (ratio - 1.1f) * 0.55f));
            [self pushStrength:strength time:start + duration * frame / frames];
            windowsSinceBeat = 0;
        }
        referenceLow += (bass - referenceLow) * 0.055f;
        referenceTotal += (level - referenceTotal) * 0.055f;
        previousLow = bass;
        previousTotal = level;
    }
}
@end

static void PrepareTap(MTAudioProcessingTapRef tap, CMItemCount maxFrames,
                       const AudioStreamBasicDescription *asbd) {
    EchoBeatMeter *meter = (__bridge EchoBeatMeter *)MTAudioProcessingTapGetStorage(tap);
    meter->format = *asbd;
    meter->stride = MAX(1, (int)(asbd->mSampleRate / 6000));
    double rate = asbd->mSampleRate / meter->stride;
    meter->windowSize = rate > 0 ? MAX(1, (int)(rate * 0.020)) : 0;
    meter->smoothing = rate > 0 ? 1 - exp(-2 * M_PI * 145 / rate) : 0;
    [meter reset];
}

static void ProcessTap(MTAudioProcessingTapRef tap, CMItemCount frames,
                       MTAudioProcessingTapFlags flags, AudioBufferList *buffers,
                       CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut) {
    CMTimeRange range = kCMTimeRangeInvalid;
    if (MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, &range, framesOut) != noErr) {
        *framesOut = 0;
        return;
    }
    EchoBeatMeter *meter = (__bridge EchoBeatMeter *)MTAudioProcessingTapGetStorage(tap);
    [meter consume:buffers frames:*framesOut range:range];
}

@implementation EchoAmbientAudio {
    __weak AVPlayer *_player;
    AVPlayer *_observedPlayer;
    __weak AVPlayerItem *_pendingItem;
    __weak AVPlayerItem *_attachedItem;
    EchoBeatMeter *_meter;
    FlutterEventSink _events;
    NSTimer *_timer;
    id _playerObserver;
    id _seekObserver;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    FlutterEventChannel *channel = [FlutterEventChannel eventChannelWithName:@"echo_music/ambient_beats"
                                                            binaryMessenger:registrar.messenger];
    [channel setStreamHandler:[[EchoAmbientAudio alloc] init]];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        __weak EchoAmbientAudio *weakSelf = self;
        _playerObserver = [[NSNotificationCenter defaultCenter] addObserverForName:PlayerCreated
                                                                            object:nil
                                                                             queue:NSOperationQueue.mainQueue
                                                                        usingBlock:^(NSNotification *notice) {
            EchoAmbientAudio *light = weakSelf;
            AVPlayer *player = notice.object;
            if (!light || ![player isKindOfClass:AVPlayer.class]) return;
            light->_player = player;
            [light updatePlayerObservation];
        }];
    }
    return self;
}

- (FlutterError *)onListenWithArguments:(id)arguments eventSink:(FlutterEventSink)events {
    _events = events;
    [self updatePlayerObservation];
    [_timer invalidate];
    __weak EchoAmbientAudio *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer *timer) {
        EchoAmbientAudio *light = weakSelf;
        if (!light) return;
        [light sendPulse];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    return nil;
}

- (FlutterError *)onCancelWithArguments:(id)arguments {
    _events = nil;
    [_timer invalidate];
    _timer = nil;
    [self updatePlayerObservation];
    return nil;
}

- (void)updatePlayerObservation {
    AVPlayer *desired = _events ? _player : nil;
    if (_observedPlayer == desired) return;
    [_observedPlayer removeObserver:self forKeyPath:@"currentItem" context:CurrentItemContext];
    [self detachTap];
    _pendingItem = nil;
    _observedPlayer = desired;
    [_observedPlayer addObserver:self
                       forKeyPath:@"currentItem"
                          options:NSKeyValueObservingOptionInitial | NSKeyValueObservingOptionNew
                          context:CurrentItemContext];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                       change:(NSDictionary<NSKeyValueChangeKey, id> *)change context:(void *)context {
    if (context != CurrentItemContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    __weak EchoAmbientAudio *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf attachCurrentItem];
    });
}

- (void)sendPulse {
    if (!_events || !_meter || _observedPlayer.timeControlStatus != AVPlayerTimeControlStatusPlaying ||
        _observedPlayer.currentItem != _attachedItem) return;
    float strength = [_meter strengthAtTime:CMTimeGetSeconds(_observedPlayer.currentTime)];
    if (strength > 0) _events(@(strength));
}

- (void)attachCurrentItem {
    AVPlayerItem *item = _observedPlayer.currentItem;
    if (item && (item == _attachedItem || item == _pendingItem)) return;
    [self detachTap];
    _pendingItem = item;
    if (!item || !_events || item.audioMix) return;

    __weak EchoAmbientAudio *weakSelf = self;
    [item.asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            EchoAmbientAudio *light = weakSelf;
            if (!light || !light->_events || light->_pendingItem != item ||
                light->_observedPlayer.currentItem != item || item.audioMix) return;
            light->_pendingItem = nil;
            if ([item.asset statusOfValueForKey:@"tracks" error:NULL] != AVKeyValueStatusLoaded) return;
            AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
            if (track) [light installTapForItem:item track:track];
        });
    }];
}

static void InitTap(MTAudioProcessingTapRef tap, void *clientInfo, void **storageOut) {
    *storageOut = (__bridge_retained void *)(__bridge EchoBeatMeter *)clientInfo;
}

static void FinalizeTap(MTAudioProcessingTapRef tap) {
    (void)CFBridgingRelease(MTAudioProcessingTapGetStorage(tap));
}

- (void)installTapForItem:(AVPlayerItem *)item track:(AVAssetTrack *)track {
    EchoBeatMeter *meter = [[EchoBeatMeter alloc] init];
    MTAudioProcessingTapCallbacks callbacks = {
        .version = kMTAudioProcessingTapCallbacksVersion_0,
        .clientInfo = (__bridge void *)meter,
        .init = InitTap,
        .finalize = FinalizeTap,
        .prepare = PrepareTap,
        .unprepare = NULL,
        .process = ProcessTap,
    };
    MTAudioProcessingTapRef tap = NULL;
    if (MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks,
                                  kMTAudioProcessingTapCreationFlag_PreEffects, &tap) != noErr || !tap) return;
    AVMutableAudioMixInputParameters *parameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    parameters.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[parameters];
    _attachedItem = item;
    _meter = meter;
    item.audioMix = mix;
    _seekObserver = [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemTimeJumpedNotification
                                                                      object:item
                                                                       queue:NSOperationQueue.mainQueue
                                                                  usingBlock:^(NSNotification *notice) {
        [meter clearPulses];
    }];
}

- (void)detachTap {
    if (_seekObserver) [[NSNotificationCenter defaultCenter] removeObserver:_seekObserver];
    _seekObserver = nil;
    _attachedItem.audioMix = nil;
    _attachedItem = nil;
    _meter = nil;
}

- (void)dealloc {
    [_timer invalidate];
    [_observedPlayer removeObserver:self forKeyPath:@"currentItem" context:CurrentItemContext];
    [self detachTap];
    if (_playerObserver) [[NSNotificationCenter defaultCenter] removeObserver:_playerObserver];
}

@end
