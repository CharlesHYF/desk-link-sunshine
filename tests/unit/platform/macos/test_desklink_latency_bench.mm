/**
 * 本机基准用例：经真实抓屏与 VideoToolbox 编码路径测量抓屏到编码完成的耗时分布
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#ifdef __APPLE__
  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <chrono>
  #include <cstdint>
  #include <cstdio>
  #include <cstdlib>
  #include <fstream>
  #include <memory>
  #include <optional>
  #include <string>

  // local includes
  #include "src/platform/common.h"
  #include "src/platform/macos/desklink_latency_stats.h"
  #include "src/platform/macos/misc.h"
  #include "src/video.h"
  #include "src/video_colorspace.h"

namespace {
  using desklink::latency::format_summary_line;
  using desklink::latency::latency_recorder_t;

  constexpr const char *ENV_ENABLE = "DESKLINK_LATENCY_BENCH";
  constexpr const char *ENV_SECONDS = "DESKLINK_LATENCY_SECONDS";
  constexpr const char *ENV_CODEC = "DESKLINK_LATENCY_CODEC";
  constexpr const char *ENV_WIDTH = "DESKLINK_LATENCY_WIDTH";
  constexpr const char *ENV_HEIGHT = "DESKLINK_LATENCY_HEIGHT";
  constexpr const char *ENV_FPS = "DESKLINK_LATENCY_FPS";
  constexpr const char *ENV_OUTPUT = "DESKLINK_LATENCY_OUTPUT";

  constexpr int DEFAULT_SECONDS = 180;
  constexpr int DEFAULT_WIDTH = 1920;
  constexpr int DEFAULT_HEIGHT = 1080;
  constexpr int DEFAULT_FPS = 60;
  constexpr int BITRATE_KBPS = 20000;
  constexpr int MAX_SECONDS = 3600;
  constexpr int MAX_DIMENSION = 7680;
  constexpr int MAX_FPS = 240;

  /**
   * 基准参数，来自环境变量。
   */
  struct bench_params_t {
    int seconds = DEFAULT_SECONDS;
    std::string codec = "h264";
    int width = DEFAULT_WIDTH;
    int height = DEFAULT_HEIGHT;
    int fps = DEFAULT_FPS;
  };

  /**
   * 读取整数环境变量，未设置时保留默认值，非法值写入失败原因。
   *
   * @param name 环境变量名。
   * @param min_value 允许的最小值。
   * @param max_value 允许的最大值。
   * @param value 默认值，读取成功时被覆盖。
   * @param error 失败原因。
   * @return 读取成功或未设置返回 true，非法值返回 false。
   */
  bool parse_int_env(const char *name, int min_value, int max_value, int &value, std::string &error) {
    const char *raw = std::getenv(name);
    if (raw == nullptr || raw[0] == '\0') {
      return true;
    }

    char *end = nullptr;
    const long parsed = std::strtol(raw, &end, 10);
    if (end == raw || *end != '\0' || parsed < min_value || parsed > max_value) {
      error = std::string(name) + "=" + raw + " 不合法，应为 " + std::to_string(min_value) + " 到 " + std::to_string(max_value) + " 的整数";
      return false;
    }

    value = static_cast<int>(parsed);
    return true;
  }

  /**
   * 解析全部基准参数。
   *
   * @param params 输出参数。
   * @param error 失败原因。
   * @return 全部合法返回 true。
   */
  bool parse_params(bench_params_t &params, std::string &error) {
    if (!parse_int_env(ENV_SECONDS, 1, MAX_SECONDS, params.seconds, error) ||
        !parse_int_env(ENV_WIDTH, 16, MAX_DIMENSION, params.width, error) ||
        !parse_int_env(ENV_HEIGHT, 16, MAX_DIMENSION, params.height, error) ||
        !parse_int_env(ENV_FPS, 1, MAX_FPS, params.fps, error)) {
      return false;
    }

    const char *codec = std::getenv(ENV_CODEC);
    if (codec != nullptr && codec[0] != '\0') {
      params.codec = codec;
    }

    if (params.codec != "h264" && params.codec != "hevc") {
      error = std::string(ENV_CODEC) + "=" + params.codec + " 不合法，应为 h264 或 hevc";
      return false;
    }

    return true;
  }

  /**
   * 输出一行结果到标准输出；设置了 DESKLINK_LATENCY_OUTPUT 时同时追加到该文件，供脚本稳定读取。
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
   * 组装与串流会话一致的客户端视频配置。
   *
   * @param params 基准参数。
   * @return 视频配置。
   */
  video::config_t build_video_config(const bench_params_t &params) {
    video::config_t config {};
    config.width = params.width;
    config.height = params.height;
    config.framerate = params.fps;
    config.framerateX100 = params.fps * 100;
    config.bitrate = BITRATE_KBPS;
    config.slicesPerFrame = 1;
    config.numRefFrames = 1;
    config.encoderCscMode = 0;
    config.videoFormat = params.codec == "hevc" ? 1 : 0;
    config.dynamicRange = 0;
    config.chromaSamplingType = 0;
    config.enableIntraRefresh = 0;
    return config;
  }
}  // namespace

TEST(DeskLinkLatencyBench, CaptureToEncoded) {
  /**
   * 跳过用例前把原因打印到标准输出，便于脚本日志里看到跳过原因。
   */
  std::string skip_reason;
  auto report_skip_reason = [](const std::string &reason) {
    emit_line("DESKLINK_LATENCY_SKIP reason=" + reason);
  };

  const char *enable = std::getenv(ENV_ENABLE);
  if (enable == nullptr || std::string(enable) != "1") {
    GTEST_SKIP() << "未设置 DESKLINK_LATENCY_BENCH=1，跳过本机延迟基准";
  }

  bench_params_t params;
  std::string error;
  if (!parse_params(params, error)) {
    FAIL() << error;
  }

  // platf::init 会检查屏幕录制权限并设置 is_screen_capture_allowed 的结果
  auto platform_deinit = platf::init();
  if (!platform_deinit || !platf::is_screen_capture_allowed()) {
    skip_reason = "缺少屏幕录制权限，无法测量抓屏延迟";
    report_skip_reason(skip_reason);
    GTEST_SKIP() << skip_reason;
  }

  const auto config = build_video_config(params);
  auto display = platf::display(platf::mem_type_e::videotoolbox, "", config);
  if (!display) {
    skip_reason = "无法创建 VideoToolbox 抓屏显示器";
    report_skip_reason(skip_reason);
    GTEST_SKIP() << skip_reason;
  }

  auto image = display->alloc_img();
  if (!image || display->dummy_img(image.get())) {
    skip_reason = "无法分配抓屏图像，通常是屏幕录制权限缺失";
    report_skip_reason(skip_reason);
    GTEST_SKIP() << skip_reason;
  }

  const auto colorspace = video::colorspace_from_client_config(config, false);
  auto encode_device = display->make_vt_encode_device(platf::pix_fmt_e::nv12);
  if (!encode_device) {
    skip_reason = "无法创建 VideoToolbox 编码设备";
    report_skip_reason(skip_reason);
    GTEST_SKIP() << skip_reason;
  }

  encode_device->colorspace = colorspace;
  if (!encode_device->init_encoder(config, colorspace)) {
    skip_reason = "无法创建硬件编码会话，编码格式 " + params.codec;
    report_skip_reason(skip_reason);
    GTEST_SKIP() << skip_reason;
  }

  latency_recorder_t capture_to_encoded;
  latency_recorder_t frame_interval;
  std::optional<std::chrono::steady_clock::time_point> previous_timestamp;
  std::uint64_t frame_index = 0;
  std::uint64_t duplicate_frame_count = 0;
  std::uint64_t encode_failure_count = 0;
  bool is_first_frame = true;

  const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(params.seconds);

  auto push_captured_image = [&](std::shared_ptr<platf::img_t> &&captured_image, bool is_frame_captured) {
    if (std::chrono::steady_clock::now() >= deadline) {
      return false;
    }

    if (!is_frame_captured) {
      ++duplicate_frame_count;
      return true;
    }

    if (encode_device->convert(*captured_image)) {
      ++encode_failure_count;
      return true;
    }

    const auto encoded_frame = encode_device->encode_frame(frame_index++, is_first_frame);
    const auto encoded_at = std::chrono::steady_clock::now();
    is_first_frame = false;
    if (encoded_frame.data.empty()) {
      ++encode_failure_count;
      return true;
    }

    if (captured_image->frame_timestamp) {
      capture_to_encoded.add_sample(encoded_at - *captured_image->frame_timestamp);

      if (previous_timestamp) {
        frame_interval.add_sample(*captured_image->frame_timestamp - *previous_timestamp);
      }

      previous_timestamp = captured_image->frame_timestamp;
    }

    return true;
  };

  auto pull_free_image = [&image](std::shared_ptr<platf::img_t> &image_out) {
    image_out = image;
    image_out->frame_timestamp.reset();
    return true;
  };

  bool is_cursor_visible = false;
  const auto status = display->capture(push_captured_image, pull_free_image, &is_cursor_visible);
  ASSERT_EQ(status, platf::capture_e::ok) << "抓屏循环异常结束";

  const auto latency_summary = capture_to_encoded.build_summary();
  const auto interval_summary = frame_interval.build_summary();
  ASSERT_TRUE(latency_summary.has_value()) << "没有取得任何有效样本，请确认屏幕有内容变化";

  char meta_line[256];
  std::snprintf(
    meta_line,
    sizeof(meta_line),
    "DESKLINK_LATENCY_META codec=%s width=%d height=%d fps=%d seconds=%d frames=%llu duplicate_frames=%llu encode_failures=%llu rejected_samples=%zu",
    params.codec.c_str(),
    params.width,
    params.height,
    params.fps,
    params.seconds,
    static_cast<unsigned long long>(frame_index),
    static_cast<unsigned long long>(duplicate_frame_count),
    static_cast<unsigned long long>(encode_failure_count),
    capture_to_encoded.rejected_count() + frame_interval.rejected_count()
  );
  emit_line(meta_line);
  emit_line(format_summary_line("capture_to_encoded", *latency_summary));
  if (interval_summary) {
    emit_line(format_summary_line("frame_interval", *interval_summary));
  }
}
#endif
