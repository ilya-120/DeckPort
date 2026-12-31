#import <Cocoa/Cocoa.h>
int main(){@autoreleasepool{
    for(int s=16;s<=512;s*=2){
        if(s==64)continue;
        for(int r=1;r<=2;r++){
            int n=s*r;
            NSBitmapImageRep *image=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:image];
            NSAffineTransform *t=[NSAffineTransform transform];[t scaleBy:n/128.];[t concat];
            NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(9,9,110,110) xRadius:25 yRadius:25];
            NSGradient *g=[[NSGradient alloc]initWithStartingColor:[NSColor colorWithRed:.19 green:.21 blue:.25 alpha:1] endingColor:[NSColor colorWithRed:.04 green:.05 blue:.08 alpha:1]];
            [g drawInBezierPath:path angle:-80];
            [[NSColor colorWithWhite:.35 alpha:.7]setStroke];[path stroke];
            int h[]={24,50,73,43,20};
            for(int i=0;i<5;i++){
                [(i>2?[NSColor colorWithRed:1 green:.61 blue:.41 alpha:1]:[NSColor colorWithRed:.46 green:.93 blue:.76 alpha:1]) setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(26+i*16,64-h[i]*.5,12,h[i]) xRadius:6 yRadius:6]fill];
            }
            NSData *png=[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            [png writeToFile:[NSString stringWithFormat:@".build/DeckPort.iconset/icon_%dx%d%@.png",s,s,r==1?@"":@"@2x"] atomically:YES];
        }
    }
}return 0;}
