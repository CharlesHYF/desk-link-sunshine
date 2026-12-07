/**
 * 全屏运动画面窗口，按显示刷新率平移颜色块，使抓屏在测量期间持续出帧
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

static const CGFloat BLOCK_SIZE_RATIO = 0.25;
static const CGFloat BLOCK_SPEED_SCREEN_WIDTHS_PER_SECOND = 0.5;

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    NSTimeInterval lifetimeSeconds = 0;
    if (argc > 1) {
      lifetimeSeconds = atof(argv[1]);
    }

    NSApplication *application = [NSApplication sharedApplication];
    [application setActivationPolicy:NSApplicationActivationPolicyAccessory];

    NSScreen *screen = [NSScreen mainScreen];
    NSRect frame = screen.frame;
    NSInteger framesPerSecond = screen.maximumFramesPerSecond > 0 ? screen.maximumFramesPerSecond : 60;

    NSWindow *window = [[NSWindow alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.level = NSMainMenuWindowLevel + 1;
    window.backgroundColor = [NSColor blackColor];
    window.ignoresMouseEvents = YES;
    window.opaque = YES;

    NSView *contentView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, frame.size.width, frame.size.height)];
    contentView.wantsLayer = YES;
    window.contentView = contentView;

    CGFloat blockSize = frame.size.height * BLOCK_SIZE_RATIO;
    CALayer *block = [CALayer layer];
    block.backgroundColor = [[NSColor systemOrangeColor] CGColor];
    block.bounds = CGRectMake(0, 0, blockSize, blockSize);
    block.position = CGPointMake(0, frame.size.height / 2);
    [contentView.layer addSublayer:block];

    [window makeKeyAndOrderFront:nil];
    [application activateIgnoringOtherApps:YES];

    CFTimeInterval startTime = CACurrentMediaTime();
    NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / framesPerSecond repeats:YES block:^(NSTimer *firedTimer) {
      CFTimeInterval elapsed = CACurrentMediaTime() - startTime;
      CGFloat travel = frame.size.width + blockSize;
      CGFloat offset = fmod(elapsed * BLOCK_SPEED_SCREEN_WIDTHS_PER_SECOND * frame.size.width, travel);
      CGFloat hue = fmod(elapsed * 0.2, 1.0);

      [CATransaction begin];
      [CATransaction setDisableActions:YES];
      block.position = CGPointMake(offset - blockSize / 2, frame.size.height / 2);
      block.backgroundColor = [[NSColor colorWithHue:hue saturation:0.9 brightness:0.95 alpha:1.0] CGColor];
      [CATransaction commit];
    }];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];

    if (lifetimeSeconds > 0) {
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t) (lifetimeSeconds * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [application terminate:nil];
      });
    }

    [application run];
  }

  return 0;
}
