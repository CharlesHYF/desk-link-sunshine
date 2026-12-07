/**
 * 延迟样本的汇总统计，输出最小值、最大值、均值与 p50、p95，并生成可解析的单行文本
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#pragma once

// standard includes
#include <chrono>
#include <cstddef>
#include <optional>
#include <string>
#include <vector>

namespace desklink::latency {
  /**
   * 一组延迟样本的汇总结果，时间单位为毫秒。
   */
  struct latency_summary_t {
    std::size_t sample_count = 0;  ///< 有效样本数。
    double min_ms = 0.0;  ///< 最小值。
    double max_ms = 0.0;  ///< 最大值。
    double mean_ms = 0.0;  ///< 算术平均值。
    double p50_ms = 0.0;  ///< 中位数，nearest-rank 法。
    double p95_ms = 0.0;  ///< 第 95 百分位，nearest-rank 法。
  };

  /**
   * 收集延迟样本并计算汇总结果。
   */
  class latency_recorder_t {
  public:
    /**
     * 记录一个样本；负值样本拒收并计入 rejected_count。
     *
     * @param sample 延迟样本。
     */
    void add_sample(std::chrono::nanoseconds sample);

    /**
     * 汇总已收集的样本。
     *
     * @return 汇总结果；没有有效样本时返回 std::nullopt。
     */
    std::optional<latency_summary_t> build_summary() const;

    /**
     * 获取被拒收的负值样本数。
     *
     * @return 拒收样本数。
     */
    std::size_t rejected_count() const;

  private:
    std::vector<std::chrono::nanoseconds> samples;
    std::size_t rejected_samples = 0;
  };

  /**
   * 组装单行汇总文本，格式为 `DESKLINK_LATENCY label=<标签> samples=<n> min_ms=<x.xx> ...`。
   *
   * @param label 分布名称，不含空白字符。
   * @param summary 汇总结果。
   * @return 单行文本，不含换行。
   */
  std::string format_summary_line(const std::string &label, const latency_summary_t &summary);
}  // namespace desklink::latency
