#import <Foundation/Foundation.h>
#import "../Sources/MIDI.h"
int main(){@autoreleasepool {
    openMIDI(^(int s,int a,int b){if(midiEvents<40)printf("%02x %02x %u\n",s,a,b);});
    connectMIDI();
    [[NSRunLoop mainRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.5]];
    printf("source=%u dest=%u messages=%u\n",source,dest,midiEvents);
    if(midiClient)MIDIClientDispose(midiClient);
    return !(source&&dest);
}}
