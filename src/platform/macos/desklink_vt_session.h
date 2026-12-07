/**
 * 核验 VideoToolbox 压缩会话是否为硬件编码，并读取实时与低延迟相关属性生成日志行
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#pragma once

// standard includes
#include <cstdint>
#include <optional>
#include <string>
#include <string_view>

// platform includes
#include <CoreMedia/CoreMedia.h>
#include <VideoToolbox/VideoToolbox.h>

namespace desklink::vt {
  /**
   * 一次布尔属性读取的结果。
   */
  struct bool_read_t {
    std::int32_t status = 0;  ///< VTSessionCopyProperty 返回的 OSStatus，0 表示读取成功。
    std::optional<bool> value;  ///< 读取成功且类型正确时的属性值。
  };

  /**
   * 一次整数属性读取的结果。
   */
  struct int_read_t {
    std::int32_t status = 0;  ///< VTSessionCopyProperty 返回的 OSStatus，0 表示读取成功。
    std::optional<int> value;  ///< 读取成功且类型正确时的属性值。
  };

  /**
   * 低延迟相关属性的读取报告。
   */
  struct low_latency_report_t {
    bool_read_t real_time;  ///< RealTime 属性。
    bool_read_t allow_frame_reordering;  ///< AllowFrameReordering 属性。
    int_read_t max_frame_delay_count;  ///< MaxFrameDelayCount 属性。
    bool is_low_latency_rate_control = false;  ///< 会话是否以低延迟码控创建。
  };

  /**
   * 会话创建后的完整核验报告。
   */
  struct session_report_t {
    std::string codec;  ///< 编码名称，h264 或 hevc。
    bool_read_t hardware;  ///< UsingHardwareAcceleratedVideoEncoder 属性。
    low_latency_report_t low_latency;  ///< 低延迟相关属性。
  };

  /**
   * 判定硬件编码器是否可用，读取失败、类型错误或值为 false 都按不可用处理。
   *
   * @param hardware_read UsingHardwareAcceleratedVideoEncoder 的读取结果。
   * @return 值为 true 且读取成功时返回 true。
   */
  bool verify_hardware_encoder(const bool_read_t &hardware_read);

  /**
   * 判定会话是否为硬件编码：属性读取为 true 即可用；低延迟码控会话不支持该属性(-12900)，创建时已要求硬件编码则按可用处理。
   *
   * @param hardware_read UsingHardwareAcceleratedVideoEncoder 的读取结果。
   * @param is_hardware_required 会话创建时是否设置了 RequireHardwareAcceleratedVideoEncoder。
   * @return 硬件编码可用时返回 true。
   */
  bool verify_hardware_session(const bool_read_t &hardware_read, bool is_hardware_required);

  /**
   * 把 CoreMedia 编码类型转换为日志里的编码名称。
   *
   * @param codec CoreMedia 编码类型。
   * @return hevc 或 h264。
   */
  std::string_view get_codec_name(CMVideoCodecType codec);

  /**
   * 组装硬件编码核验日志行，可用与不可用使用不同的固定关键字。
   *
   * @param codec 编码名称。
   * @param hardware_read UsingHardwareAcceleratedVideoEncoder 的读取结果。
   * @param is_hardware_required 会话创建时是否设置了 RequireHardwareAcceleratedVideoEncoder。
   * @return 可用时 DESKLINK_HW_ENCODER codec=...，不可用时 DESKLINK_HW_ENCODER_UNAVAILABLE codec=... status=...。
   */
  std::string build_hardware_log_line(std::string_view codec, const bool_read_t &hardware_read, bool is_hardware_required = false);

  /**
   * 读取会话的 RealTime、AllowFrameReordering 与 MaxFrameDelayCount。
   *
   * @param session 已创建的压缩会话。
   * @param is_low_latency_rate_control 会话是否以低延迟码控创建。
   * @return 低延迟相关属性报告。
   */
  low_latency_report_t build_low_latency_report(VTSessionRef session, bool is_low_latency_rate_control);

  /**
   * 组装 DESKLINK_VT_SESSION 日志行，读取失败的属性写 unknown。
   *
   * @param codec 编码名称。
   * @param report 低延迟相关属性报告。
   * @return 单行日志文本。
   */
  std::string build_low_latency_log_line(std::string_view codec, const low_latency_report_t &report);

  /**
   * 核验会话硬件编码并输出日志，同时保存本次报告供测试读取。
   *
   * @param session 已创建的压缩会话。
   * @param codec CoreMedia 编码类型。
   * @param is_low_latency_rate_control 会话是否以低延迟码控创建。
   * @return 硬件编码可用时返回 true。
   */
  bool verify_session(VTSessionRef session, CMVideoCodecType codec, bool is_low_latency_rate_control);

  /**
   * 获取最近一次 verify_session 保存的报告。
   *
   * @return 最近一次报告，尚未核验过时返回空。
   */
  std::optional<session_report_t> get_last_session_report();

  /**
   * 清空最近一次保存的报告，测试用来区分会话未创建与核验未通过。
   */
  void reset_last_session_report();
}  // namespace desklink::vt
