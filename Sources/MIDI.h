#import <CoreMIDI/CoreMIDI.h>
typedef void (^MidiHandler)(int,int,int);
static MIDIClientRef midiClient;
static MIDIPortRef midiIn, midiOut;
static MIDIEndpointRef source,dest;
static unsigned midiEvents;
static MIDIEndpointRef endpoint(bool input) {
    ItemCount count=input?MIDIGetNumberOfSources():MIDIGetNumberOfDestinations();
    for(ItemCount n=0;n<count;++n){
        MIDIEndpointRef end=input?MIDIGetSource(n):MIDIGetDestination(n);
        CFStringRef cf=NULL;
        MIDIObjectGetStringProperty(end,kMIDIPropertyDisplayName,&cf);
        NSString *name=CFBridgingRelease(cf);
        if([name containsString:@"DDJ-400"])return end;
    }
    return 0;
}
static void openMIDI(MidiHandler handler){
    if(MIDIClientCreateWithBlock(CFSTR("DeckPort"),&midiClient,^(const MIDINotification *event){}))return;
    MIDIOutputPortCreate(midiClient,CFSTR("LED"),&midiOut);
    MIDIInputPortCreateWithBlock(midiClient,CFSTR("DeckPort MIDI"),&midiIn,^(const MIDIPacketList *list,void *ref){
        const MIDIPacket *p=&list->packet[0];
        for(UInt32 i=0;i<list->numPackets;i++){
            int status=0;
            for(int j=0;j<p->length;){
                if(p->data[j]&128)status=p->data[j++];
                if(!status||status>=0xf0||j>=p->length)break;
                int a=p->data[j++];
                if((status&0xe0)==0xc0)continue;
                if(j>=p->length)break;
                int b=p->data[j++];
                if((status&0xf0)==0xb0||((status&0xf0)==0x90&&b>0))
                    dispatch_async(dispatch_get_main_queue(),^{midiEvents++;handler(status,a,b);});
            }
            p=MIDIPacketNext(p);
        }
    });
}
static void midiSend(const Byte *bytes,size_t n){
    if(!dest||!midiOut)return;
    MIDIPacketList list;
    MIDIPacket *packet=MIDIPacketListInit(&list);
    if(MIDIPacketListAdd(&list,sizeof(list),packet,0,n,bytes))MIDISend(midiOut,dest,&list);
}
static void led(Byte channel,Byte note,Byte value) {
    const Byte bytes[]={channel,note,value};midiSend(bytes,sizeof(bytes));
}
static void connectMIDI(void){
    MIDIEndpointRef latest=endpoint(true),output=endpoint(false);
    if(latest==source && output==dest)return;
    if(source)MIDIPortDisconnectSource(midiIn,source);
    source=0;dest=output;
    if(latest&&midiIn&&!MIDIPortConnectSource(midiIn,latest,NULL)){
        source=latest;
        // DDJ-400 status request from the Mixxx mapping. See THIRD_PARTY_NOTICES.md.
        const Byte query[]={0xf0,0x00,0x40,0x05,0,0,2,6,0,3,1,0xf7};
        midiSend(query,sizeof(query));
    }
}
static void closeMIDI(void){
    for(int i=0;i<2;++i){
        led(0x90+i,0x0b,0);led(0x90+i,0x0c,0);led(0x90+i,0x54,0);led(0xb0+i,2,0);
    }
    if(midiClient)MIDIClientDispose(midiClient);
}
