/**
 * 未启用系统托盘时主线程事件循环的单元测试
 * 创建日期：2026-12-12
 * 修改日期：2026-12-12
 */
#ifdef __APPLE__
  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <atomic>
  #include <chrono>
  #include <memory>

  // platform includes
  #import <AppKit/AppKit.h>
  #import <Foundation/Foundation.h>

  // local includes
  #include <src/platform/macos/desklink_main_loop.h>

namespace {
  constexpr std::chrono::seconds LOOP_DEADLINE {3};
  constexpr std::chrono::milliseconds IDLE_DURATION {600};

  /**
   * 空闲时 RunLoop 每 0.2 秒返回一次，0.6 秒内的检查次数上限，超过说明 RunLoop 没有阻塞等待。
   */
  constexpr int MAX_IDLE_CHECKS = 10;
}  // namespace

TEST(DeskLinkMainLoopTest, RunsMainQueueTasksUntilStopped) {
  if (![NSThread isMainThread]) {
    GTEST_SKIP() << "main queue tasks only run when the test runs on the main thread";
  }

  auto isTaskRun = std::make_shared<std::atomic<bool>>(false);
  dispatch_async(dispatch_get_main_queue(), ^{
    isTaskRun->store(true);
  });

  const auto deadline = std::chrono::steady_clock::now() + LOOP_DEADLINE;
  desklink_run_main_loop_until([&deadline, &isTaskRun]() {
    return isTaskRun->load() || std::chrono::steady_clock::now() > deadline;
  });

  EXPECT_TRUE(isTaskRun->load());
}

TEST(DeskLinkMainLoopTest, WaitsWithoutBusyLoopWhenIdle) {
  if (![NSThread isMainThread]) {
    GTEST_SKIP() << "the run loop under test belongs to the main thread";
  }

  int checkCount = 0;
  const auto stopTime = std::chrono::steady_clock::now() + IDLE_DURATION;
  desklink_run_main_loop_until([&checkCount, &stopTime]() {
    checkCount++;
    return std::chrono::steady_clock::now() > stopTime;
  });

  EXPECT_LE(checkCount, MAX_IDLE_CHECKS);
}

TEST(DeskLinkMainLoopTest, RunsMainQueueTasksAfterApplicationIsCreated) {
  if (![NSThread isMainThread]) {
    GTEST_SKIP() << "main queue tasks only run when the test runs on the main thread";
  }

  [NSApplication sharedApplication];
  auto isTaskRun = std::make_shared<std::atomic<bool>>(false);
  dispatch_async(dispatch_get_main_queue(), ^{
    isTaskRun->store(true);
  });

  const auto deadline = std::chrono::steady_clock::now() + LOOP_DEADLINE;
  desklink_run_main_loop_until([&deadline, &isTaskRun]() {
    return isTaskRun->load() || std::chrono::steady_clock::now() > deadline;
  });

  EXPECT_TRUE(isTaskRun->load());
}
#endif
