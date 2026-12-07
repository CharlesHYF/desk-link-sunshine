/**
 * 延迟样本的汇总统计，输出最小值、最大值、均值与 p50、p95，并生成可解析的单行文本
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

// standard includes
#include <algorithm>
#include <cstdio>

// local includes
#include "src/platform/macos/desklink_latency_stats.h"

namespace desklink::latency {
  namespace {
    constexpr double NANOSECONDS_PER_MILLISECOND = 1.0e6;
    constexpr std::size_t P50_PERCENT = 50;
    constexpr std::size_t P95_PERCENT = 95;

    /**
     * 按 nearest-rank 法取百分位，下标为 ceil(percent * count / 100) - 1，用整数运算避免浮点误差。
     *
     * @param sorted_samples 升序样本，不能为空。
     * @param percent 百分位，取值 1 到 100。
     * @return 对应的样本，单位毫秒。
     */
    double get_percentile_ms(const std::vector<std::chrono::nanoseconds> &sorted_samples, std::size_t percent) {
      const std::size_t rank = (percent * sorted_samples.size() + 99) / 100;
      const std::size_t index = rank == 0 ? 0 : rank - 1;

      return static_cast<double>(sorted_samples[index].count()) / NANOSECONDS_PER_MILLISECOND;
    }
  }  // namespace

  void latency_recorder_t::add_sample(std::chrono::nanoseconds sample) {
    if (sample.count() < 0) {
      ++rejected_samples;
      return;
    }

    samples.push_back(sample);
  }

  std::optional<latency_summary_t> latency_recorder_t::build_summary() const {
    if (samples.empty()) {
      return std::nullopt;
    }

    std::vector<std::chrono::nanoseconds> sorted_samples = samples;
    std::sort(sorted_samples.begin(), sorted_samples.end());

    double total_ns = 0.0;
    for (const auto &sample : sorted_samples) {
      total_ns += static_cast<double>(sample.count());
    }

    latency_summary_t summary;
    summary.sample_count = sorted_samples.size();
    summary.min_ms = static_cast<double>(sorted_samples.front().count()) / NANOSECONDS_PER_MILLISECOND;
    summary.max_ms = static_cast<double>(sorted_samples.back().count()) / NANOSECONDS_PER_MILLISECOND;
    summary.mean_ms = total_ns / static_cast<double>(sorted_samples.size()) / NANOSECONDS_PER_MILLISECOND;
    summary.p50_ms = get_percentile_ms(sorted_samples, P50_PERCENT);
    summary.p95_ms = get_percentile_ms(sorted_samples, P95_PERCENT);
    return summary;
  }

  std::size_t latency_recorder_t::rejected_count() const {
    return rejected_samples;
  }

  std::string format_summary_line(const std::string &label, const latency_summary_t &summary) {
    char buffer[256];
    std::snprintf(
      buffer,
      sizeof(buffer),
      "DESKLINK_LATENCY label=%s samples=%zu min_ms=%.2f max_ms=%.2f mean_ms=%.2f p50_ms=%.2f p95_ms=%.2f",
      label.c_str(),
      summary.sample_count,
      summary.min_ms,
      summary.max_ms,
      summary.mean_ms,
      summary.p50_ms,
      summary.p95_ms
    );
    return std::string(buffer);
  }
}  // namespace desklink::latency
