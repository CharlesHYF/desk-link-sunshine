/**
 * 按请求帧率与显示器刷新率计算抓屏最小帧间隔和重复帧等待时长
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#pragma once

// standard includes
#include <chrono>

namespace desklink::pacing {
  /**
   * 请求帧率无效(小于等于 0)时使用的帧率。
   */
  constexpr int DEFAULT_FRAME_RATE = 60;

  /**
   * 计算 ScreenCaptureKit 的最小帧间隔，取目标间隔的 0.9 倍。
   * 请求帧率高于显示器刷新率时按刷新率计算；刷新率小于等于 0 时按请求帧率计算。
   *
   * @param requested_frame_rate 请求帧率，小于等于 0 时按 60 处理。
   * @param display_refresh_rate 显示器刷新率(Hz)，取不到时传 0。
   * @return 最小帧间隔，恒大于 0。
   */
  std::chrono::nanoseconds compute_minimum_frame_interval(int requested_frame_rate, double display_refresh_rate);

  /**
   * 计算等待新帧的超时时长，超时后重复上一帧，等于请求帧率下的一个帧周期。
   *
   * @param requested_frame_rate 请求帧率，小于等于 0 时按 60 处理。
   * @return 等待时长，恒大于 0。
   */
  std::chrono::nanoseconds compute_poll_interval(int requested_frame_rate);
}  // namespace desklink::pacing
