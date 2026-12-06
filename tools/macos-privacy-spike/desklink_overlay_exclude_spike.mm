/**
 * 方案 B 原型：全屏黑色遮罩窗口加 SCContentFilter 排除窗口的抓屏实测
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#import <Cocoa/Cocoa.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreMedia/CoreMedia.h>
#include <vector>
#include <algorithm>
@interface Out : NSObject <SCStreamOutput>
@property std::vector<double> stamps; @property double avgLuma; @property int lumaN;
@end
@implementation Out
- (void)stream:(SCStream*)s didOutputSampleBuffer:(CMSampleBufferRef)sb ofType:(SCStreamOutputType)t {
  if (t != SCStreamOutputTypeScreen) return;
  CFArrayRef a = CMSampleBufferGetSampleAttachmentsArray(sb, false);
  if (!a || CFArrayGetCount(a)==0) return;
  CFDictionaryRef d=(CFDictionaryRef)CFArrayGetValueAtIndex(a,0);
  CFNumberRef st=(CFNumberRef)CFDictionaryGetValue(d,(CFStringRef)SCStreamFrameInfoStatus);
  int v=-1; if(st) CFNumberGetValue(st,kCFNumberIntType,&v); if(v!=0) return;
  _stamps.push_back(CFAbsoluteTimeGetCurrent());
  CVPixelBufferRef pb=CMSampleBufferGetImageBuffer(sb); if(!pb) return;
  if(_lumaN<3 && _stamps.size()%20==0){ CVPixelBufferLockBaseAddress(pb,kCVPixelBufferLock_ReadOnly);
    uint8_t*p=(uint8_t*)CVPixelBufferGetBaseAddress(pb); size_t w=CVPixelBufferGetWidth(pb),h=CVPixelBufferGetHeight(pb),bpr=CVPixelBufferGetBytesPerRow(pb);
    double sum=0;long n=0; for(size_t y=0;y<h;y+=16)for(size_t x=0;x<w;x+=16){uint8_t*q=p+y*bpr+x*4;sum+=(q[0]+q[1]+q[2])/3.0;n++;}
    _avgLuma+=sum/n;_lumaN++; CVPixelBufferUnlockBaseAddress(pb,kCVPixelBufferLock_ReadOnly);}
}
@end
static void report(const char*tag, Out*o){ auto s=o.stamps; std::vector<double> dt; for(size_t i=1;i<s.size();i++) dt.push_back((s[i]-s[i-1])*1000);
 std::sort(dt.begin(),dt.end()); double fps = s.size()>1? (s.size()-1)/(s.back()-s.front()):0;
 printf("%s frames=%zu fps=%.1f dt_p50=%.1fms dt_p95=%.1fms avgLuma=%.1f\n",tag,s.size(),fps, dt.empty()?0:dt[dt.size()/2], dt.empty()?0:dt[dt.size()*95/100], o.lumaN? o.avgLuma/o.lumaN:-1); }
static void run(const char*tag, bool overlay, bool exclude){
  @autoreleasepool {
  NSWindow*w=nil;
  if(overlay){ NSRect f=[NSScreen mainScreen].frame; w=[[NSWindow alloc] initWithContentRect:f styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    w.level=CGShieldingWindowLevel(); w.backgroundColor=NSColor.blackColor; w.opaque=YES; w.title=@"desklink-privacy-overlay";
    NSTextField*t=[NSTextField labelWithString:@"远程协助进行中"]; t.textColor=NSColor.whiteColor; t.font=[NSFont systemFontOfSize:48]; t.frame=NSMakeRect(f.size.width/2-250,f.size.height/2,500,60); t.alignment=NSTextAlignmentCenter;
    [w.contentView addSubview:t]; w.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorStationary; [w makeKeyAndOrderFront:nil]; }
  for(int i=0;i<20;i++) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
  __block SCShareableContent*content=nil; dispatch_semaphore_t sem=dispatch_semaphore_create(0);
  [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent*c,NSError*e){content=c;if(e)NSLog(@"err %@",e);dispatch_semaphore_signal(sem);}];
  while(dispatch_semaphore_wait(sem,DISPATCH_TIME_NOW)) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
  if(!content){puts("no content (permission?)");return;}
  SCDisplay*disp=content.displays.firstObject; NSMutableArray*ex=[NSMutableArray array]; int found=0;
  for(SCWindow*sw in content.windows){ if(sw.windowID==(CGWindowID)w.windowNumber && w){found++; if(exclude)[ex addObject:sw];}}
  printf("%s: overlay window visible in SCK list=%d excluded=%zu\n",tag,found,(size_t)ex.count);
  SCContentFilter*flt=[[SCContentFilter alloc] initWithDisplay:disp excludingWindows:ex];
  SCStreamConfiguration*cfg=[SCStreamConfiguration new]; cfg.width=1920; cfg.height=1080; cfg.pixelFormat=kCVPixelFormatType_32BGRA; cfg.minimumFrameInterval=CMTimeMake(1,60); cfg.queueDepth=8;
  SCStream*st=[[SCStream alloc] initWithFilter:flt configuration:cfg delegate:nil]; Out*o=[Out new];
  [st addStreamOutput:o type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_queue_create("q",0) error:nil];
  dispatch_semaphore_t s2=dispatch_semaphore_create(0); [st startCaptureWithCompletionHandler:^(NSError*e){if(e)NSLog(@"start err %@",e);dispatch_semaphore_signal(s2);}];
  while(dispatch_semaphore_wait(s2,DISPATCH_TIME_NOW)) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:6]];
  dispatch_semaphore_t s3=dispatch_semaphore_create(0); [st stopCaptureWithCompletionHandler:^(NSError*e){dispatch_semaphore_signal(s3);}];
  while(dispatch_semaphore_wait(s3,DISPATCH_TIME_NOW)) [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
  report(tag,o); [w orderOut:nil];
  }}
int main(){ @autoreleasepool{ [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
  run("baseline(no overlay)",false,false); run("overlay+exclude",true,true); run("overlay,no exclude",true,false);} return 0;}
