/**
 * 方案 A 原型：用 CGVirtualDisplay 私有接口创建虚拟显示器并用 ScreenCaptureKit 抓取实测
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#import <Cocoa/Cocoa.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreMedia/CoreMedia.h>
#include <vector>
#include <algorithm>
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned)w height:(unsigned)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property unsigned hiDPI; @property(retain) NSArray*modes;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(retain) NSString*name; @property unsigned maxPixelsWide,maxPixelsHigh; @property CGSize sizeInMillimeters;
@property unsigned productID,vendorID,serialNum; @property(retain) dispatch_queue_t queue; @property(copy) void(^terminationHandler)(id,id);
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor*)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings*)s;
@property(readonly) unsigned displayID;
@end
@interface Out : NSObject <SCStreamOutput>
@property std::vector<double> stamps;
@end
@implementation Out
- (void)stream:(SCStream*)s didOutputSampleBuffer:(CMSampleBufferRef)sb ofType:(SCStreamOutputType)t {
  if (t != SCStreamOutputTypeScreen) return;
  CFArrayRef a = CMSampleBufferGetSampleAttachmentsArray(sb, false); if (!a||!CFArrayGetCount(a)) return;
  CFDictionaryRef d=(CFDictionaryRef)CFArrayGetValueAtIndex(a,0);
  CFNumberRef st=(CFNumberRef)CFDictionaryGetValue(d,(CFStringRef)SCStreamFrameInfoStatus); int v=-1; if(st)CFNumberGetValue(st,kCFNumberIntType,&v); if(v!=0)return;
  _stamps.push_back(CFAbsoluteTimeGetCurrent());
}
@end
static void spin(double s){[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]];}
int main(){ @autoreleasepool{ [NSApplication sharedApplication];
  uint32_t before=0; CGGetActiveDisplayList(0,NULL,&before); printf("active displays before=%u\n",before);
  CFAbsoluteTime t0=CFAbsoluteTimeGetCurrent();
  CGVirtualDisplayDescriptor*d=[CGVirtualDisplayDescriptor new]; d.name=@"DeskLink Virtual"; d.maxPixelsWide=1920; d.maxPixelsHigh=1080; d.sizeInMillimeters=CGSizeMake(530,300);
  d.productID=0x1234; d.vendorID=0x3456; d.serialNum=1; d.queue=dispatch_get_main_queue(); d.terminationHandler=^(id a,id b){puts("terminated");};
  CGVirtualDisplay*vd=[[CGVirtualDisplay alloc] initWithDescriptor:d]; if(!vd){puts("create FAILED");return 1;}
  CGVirtualDisplaySettings*s=[CGVirtualDisplaySettings new]; s.hiDPI=0; s.modes=@[[[CGVirtualDisplayMode alloc] initWithWidth:1920 height:1080 refreshRate:60]];
  BOOL ok=[vd applySettings:s]; printf("applySettings=%d displayID=%u create+apply=%.0fms\n",ok,vd.displayID,(CFAbsoluteTimeGetCurrent()-t0)*1000);
  spin(2); uint32_t after=0; CGGetActiveDisplayList(0,NULL,&after); printf("active displays after=%u isActive=%d mirror=%d bounds=%s\n",after,CGDisplayIsActive(vd.displayID),CGDisplayIsInMirrorSet(vd.displayID),NSStringFromRect(CGDisplayBounds(vd.displayID)).UTF8String);
  __block SCShareableContent*content=nil; dispatch_semaphore_t sem=dispatch_semaphore_create(0);
  [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent*c,NSError*e){content=c;dispatch_semaphore_signal(sem);}];
  while(dispatch_semaphore_wait(sem,DISPATCH_TIME_NOW))spin(0.02);
  SCDisplay*disp=nil; for(SCDisplay*x in content.displays) if(x.displayID==vd.displayID) disp=x; printf("SCK sees virtual display=%d (total %zu)\n",disp!=nil,(size_t)content.displays.count);
  if(disp){ SCContentFilter*f=[[SCContentFilter alloc] initWithDisplay:disp excludingWindows:@[]]; SCStreamConfiguration*c=[SCStreamConfiguration new]; c.width=1920;c.height=1080;c.pixelFormat=kCVPixelFormatType_32BGRA;c.minimumFrameInterval=CMTimeMake(1,60);c.queueDepth=8;
    SCStream*st=[[SCStream alloc] initWithFilter:f configuration:c delegate:nil]; Out*o=[Out new]; [st addStreamOutput:o type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_queue_create("q",0) error:nil];
    dispatch_semaphore_t s2=dispatch_semaphore_create(0); [st startCaptureWithCompletionHandler:^(NSError*e){if(e)NSLog(@"start err %@",e);dispatch_semaphore_signal(s2);}]; while(dispatch_semaphore_wait(s2,DISPATCH_TIME_NOW))spin(0.02);
    spin(6); auto ss=o.stamps; std::vector<double> dt; for(size_t i=1;i<ss.size();i++)dt.push_back((ss[i]-ss[i-1])*1000); std::sort(dt.begin(),dt.end());
    printf("virtual capture frames=%zu fps=%.1f dt_p50=%.1fms dt_p95=%.1fms\n",ss.size(),ss.size()>1?(ss.size()-1)/(ss.back()-ss.front()):0,dt.empty()?0:dt[dt.size()/2],dt.empty()?0:dt[dt.size()*95/100]);
    dispatch_semaphore_t s3=dispatch_semaphore_create(0); [st stopCaptureWithCompletionHandler:^(NSError*e){dispatch_semaphore_signal(s3);}]; while(dispatch_semaphore_wait(s3,DISPATCH_TIME_NOW))spin(0.02);}
  vd=nil; spin(2); uint32_t end=0; CGGetActiveDisplayList(0,NULL,&end); printf("active displays after release=%u\n",end);
 } return 0;}
