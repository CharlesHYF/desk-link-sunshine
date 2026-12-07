/**
 * 验证硬件编码判定函数、日志行组装，以及真实 VideoToolbox 会话的硬件与低延迟属性
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

#ifdef __APPLE__
  // test includes
  #include "../../../tests_common.h"

  // standard includes
  #include <optional>
  #include <string>

  // local includes
  #include "src/platform/macos/desklink_vt_session.h"
  #include "src/platform/macos/vt_encoder.h"
  #include "src/video.h"
  #include "src/video_colorspace.h"

namespace {
  using desklink::vt::bool_read_t;
  using desklink::vt::int_read_t;
  using desklink::vt::low_latency_report_t;

  constexpr int SESSION_WIDTH = 1280;
  constexpr int SESSION_HEIGHT = 720;
  constexpr int SESSION_FPS = 60;
  constexpr int SESSION_BITRATE_KBPS = 20000;
  constexpr std::int32_t FAKE_READ_FAILURE_STATUS = -12902;

  /**
   * 组装不依赖屏幕录制的客户端视频配置。
   *
   * @param video_format 0 为 H.264，1 为 HEVC。
   * @return 视频配置。
   */
  video::config_t build_session_config(int video_format) {
    video::config_t config {};
    config.width = SESSION_WIDTH;
    config.height = SESSION_HEIGHT;
    config.framerate = SESSION_FPS;
    config.framerateX100 = SESSION_FPS * 100;
    config.bitrate = SESSION_BITRATE_KBPS;
    config.slicesPerFrame = 1;
    config.numRefFrames = 1;
    config.encoderCscMode = 0;
    config.videoFormat = video_format;
    config.dynamicRange = 0;
    config.chromaSamplingType = 0;
    config.enableIntraRefresh = 0;
    return config;
  }

  /**
   * 创建真实编码会话并检查读回的硬件与低延迟属性，无法创建硬件会话时跳过。
   *
   * @param video_format 0 为 H.264，1 为 HEVC。
   * @param codec_name 期望的编码名称。
   */
  void expect_hardware_low_latency_session(int video_format, const std::string &codec_name) {
    const auto config = build_session_config(video_format);
    const auto colorspace = video::colorspace_from_client_config(config, false);
    auto encode_device = platf::vt::make_encode_device(
      platf::pix_fmt_e::nv12,
      [](int, int) {},
      [](int) {}
    );
    ASSERT_TRUE(encode_device);

    desklink::vt::reset_last_session_report();
    const bool is_initialized = encode_device->init_encoder(config, colorspace);
    if (!is_initialized && !desklink::vt::get_last_session_report().has_value()) {
      GTEST_SKIP() << "无法创建 " << codec_name << " 硬件编码会话，可能运行在虚拟机或不支持该格式的机型上";
    }
    ASSERT_TRUE(is_initialized) << codec_name << " 会话已创建但硬件核验未通过";

    const auto report = desklink::vt::get_last_session_report();
    ASSERT_TRUE(report.has_value());
    EXPECT_EQ(report->codec, codec_name);
    EXPECT_TRUE(desklink::vt::verify_hardware_session(report->hardware, true));
    if (report->hardware.value.has_value()) {
      EXPECT_EQ(report->hardware.value, std::optional<bool> {true});
    } else {
      // 低延迟码控会话不支持该属性，硬件编码由创建时的 RequireHardwareAcceleratedVideoEncoder 保证
      EXPECT_EQ(report->hardware.status, kVTPropertyNotSupportedErr);
      EXPECT_TRUE(report->low_latency.is_low_latency_rate_control);
    }
    EXPECT_EQ(report->low_latency.real_time.value, std::optional<bool> {true});
    EXPECT_EQ(report->low_latency.allow_frame_reordering.value, std::optional<bool> {false});
  }
}  // namespace

TEST(DeskLinkVtSession, VerifyHardwareEncoderAcceptsTrue) {
  bool_read_t read;
  read.status = 0;
  read.value = true;
  EXPECT_TRUE(desklink::vt::verify_hardware_encoder(read));
}

TEST(DeskLinkVtSession, VerifyHardwareEncoderRejectsFalse) {
  bool_read_t read;
  read.status = 0;
  read.value = false;
  EXPECT_FALSE(desklink::vt::verify_hardware_encoder(read));
}

TEST(DeskLinkVtSession, VerifyHardwareEncoderRejectsReadFailure) {
  bool_read_t failed_status;
  failed_status.status = FAKE_READ_FAILURE_STATUS;
  EXPECT_FALSE(desklink::vt::verify_hardware_encoder(failed_status));

  bool_read_t failed_with_value;
  failed_with_value.status = FAKE_READ_FAILURE_STATUS;
  failed_with_value.value = true;
  EXPECT_FALSE(desklink::vt::verify_hardware_encoder(failed_with_value));

  bool_read_t missing_value;
  EXPECT_FALSE(desklink::vt::verify_hardware_encoder(missing_value));
}

TEST(DeskLinkVtSession, VerifyHardwareSessionHandlesUnsupportedProperty) {
  bool_read_t unsupported;
  unsupported.status = kVTPropertyNotSupportedErr;
  EXPECT_TRUE(desklink::vt::verify_hardware_session(unsupported, true));
  EXPECT_FALSE(desklink::vt::verify_hardware_session(unsupported, false));

  bool_read_t other_failure;
  other_failure.status = FAKE_READ_FAILURE_STATUS + 1;
  EXPECT_FALSE(desklink::vt::verify_hardware_session(other_failure, true));

  bool_read_t false_value;
  false_value.value = false;
  EXPECT_FALSE(desklink::vt::verify_hardware_session(false_value, true));

  bool_read_t true_value;
  true_value.value = true;
  EXPECT_TRUE(desklink::vt::verify_hardware_session(true_value, false));
}

TEST(DeskLinkVtSession, BuildHardwareLogLine) {
  bool_read_t available;
  available.value = true;
  EXPECT_EQ(desklink::vt::build_hardware_log_line("h264", available), "DESKLINK_HW_ENCODER codec=h264");

  bool_read_t unavailable;
  unavailable.status = FAKE_READ_FAILURE_STATUS;
  EXPECT_EQ(desklink::vt::build_hardware_log_line("hevc", unavailable), "DESKLINK_HW_ENCODER_UNAVAILABLE codec=hevc status=-12902");

  bool_read_t unsupported;
  unsupported.status = kVTPropertyNotSupportedErr;
  EXPECT_EQ(desklink::vt::build_hardware_log_line("hevc", unsupported, true), "DESKLINK_HW_ENCODER codec=hevc verified_by=require_spec");
}

TEST(DeskLinkVtSession, BuildLowLatencyLogLine) {
  low_latency_report_t report;
  report.real_time.value = true;
  report.allow_frame_reordering.value = false;
  report.max_frame_delay_count.value = 0;
  report.is_low_latency_rate_control = true;
  EXPECT_EQ(desklink::vt::build_low_latency_log_line("h264", report), "DESKLINK_VT_SESSION codec=h264 realtime=true reorder=false max_frame_delay=0 low_latency_rc=true");

  low_latency_report_t unreadable;
  EXPECT_EQ(desklink::vt::build_low_latency_log_line("hevc", unreadable), "DESKLINK_VT_SESSION codec=hevc realtime=unknown reorder=unknown max_frame_delay=unknown low_latency_rc=false");
}

TEST(DeskLinkVtSession, GetCodecName) {
  EXPECT_EQ(desklink::vt::get_codec_name(kCMVideoCodecType_H264), "h264");
  EXPECT_EQ(desklink::vt::get_codec_name(kCMVideoCodecType_HEVC), "hevc");
}

TEST(DeskLinkVtSession, RealH264SessionIsHardwareLowLatency) {
  expect_hardware_low_latency_session(0, "h264");
}

TEST(DeskLinkVtSession, RealHevcSessionIsHardwareLowLatency) {
  expect_hardware_low_latency_session(1, "hevc");
}
#endif
