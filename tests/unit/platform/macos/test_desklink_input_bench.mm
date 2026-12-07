/**
 * 本机基准用例：以 1000 Hz 注入鼠标移动，统计单次调用耗时与系统实际投递的 mouseMoved 事件数和位移
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#ifdef __APPLE__
  // platform includes
  #include <ApplicationServices/ApplicationServices.h>
  #include <CoreFoundation/CoreFoundation.h>

  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <atomic>
  #include <chrono>
  #include <cstdint>
  #include <cstdio>
  #include <cstdlib>
  #include <fstream>
  #include <string>
  #include <thread>

  // local includes
  #include "src/platform/common.h"
  #include "src/platform/macos/desklink_latency_stats.h"
  #include "src/platform/virtualhid_input.h"

namespace {
  using desklink::latency::format_summary_line;
  using desklink::latency::latency_recorder_t;

  constexpr const char *ENV_ENABLE = "DESKLINK_INPUT_BENCH";
  constexpr const char *ENV_SECONDS = "DESKLINK_INPUT_SECONDS";
  constexpr const char *ENV_OUTPUT = "DESKLINK_INPUT_OUTPUT";

  constexpr int DEFAULT_SECONDS = 30;
  constexpr int MAX_SECONDS = 600;
  constexpr int SEND_RATE_HZ = 1000;
  constexpr int DRAIN_MILLISECONDS = 500;
  constexpr int TAP_READY_TIMEOUT_MILLISECONDS = 2000;

  /**
   * 固定的位移序列：有正有负、绝对值不同，带符号总和为 0，避免光标漂出屏幕。
   */
  constexpr int DELTA_PATTERN[] = {3, -1, 2, -3, 1, -2};
  constexpr int DELTA_PATTERN_LENGTH = 6;

  /**
   * 事件监听线程与测试线程共享的统计，回调线程写入、测试线程读取。
   */
  struct tap_counters_t {
    std::atomic<std::uint64_t> event_count {0};
    std::atomic<std::int64_t> signed_delta_x {0};
    std::atomic<std::int64_t> absolute_delta_x {0};
    std::atomic<bool> is_ready {false};
    std::atomic<bool> is_tap_created {false};
    std::atomic<bool> should_stop {false};
    CFMachPortRef tap = nullptr;
  };

  /**
   * 输出一行结果到标准输出；设置了 DESKLINK_INPUT_OUTPUT 时同时追加到该文件。
   *
   * @param line 单行文本，不含换行。
   */
  void emit_line(const std::string &line) {
    std::printf("%s\n", line.c_str());
    std::fflush(stdout);

    const char *output_path = std::getenv(ENV_OUTPUT);
    if (output_path != nullptr && output_path[0] != '\0') {
      std::ofstream output_file(output_path, std::ios::app);
      output_file << line << '\n';
    }
  }

  /**
   * 读取秒数环境变量，未设置时使用默认值。
   *
   * @param seconds 输出秒数。
   * @param error 失败原因。
   * @return 合法或未设置返回 true。
   */
  bool parse_seconds(int &seconds, std::string &error) {
    seconds = DEFAULT_SECONDS;
    const char *raw = std::getenv(ENV_SECONDS);
    if (raw == nullptr || raw[0] == '\0') {
      return true;
    }

    char *end = nullptr;
    const long parsed = std::strtol(raw, &end, 10);
    if (end == raw || *end != '\0' || parsed < 1 || parsed > MAX_SECONDS) {
      error = std::string(ENV_SECONDS) + "=" + raw + " 不合法，应为 1 到 " + std::to_string(MAX_SECONDS) + " 的整数";
      return false;
    }

    seconds = static_cast<int>(parsed);
    return true;
  }

  /**
   * 事件监听回调，只累计 mouseMoved 事件数与水平位移，不修改事件。
   *
   * @param proxy 事件代理，未使用。
   * @param type 事件类型。
   * @param event 事件。
   * @param user_info 指向 tap_counters_t。
   * @return 原样返回事件。
   */
  CGEventRef on_mouse_event(CGEventTapProxy /*proxy*/, CGEventType type, CGEventRef event, void *user_info) {
    auto *counters = static_cast<tap_counters_t *>(user_info);
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
      CGEventTapEnable(counters->tap, true);
      return event;
    }

    if (type != kCGEventMouseMoved) {
      return event;
    }

    const auto delta_x = CGEventGetIntegerValueField(event, kCGMouseEventDeltaX);
    counters->event_count.fetch_add(1);
    counters->signed_delta_x.fetch_add(delta_x);
    counters->absolute_delta_x.fetch_add(delta_x < 0 ? -delta_x : delta_x);
    return event;
  }

  /**
   * 在独立线程创建 listen-only 事件监听并运行 RunLoop，直到 should_stop 置位。
   *
   * @param counters 共享统计。
   */
  void run_event_tap(tap_counters_t *counters) {
    const CGEventMask mask = CGEventMaskBit(kCGEventMouseMoved);
    counters->tap = CGEventTapCreate(kCGHIDEventTap, kCGHeadInsertEventTap, kCGEventTapOptionListenOnly, mask, on_mouse_event, counters);
    if (counters->tap == nullptr) {
      counters->is_ready.store(true);
      return;
    }

    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, counters->tap, 0);
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopCommonModes);
    CGEventTapEnable(counters->tap, true);
    counters->is_tap_created.store(true);
    counters->is_ready.store(true);

    while (!counters->should_stop.load()) {
      CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    }

    CGEventTapEnable(counters->tap, false);
    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    CFRelease(counters->tap);
    counters->tap = nullptr;
  }
}  // namespace

TEST(DeskLinkInputBench, MouseMove) {
  auto report_skip_reason = [](const std::string &reason) {
    emit_line("DESKLINK_INPUT_SKIP reason=" + reason);
  };

  const char *enable = std::getenv(ENV_ENABLE);
  if (enable == nullptr || std::string(enable) != "1") {
    GTEST_SKIP() << "未设置 DESKLINK_INPUT_BENCH=1，跳过本机输入注入基准";
  }

  int seconds = 0;
  std::string error;
  if (!parse_seconds(seconds, error)) {
    FAIL() << error;
  }

  if (!CGPreflightListenEventAccess()) {
    const std::string reason = "缺少输入监控权限，无法统计实际投递的鼠标事件";
    report_skip_reason(reason);
    GTEST_SKIP() << reason;
  }

  auto input = platf::input();
  auto &context = platf::virtualhid::get_input_context(input);
  if (!context.runtime || !context.mouse) {
    const std::string reason = "virtualhid 运行时或虚拟鼠标不可用，无法注入";
    report_skip_reason(reason);
    GTEST_SKIP() << reason;
  }

  tap_counters_t counters;
  std::thread tap_thread(run_event_tap, &counters);
  const auto ready_deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(TAP_READY_TIMEOUT_MILLISECONDS);
  while (!counters.is_ready.load() && std::chrono::steady_clock::now() < ready_deadline) {
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }

  if (!counters.is_tap_created.load()) {
    counters.should_stop.store(true);
    tap_thread.join();
    const std::string reason = "无法创建 CGEventTap，缺少输入监控或辅助功能权限";
    report_skip_reason(reason);
    GTEST_SKIP() << reason;
  }

  latency_recorder_t call_duration;
  std::uint64_t sent_count = 0;
  std::int64_t sent_signed_delta_x = 0;
  std::int64_t sent_absolute_delta_x = 0;

  const auto interval = std::chrono::nanoseconds(1000000000LL / SEND_RATE_HZ);
  const auto start = std::chrono::steady_clock::now();
  const auto deadline = start + std::chrono::seconds(seconds);
  auto next_send = start;
  while (next_send < deadline) {
    std::this_thread::sleep_until(next_send);
    const int delta_x = DELTA_PATTERN[sent_count % DELTA_PATTERN_LENGTH];

    const auto call_start = std::chrono::steady_clock::now();
    platf::move_mouse(input, delta_x, 0);
    const auto call_end = std::chrono::steady_clock::now();

    call_duration.add_sample(call_end - call_start);
    ++sent_count;
    sent_signed_delta_x += delta_x;
    sent_absolute_delta_x += delta_x < 0 ? -delta_x : delta_x;
    next_send += interval;
  }

  const auto sending_elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
  std::this_thread::sleep_for(std::chrono::milliseconds(DRAIN_MILLISECONDS));
  counters.should_stop.store(true);
  tap_thread.join();

  const auto summary = call_duration.build_summary();
  ASSERT_TRUE(summary.has_value());
  emit_line(format_summary_line("input_move_mouse_call", *summary));

  const auto received_count = counters.event_count.load();
  char line[640];
  std::snprintf(
    line,
    sizeof(line),
    "DESKLINK_INPUT seconds=%d send_rate_hz=%d elapsed_s=%.2f sent_events=%llu received_events=%llu "
    "sent_signed_dx=%lld received_signed_dx=%lld sent_abs_dx=%lld received_abs_dx=%lld",
    seconds,
    SEND_RATE_HZ,
    sending_elapsed,
    static_cast<unsigned long long>(sent_count),
    static_cast<unsigned long long>(received_count),
    static_cast<long long>(sent_signed_delta_x),
    static_cast<long long>(counters.signed_delta_x.load()),
    static_cast<long long>(sent_absolute_delta_x),
    static_cast<long long>(counters.absolute_delta_x.load())
  );
  emit_line(line);

  const auto received_absolute_delta_x = counters.absolute_delta_x.load();
  EXPECT_GT(sent_count, 0u);
  EXPECT_GE(received_count, sent_count) << "监听到的 mouseMoved 事件数少于发送数，存在丢事件";
  EXPECT_GE(received_absolute_delta_x, sent_absolute_delta_x) << "监听到的位移绝对值总和少于发送值，存在位移丢失";
}
#endif
