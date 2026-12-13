/**
 * 防窥模式的启用判定、会话开关、遮罩生命周期控制与窗口筛选逻辑实现
 * 创建日期：2026-12-07
 * 修改日期：2026-12-12
 */
#include "desklink_privacy.h"

// standard includes
#include <atomic>
#include <condition_variable>
#include <mutex>
#include <utility>

// lib includes
#include <nlohmann/json.hpp>

namespace desklink::privacy {

  namespace {
    std::atomic<bool> is_session_enabled {false};
    std::mutex hide_handler_mutex;
    task_t hide_handler;

    enum class call_phase_e {
      pending,  ///< 已投递，主线程尚未开始执行。
      running,  ///< 主线程正在执行。
      done,  ///< 主线程已执行完。
      cancelled,  ///< 调用方已超时放弃，主线程取到后不执行。
    };

    struct main_call_t {
      std::mutex mutex;
      std::condition_variable finished;
      call_phase_e phase = call_phase_e::pending;
    };

    /**
     * 在主线程执行任务并等待，主线程内直接执行。
     * 可取消调用超时后标记取消，主线程之后取到也不执行；不可取消调用超时后任务仍留在队列中执行。
     */
    bool run_on_main(const platform_hooks_t &hooks, task_t task, std::chrono::milliseconds timeout, bool is_cancellable) {
      if (hooks.is_main_thread()) {
        task();
        return true;
      }

      auto call = std::make_shared<main_call_t>();
      hooks.post_to_main([call, task = std::move(task)]() {
        {
          std::lock_guard<std::mutex> lock(call->mutex);
          if (call->phase == call_phase_e::cancelled) {
            return;
          }
          call->phase = call_phase_e::running;
        }

        task();

        {
          std::lock_guard<std::mutex> lock(call->mutex);
          call->phase = call_phase_e::done;
        }
        call->finished.notify_all();
      });

      std::unique_lock<std::mutex> lock(call->mutex);
      if (call->finished.wait_for(lock, timeout, [&call]() { return call->phase == call_phase_e::done; })) {
        return true;
      }

      // 主线程已开始执行，等待它执行完以保证返回值与窗口状态一致
      if (call->phase == call_phase_e::running) {
        call->finished.wait(lock, [&call]() { return call->phase == call_phase_e::done; });
        return true;
      }

      if (is_cancellable) {
        call->phase = call_phase_e::cancelled;
      }

      return false;
    }
  }  // namespace

  struct overlay_controller_t::state_t {
    platform_hooks_t hooks;
    std::chrono::milliseconds main_thread_timeout {0};
    std::chrono::milliseconds hide_grace_period {0};
    std::atomic<bool> is_visible {false};
    std::atomic<std::uint64_t> hide_generation {0};
    std::uint32_t display_id = 0;  ///< 只在主线程读写。

    void destroy_on_main() {
      if (!is_visible) {
        return;
      }

      hooks.destroy_overlay();
      is_visible = false;
    }
  };

  overlay_controller_t::overlay_controller_t(platform_hooks_t hooks, std::chrono::milliseconds main_thread_timeout, std::chrono::milliseconds hide_grace_period):
      state(std::make_shared<state_t>()) {
    state->hooks = std::move(hooks);
    state->main_thread_timeout = main_thread_timeout;
    state->hide_grace_period = hide_grace_period;
  }

  bool overlay_controller_t::show(std::uint32_t display_id) {
    std::shared_ptr<state_t> shared_state = state;

    return run_on_main(
      shared_state->hooks,
      [shared_state, display_id]() {
        shared_state->hide_generation++;

        if (shared_state->is_visible && shared_state->display_id == display_id) {
          return;
        }

        shared_state->destroy_on_main();
        shared_state->hooks.create_overlay(display_id);
        shared_state->display_id = display_id;
        shared_state->is_visible = true;
      },
      shared_state->main_thread_timeout,
      true
    );
  }

  void overlay_controller_t::hide_now() {
    if (!state->is_visible) {
      return;
    }

    std::shared_ptr<state_t> shared_state = state;
    run_on_main(
      shared_state->hooks,
      [shared_state]() {
        shared_state->hide_generation++;
        shared_state->destroy_on_main();
      },
      shared_state->main_thread_timeout,
      false
    );
  }

  void overlay_controller_t::schedule_hide() {
    if (!state->is_visible) {
      return;
    }

    std::shared_ptr<state_t> shared_state = state;
    std::uint64_t scheduled_generation = ++shared_state->hide_generation;

    shared_state->hooks.post_to_main_after(shared_state->hide_grace_period, [shared_state, scheduled_generation]() {
      if (shared_state->hide_generation != scheduled_generation) {
        return;
      }

      shared_state->destroy_on_main();
    });
  }

  bool overlay_controller_t::is_visible() const {
    return state->is_visible;
  }

  bool retry_lookup(int max_attempts, const std::function<bool()> &try_once, const std::function<void()> &wait_between) {
    for (int attempt = 1; attempt <= max_attempts; attempt++) {
      if (try_once()) {
        return true;
      }

      if (attempt < max_attempts) {
        wait_between();
      }
    }

    return false;
  }

  bool is_privacy_bypassed(bool is_enabled, bool is_overlay_capable_backend) {
    return is_enabled && !is_overlay_capable_backend;
  }

  void set_session_privacy_enabled(bool is_enabled) {
    is_session_enabled = is_enabled;

    if (is_enabled) {
      return;
    }

    task_t handler;
    {
      std::lock_guard<std::mutex> lock(hide_handler_mutex);
      handler = hide_handler;
    }

    if (handler) {
      handler();
    }
  }

  bool is_session_privacy_enabled() {
    return is_session_enabled;
  }

  bool is_privacy_requested(bool is_config_enabled) {
    return is_config_enabled || is_session_enabled;
  }

  void set_hide_handler(task_t handler) {
    std::lock_guard<std::mutex> lock(hide_handler_mutex);
    hide_handler = std::move(handler);
  }

  std::optional<bool> parse_privacy_mode_request(const std::string &body) {
    nlohmann::json request = nlohmann::json::parse(body, nullptr, false);

    if (request.is_discarded() || !request.is_object()) {
      return std::nullopt;
    }

    auto enabled = request.find("enabled");
    if (enabled == request.end() || !enabled->is_boolean()) {
      return std::nullopt;
    }

    return enabled->get<bool>();
  }

  action_e decide_action(bool is_enabled, int os_major_version) {
    if (!is_enabled) {
      return action_e::disabled;
    }

    if (os_major_version < MIN_SUPPORTED_OS_MAJOR) {
      return action_e::fallback_unprotected;
    }

    return action_e::enable_overlay;
  }

  std::string resolve_overlay_text(const std::string &configured_text) {
    for (char character : configured_text) {
      if (character != ' ' && character != '\t' && character != '\n' && character != '\r') {
        return configured_text;
      }
    }

    return std::string(DEFAULT_OVERLAY_TEXT);
  }

  std::vector<std::uint32_t> select_overlay_window_ids(const std::vector<window_snapshot_t> &windows, std::int32_t owner_pid) {
    std::vector<std::uint32_t> excluded_ids;

    for (const window_snapshot_t &window : windows) {
      if (window.owner_pid != owner_pid) {
        continue;
      }

      if (window.title != OVERLAY_WINDOW_TITLE) {
        continue;
      }

      excluded_ids.push_back(window.window_id);
    }

    return excluded_ids;
  }

}  // namespace desklink::privacy
