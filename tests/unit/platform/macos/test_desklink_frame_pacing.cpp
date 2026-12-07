/**
 * 抓屏最小帧间隔与重复帧等待时长计算函数的单元测试
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#ifdef __APPLE__
  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <chrono>

  // local includes
  #include "src/platform/macos/desklink_frame_pacing.h"

namespace {
  using desklink::pacing::compute_minimum_frame_interval;
  using desklink::pacing::compute_poll_interval;

  constexpr std::chrono::nanoseconds MINIMUM_INTERVAL_60 {15'000'000};
  constexpr std::chrono::nanoseconds MINIMUM_INTERVAL_120 {7'500'000};
  constexpr std::chrono::nanoseconds POLL_INTERVAL_60 {16'666'666};
  constexpr std::chrono::nanoseconds POLL_INTERVAL_120 {8'333'333};
}  // namespace

TEST(DeskLinkFramePacing, Request60At60HzUsesRequestedRate) {
  EXPECT_EQ(compute_minimum_frame_interval(60, 60.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_poll_interval(60), POLL_INTERVAL_60);
}

TEST(DeskLinkFramePacing, Request120At60HzIsCappedToRefreshRate) {
  EXPECT_EQ(compute_minimum_frame_interval(120, 60.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_poll_interval(120), POLL_INTERVAL_120);
}

TEST(DeskLinkFramePacing, Request60At120HzUsesRequestedRate) {
  EXPECT_EQ(compute_minimum_frame_interval(60, 120.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_minimum_frame_interval(120, 120.0), MINIMUM_INTERVAL_120);
}

TEST(DeskLinkFramePacing, ZeroRefreshRateFallsBackToRequestedRate) {
  EXPECT_EQ(compute_minimum_frame_interval(120, 0.0), MINIMUM_INTERVAL_120);
  EXPECT_EQ(compute_minimum_frame_interval(60, -1.0), MINIMUM_INTERVAL_60);
}

TEST(DeskLinkFramePacing, ZeroRequestedRateIsTreatedAs60) {
  EXPECT_EQ(compute_minimum_frame_interval(0, 0.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_minimum_frame_interval(0, 120.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_poll_interval(0), POLL_INTERVAL_60);
}

TEST(DeskLinkFramePacing, NegativeRequestedRateIsTreatedAs60) {
  EXPECT_EQ(compute_minimum_frame_interval(-30, 0.0), MINIMUM_INTERVAL_60);
  EXPECT_EQ(compute_poll_interval(-30), POLL_INTERVAL_60);
}

TEST(DeskLinkFramePacing, ExtremeRatesStillReturnPositiveIntervals) {
  EXPECT_GT(compute_minimum_frame_interval(2'000'000'000, 0.0).count(), 0);
  EXPECT_GT(compute_poll_interval(2'000'000'000).count(), 0);
}
#endif
