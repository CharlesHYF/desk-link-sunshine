/**
 * 按请求帧率与显示器刷新率计算抓屏最小帧间隔和重复帧等待时长
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

// standard includes
#include <algorithm>
#include <cstdint>

// local includes
#include "src/platform/macos/desklink_frame_pacing.h"

namespace desklink::pacing {
  namespace {
    constexpr double NANOSECONDS_PER_SECOND = 1.0e9;
    constexpr double MINIMUM_INTERVAL_RATIO = 0.9;

    /**
     * 将小于等于 0 的请求帧率替换为默认帧率。
     */
    int normalize_frame_rate(int requested_frame_rate) {
      if (requested_frame_rate <= 0) {
        return DEFAULT_FRAME_RATE;
      }

      return requested_frame_rate;
    }
  }  // namespace

  std::chrono::nanoseconds compute_minimum_frame_interval(int requested_frame_rate, double display_refresh_rate) {
    double effective_frame_rate = normalize_frame_rate(requested_frame_rate);
    if (display_refresh_rate > 0.0 && display_refresh_rate < effective_frame_rate) {
      effective_frame_rate = display_refresh_rate;
    }

    const auto interval_ns = static_cast<std::int64_t>(MINIMUM_INTERVAL_RATIO * NANOSECONDS_PER_SECOND / effective_frame_rate);
    return std::chrono::nanoseconds {std::max<std::int64_t>(interval_ns, 1)};
  }

  std::chrono::nanoseconds compute_poll_interval(int requested_frame_rate) {
    const auto interval_ns = static_cast<std::int64_t>(NANOSECONDS_PER_SECOND / normalize_frame_rate(requested_frame_rate));
    return std::chrono::nanoseconds {std::max<std::int64_t>(interval_ns, 1)};
  }
}  // namespace desklink::pacing
