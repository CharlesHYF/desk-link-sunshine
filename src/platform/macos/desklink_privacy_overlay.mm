/**
 * 防窥遮罩窗口的创建销毁，以及从可共享内容中筛选需排除窗口
 * 创建日期：2026-12-07
 * 修改日期：2026-12-12
 */
#import "desklink_privacy_overlay.h"

// platform includes
#import <AppKit/AppKit.h>

// standard includes
#include <chrono>
#include <cstdint>
#include <vector>

// local includes
#include "src/config.h"
#include "src/desklink_privacy.h"
#include "src/logging.h"

using namespace std::literals;

namespace {
  constexpr CGFloat OVERLAY_FONT_SIZE = 48;
  constexpr int EXCLUDE_LOOKUP_MAX_ATTEMPTS = 5;
  constexpr NSTimeInterval EXCLUDE_LOOKUP_INTERVAL_SECONDS = 0.2;

  NSMutableArray<NSWindow *> *overlay_windows = nil;

  /**
   * 在主线程为一个屏幕创建遮罩窗口并置顶显示，调用方保证已在主线程。
   */
  NSWindow *create_overlay_window(NSRect displayFrame) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:displayFrame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    window.title = [NSString stringWithUTF8String:std::string(desklink::privacy::OVERLAY_WINDOW_TITLE).c_str()];
    window.level = CGShieldingWindowLevel();
    window.backgroundColor = [NSColor blackColor];
    window.opaque = YES;
    window.ignoresMouseEvents = YES;
    window.releasedWhenClosed = NO;
    window.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary;

    std::string text = desklink::privacy::resolve_overlay_text(config::video.desklink_privacy_text);
    NSTextField *label = [NSTextField labelWithString:[NSString stringWithUTF8String:text.c_str()]];
    label.textColor = [NSColor whiteColor];
    label.font = [NSFont systemFontOfSize:OVERLAY_FONT_SIZE];
    label.alignment = NSTextAlignmentCenter;
    label.frame = NSMakeRect(0, displayFrame.size.height / 2, displayFrame.size.width, OVERLAY_FONT_SIZE * 1.4);
    [window.contentView addSubview:label];

    [window setFrame:displayFrame display:YES];
    [window orderFrontRegardless];

    return window;
  }

  /**
   * 在主线程为全部屏幕创建遮罩窗口，被抓取的显示器不在屏幕列表中时按其像素尺寸补建一个。
   */
  void create_overlay_on_main_thread(CGDirectDisplayID displayID) {
    if (overlay_windows) {
      return;
    }

    [NSApplication sharedApplication];

    overlay_windows = [[NSMutableArray alloc] init];
    bool isCapturedScreenFound = false;
    for (NSScreen *screen in [NSScreen screens]) {
      NSNumber *screenNumber = screen.deviceDescription[@"NSScreenNumber"];
      if (screenNumber.unsignedIntValue == displayID) {
        isCapturedScreenFound = true;
      }

      NSWindow *window = create_overlay_window(screen.frame);
      [overlay_windows addObject:window];
      [window release];
    }

    if (!isCapturedScreenFound) {
      NSWindow *window = create_overlay_window(NSMakeRect(0, 0, CGDisplayPixelsWide(displayID), CGDisplayPixelsHigh(displayID)));
      [overlay_windows addObject:window];
      [window release];
    }
  }

  void destroy_overlay_on_main_thread() {
    if (!overlay_windows) {
      return;
    }

    for (NSWindow *window in overlay_windows) {
      [window orderOut:nil];
      [window close];
    }

    [overlay_windows release];
    overlay_windows = nil;
  }

  /**
   * 获取遮罩控制器，窗口操作与主队列投递通过 AppKit 与 GCD 实现。
   */
  desklink::privacy::overlay_controller_t &get_overlay_controller() {
    static desklink::privacy::overlay_controller_t *controller = new desklink::privacy::overlay_controller_t(
      desklink::privacy::platform_hooks_t {
        []() {
          return (bool) [NSThread isMainThread];
        },
        [](desklink::privacy::task_t task) {
          dispatch_async(dispatch_get_main_queue(), ^{
            task();
          });
        },
        [](std::chrono::milliseconds delay, desklink::privacy::task_t task) {
          dispatch_after(dispatch_time(DISPATCH_TIME_NOW, std::chrono::duration_cast<std::chrono::nanoseconds>(delay).count()), dispatch_get_main_queue(), ^{
            task();
          });
        },
        [](std::uint32_t displayID) {
          create_overlay_on_main_thread(displayID);
        },
        []() {
          destroy_overlay_on_main_thread();
        },
      },
      desklink::privacy::MAIN_THREAD_TIMEOUT,
      desklink::privacy::HIDE_GRACE_PERIOD
    );
    static const bool isHideHandlerRegistered = []() {
      desklink::privacy::set_hide_handler([]() {
        controller->hide_now();
      });
      return true;
    }();
    (void) isHideHandlerRegistered;

    return *controller;
  }
}  // namespace

BOOL desklink_privacy_show_overlay_if_enabled(CGDirectDisplayID displayID) {
  int osMajorVersion = (int) [NSProcessInfo processInfo].operatingSystemVersion.majorVersion;
  desklink::privacy::action_e action = desklink::privacy::decide_action(desklink::privacy::is_privacy_requested(config::video.desklink_privacy_mode), osMajorVersion);

  if (action == desklink::privacy::action_e::disabled) {
    return YES;
  }

  if (action == desklink::privacy::action_e::fallback_unprotected) {
    BOOST_LOG(error) << "DeskLink privacy mode requires macOS "sv << desklink::privacy::MIN_SUPPORTED_OS_MAJOR << " or later, streaming without privacy overlay"sv;
    return NO;
  }

  BOOL isShown = get_overlay_controller().show(displayID);
  if (!isShown) {
    BOOST_LOG(error) << "DeskLink privacy overlay could not be created because the main thread did not respond, streaming without privacy overlay"sv;
  }

  return isShown;
}

void desklink_privacy_hide_overlay(void) {
  get_overlay_controller().hide_now();
}

void desklink_privacy_schedule_hide_overlay(void) {
  get_overlay_controller().schedule_hide();
}

void desklink_privacy_report_unprotected_capture(void) {
  if (desklink::privacy::is_privacy_bypassed(desklink::privacy::is_privacy_requested(config::video.desklink_privacy_mode), false)) {
    BOOST_LOG(error) << "DeskLink privacy mode is enabled but this capture backend cannot exclude the overlay, streaming without privacy overlay"sv;
    get_overlay_controller().hide_now();
  }
}

/**
 * 获取最新可共享内容，失败返回 nil。
 */
static SCShareableContent *get_shareable_content(void) {
  __block SCShareableContent *shareableContent = nil;
  dispatch_semaphore_t finished = dispatch_semaphore_create(0);

  [SCShareableContent getShareableContentWithCompletionHandler:^(SCShareableContent *content, NSError *contentError) {
    shareableContent = [content retain];
    dispatch_semaphore_signal(finished);
  }];

  dispatch_semaphore_wait(finished, DISPATCH_TIME_FOREVER);
  dispatch_release(finished);

  return [shareableContent autorelease];
}

/**
 * 在可共享内容中筛选遮罩窗口。
 */
static NSArray<SCWindow *> *select_excluded_windows(SCShareableContent *content) {
  std::vector<desklink::privacy::window_snapshot_t> snapshots;
  for (SCWindow *window in content.windows) {
    desklink::privacy::window_snapshot_t snapshot;
    snapshot.window_id = window.windowID;
    snapshot.owner_pid = window.owningApplication.processID;
    snapshot.title = window.title ? std::string(window.title.UTF8String) : std::string();
    snapshots.push_back(snapshot);
  }

  std::vector<std::uint32_t> excludedIds = desklink::privacy::select_overlay_window_ids(snapshots, [NSProcessInfo processInfo].processIdentifier);

  NSMutableArray<SCWindow *> *excludedWindows = [NSMutableArray array];
  for (SCWindow *window in content.windows) {
    for (std::uint32_t excludedId : excludedIds) {
      if (window.windowID == excludedId) {
        [excludedWindows addObject:window];
        break;
      }
    }
  }

  return excludedWindows;
}

NSArray<SCWindow *> *desklink_privacy_copy_excluded_windows(void) {
  if (!get_overlay_controller().is_visible()) {
    return @[];
  }

  NSArray<SCWindow *> *excludedWindows = @[];
  bool isFound = desklink::privacy::retry_lookup(
    EXCLUDE_LOOKUP_MAX_ATTEMPTS,
    [&excludedWindows]() {
      NSArray<SCWindow *> *foundWindows = select_excluded_windows(get_shareable_content());
      if (foundWindows.count == 0) {
        return false;
      }

      excludedWindows = foundWindows;
      return true;
    },
    []() {
      [NSThread sleepForTimeInterval:EXCLUDE_LOOKUP_INTERVAL_SECONDS];
    }
  );

  if (isFound) {
    return excludedWindows;
  }

  BOOST_LOG(error) << "DeskLink privacy overlay not found in shareable windows, hiding overlay and streaming without privacy"sv;
  desklink_privacy_hide_overlay();

  return @[];
}
