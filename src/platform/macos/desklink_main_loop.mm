/**
 * 未启用系统托盘时在主线程运行事件循环的实现
 * 创建日期：2026-12-12
 * 修改日期：2026-12-12
 */
#import "desklink_main_loop.h"

// platform includes
#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>

namespace {
  /**
   * 单次运行 RunLoop 的最长秒数，决定检查退出条件的间隔。
   */
  constexpr CFTimeInterval MAIN_LOOP_POLL_SECONDS = 0.2;

  /**
   * 保活定时器的间隔秒数，定时器只用于让 RunLoop 有输入源而阻塞等待，不执行任何动作。
   */
  constexpr CFTimeInterval KEEP_ALIVE_INTERVAL_SECONDS = 3600;

  void ignore_timer(CFRunLoopTimerRef, void *) {
  }

  /**
   * 运行一次主线程 RunLoop，遮罩已创建 NSApplication 时同时分发窗口服务器事件，避免系统判定进程无响应。
   */
  void run_main_loop_once() {
    if (NSApp == nil) {
      CFRunLoopRunInMode(kCFRunLoopDefaultMode, MAIN_LOOP_POLL_SECONDS, false);
      return;
    }

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:MAIN_LOOP_POLL_SECONDS];
    NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline inMode:NSDefaultRunLoopMode dequeue:YES];
    if (event != nil) {
      [NSApp sendEvent:event];
    }
  }
}  // namespace

void desklink_run_main_loop_until(const std::function<bool()> &should_stop) {
  CFRunLoopTimerRef keepAliveTimer = CFRunLoopTimerCreate(kCFAllocatorDefault, CFAbsoluteTimeGetCurrent() + KEEP_ALIVE_INTERVAL_SECONDS, KEEP_ALIVE_INTERVAL_SECONDS, 0, 0, ignore_timer, nullptr);
  CFRunLoopAddTimer(CFRunLoopGetCurrent(), keepAliveTimer, kCFRunLoopCommonModes);

  while (!should_stop()) {
    @autoreleasepool {
      run_main_loop_once();
    }
  }

  CFRunLoopTimerInvalidate(keepAliveTimer);
  CFRelease(keepAliveTimer);
}
