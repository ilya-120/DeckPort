#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

// Compare elapsed media time before and after hiding each web view.
// The two local fixtures contain only zero-valued PCM samples.
static void runFor(double seconds) {
    [[NSRunLoop mainRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
int main(){@autoreleasepool{
    [NSApplication sharedApplication];
    NSWindow *win=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,320,120) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    [win orderBack:nil];
    NSMutableArray<WKWebView *> *views=[NSMutableArray new];
    NSData *silent=[NSData dataWithContentsOfFile:@".build/long.wav"];
    if(!silent.length)return 3;
    NSString *html=[NSString stringWithFormat:@"<audio autoplay src='data:audio/wav;base64,%@'></audio>",[silent base64EncodedStringWithOptions:0]];
    for(int k=0;k<2;k++){
        WKWebViewConfiguration *config=[WKWebViewConfiguration new];
        config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
        config.mediaTypesRequiringUserActionForPlayback=WKAudiovisualMediaTypeNone;
        WKWebView *w=[[WKWebView alloc]initWithFrame:win.contentView.bounds configuration:config];
        [win.contentView addSubview:w];[views addObject:w];
        [w loadHTMLString:html baseURL:nil];
        runFor(2.5);
        [w evaluateJavaScript:@"Array.from(document.querySelectorAll('audio')).map(a=>[a.currentTime,a.paused,a.readyState])" completionHandler:^(id r,NSError *e){NSLog(@"Before hiding %d %@",k,r);}]; w.hidden=YES;
    }
    runFor(.5);
    __block int success=0;
    for(WKWebView *w in views){
        [w evaluateJavaScript:@"document.querySelector('audio').currentTime" completionHandler:^(id before,NSError *error){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                [w evaluateJavaScript:@"document.querySelector('audio').currentTime" completionHandler:^(id after,NSError *error){
                    NSLog(@"Silent background player, from %@ to %@",before,after);
                    if(before && after && fabs([after doubleValue]-[before doubleValue])>.15)success++;
                }];
            });
        }];
    }
    runFor(1);return success==2?0:1;
}}
