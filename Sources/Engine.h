#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import <os/lock.h>
#include <stdatomic.h>

#define RATE 44100
#define BINS 620
#define MAX_FRAMES (30*60*RATE)
typedef struct {
    int16_t *pcm;
    int count;
    double pos, cue;
    bool playing, phones;
    float speed, volume, trim, low, mid, high;
    float bass[2], slow[2], peak;
} Deck;
typedef struct {
    os_unfair_lock lock;
    Deck deck[2];
    float cross;
    int testFrames, testPair;
    _Atomic unsigned long callbacks;
} Mixer;
static Mixer mix;
static AudioUnit deviceUnit;
static AudioDeviceID activeID;
static void initMixer(void) {
    mix.cross = 0.5;
    for (int i=0;i<2;++i) {
        Deck *d=&mix.deck[i];
        d->speed = d->volume = d->trim = d->low = d->mid = d->high = 1;
    }
}
static float clampf(float a,float lo,float hi) {return fminf(hi,fmaxf(lo,a));}
static OSStatus render(void *ctx, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *ts, UInt32 bus, UInt32 n, AudioBufferList *buf) {
    // HAL client format is always one interleaved buffer with four channels.
    atomic_fetch_add_explicit(&mix.callbacks,1,memory_order_relaxed);
    for (int i=0;i<buf->mNumberBuffers;++i)
        if (buf->mBuffers[i].mData) memset(buf->mBuffers[i].mData,0,buf->mBuffers[i].mDataByteSize);
    if (buf->mNumberBuffers!=1 || !buf->mBuffers[0].mData || buf->mBuffers[0].mDataByteSize<n*16) return noErr;
    if (!os_unfair_lock_trylock(&mix.lock)) return noErr;
    float *out=buf->mBuffers[0].mData;
    // User-initiated level check, with a short fade at either end (-36 dBFS).
    for (UInt32 j=0;j<n && mix.testFrames>0;++j) {
        int t=RATE/2-mix.testFrames;
        float envelope=fminf(1, MIN(t,mix.testFrames)/1200.f);
        float tone=.0158f*envelope*sinf(2*M_PI*440*t/RATE);
        out[4*j+mix.testPair]=out[4*j+mix.testPair+1]=tone;
        mix.testFrames--;
    }
    for (int k=0;k<2;k++) {
        Deck *d=&mix.deck[k];
        if (!d->playing || !d->pcm) continue;
        float gain=d->volume*fminf(1,2*(k?mix.cross:1-mix.cross));
        for (UInt32 j=0;j<n;j++) {
            int p=(int)d->pos;
            if (p>=d->count-1) {d->playing=false;d->pos=0;break;}
            float f=d->pos-p;
            for (int c=0;c<2;++c) {
                float a=d->pcm[p*2+c],b=d->pcm[p*2+2+c];
                float x=(a+(b-a)*f)/32768.f;
                d->bass[c]+=0.035f*(x-d->bass[c]);
                d->slow[c]+=0.35f*(x-d->slow[c]);
                float y=(d->bass[c]*d->low + (d->slow[c]-d->bass[c])*d->mid + (x-d->slow[c])*d->high)*d->trim*0.48f;
                d->peak=fmaxf(d->peak,fabsf(y*2));
                out[4*j+c]+=y*gain;
                if(d->phones) out[4*j+2+c]+=y;
            }
            d->pos+=d->speed;
        }
    }
    os_unfair_lock_unlock(&mix.lock);
    for (int i=0; i<n*4; ++i) out[i]=clampf(out[i],-1,1);
    return noErr;
}
static OSStatus audioRead(AudioObjectID obj,AudioObjectPropertySelector key,UInt32 *s,void *v) {
    AudioObjectPropertyAddress addr={key,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    return AudioObjectGetPropertyData(obj,&addr,0,NULL,s,v);
}
static NSString *deviceString(AudioDeviceID idn,AudioObjectPropertySelector key) {
    CFStringRef s=NULL;UInt32 size=sizeof(s);
    if (audioRead(idn,key,&size,&s)||!s) return @"";
    return CFBridgingRelease(s);
}
static AudioDeviceID findDevice(NSString *uid) {
    AudioDeviceID ids[256];UInt32 size=sizeof(ids);
    if(audioRead(kAudioObjectSystemObject,kAudioHardwarePropertyDevices,&size,ids))return 0;
    for(int i=0;i<size/sizeof(*ids);++i){
        NSString *name=deviceString(ids[i],kAudioObjectPropertyName);
        if(uid ? [deviceString(ids[i],kAudioDevicePropertyDeviceUID) isEqualToString:uid] :
            ([name containsString:@"DDJ-400"] && [name containsString:@"Out"]))return ids[i];
    }
    return 0;
}
static AudioDeviceID systemOutput(void) {
    AudioDeviceID idn=0;UInt32 size=sizeof(idn);
    audioRead(kAudioObjectSystemObject,kAudioHardwarePropertyDefaultOutputDevice,&size,&idn);
    return idn;
}
static bool changeOutput(AudioDeviceID idn) {
    if (!idn) return false;
    AudioObjectPropertyAddress addr={kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    return !AudioObjectSetPropertyData(kAudioObjectSystemObject,&addr,0,NULL,sizeof(idn),&idn);
}
static void pauseLocal(void) {
    os_unfair_lock_lock(&mix.lock);
    mix.deck[0].playing=mix.deck[1].playing=false;
    mix.testFrames=0;
    os_unfair_lock_unlock(&mix.lock);
}
static void closeOutput(void) {
    pauseLocal();
    if(deviceUnit){
        AudioOutputUnitStop(deviceUnit);
        AudioUnitUninitialize(deviceUnit);
        AudioComponentInstanceDispose(deviceUnit);
    }
    deviceUnit=NULL; activeID=0;
}
static OSStatus startOutput(AudioDeviceID idn) {
    if(!idn) return kAudioHardwareBadDeviceError;
    if(deviceUnit && activeID==idn)return noErr;
    closeOutput();
    AudioComponentDescription def={kAudioUnitType_Output,kAudioUnitSubType_HALOutput,kAudioUnitManufacturer_Apple,0,0};
    AudioComponent c=AudioComponentFindNext(NULL,&def);
    if(!c) return -1;
    AudioStreamBasicDescription fmt={RATE,kAudioFormatLinearPCM,kAudioFormatFlagsNativeFloatPacked,16,1,16,4,32,0};
    AURenderCallbackStruct cb={render,NULL};
    OSStatus e=AudioComponentInstanceNew(c,&deviceUnit);
    if(!e)e=AudioUnitSetProperty(deviceUnit,kAudioOutputUnitProperty_CurrentDevice,kAudioUnitScope_Global,0,&idn,sizeof(idn));
    if(!e)e=AudioUnitSetProperty(deviceUnit,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Input,0,&fmt,sizeof(fmt));
    if(!e)e=AudioUnitSetProperty(deviceUnit,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&cb,sizeof(cb));
    if(!e)e=AudioUnitInitialize(deviceUnit);
    if(!e)e=AudioOutputUnitStart(deviceUnit);
    if(e) closeOutput(); else activeID=idn;
    return e;
}
// Decode off the audio thread. Bounded memory and no access to streamed content.
static int16_t *decodeFile(NSURL *url,int *frames,NSString **error,NSArray **wave) {
    ExtAudioFileRef file=NULL;
    OSStatus e=ExtAudioFileOpenURL((__bridge CFURLRef)url,&file);
    if(e){*error=@"Не удалось открыть аудиофайл. Выберите локальный файл без защиты.";return NULL;}
    AudioStreamBasicDescription fmt={RATE,kAudioFormatLinearPCM,kAudioFormatFlagIsSignedInteger|kAudioFormatFlagIsPacked,4,1,4,2,16,0};
    e=ExtAudioFileSetProperty(file,kExtAudioFileProperty_ClientDataFormat,sizeof(fmt),&fmt);
    int capacity=RATE*30, total=0;
    int16_t *samples=malloc((size_t)capacity*4);
    if (!samples)e=-1;
    while(!e) {
        if(total==capacity){
            if(capacity>=MAX_FRAMES+1)break;
            capacity=MIN(capacity*2,MAX_FRAMES+1);
            void *more=realloc(samples,(size_t)capacity*4);
            if(!more){e=-1;break;}
            samples=more;
        }
        UInt32 n=MIN(capacity-total,32768);
        AudioBufferList b={1,{{2,n*4,samples+total*2}}};
        e=ExtAudioFileRead(file,&n,&b);
        if(e||!n)break;
        total+=n;
    }
    ExtAudioFileDispose(file);
    if(e||total<2||total>MAX_FRAMES){
        *error=total>MAX_FRAMES?@"Выберите трек длиной до 30 минут.":@"Не удалось прочитать трек. Попробуйте MP3, WAV, AIFF, FLAC или M4A без защиты.";
        free(samples);return NULL;
    }
    NSMutableArray *bins=[NSMutableArray arrayWithCapacity:BINS];
    for(int i=0;i<BINS;++i){
        int peak=0;
        for(int j=(int64_t)i*total/BINS;j<(int64_t)(i+1)*total/BINS;j++)
            peak=MAX(peak,MAX(abs(samples[j*2]),abs(samples[j*2+1])));
        [bins addObject:@(roundf(sqrtf(peak/32768.f)*100))];
    }
    *wave=bins;*frames=total;return samples;
}
