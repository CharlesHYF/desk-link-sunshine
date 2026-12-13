/**
 * 防窥模式的启用判定、会话开关、遮罩生命周期控制与窗口筛选逻辑，不依赖平台窗口接口
 * 创建日期：2026-12-07
 * 修改日期：2026-12-12
 */
#pragma once

// standard includes
#include <chrono>
#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace desklink::privacy {

  /**
   * 防窥模式的最低 macOS 主版本号，与 SCCapture 的可用版本一致，更低版本只能走无法排除窗口的 AVFoundation 抓屏。
   */
  inline constexpr int MIN_SUPPORTED_OS_MAJOR = 14;

  /**
   * 等待主线程执行遮罩操作的超时时间，主线程没有运行 RunLoop 时避免无限等待。
   */
  inline constexpr std::chrono::milliseconds MAIN_THREAD_TIMEOUT {3000};

  /**
   * 抓屏会话销毁后保留遮罩的宽限时间，覆盖抓屏重建期间，超时仍无新会话才移除遮罩。
   */
  inline constexpr std::chrono::milliseconds HIDE_GRACE_PERIOD {5000};

  /**
   * 遮罩窗口标题，用于在可共享窗口列表中识别自身窗口。
   */
  inline constexpr std::string_view OVERLAY_WINDOW_TITLE = "desklink-privacy-overlay";

  /**
   * 配置未提供提示文字时使用的默认文案。
   */
  inline constexpr std::string_view DEFAULT_OVERLAY_TEXT = "远程协助进行中";

  /**
   * 防窥模式的处理结果。
   */
  enum class action_e {
    disabled,  ///< 配置开关关闭，不做任何处理。
    enable_overlay,  ///< 显示遮罩窗口，并在抓屏过滤器中排除它。
    fallback_unprotected,  ///< 系统版本不支持，降级为不防窥并记录错误。
  };

  /**
   * 可共享窗口列表中与筛选相关的字段快照。
   */
  struct window_snapshot_t {
    std::uint32_t window_id;  ///< 窗口编号。
    std::int32_t owner_pid;  ///< 窗口所属进程编号。
    std::string title;  ///< 窗口标题，无标题时为空。
  };

  /**
   * 投递到主线程的任务。
   */
  using task_t = std::function<void()>;

  /**
   * 遮罩控制器依赖的平台能力，生产环境由 AppKit 与 GCD 实现，测试中由桩实现替换。
   */
  struct platform_hooks_t {
    std::function<bool()> is_main_thread;  ///< 当前线程是否为主线程。
    std::function<void(task_t)> post_to_main;  ///< 异步投递任务到主线程。
    std::function<void(std::chrono::milliseconds, task_t)> post_to_main_after;  ///< 延迟异步投递任务到主线程。
    std::function<void(std::uint32_t)> create_overlay;  ///< 在主线程为指定显示器创建遮罩窗口。
    std::function<void()> destroy_overlay;  ///< 在主线程销毁遮罩窗口。
  };

  /**
   * 遮罩窗口的显示、立即隐藏与延迟隐藏控制，线程安全，窗口操作只在主线程执行。
   */
  class overlay_controller_t {
  public:
    /**
     * @param hooks 平台能力。
     * @param main_thread_timeout 等待主线程执行的超时时间。
     * @param hide_grace_period 延迟隐藏的宽限时间。
     */
    overlay_controller_t(platform_hooks_t hooks, std::chrono::milliseconds main_thread_timeout, std::chrono::milliseconds hide_grace_period);

    /**
     * 在主线程显示遮罩，同一显示器已显示时保持不变，并取消已排队的延迟隐藏。
     * 超时后任务被取消，之后主线程恢复也不会再创建遮罩。
     *
     * @param display_id 被抓取的显示器编号。
     * @return 遮罩已显示返回真，主线程超时未响应返回假。
     */
    bool show(std::uint32_t display_id);

    /**
     * 立即隐藏遮罩并等待完成，未显示时直接返回，不访问主线程。
     */
    void hide_now();

    /**
     * 排队宽限期后隐藏遮罩，立即返回不阻塞调用线程，未显示时不访问主线程。
     * 宽限期内再次 show 会取消这次隐藏。
     */
    void schedule_hide();

    /**
     * 遮罩窗口当前是否已显示。
     */
    bool is_visible() const;

  private:
    struct state_t;
    std::shared_ptr<state_t> state;
  };

  /**
   * 反复尝试查找直到成功，失败时在两次尝试之间等待。
   *
   * @param max_attempts 最大尝试次数。
   * @param try_once 单次尝试，找到返回真。
   * @param wait_between 两次尝试之间的等待动作。
   * @return 任意一次尝试成功返回真，全部失败返回假。
   */
  bool retry_lookup(int max_attempts, const std::function<bool()> &try_once, const std::function<void()> &wait_between);

  /**
   * 判定抓屏后端是否让开启的防窥模式失效：开关开启但抓屏后端无法排除遮罩窗口时返回真。
   *
   * @param is_enabled 配置项 desklink_privacy_mode 是否开启。
   * @param is_overlay_capable_backend 当前抓屏后端是否为支持排除窗口的 ScreenCaptureKit。
   * @return 防窥失效返回真。
   */
  bool is_privacy_bypassed(bool is_enabled, bool is_overlay_capable_backend);

  /**
   * 保存 DeskLink 为当前会话请求的防窥开关，关闭时调用已登记的隐藏处理立即移除遮罩。
   *
   * @param is_enabled 会话是否需要防窥。
   */
  void set_session_privacy_enabled(bool is_enabled);

  /**
   * 读取 DeskLink 为当前会话请求的防窥开关，进程启动后默认关闭。
   */
  bool is_session_privacy_enabled();

  /**
   * 判断抓屏开始时是否需要防窥：配置开关或会话开关任一开启即需要。
   *
   * @param is_config_enabled 配置项 desklink_privacy_mode 是否开启。
   * @return 需要防窥返回真。
   */
  bool is_privacy_requested(bool is_config_enabled);

  /**
   * 登记会话开关关闭时立即隐藏遮罩的处理，由平台遮罩实现在创建控制器时登记，传空处理表示取消登记。
   *
   * @param handler 隐藏遮罩的处理。
   */
  void set_hide_handler(task_t handler);

  /**
   * 解析会话防窥开关接口的请求体，只接受带布尔字段 enabled 的 JSON 对象。
   *
   * @param body 请求体原文。
   * @return enabled 字段的值，格式不符时返回空。
   */
  std::optional<bool> parse_privacy_mode_request(const std::string &body);

  /**
   * 根据配置开关与系统版本决定防窥模式的处理方式。
   *
   * @param is_enabled 配置项 desklink_privacy_mode 是否开启。
   * @param os_major_version 当前 macOS 主版本号。
   * @return 处理方式。
   */
  action_e decide_action(bool is_enabled, int os_major_version);

  /**
   * 解析遮罩提示文字，配置为空或只含空白时使用默认文案。
   *
   * @param configured_text 配置项 desklink_privacy_text 的值。
   * @return 实际显示的提示文字。
   */
  std::string resolve_overlay_text(const std::string &configured_text);

  /**
   * 从可共享窗口列表中筛选需要排除的遮罩窗口，只匹配本进程且标题一致的窗口。
   *
   * @param windows 可共享窗口快照。
   * @param owner_pid 本进程编号。
   * @return 需要从抓屏中排除的窗口编号。
   */
  std::vector<std::uint32_t> select_overlay_window_ids(const std::vector<window_snapshot_t> &windows, std::int32_t owner_pid);

}  // namespace desklink::privacy
