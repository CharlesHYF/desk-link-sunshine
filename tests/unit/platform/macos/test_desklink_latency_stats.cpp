/**
 * 延迟样本统计与单行汇总文本格式的单元测试
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#ifdef __APPLE__
  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <chrono>
  #include <string>

  // local includes
  #include "src/platform/macos/desklink_latency_stats.h"

namespace {
  using desklink::latency::format_summary_line;
  using desklink::latency::latency_recorder_t;
  using desklink::latency::latency_summary_t;

  constexpr double MILLISECOND_TOLERANCE = 1.0e-9;
}  // namespace

TEST(DeskLinkLatencyStats, EmptyRecorderReturnsNullopt) {
  latency_recorder_t recorder;

  EXPECT_FALSE(recorder.build_summary().has_value());
  EXPECT_EQ(recorder.rejected_count(), 0U);
}

TEST(DeskLinkLatencyStats, SingleSampleGivesSameP50AndP95) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::microseconds(12500));

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_EQ(summary->sample_count, 1U);
  EXPECT_NEAR(summary->p50_ms, 12.5, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 12.5, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->min_ms, 12.5, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->max_ms, 12.5, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, OneToHundredMillisecondsUsesNearestRank) {
  latency_recorder_t recorder;

  // 倒序写入，确认汇总前会排序
  for (int milliseconds = 100; milliseconds >= 1; --milliseconds) {
    recorder.add_sample(std::chrono::milliseconds(milliseconds));
  }

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_EQ(summary->sample_count, 100U);
  EXPECT_NEAR(summary->p50_ms, 50.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 95.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->min_ms, 1.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->max_ms, 100.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->mean_ms, 50.5, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, NegativeSamplesAreRejectedAndCounted) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::milliseconds(-1));
  recorder.add_sample(std::chrono::milliseconds(4));
  recorder.add_sample(std::chrono::nanoseconds(-5));

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_EQ(summary->sample_count, 1U);
  EXPECT_EQ(recorder.rejected_count(), 2U);
  EXPECT_NEAR(summary->p50_ms, 4.0, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, OnlyNegativeSamplesReturnNullopt) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::milliseconds(-3));

  EXPECT_FALSE(recorder.build_summary().has_value());
  EXPECT_EQ(recorder.rejected_count(), 1U);
}

TEST(DeskLinkLatencyStats, ZeroSampleIsAccepted) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::nanoseconds(0));

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_EQ(summary->sample_count, 1U);
  EXPECT_EQ(recorder.rejected_count(), 0U);
}

TEST(DeskLinkLatencyStats, TwoSamplesPickLowerForP50AndUpperForP95) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::milliseconds(9));
  recorder.add_sample(std::chrono::milliseconds(3));

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_NEAR(summary->p50_ms, 3.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 9.0, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, P95RankIsExactWhenCountIsMultipleOfTwenty) {
  latency_recorder_t recorder;

  for (int milliseconds = 1; milliseconds <= 20; ++milliseconds) {
    recorder.add_sample(std::chrono::milliseconds(milliseconds));
  }

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_NEAR(summary->p50_ms, 10.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 19.0, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, P95RankRoundsUpWhenCountIsNotMultipleOfTwenty) {
  latency_recorder_t recorder;

  for (int milliseconds = 1; milliseconds <= 21; ++milliseconds) {
    recorder.add_sample(std::chrono::milliseconds(milliseconds));
  }

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_NEAR(summary->p50_ms, 11.0, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 20.0, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, RepeatedValuesKeepPercentilesEqual) {
  latency_recorder_t recorder;

  for (int sample_index = 0; sample_index < 50; ++sample_index) {
    recorder.add_sample(std::chrono::microseconds(7250));
  }

  const auto summary = recorder.build_summary();
  ASSERT_TRUE(summary.has_value());
  EXPECT_EQ(summary->sample_count, 50U);
  EXPECT_NEAR(summary->p50_ms, 7.25, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->p95_ms, 7.25, MILLISECOND_TOLERANCE);
  EXPECT_NEAR(summary->mean_ms, 7.25, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, BuildSummaryDoesNotConsumeSamples) {
  latency_recorder_t recorder;
  recorder.add_sample(std::chrono::milliseconds(5));

  const auto first_summary = recorder.build_summary();
  recorder.add_sample(std::chrono::milliseconds(15));
  const auto second_summary = recorder.build_summary();

  ASSERT_TRUE(first_summary.has_value());
  ASSERT_TRUE(second_summary.has_value());
  EXPECT_EQ(first_summary->sample_count, 1U);
  EXPECT_EQ(second_summary->sample_count, 2U);
  EXPECT_NEAR(second_summary->mean_ms, 10.0, MILLISECOND_TOLERANCE);
}

TEST(DeskLinkLatencyStats, FormatSummaryLineKeepsTwoDecimals) {
  latency_summary_t summary;
  summary.sample_count = 3;
  summary.min_ms = 1.0;
  summary.max_ms = 12.345;
  summary.mean_ms = 5.0 / 3.0;
  summary.p50_ms = 2.5;
  summary.p95_ms = 12.0;

  const std::string line = format_summary_line("capture_to_encoded", summary);

  EXPECT_EQ(
    line,
    "DESKLINK_LATENCY label=capture_to_encoded samples=3 min_ms=1.00 max_ms=12.35 mean_ms=1.67 p50_ms=2.50 p95_ms=12.00"
  );
  EXPECT_EQ(line.find('\n'), std::string::npos);
}
#endif
