/**
 * 核验 VideoToolbox 压缩会话是否为硬件编码，并读取实时与低延迟相关属性生成日志行
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#include "desklink_vt_session.h"

// standard includes
#include <mutex>
#include <utility>

// local includes
#include "src/logging.h"

namespace desklink::vt {
  namespace {
    using namespace std::literals;

    std::mutex last_report_mutex;
    std::optional<session_report_t> last_report;

    /**
     * 读取会话属性，失败时返回空指针，调用方负责释放返回值。
     */
    CFTypeRef copy_property(VTSessionRef session, CFStringRef key, std::int32_t &status) {
      CFTypeRef value = nullptr;
      status = VTSessionCopyProperty(session, key, kCFAllocatorDefault, &value);
      if (status != noErr) {
        return nullptr;
      }
      return value;
    }

    bool_read_t read_bool_property(VTSessionRef session, CFStringRef key) {
      bool_read_t result;
      CFTypeRef value = copy_property(session, key, result.status);
      if (value == nullptr) {
        return result;
      }
      if (CFGetTypeID(value) == CFBooleanGetTypeID()) {
        result.value = CFBooleanGetValue(static_cast<CFBooleanRef>(value));
      }
      CFRelease(value);
      return result;
    }

    int_read_t read_int_property(VTSessionRef session, CFStringRef key) {
      int_read_t result;
      CFTypeRef value = copy_property(session, key, result.status);
      if (value == nullptr) {
        return result;
      }
      int number = 0;
      if (CFGetTypeID(value) == CFNumberGetTypeID() && CFNumberGetValue(static_cast<CFNumberRef>(value), kCFNumberIntType, &number)) {
        result.value = number;
      }
      CFRelease(value);
      return result;
    }

    std::string format_bool(const bool_read_t &read) {
      if (!read.value) {
        return "unknown";
      }
      return *read.value ? "true" : "false";
    }
  }  // namespace

  bool verify_hardware_encoder(const bool_read_t &hardware_read) {
    return hardware_read.status == 0 && hardware_read.value.value_or(false);
  }

  bool verify_hardware_session(const bool_read_t &hardware_read, bool is_hardware_required) {
    if (verify_hardware_encoder(hardware_read)) {
      return true;
    }
    return is_hardware_required && hardware_read.status == kVTPropertyNotSupportedErr && !hardware_read.value.has_value();
  }

  std::string_view get_codec_name(CMVideoCodecType codec) {
    return codec == kCMVideoCodecType_HEVC ? "hevc"sv : "h264"sv;
  }

  std::string build_hardware_log_line(std::string_view codec, const bool_read_t &hardware_read, bool is_hardware_required) {
    std::string line;
    if (verify_hardware_session(hardware_read, is_hardware_required)) {
      line = "DESKLINK_HW_ENCODER codec="s;
      line += codec;
      if (!verify_hardware_encoder(hardware_read)) {
        line += " verified_by=require_spec"s;
      }
      return line;
    }
    line = "DESKLINK_HW_ENCODER_UNAVAILABLE codec="s;
    line += codec;
    line += " status="s + std::to_string(hardware_read.status);
    return line;
  }

  low_latency_report_t build_low_latency_report(VTSessionRef session, bool is_low_latency_rate_control) {
    low_latency_report_t report;
    report.real_time = read_bool_property(session, kVTCompressionPropertyKey_RealTime);
    report.allow_frame_reordering = read_bool_property(session, kVTCompressionPropertyKey_AllowFrameReordering);
    report.max_frame_delay_count = read_int_property(session, kVTCompressionPropertyKey_MaxFrameDelayCount);
    report.is_low_latency_rate_control = is_low_latency_rate_control;
    return report;
  }

  std::string build_low_latency_log_line(std::string_view codec, const low_latency_report_t &report) {
    std::string line = "DESKLINK_VT_SESSION codec="s;
    line += codec;
    line += " realtime="s + format_bool(report.real_time);
    line += " reorder="s + format_bool(report.allow_frame_reordering);
    line += " max_frame_delay="s;
    line += report.max_frame_delay_count.value ? std::to_string(*report.max_frame_delay_count.value) : "unknown"s;
    line += " low_latency_rc="s;
    line += report.is_low_latency_rate_control ? "true"s : "false"s;
    return line;
  }

  bool verify_session(VTSessionRef session, CMVideoCodecType codec, bool is_low_latency_rate_control) {
    session_report_t report;
    report.codec = std::string {get_codec_name(codec)};
    report.hardware = read_bool_property(session, kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder);
    report.low_latency = build_low_latency_report(session, is_low_latency_rate_control);

    // create_session 总是设置 RequireHardwareAcceleratedVideoEncoder
    const bool is_hardware = verify_hardware_session(report.hardware, true);
    const auto hardware_line = build_hardware_log_line(report.codec, report.hardware, true);
    if (is_hardware) {
      BOOST_LOG(info) << hardware_line;
    } else {
      BOOST_LOG(error) << hardware_line;
    }
    BOOST_LOG(info) << build_low_latency_log_line(report.codec, report.low_latency);

    std::lock_guard lock {last_report_mutex};
    last_report = std::move(report);
    return is_hardware;
  }

  std::optional<session_report_t> get_last_session_report() {
    std::lock_guard lock {last_report_mutex};
    return last_report;
  }

  void reset_last_session_report() {
    std::lock_guard lock {last_report_mutex};
    last_report.reset();
  }
}  // namespace desklink::vt
