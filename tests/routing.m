#define main DeckPortMain
#import "../Sources/main.m"
#undef main
#include <unistd.h>
int main(){@autoreleasepool {
    AudioDeviceID original=systemOutput(), ddjID=findDevice(nil);
    UInt32 running=1, n=sizeof(running);
    if(!original||!ddjID||original==ddjID||audioRead(original,kAudioDevicePropertyDeviceIsRunningSomewhere,&n,&running)||running){
        puts("Skipping test. Connect the controller and stop other audio first.");return 2;
    }
    App *bridge=[App new];[bridge refreshHardware];closeOutput();
    AudioDeviceID routed=0;
    @try {
        [bridge route];
        usleep(300000);
        routed=systemOutput();
    } @finally {
        [bridge restore];
        usleep(300000);
        if(systemOutput()==ddjID){changeOutput(original);usleep(300000);return 3;}
    }
    printf("System output %u -> %u -> %u\n",original,routed,systemOutput());
    return original!=systemOutput()||ddjID!=routed;
}}
