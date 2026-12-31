// Included in App's implementation. A service has exactly one official player.
// Deck bindings control ordinary transport and volume only. Web audio never
// enters the local sample mixer.
- (NSInteger)serviceForView:(WKWebView *)w {
    for(int i=1;i<=3;i++)if(views[i] && w==views[i])return i;
    return [[popupServices objectForKey:w] integerValue];
}
- (int)boundDeck:(NSInteger)i {
    if(i>0)for(int k=0;k<2;k++)if(assigned[k]==i)return k;
    return -1;
}
- (void)pausePlayers {
    for(int i=1;i<=3;i++)[views[i] pauseAllMediaPlaybackWithCompletionHandler:nil];
}
- (void)removePlayer {
    for(NSWindow *p in popups.copy)[p close];
    for(int i=1;i<=3;i++){
        WKWebView *w=views[i];
        [w stopLoading];[w pauseAllMediaPlaybackWithCompletionHandler:nil];
        w.navigationDelegate=nil;w.UIDelegate=nil;
        [w removeFromSuperview];views[i]=nil;
    }
    player=nil;
}
- (void)switchMode:(NSInteger)target useDDJ:(BOOL)useDDJ {
    if(target<0||target>3||target==mode)return;
    if(player){
        if([self boundDeck:mode]<0)[player pauseAllMediaPlaybackWithCompletionHandler:nil];
        player.hidden=YES;
    }
    mode=target;player=views[mode];
    if(!target){
        if(!assigned[0]&&!assigned[1])[self restore];
        [self refreshHardware];[self update];return;
    }
    if(useDDJ)[self route];
    if(!player){
        WKWebViewConfiguration *config=[WKWebViewConfiguration new];
        config.mediaTypesRequiringUserActionForPlayback=WKAudiovisualMediaTypeAll;
#ifdef TEST_INTEGRATION
        config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
#endif
        NSRect frame=ui.bounds;frame.size.height-=116;
        views[mode]=player=[[WKWebView alloc]initWithFrame:frame configuration:config];
        player.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
        player.navigationDelegate=self;player.UIDelegate=self;
        player.allowsBackForwardNavigationGestures=YES;
        [window.contentView addSubview:player];
        [player loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:urls[mode]]]];
    }
    player.hidden=NO;
    [self update];
}
- (void)transport:(int)direction service:(NSInteger)i {
    WKWebView *w=views[i];
    if(!w||!playerHost(i,w.URL.host)){[self toast:@"Сначала откройте плеер сервиса."];return;}
    NSString *cmd=[NSString stringWithFormat:@"(%@)(%d)",transportJS,direction];
    [w evaluateJavaScript:cmd completionHandler:^(id ok,NSError *err){
        if(![ok isKindOfClass:NSNumber.class]||![ok boolValue])
            [self toast:@"Выберите трек и запустите его в плеере сервиса."];
    }];
}
- (void)releasePlayerOnDeck:(int)k {
    if(k<0||k>1||!assigned[k])return;
    int i=assigned[k];assigned[k]=0;revision[k]++;
    WKWebView *w=views[i];
    double initial=initialLevel[k];
    [w pauseAllMediaPlaybackWithCompletionHandler:^{
        if([self boundDeck:i]>=0||initial<0||!playerHost(i,w.URL.host))return;
        NSString *js=[NSString stringWithFormat:@"(%@)(1,%@)",self->levelJS,@(initial)];
        [w evaluateJavaScript:js completionHandler:nil];
    }];
    webInfo[k]=nil;initialLevel[k]=-1;busyJS[k]=NO;webPlaying[k]=NO;
    if(!mode&&!assigned[0]&&!assigned[1])[self restore];
}
- (void)bindPlayer:(int)k {
    if(!mode||!player||k<0||k>1)return;
    if(assigned[k]==mode){[self releasePlayerOnDeck:k];[self update];return;}
    if(!playerHost(mode,player.URL.host)){[self toast:@"Вернитесь в плеер после входа."];return;}
    if(assigned[1-k]==mode){[self toast:@"Этот плеер уже назначен. Для второй деки выберите другой сервис."];return;}
    if(assigned[k]){[self toast:@"Сначала снимите предыдущий плеер с деки."];return;}
    os_unfair_lock_lock(&mix.lock);
    BOOL busy=mix.deck[k].playing||loading[k];
    os_unfair_lock_unlock(&mix.lock);
    if(busy){[self toast:@"Перед назначением поставьте локальную деку на паузу."];return;}
    assigned[k]=(int)mode;revision[k]++;initialLevel[k]=-1;sentLevel[k]=-1;
    webInfo[k]=nil;webPlaying[k]=NO;busyJS[k]=NO;
    [self update];
}
- (void)syncDeck:(int)k level:(double)level {
    int i=assigned[k];
    if(!i||busyJS[k])return;
    WKWebView *w=views[i];
    if(!playerHost(i,w.URL.host)){webInfo[k]=nil;webPlaying[k]=NO;return;}
    BOOL dirty=fabs(level-sentLevel[k])>.0001;
    if(!dirty&&tick%9!=0)return;
    unsigned token=revision[k];busyJS[k]=YES;sentLevel[k]=level;
    NSString *cmd=[NSString stringWithFormat:@"(%@)(%@,%@)",levelJS,@(level),@(initialLevel[k])];
    [w evaluateJavaScript:cmd completionHandler:^(id info,NSError *err){
        if(self->revision[k]!=token)return;
        self->busyJS[k]=NO;
        if(![info isKindOfClass:NSDictionary.class]){self->webInfo[k]=nil;self->webPlaying[k]=NO;return;}
        self->webPlaying[k]=[info[@"playing"] boolValue];
        if(self->initialLevel[k]<0 && [info[@"base"] isKindOfClass:NSNumber.class] && [info[@"base"] doubleValue]>=0)
            self->initialLevel[k]=clampf([info[@"base"] floatValue],0,1);
        self->webInfo[k]=info;
    }];
}
