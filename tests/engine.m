#import "../Sources/Engine.h"
#include <assert.h>
#include <string.h>
#include <unistd.h>
int main(int argc,char **argv){@autoreleasepool{
    initMixer();
    // Verify the four channel routing in memory only. Hardware receives silence.
    int16_t one[]={16384, -8192, 16384, -8192, 0,0};
    int16_t two[]={-8192,16384,-8192,16384,0,0};
    mix.deck[0].pcm=one; mix.deck[1].pcm=two;
    for(int k=0;k<2;k++){mix.deck[k].count=3;mix.deck[k].playing=true;}
    mix.deck[1].phones=true;mix.cross=0;
    float out[4];AudioBufferList b={1,{{4,sizeof(out),out}}};
    render(NULL,NULL,NULL,0,1,&b);
    assert(fabs(out[0]-.24)<.0001 && fabs(out[1]+.12)<.0001);
    assert(fabs(out[2]+.12)<.0001 && fabs(out[3]-.24)<.0001);
    mix.cross=1;mix.deck[1].phones=false;
    render(NULL,NULL,NULL,0,1,&b);
    assert(fabs(out[0]+.12)<.0001 && fabs(out[1]-.24)<.0001);
    assert(!out[2]&&!out[3]); pauseLocal();
    for(int pair=0;pair<=2;pair+=2){
        mix.testFrames=RATE/2;mix.testPair=pair;
        for(int i=0;i<1300;i++)render(NULL,NULL,NULL,0,1,&b);
        assert(out[pair]==out[pair+1] && fabsf(out[pair])>0 && fabsf(out[pair])<=.0158f);
        assert(!out[2-pair]&&!out[3-pair]);
        pauseLocal();
    }
    if(argc>1){
        int count;NSString *err=nil;NSArray *wave;
        int16_t *data=decodeFile([NSURL fileURLWithPath:@(argv[1])],&count,&err,&wave);
        if(err)NSLog(@"%@",err);
        assert(data && count>0 && wave.count==BINS);
        printf("Decoded %d frames, %lu bins\n",count,wave.count);
        free(data);
    }
    puts("Mixer OK");
    if(argc>2 && strcmp(argv[2],"--offline")==0)return 0;
    AudioDeviceID original=systemOutput(), ddj=findDevice(nil);
    printf("DDJ %u, default %u\n",ddj,original);
    if(!ddj)return 2;
    OSStatus e=startOutput(ddj);unsigned long from=mix.callbacks;
    usleep(650000);closeOutput();
    printf("HAL output status %d, silent buffers %lu\n",e,mix.callbacks-from);
    assert(systemOutput()==original);
    return e||mix.callbacks==from;
}}
