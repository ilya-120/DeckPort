// Built into the isolated test bundle only. All audio data in this test is silent.
- (void)captureLocal:(NSString *)name next:(void (^)(void))next {
    [ui takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image,NSError *error){
        if(!image){NSLog(@"Snapshot error %@",error);exit(4);}
        NSBitmapImageRep *bmp=[[NSBitmapImageRep alloc] initWithData:image.TIFFRepresentation];
        NSData *png=[bmp representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:[@".build/" stringByAppendingString:name] atomically:YES];
        next();
    }];
}
- (void)after:(double)seconds run:(dispatch_block_t)block {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(seconds*NSEC_PER_SEC)),dispatch_get_main_queue(),block);
}

- (void)checkLevel:(int)k ratio:(double)ratio {
    NSDictionary *r=webInfo[k];
    NSLog(@"Deck %d, supported=%@ base=%@ actual=%@ ratio=%.3f",k,r[@"supported"],r[@"base"],r[@"actual"],ratio);
    if(fabs([r[@"before"] doubleValue]-ratio*[r[@"base"] doubleValue])>.02 || ![r[@"supported"] boolValue] || fabs([r[@"actual"] doubleValue]-ratio*[r[@"base"] doubleValue])>.02)exit(8+k);
}
- (void)testFaders {
    WKWebView *a=views[1],*b=views[2];
    [self switchMode:1 useDDJ:NO];
    if(player!=a||!b.hidden||a.hidden)exit(7);
    [self switchMode:2 useDDJ:NO];
    if(player!=b||!a.hidden||b.hidden)exit(7);
    [self switchMode:0 useDDJ:NO];
    if(!a.hidden||!b.hidden||!activeID||assigned[0]!=2||assigned[1]!=1)exit(7);
    [self midi:0xb6 key:0x1f value:0];
    [self after:1 run:^{
        [self checkLevel:0 ratio:1];[self checkLevel:1 ratio:0];
        [self midi:0xb6 key:0x1f value:127];
        [self midi:0xb6 key:0x3f value:127];
        [self after:1 run:^{
            [self checkLevel:0 ratio:0];[self checkLevel:1 ratio:1];
            [self midi:0xb6 key:0x1f value:64];[self midi:0xb6 key:0x3f value:0];
            [self midi:0xb0 key:0x13 value:72];[self midi:0xb1 key:0x13 value:90];
            [self after:1 run:^{
                [self checkLevel:0 ratio:72./128];[self checkLevel:1 ratio:90./128];
                [self captureLocal:@"webdecks.png" next:^{
                    [self releasePlayerOnDeck:0];[self releasePlayerOnDeck:1];
                    [self switchMode:1 useDDJ:NO];
                    [self switchMode:0 useDDJ:NO];
                    if(a!=self->views[1]||b!=self->views[2])exit(10);
                    [self after:1 run:^{
                        NSLog(@"Retained both site sessions. HAL %u, default %u", activeID,systemOutput());
                        [NSApp terminate:nil];
                    }];
                }];
            }];
        }];
    }];
}
- (void)testService:(int)i {
    if(i>2){[self testFaders];return;}
    [self switchMode:i useDDJ:NO];
    [self after:14 run:^{
        NSLog(@"Mode %d, loaded %@, page title %@, loading %d",i,self->player.URL.host,self->player.title,self->player.loading);
        [self midi:0x96 key:(i==1?0x47:0x46) value:127];
        if(self->assigned[2-i]!=i)exit(12);
        [self after:1 run:^{
            [self captureLocal:i==1?@"webA.png":@"webB.png" next:^{
                [self testService:i+1];
            }];
        }];
    }];
}
- (void)selfTest {
    [self after:4 run:^{
        NSLog(@"Ready %d MIDI %u events %u, output %u, callbacks %lu",self->ready,endpoint(true),midiEvents,activeID,(unsigned long)mix.callbacks);
        if(!self->ready||!activeID||!endpoint(true))exit(2);
        [self captureLocal:@"dashboard.png" next:^{
            [self->tracks addObject:[NSURL fileURLWithPath:@".build/silence.wav"]];
            [self send:@"tracks" value:[self->tracks valueForKey:@"lastPathComponent"]];
            [self load:0];[self load:1];
            [self after:.8 run:^{
                if(!mix.deck[0].count||!mix.deck[1].count)exit(3);
                [self midi:0x90 key:11 value:127];
                [self midi:0x91 key:84 value:127];
                [self after:.3 run:^{
                    NSLog(@"Silent test: %.2fs / %d frames, phones B %d",mix.deck[0].pos/RATE,mix.deck[0].count,mix.deck[1].phones);
                    if(mix.deck[0].pos<=0 || !mix.deck[1].phones)exit(5);
                    [self captureLocal:@"loaded.png" next:^{
                        [self midi:0x90 key:12 value:127];
                        [self testService:1];
                    }];
                }];
            }];
        }];
    }];
}
