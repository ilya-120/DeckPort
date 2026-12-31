#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import "Engine.h"
#import "MIDI.h"

static NSString *const urls[]={@"", @"https://music.yandex.ru/", @"https://music.apple.com/ru/", @"https://soundcloud.com/"};
static bool hostMatches(NSString *host,NSString *domain) {
    return [host isEqual:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}
static bool playerHost(NSInteger mode,NSString *host) {
    if(mode==1)return [host isEqual:@"music.yandex.ru"]||[host isEqual:@"music.yandex.com"];
    if(mode==2)return [host isEqual:@"music.apple.com"];
    return mode==3&&([host isEqual:@"soundcloud.com"]||[host isEqual:@"www.soundcloud.com"]);
}
static bool authHost(NSInteger mode,NSString *host){
    if(mode==1)return hostMatches(host,@"yandex.ru")||hostMatches(host,@"yandex.com")||hostMatches(host,@"ya.ru");
    if(mode==2)return hostMatches(host,@"apple.com")||hostMatches(host,@"icloud.com");
    return mode==3&&(hostMatches(host,@"soundcloud.com")||[host isEqual:@"accounts.google.com"]||[host isEqual:@"appleid.apple.com"]);
}
static NSString *json(id obj){
    NSData *data=[NSJSONSerialization dataWithJSONObject:obj options:NSJSONWritingFragmentsAllowed error:nil];
    return [[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding];
}

@interface App : NSObject <NSApplicationDelegate,NSWindowDelegate,WKScriptMessageHandler,WKUIDelegate,WKNavigationDelegate> {
    NSWindow *window;
    WKWebView *ui,*player,*views[4];
    NSMapTable<WKWebView *,NSNumber *> *popupServices;
    int assigned[2];
    unsigned revision[2];
    BOOL busyJS[2],webPlaying[2];
    double initialLevel[2],sentLevel[2];
    NSDictionary *webInfo[2];
    NSString *levelJS,*transportJS;
    NSMutableArray<NSWindow *> *popups;
    NSURL *shell;
    NSMutableArray<NSURL *> *tracks;
    NSInteger selected, mode;
    BOOL ready,loading[2],routing;
    NSString *previousUID,*routedUID;
    AudioDeviceID ddj;
    OSStatus audioError;
    int tick,ledState[2][4],msb[7][32];
    NSString *lastState;
}
@end

@implementation App
#ifdef TEST_INTEGRATION
#import "../tests/integration.h"
#endif
- (void)menu {
    NSMenu *bar=[NSMenu new];NSApp.mainMenu=bar;
    NSMenu *app=[NSMenu new];
    [bar addItemWithTitle:@"" action:NULL keyEquivalent:@""].submenu=app;
    [app addItemWithTitle:@"Скрыть DeckPort" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItemWithTitle:@"Завершить DeckPort" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *edit=[[NSMenu alloc]initWithTitle:@"Правка"];
    [bar addItemWithTitle:@"" action:NULL keyEquivalent:@""].submenu=edit;
    [edit addItemWithTitle:@"Отменить" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Вырезать" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Скопировать" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *win=[[NSMenu alloc]initWithTitle:@"Окно"];
    [bar addItemWithTitle:@"" action:NULL keyEquivalent:@""].submenu=win;
    [win addItemWithTitle:@"Свернуть" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [win addItemWithTitle:@"Закрыть" action:@selector(performClose:) keyEquivalent:@"w"];
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [self menu];initMixer();
    popups=[NSMutableArray new];tracks=[NSMutableArray new];
    popupServices=[NSMapTable weakToStrongObjectsMapTable];
    memset(ledState,-1,sizeof(ledState));
    NSApp.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSUInteger style=NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable;
    NSRect screen=NSScreen.mainScreen.visibleFrame;
    window=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,MIN(1220,screen.size.width-32),MIN(785,screen.size.height-56)) styleMask:style backing:NSBackingStoreBuffered defer:NO];
    window.delegate=self;window.title=@"DeckPort";window.releasedWhenClosed=NO;
    window.contentMinSize=NSMakeSize(960,600);
    window.backgroundColor=[NSColor colorWithRed:.055 green:.062 blue:.079 alpha:1];
    WKWebViewConfiguration *config=[WKWebViewConfiguration new];
    [config.userContentController addScriptMessageHandler:self name:@"deck"];
    ui=[[WKWebView alloc]initWithFrame:window.contentView.bounds configuration:config];
    ui.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    ui.navigationDelegate=self;
    [window.contentView addSubview:ui];
    NSURL *folder=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"UI"];
    shell=[folder URLByAppendingPathComponent:@"index.html"];
    levelJS=[NSString stringWithContentsOfURL:[folder URLByAppendingPathComponent:@"level.js"] encoding:NSUTF8StringEncoding error:nil];
    transportJS=[NSString stringWithContentsOfURL:[folder URLByAppendingPathComponent:@"transport.js"] encoding:NSUTF8StringEncoding error:nil];
    [ui loadFileURL:shell allowingReadAccessToURL:folder];
    [window center];
#ifdef TEST_INTEGRATION
    [window orderBack:nil];
#else
    [window makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
#endif
#ifndef TEST_INTEGRATION
    openMIDI(^(int status,int key,int value){[self midi:status key:key value:value];});
#endif
    [self refreshHardware];
#ifdef TEST_INTEGRATION
    [self selfTest];
#endif
    [NSTimer scheduledTimerWithTimeInterval:0.06 repeats:YES block:^(NSTimer *timer){[self update];}];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app{return YES;}
- (void)windowWillClose:(NSNotification *)n {
    if(n.object==window)[NSApp terminate:nil];else [popups removeObject:n.object];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    if(!assigned[0]&&!assigned[1])return NSTerminateNow;
    [self releasePlayerOnDeck:0];[self releasePlayerOnDeck:1];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,600*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[app replyToApplicationShouldTerminate:YES];});
    return NSTerminateLater;
}
- (void)applicationWillTerminate:(NSNotification *)note {
    [self removePlayer];[self restore];closeOutput();closeMIDI();
}
- (void)send:(NSString *)event value:(id)payload {
    if(ready)[ui evaluateJavaScript:[NSString stringWithFormat:@"window.receive('%@',%@)",event,json(payload)] completionHandler:nil];
}
- (void)toast:(NSString *)s{[self send:@"toast" value:s];}
- (void)refreshHardware {
    AudioDeviceID current=findDevice(nil);
    if(ddj!=current) {
        if(ddj){
            closeOutput();
            [self pausePlayers];[self restore];
        }
        ddj=current;memset(ledState,-1,sizeof(ledState));audioError=0;
    }
    if(ddj&&!activeID)audioError=startOutput(ddj);
    connectMIDI();
    if(routing && systemOutput()!=ddj){
        routing=NO; previousUID=nil; routedUID=nil;
        [self pausePlayers];
        [self toast:@"Выход Mac изменился. Проверьте устройство вывода."];
    }
}
- (void)route {
    AudioDeviceID current=systemOutput();
    if(!ddj||!current){[self toast:@"Подключите DDJ-400 по USB."];return;}
    if(ddj==current)return;
    NSString *before=deviceString(current,kAudioDevicePropertyDeviceUID);
    if(!before.length||!changeOutput(ddj)){[self toast:@"Не удалось сменить выход Mac. Проверьте настройки звука."];return;}
    previousUID=before;routedUID=deviceString(ddj,kAudioDevicePropertyDeviceUID);routing=YES;
}
- (void)restore {
    if(routing && previousUID && [deviceString(systemOutput(),kAudioDevicePropertyDeviceUID) isEqual:routedUID]){
        AudioDeviceID old=findDevice(previousUID);
        if(!changeOutput(old))[self toast:@"Верните прежний выход в настройках звука macOS."];
    }
    routing=NO;previousUID=nil;routedUID=nil;
}
- (void)update {
    if(++tick%20==0)[self refreshHardware];
    if(!ready)return;
    Deck d[2];float cross;
    os_unfair_lock_lock(&mix.lock);
    memcpy(d,mix.deck,sizeof(d)); cross=mix.cross;
    for(int k=0;k<2;k++)mix.deck[k].peak*=.66f;
    os_unfair_lock_unlock(&mix.lock);
    NSMutableArray *decks=[NSMutableArray new];
    for(int k=0;k<2;++k) {
        Deck p=d[k];
        int service=assigned[k];
        double gain=p.volume*fminf(1,2*(k?cross:1-cross));
        if(service)[self syncDeck:k level:gain];
        BOOL playing=service?webPlaying[k]:p.playing;
        int lights[]={playing?127:0,!service&&p.count?127:0,!service&&p.phones?127:0,MIN((int)(p.peak*120),127)};
        int notes[]={0x0b,0x0c,0x54,2};
        for(int j=0;j<4;++j){
            int val=lights[j];
            if(val!=ledState[k][j]&&dest){
                led((j==3?0xb0:0x90)+k,notes[j],val);ledState[k][j]=val;
            }
        }
        [decks addObject:@{@"pos":@(p.pos/RATE),@"duration":@((double)p.count/RATE),@"playing":@(playing),@"service":@(service),@"stream":webInfo[k]?:@{},@"gain":@(gain),
            @"phones":@(p.phones),@"volume":@(p.volume),@"speed":@(p.speed),@"trim":@(p.trim),
            @"low":@(p.low),@"mid":@(p.mid),@"high":@(p.high),@"peak":@(lights[3]),@"busy":@(loading[k]),@"cue":@(p.cue/RATE)}];
    }
    NSDictionary *state=@{@"audio":@(mode?ddj!=0:activeID!=0),@"error":@(audioError),@"midi":@(source!=0),@"events":@(midiEvents),
        @"cross":@(cross),@"decks":decks,@"selected":@(selected),@"mode":@(mode),@"routed":@(ddj&&systemOutput()==ddj),@"canGoBack":@(player.canGoBack),
        @"restore":@(routing),@"host":player.URL.host?:@"",@"waiting":@(player.loading)};
    NSString *s=json(state);
    if(![lastState isEqual:s]){
        lastState=s;
        [ui evaluateJavaScript:[@"window.receive('state'," stringByAppendingFormat:@"%@)",s] completionHandler:nil];
    }
}
- (void)pick:(int)k {
    if(mode||window.attachedSheet)return;
    NSOpenPanel *panel=NSOpenPanel.openPanel;
    panel.allowedFileTypes=@[@"mp3",@"m4a",@"aac",@"wav",@"aiff",@"aif",@"flac",@"caf",@"alac",@"wave"];
    panel.allowsMultipleSelection=YES;panel.canChooseDirectories=NO;
    panel.message=k==2?@"Добавьте треки в список. Выберите деку кнопкой LOAD.":@"Первый выбранный трек загрузится на деку. Остальные останутся в списке.";
    [panel beginSheetModalForWindow:window completionHandler:^(NSModalResponse result){
        if(result!=NSModalResponseOK||self->mode)return;
        for(NSURL *u in panel.URLs)if(![self->tracks containsObject:u])[self->tracks addObject:u];
        self->selected=[self->tracks indexOfObject:panel.URLs.firstObject];
        [self send:@"tracks" value:[self->tracks valueForKey:@"lastPathComponent"]];
        if(k<2)[self load:k];
    }];
}
- (void)load:(int)k {
    if(mode||loading[k])return;
    if(assigned[k]){[self toast:@"Сначала снимите веб-плеер с деки."];return;}
    if(!tracks.count){[self pick:k];return;}
    os_unfair_lock_lock(&mix.lock);
    BOOL playing=mix.deck[k].playing;
    os_unfair_lock_unlock(&mix.lock);
    if(playing){[self toast:@"Сначала поставьте деку на паузу."];return;}
    NSURL *url=tracks[selected];loading[k]=YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            NSString *error=nil;NSArray *wave=nil;int count=0;
            int16_t *samples=decodeFile(url,&count,&error,&wave);
            dispatch_async(dispatch_get_main_queue(),^{
                self->loading[k]=NO;
                if(!samples){[self toast:error];return;}
                os_unfair_lock_lock(&mix.lock);
                Deck *d=&mix.deck[k];int16_t *old=d->pcm;
                d->playing=false;d->pcm=samples;d->count=count;d->pos=d->cue=d->peak=0;
                memset(d->bass,0,sizeof(d->bass));memset(d->slow,0,sizeof(d->slow));
                os_unfair_lock_unlock(&mix.lock);
                free(old);
                [self send:@"loaded" value:@{@"deck":@(k),@"title":url.lastPathComponent.stringByDeletingPathExtension,@"wave":wave}];
            });
        }
    });
}
- (void)control:(NSString *)action deck:(int)k value:(double)v {
    if(k<0||k>1||!isfinite(v))return;
    if(assigned[k]&&![action isEqual:@"volume"]&&![action isEqual:@"cross"]){
        if([action isEqual:@"play"])[self transport:0 service:assigned[k]];
        else if([action isEqual:@"cue"])[views[assigned[k]] pauseAllMediaPlaybackWithCompletionHandler:nil];
        return;
    }
    if(mode && [action isEqual:@"play"] && !mix.deck[k].count) return;
    if([action isEqual:@"load"]){[self load:k];return;}
    if([action isEqual:@"play"]){
        if(loading[k])return;
        if(!mix.deck[k].count){[self load:k];return;}
        if(!activeID){[self toast:@"Подключите DDJ-400 для воспроизведения."];return;}
    }
    os_unfair_lock_lock(&mix.lock);
    Deck *d=&mix.deck[k];
    if([action isEqual:@"play"]){mix.testFrames=0;d->playing=!d->playing;}
    if([action isEqual:@"cue"]){d->playing=false;d->pos=d->cue;}
    if([action isEqual:@"mark"])d->cue=d->pos;
    if([action isEqual:@"phones"])d->phones=!d->phones;
    if([action isEqual:@"seek"])d->pos=MAX(0,MIN(d->count-2,v*d->count));
    if([action isEqual:@"jog"])d->pos=MAX(0,MIN(d->count-2,d->pos+v*RATE));
    if([action isEqual:@"speed"])d->speed=clampf(v,.90,1.10);
    if([action isEqual:@"volume"])d->volume=clampf(v,0,1);
    if([action isEqual:@"cross"])mix.cross=clampf(v,0,1);
    if([action isEqual:@"trim"])d->trim=clampf(v,0,2);
    if([action isEqual:@"high"])d->high=clampf(v,0,2);
    if([action isEqual:@"mid"])d->mid=clampf(v,0,2);
    if([action isEqual:@"low"])d->low=clampf(v,0,2);
    os_unfair_lock_unlock(&mix.lock);
}
- (void)midi:(int)s key:(int)a value:(int)b {
    int k=s&15;
    if(mode && s==0x96 && (a==0x46||a==0x47)){
        if(assigned[a-0x46]!=mode)[self bindPlayer:a-0x46];
        return;
    }
    if(mode && !assigned[0] && !assigned[1] && (s==0x90||s==0x91) && a==0x0b && !mix.deck[k].count){
        [self transport:0 service:mode];return;
    }
    if(s==0x96&&(a==0x46||a==0x47)) [self load:a-0x46];
    if(s==0xb6&&a==0x40&&tracks.count)selected=(selected+(b>63?-1:1)+(NSInteger)tracks.count)%tracks.count;
    if(s==0x90||s==0x91){
        NSString *action=@{@11:@"play",@12:@"cue",@72:@"mark",@84:@"phones"}[@(a)];
        if(action)[self control:action deck:k value:0];
    }
    if(s!=0xb0&&s!=0xb1&&s!=0xb6)return;
    if(k<2&&(a==0x21||a==0x22||a==0x23||a==0x29)){
        [self control:@"jog" deck:k value:(b-64)*(a==0x29?.10:.007)];return;
    }
    if(a>=64)return;
    int key=a&31;
    if(a<32)msb[k][key]=b;
    float value=(msb[k][key]*128+(a<32?0:b))/16383.f;
    if(k==6){
        if(key==31)[self control:@"cross" deck:0 value:value];return;
    }
    NSString *action=@{@0:@"speed",@4:@"trim",@7:@"high",@11:@"mid",@15:@"low",@19:@"volume"}[@(key)];
    if(action)[self control:action deck:k value:key==0?1+.16*(.5-value):key==19?value:2*value];
}
#import "Players.h"
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    NSURL *url=a.request.URL;
#ifdef TEST_INTEGRATION
    if(w==ui)NSLog(@"Shell nav %@ vs %@",url,shell);
#endif
    if(w==ui){handler([url.absoluteString isEqualToString:shell.absoluteString]?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);return;}
    if(!a.targetFrame.mainFrame&&a.targetFrame){handler(WKNavigationActionPolicyAllow);return;}
    BOOL allowed=[url.absoluteString isEqual:@"about:blank"]||([url.scheme isEqual:@"https"]&&authHost([self serviceForView:w],url.host));
    if(!allowed && a.navigationType==WKNavigationTypeLinkActivated && [url.scheme isEqual:@"https"]){
        [NSWorkspace.sharedWorkspace openURL:url];
    }
    handler(allowed?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
}
- (WKWebView *)webView:(WKWebView *)w createWebViewWithConfiguration:(WKWebViewConfiguration *)cfg forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
    if(w==ui||![self serviceForView:w])return nil;
    NSWindow *popup=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,590,650) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    popup.releasedWhenClosed=NO;popup.delegate=self;
    WKWebView *child=[[WKWebView alloc]initWithFrame:popup.contentView.bounds configuration:cfg];
    [popupServices setObject:@([self serviceForView:w]) forKey:child];
    child.UIDelegate=self;child.navigationDelegate=self;
    popup.contentView=child;[popups addObject:popup];[popup center];[popup makeKeyAndOrderFront:nil];
    return child;
}
- (void)webViewDidClose:(WKWebView *)w{if([popups containsObject:w.window])[w.window close];}
- (void)webView:(WKWebView *)w didCommitNavigation:(WKNavigation *)nav {
    int k=[self boundDeck:[self serviceForView:w]];
    if(k>=0&&w==views[assigned[k]]){
        revision[k]++;busyJS[k]=NO;webInfo[k]=nil;webPlaying[k]=NO;sentLevel[k]=-1;
    }
    if([popups containsObject:w.window])w.window.title=w.URL.host?:@"Вход";
}
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)nav {
    if(w==ui){lastState=nil;[self update];}
}
- (void)webView:(WKWebView *)w didFailProvisionalNavigation:(WKNavigation *)nav withError:(NSError *)error {
#ifdef TEST_INTEGRATION
    NSLog(@"Navigation error %@",error.localizedDescription);
#endif
    if(error.code!=NSURLErrorCancelled&&w==player)[self toast:@"Сайт недоступен. Обновите страницу или откройте её в браузере."];
}
- (void)webView:(WKWebView *)w didFailNavigation:(WKNavigation *)nav withError:(NSError *)error{
    [self webView:w didFailProvisionalNavigation:nav withError:error];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
    if(w==ui){pauseLocal();ready=NO;[ui reload];}else if(w==player)[self toast:@"Обновите страницу плеера."];
}
- (void)userContentController:(WKUserContentController *)ctl didReceiveScriptMessage:(WKScriptMessage *)m {
    if(m.webView!=ui||!m.frameInfo.mainFrame||![ui.URL.absoluteString isEqualToString:shell.absoluteString]||![m.body isKindOfClass:NSDictionary.class])return;
    NSDictionary *msg=m.body;
    NSString *action=msg[@"action"];
    int deck=[msg[@"deck"] intValue];double v=[msg[@"value"] doubleValue];
    if(deck<0||deck>2)return;
    if([action isEqual:@"ready"]){
        ready=YES;lastState=nil;[self update];
        if(tracks.count)[self send:@"tracks" value:[tracks valueForKey:@"lastPathComponent"]];
    }
    else if([action isEqual:@"check"]&&!mode){
        if(!activeID){[self toast:@"Подключите DDJ-400 по USB."];return;}
        os_unfair_lock_lock(&mix.lock);
        BOOL busy=mix.deck[0].playing||mix.deck[1].playing||webPlaying[0]||webPlaying[1];
        if(!busy){mix.testPair=deck==1?2:0;mix.testFrames=RATE/2;}
        os_unfair_lock_unlock(&mix.lock);
        if(busy)[self toast:@"Перед проверкой поставьте обе деки на паузу."];
    }
    else if([action isEqual:@"mode"])[self switchMode:(NSInteger)v useDDJ:[msg[@"route"] boolValue]];
    else if([action isEqual:@"bind"])[self bindPlayer:deck];
    else if([action isEqual:@"unbind"])[self releasePlayerOnDeck:deck];
    else if([action isEqual:@"pick"])[self pick:deck];
    else if([action isEqual:@"select"]&&v>=0&&v<tracks.count)selected=(NSInteger)v;
    else if([action isEqual:@"route"]&&(mode||assigned[0]||assigned[1])) {
        if(routing){[self pausePlayers];[self restore];}
        else [self route];
    }
    else if([action isEqual:@"back"]&&mode){if(player.canGoBack)[player goBack];}
    else if([action isEqual:@"reload"]&&mode){if(player.URL)[player reload];else [player loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:urls[mode]]]];}
    else if([action isEqual:@"transport"]&&mode)[self transport:(int)v service:mode];
    else if([action isEqual:@"browser"]&&mode){
        [player pauseAllMediaPlaybackWithCompletionHandler:nil];
        [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:urls[mode]]];
    }
    else if([action isEqual:@"native"]&&mode==2){
        [player pauseAllMediaPlaybackWithCompletionHandler:nil];
        [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:@"/System/Applications/Music.app"]];
    }
    else if([action isEqual:@"help"]&&mode){
        NSAlert *alert=[NSAlert new];alert.messageText=@"Стриминг через DDJ-400";
        alert.informativeText=@"Выберите трек на сайте. Нажмите LOAD A или LOAD B в окне или на пульте, чтобы назначить плеер на деку. Для другой деки откройте другой сервис. Каждому сервису соответствует один плеер.\n\nНазначенный плеер остаётся активным при смене вкладки. Остальные при скрытии ставятся на паузу. Фейдеры уменьшают исходную громкость веб-плееров. Доступность зависит от сайта. PLAY управляет воспроизведением, CUE на деке ставит его на паузу. Отдельный CUE в наушниках, темп и эквалайзер доступны только для файлов.\n\nНажмите «Снять» для отключения плеера от деки. При назначении веб-плееров выбранный выход Mac сохраняется и на вкладке «Деки».";
        [alert beginSheetModalForWindow:window completionHandler:nil];
    }
    else [self control:action deck:deck value:v];
}
@end
int main(int argc,char **argv){
    @autoreleasepool{
        [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        App *app=[App new];NSApp.delegate=app;[NSApp run];
    }
    return 0;
}
