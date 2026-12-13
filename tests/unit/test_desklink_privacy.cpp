/**
 * 防窥模式启用判定、会话开关、遮罩生命周期控制、查找重试与窗口筛选的单元测试
 * 创建日期：2026-12-07
 * 修改日期：2026-12-12
 */
// test includes
#include "../tests_common.h"

// standard includes
#include <chrono>
#include <cstdint>
#include <deque>
#include <functional>
#include <optional>
#include <string>
#include <thread>
#include <vector>

// local includes
#include "src/desklink_privacy.h"

namespace {
  using desklink::privacy::action_e;
  using desklink::privacy::window_snapshot_t;

  constexpr std::int32_t OWN_PID = 4242;
  constexpr std::int32_t OTHER_PID = 777;
  constexpr std::uint32_t FIRST_DISPLAY_ID = 1;
  constexpr std::uint32_t SECOND_DISPLAY_ID = 2;
  constexpr std::chrono::milliseconds SHORT_TIMEOUT {50};
  constexpr std::chrono::milliseconds LONG_GRACE {5000};

  /**
   * 模拟主线程：投递的任务先排队，由测试决定何时执行，可模拟主线程无响应。
   */
  struct fake_main_thread_t {
    std::deque<desklink::privacy::task_t> immediate_tasks;
    std::vector<desklink::privacy::task_t> delayed_tasks;
    bool is_running_inline = false;
    int post_count = 0;
    int create_count = 0;
    int destroy_count = 0;
    std::uint32_t last_created_display = 0;

    desklink::privacy::platform_hooks_t make_hooks() {
      desklink::privacy::platform_hooks_t hooks;
      hooks.is_main_thread = []() { return false; };
      hooks.post_to_main = [this](desklink::privacy::task_t task) {
        post_count++;
        if (is_running_inline) {
          task();
          return;
        }
        immediate_tasks.push_back(std::move(task));
      };
      hooks.post_to_main_after = [this](std::chrono::milliseconds, desklink::privacy::task_t task) {
        post_count++;
        delayed_tasks.push_back(std::move(task));
      };
      hooks.create_overlay = [this](std::uint32_t display_id) {
        create_count++;
        last_created_display = display_id;
      };
      hooks.destroy_overlay = [this]() { destroy_count++; };
      return hooks;
    }

    void run_delayed_tasks() {
      std::vector<desklink::privacy::task_t> tasks = std::move(delayed_tasks);
      delayed_tasks.clear();
      for (desklink::privacy::task_t &task : tasks) {
        task();
      }
    }

    void run_immediate_tasks() {
      while (!immediate_tasks.empty()) {
        desklink::privacy::task_t task = std::move(immediate_tasks.front());
        immediate_tasks.pop_front();
        task();
      }
    }
  };
}  // namespace

TEST(DeskLinkPrivacyTest, DisabledSwitchNeverEnablesOverlay) {
  EXPECT_EQ(desklink::privacy::decide_action(false, 15), action_e::disabled);
  EXPECT_EQ(desklink::privacy::decide_action(false, 11), action_e::disabled);
}

TEST(DeskLinkPrivacyTest, EnabledSwitchOnSupportedVersionsShowsOverlay) {
  EXPECT_EQ(desklink::privacy::decide_action(true, desklink::privacy::MIN_SUPPORTED_OS_MAJOR), action_e::enable_overlay);
  EXPECT_EQ(desklink::privacy::decide_action(true, 14), action_e::enable_overlay);
  EXPECT_EQ(desklink::privacy::decide_action(true, 26), action_e::enable_overlay);
}

TEST(DeskLinkPrivacyTest, MinimumSupportedVersionMatchesScreenCaptureKitCapture) {
  EXPECT_EQ(desklink::privacy::MIN_SUPPORTED_OS_MAJOR, 14);
  EXPECT_EQ(desklink::privacy::decide_action(true, 13), action_e::fallback_unprotected);
}

TEST(DeskLinkPrivacyTest, EnabledSwitchOnOldVersionFallsBackUnprotected) {
  EXPECT_EQ(desklink::privacy::decide_action(true, desklink::privacy::MIN_SUPPORTED_OS_MAJOR - 1), action_e::fallback_unprotected);
  EXPECT_EQ(desklink::privacy::decide_action(true, 0), action_e::fallback_unprotected);
}

TEST(DeskLinkPrivacyTest, EmptyOrBlankTextUsesDefault) {
  EXPECT_EQ(desklink::privacy::resolve_overlay_text(""), std::string(desklink::privacy::DEFAULT_OVERLAY_TEXT));
  EXPECT_EQ(desklink::privacy::resolve_overlay_text(" \t\r\n"), std::string(desklink::privacy::DEFAULT_OVERLAY_TEXT));
}

TEST(DeskLinkPrivacyTest, ConfiguredTextIsKeptVerbatim) {
  EXPECT_EQ(desklink::privacy::resolve_overlay_text("  Remote session  "), "  Remote session  ");
}

TEST(DeskLinkPrivacyTest, SelectsOnlyOwnOverlayWindows) {
  std::vector<window_snapshot_t> windows = {
    {10, OWN_PID, std::string(desklink::privacy::OVERLAY_WINDOW_TITLE)},
    {11, OTHER_PID, std::string(desklink::privacy::OVERLAY_WINDOW_TITLE)},
    {12, OWN_PID, "Settings"},
    {13, OWN_PID, ""},
    {14, OWN_PID, std::string(desklink::privacy::OVERLAY_WINDOW_TITLE)},
  };

  std::vector<std::uint32_t> excluded_ids = desklink::privacy::select_overlay_window_ids(windows, OWN_PID);

  ASSERT_EQ(excluded_ids.size(), 2u);
  EXPECT_EQ(excluded_ids[0], 10u);
  EXPECT_EQ(excluded_ids[1], 14u);
}

TEST(DeskLinkPrivacyTest, NoOverlayWindowYieldsEmptySelection) {
  EXPECT_TRUE(desklink::privacy::select_overlay_window_ids({}, OWN_PID).empty());

  std::vector<window_snapshot_t> windows = {
    {20, OWN_PID, "Settings"},
    {21, OTHER_PID, "Safari"},
  };
  EXPECT_TRUE(desklink::privacy::select_overlay_window_ids(windows, OWN_PID).empty());
}

TEST(DeskLinkPrivacyTest, PrivacyIsBypassedWhenBackendCannotExcludeOverlay) {
  EXPECT_TRUE(desklink::privacy::is_privacy_bypassed(true, false));
  EXPECT_FALSE(desklink::privacy::is_privacy_bypassed(true, true));
  EXPECT_FALSE(desklink::privacy::is_privacy_bypassed(false, false));
  EXPECT_FALSE(desklink::privacy::is_privacy_bypassed(false, true));
}

TEST(DeskLinkPrivacyTest, RetryLookupStopsAtFirstSuccess) {
  int attempts = 0;
  int waits = 0;

  bool is_found = desklink::privacy::retry_lookup(
    5,
    [&attempts]() {
      attempts++;
      return attempts == 3;
    },
    [&waits]() { waits++; }
  );

  EXPECT_TRUE(is_found);
  EXPECT_EQ(attempts, 3);
  EXPECT_EQ(waits, 2);
}

TEST(DeskLinkPrivacyTest, RetryLookupGivesUpAfterMaxAttempts) {
  int attempts = 0;
  int waits = 0;

  bool is_found = desklink::privacy::retry_lookup(
    5,
    [&attempts]() {
      attempts++;
      return false;
    },
    [&waits]() { waits++; }
  );

  EXPECT_FALSE(is_found);
  EXPECT_EQ(attempts, 5);
  EXPECT_EQ(waits, 4);
}

TEST(DeskLinkPrivacyOverlayTest, ShowCreatesOverlayOnMainThread) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  EXPECT_TRUE(controller.show(FIRST_DISPLAY_ID));
  EXPECT_TRUE(controller.is_visible());
  EXPECT_EQ(mainThread.create_count, 1);
  EXPECT_EQ(mainThread.last_created_display, FIRST_DISPLAY_ID);
}

TEST(DeskLinkPrivacyOverlayTest, ShowOnSameDisplayKeepsExistingOverlay) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  EXPECT_TRUE(controller.show(FIRST_DISPLAY_ID));
  EXPECT_TRUE(controller.show(FIRST_DISPLAY_ID));

  EXPECT_EQ(mainThread.create_count, 1);
  EXPECT_EQ(mainThread.destroy_count, 0);
}

TEST(DeskLinkPrivacyOverlayTest, ShowOnOtherDisplayRecreatesOverlay) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  EXPECT_TRUE(controller.show(FIRST_DISPLAY_ID));
  EXPECT_TRUE(controller.show(SECOND_DISPLAY_ID));

  EXPECT_EQ(mainThread.create_count, 2);
  EXPECT_EQ(mainThread.destroy_count, 1);
  EXPECT_EQ(mainThread.last_created_display, SECOND_DISPLAY_ID);
  EXPECT_TRUE(controller.is_visible());
}

TEST(DeskLinkPrivacyOverlayTest, UnresponsiveMainThreadFailsShowWithoutBlockingForever) {
  fake_main_thread_t mainThread;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  EXPECT_FALSE(controller.show(FIRST_DISPLAY_ID));
  EXPECT_FALSE(controller.is_visible());
}

TEST(DeskLinkPrivacyOverlayTest, TimedOutShowIsCancelledAndNeverCreatesOverlayLater) {
  fake_main_thread_t mainThread;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  EXPECT_FALSE(controller.show(FIRST_DISPLAY_ID));

  mainThread.run_immediate_tasks();

  EXPECT_EQ(mainThread.create_count, 0);
  EXPECT_FALSE(controller.is_visible());
}

TEST(DeskLinkPrivacyOverlayTest, ShowWaitsForMainThreadThatRespondsLate) {
  fake_main_thread_t mainThread;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), std::chrono::milliseconds(2000), LONG_GRACE);

  std::thread main_thread_runner([&mainThread]() {
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
    mainThread.run_immediate_tasks();
  });

  EXPECT_TRUE(controller.show(FIRST_DISPLAY_ID));
  main_thread_runner.join();

  EXPECT_TRUE(controller.is_visible());
  EXPECT_EQ(mainThread.create_count, 1);
}

TEST(DeskLinkPrivacyOverlayTest, HideWhenNotVisibleNeverTouchesMainThread) {
  fake_main_thread_t mainThread;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);

  auto start_time = std::chrono::steady_clock::now();
  controller.hide_now();
  controller.schedule_hide();
  auto elapsed = std::chrono::steady_clock::now() - start_time;

  EXPECT_EQ(mainThread.post_count, 0);
  EXPECT_LT(elapsed, SHORT_TIMEOUT);
}

TEST(DeskLinkPrivacyOverlayTest, HideNowDestroysVisibleOverlay) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));

  controller.hide_now();

  EXPECT_FALSE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 1);
}

TEST(DeskLinkPrivacyOverlayTest, ScheduledHideReturnsImmediatelyAndHidesAfterGrace) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));

  controller.schedule_hide();

  EXPECT_TRUE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 0);

  mainThread.run_delayed_tasks();

  EXPECT_FALSE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 1);
}

TEST(DeskLinkPrivacyOverlayTest, ReinitKeepsOverlayWhenNewSessionShowsWithinGrace) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));

  controller.schedule_hide();
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));
  mainThread.run_delayed_tasks();

  EXPECT_TRUE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 0);
  EXPECT_EQ(mainThread.create_count, 1);
}

TEST(DeskLinkPrivacyOverlayTest, StaleScheduledHideDoesNotCancelLaterHide) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));

  controller.schedule_hide();
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));
  controller.schedule_hide();
  mainThread.run_delayed_tasks();

  EXPECT_FALSE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 1);
}

TEST(DeskLinkPrivacyOverlayTest, HideNowStaysQueuedWhenMainThreadIsLate) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));

  mainThread.is_running_inline = false;
  controller.hide_now();
  EXPECT_EQ(mainThread.destroy_count, 0);

  mainThread.run_immediate_tasks();

  EXPECT_EQ(mainThread.destroy_count, 1);
  EXPECT_FALSE(controller.is_visible());
}

namespace {
  /**
   * 每个用例前后恢复会话开关与隐藏处理，避免全局状态影响其他用例。
   */
  class DeskLinkPrivacySessionTest: public testing::Test {
  protected:
    void SetUp() override {
      desklink::privacy::set_hide_handler(nullptr);
      desklink::privacy::set_session_privacy_enabled(false);
    }

    void TearDown() override {
      desklink::privacy::set_hide_handler(nullptr);
      desklink::privacy::set_session_privacy_enabled(false);
    }
  };
}  // namespace

TEST_F(DeskLinkPrivacySessionTest, SessionSwitchIsOffByDefault) {
  EXPECT_FALSE(desklink::privacy::is_session_privacy_enabled());
  EXPECT_FALSE(desklink::privacy::is_privacy_requested(false));
}

TEST_F(DeskLinkPrivacySessionTest, ConfigOrSessionSwitchRequestsPrivacy) {
  EXPECT_TRUE(desklink::privacy::is_privacy_requested(true));

  desklink::privacy::set_session_privacy_enabled(true);
  EXPECT_TRUE(desklink::privacy::is_session_privacy_enabled());
  EXPECT_TRUE(desklink::privacy::is_privacy_requested(false));

  desklink::privacy::set_session_privacy_enabled(false);
  EXPECT_FALSE(desklink::privacy::is_privacy_requested(false));
}

TEST_F(DeskLinkPrivacySessionTest, DisablingSessionSwitchHidesOverlayImmediately) {
  int hide_count = 0;
  desklink::privacy::set_hide_handler([&hide_count]() {
    hide_count++;
  });

  desklink::privacy::set_session_privacy_enabled(true);
  EXPECT_EQ(hide_count, 0);

  desklink::privacy::set_session_privacy_enabled(false);
  EXPECT_EQ(hide_count, 1);
}

TEST_F(DeskLinkPrivacySessionTest, DisablingWithoutRegisteredHandlerDoesNothing) {
  desklink::privacy::set_session_privacy_enabled(true);
  desklink::privacy::set_session_privacy_enabled(false);
  EXPECT_FALSE(desklink::privacy::is_session_privacy_enabled());
}

TEST_F(DeskLinkPrivacySessionTest, DisablingSessionSwitchHidesOverlayShownByController) {
  fake_main_thread_t mainThread;
  mainThread.is_running_inline = true;
  desklink::privacy::overlay_controller_t controller(mainThread.make_hooks(), SHORT_TIMEOUT, LONG_GRACE);
  desklink::privacy::set_hide_handler([&controller]() {
    controller.hide_now();
  });

  desklink::privacy::set_session_privacy_enabled(true);
  ASSERT_TRUE(controller.show(FIRST_DISPLAY_ID));
  ASSERT_TRUE(controller.is_visible());

  desklink::privacy::set_session_privacy_enabled(false);
  EXPECT_FALSE(controller.is_visible());
  EXPECT_EQ(mainThread.destroy_count, 1);
}

TEST(DeskLinkPrivacyRequestTest, ParsesBooleanEnabledField) {
  EXPECT_EQ(desklink::privacy::parse_privacy_mode_request(R"({"enabled":true})"), std::optional<bool>(true));
  EXPECT_EQ(desklink::privacy::parse_privacy_mode_request(R"({"enabled":false})"), std::optional<bool>(false));
}

TEST(DeskLinkPrivacyRequestTest, RejectsMalformedRequests) {
  EXPECT_FALSE(desklink::privacy::parse_privacy_mode_request("not-json").has_value());
  EXPECT_FALSE(desklink::privacy::parse_privacy_mode_request("[]").has_value());
  EXPECT_FALSE(desklink::privacy::parse_privacy_mode_request("{}").has_value());
  EXPECT_FALSE(desklink::privacy::parse_privacy_mode_request(R"({"enabled":1})").has_value());
  EXPECT_FALSE(desklink::privacy::parse_privacy_mode_request(R"({"enabled":"true"})").has_value());
}
