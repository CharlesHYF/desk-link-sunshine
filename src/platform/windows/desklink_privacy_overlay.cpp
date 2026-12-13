/**
 * Windows 防窥遮罩：在独立线程为每个显示器创建不进入抓屏的置顶黑色窗口
 * 创建日期：2026-12-12
 * 修改日期：2026-12-13
 */
#include "desklink_privacy_overlay.h"

// standard includes
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

// platform includes
// clang-format off
#include <WinSock2.h>
#include <Windows.h>
// clang-format on

// local includes
#include "src/config.h"
#include "src/desklink_privacy.h"
#include "src/logging.h"
#include "src/platform/windows/utf_utils.h"

using namespace std::literals;

namespace {
  /**
   * 窗口不进入任何屏幕抓取的显示亲和性取值，Windows 10 2004 起支持，部分工具链头文件没有该宏。
   */
  constexpr DWORD EXCLUDE_FROM_CAPTURE_AFFINITY = 0x00000011;

  constexpr wchar_t OVERLAY_CLASS_NAME[] = L"DeskLinkPrivacyOverlay";

  constexpr wchar_t OVERLAY_WINDOW_TITLE[] = L"desklink-privacy-overlay";

  /**
   * 置顶、分层、点击穿透、不显示在任务栏且不获取焦点，注入的键鼠落到下层窗口。
   */
  constexpr DWORD OVERLAY_EXTENDED_STYLE = WS_EX_TOPMOST | WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;

  constexpr BYTE OVERLAY_OPAQUE_ALPHA = 255;

  constexpr int OVERLAY_FONT_HEIGHT = 48;

  // 系统箭头光标的资源编号，与 IDC_ARROW 相同；未定义 UNICODE 时 IDC_ARROW 是窄字符版本，不能传给 LoadCursorW
  constexpr WORD ARROW_CURSOR_ID = 32512;

  /**
   * 延迟执行的任务与到期时间。
   */
  struct delayed_task_t {
    std::chrono::steady_clock::time_point due_time;
    desklink::privacy::task_t task;
  };

  /**
   * 运行消息循环的遮罩线程，遮罩窗口只在该线程创建、绘制与销毁。
   */
  class overlay_thread_t {
  public:
    overlay_thread_t() {
      wake_event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
      if (!wake_event) {
        BOOST_LOG(error) << "DeskLink privacy overlay thread could not create its wake event, error "sv << GetLastError();
      }

      std::thread worker([this]() {
        run();
      });

      std::unique_lock<std::mutex> lock(mutex);
      started.wait(lock, [this]() {
        return thread_id != 0;
      });
      lock.unlock();

      worker.detach();
    }

    bool is_current_thread() const {
      return GetCurrentThreadId() == thread_id;
    }

    void post(desklink::privacy::task_t task) {
      {
        std::lock_guard<std::mutex> lock(mutex);
        immediate_tasks.push_back(std::move(task));
      }

      wake();
    }

    void post_after(std::chrono::milliseconds delay, desklink::privacy::task_t task) {
      {
        std::lock_guard<std::mutex> lock(mutex);
        delayed_tasks.push_back(delayed_task_t {std::chrono::steady_clock::now() + delay, std::move(task)});
      }

      wake();
    }

  private:
    HANDLE wake_event = nullptr;
    DWORD thread_id = 0;
    std::mutex mutex;
    std::condition_variable started;
    std::deque<desklink::privacy::task_t> immediate_tasks;
    std::vector<delayed_task_t> delayed_tasks;

    void wake() {
      if (wake_event) {
        SetEvent(wake_event);
      }
    }

    /**
     * 处理窗口消息与到期任务，线程随进程结束。
     */
    void run() {
      {
        std::lock_guard<std::mutex> lock(mutex);
        thread_id = GetCurrentThreadId();
      }
      started.notify_all();

      while (true) {
        DWORD handle_count = wake_event ? 1 : 0;
        MsgWaitForMultipleObjects(handle_count, &wake_event, FALSE, get_wait_milliseconds(), QS_ALLINPUT);

        MSG message;
        while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
          TranslateMessage(&message);
          DispatchMessageW(&message);
        }

        run_due_tasks();
      }
    }

    /**
     * 计算距最早一个延迟任务到期的毫秒数，没有延迟任务时无限等待。
     */
    DWORD get_wait_milliseconds() {
      std::lock_guard<std::mutex> lock(mutex);

      if (!immediate_tasks.empty()) {
        return 0;
      }

      if (delayed_tasks.empty()) {
        return INFINITE;
      }

      auto earliest_due_time = delayed_tasks.front().due_time;
      for (const delayed_task_t &delayed_task : delayed_tasks) {
        if (delayed_task.due_time < earliest_due_time) {
          earliest_due_time = delayed_task.due_time;
        }
      }

      auto remaining = std::chrono::duration_cast<std::chrono::milliseconds>(earliest_due_time - std::chrono::steady_clock::now());
      if (remaining.count() <= 0) {
        return 0;
      }

      return static_cast<DWORD>(remaining.count());
    }

    /**
     * 取出立即任务与已到期的延迟任务，释放锁后按投递顺序执行。
     */
    void run_due_tasks() {
      std::vector<desklink::privacy::task_t> ready_tasks;
      {
        std::lock_guard<std::mutex> lock(mutex);
        for (desklink::privacy::task_t &task : immediate_tasks) {
          ready_tasks.push_back(std::move(task));
        }
        immediate_tasks.clear();

        auto now = std::chrono::steady_clock::now();
        std::vector<delayed_task_t> pending_tasks;
        for (delayed_task_t &delayed_task : delayed_tasks) {
          if (delayed_task.due_time > now) {
            pending_tasks.push_back(std::move(delayed_task));
            continue;
          }

          ready_tasks.push_back(std::move(delayed_task.task));
        }
        delayed_tasks = std::move(pending_tasks);
      }

      for (desklink::privacy::task_t &task : ready_tasks) {
        task();
      }
    }
  };

  /**
   * 遮罩控制器是否已创建，未创建时隐藏操作不启动遮罩线程。
   */
  std::atomic<bool> is_controller_created {false};

  /**
   * 当前显示的遮罩窗口，只在遮罩线程读写。
   */
  std::vector<HWND> overlay_windows;

  /**
   * 遮罩提示文字，只在遮罩线程读写。
   */
  std::wstring overlay_text;

  void paint_overlay(HWND window) {
    PAINTSTRUCT paint;
    HDC device_context = BeginPaint(window, &paint);

    RECT client_rect;
    GetClientRect(window, &client_rect);
    FillRect(device_context, &client_rect, static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH)));

    HFONT font = CreateFontW(OVERLAY_FONT_HEIGHT, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, DEFAULT_PITCH | FF_DONTCARE, L"Microsoft YaHei UI");
    HGDIOBJ previous_font = nullptr;
    if (font) {
      previous_font = SelectObject(device_context, font);
    }

    SetBkMode(device_context, TRANSPARENT);
    SetTextColor(device_context, RGB(255, 255, 255));
    DrawTextW(device_context, overlay_text.c_str(), -1, &client_rect, DT_CENTER | DT_VCENTER | DT_SINGLELINE);

    if (font) {
      SelectObject(device_context, previous_font);
      DeleteObject(font);
    }

    EndPaint(window, &paint);
  }

  LRESULT CALLBACK overlay_window_proc(HWND window, UINT message, WPARAM wparam, LPARAM lparam) {
    if (message == WM_NCHITTEST) {
      return HTTRANSPARENT;
    }

    if (message == WM_MOUSEACTIVATE) {
      return MA_NOACTIVATE;
    }

    if (message == WM_PAINT) {
      paint_overlay(window);
      return 0;
    }

    return DefWindowProcW(window, message, wparam, lparam);
  }

  bool register_overlay_class() {
    WNDCLASSEXW window_class {};
    window_class.cbSize = sizeof(window_class);
    window_class.lpfnWndProc = overlay_window_proc;
    window_class.hInstance = GetModuleHandleW(nullptr);
    window_class.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(ARROW_CURSOR_ID));
    window_class.hbrBackground = static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH));
    window_class.lpszClassName = OVERLAY_CLASS_NAME;

    if (RegisterClassExW(&window_class) != 0) {
      return true;
    }

    DWORD error_code = GetLastError();
    if (error_code == ERROR_CLASS_ALREADY_EXISTS) {
      return true;
    }

    BOOST_LOG(error) << "DeskLink privacy overlay window class could not be registered, error "sv << error_code;
    return false;
  }

  BOOL CALLBACK collect_monitor_rect(HMONITOR, HDC, LPRECT monitor_rect, LPARAM context) {
    auto *monitor_rects = reinterpret_cast<std::vector<RECT> *>(context);
    monitor_rects->push_back(*monitor_rect);
    return TRUE;
  }

  /**
   * 为一个显示器创建遮罩，设置不进入抓屏失败时销毁窗口，避免控制端看到黑屏。
   */
  HWND create_overlay_window(const RECT &monitor_rect) {
    HWND window = CreateWindowExW(
      OVERLAY_EXTENDED_STYLE,
      OVERLAY_CLASS_NAME,
      OVERLAY_WINDOW_TITLE,
      WS_POPUP,
      monitor_rect.left,
      monitor_rect.top,
      monitor_rect.right - monitor_rect.left,
      monitor_rect.bottom - monitor_rect.top,
      nullptr,
      nullptr,
      GetModuleHandleW(nullptr),
      nullptr
    );
    if (!window) {
      BOOST_LOG(error) << "DeskLink privacy overlay window could not be created, error "sv << GetLastError();
      return nullptr;
    }

    SetLayeredWindowAttributes(window, 0, OVERLAY_OPAQUE_ALPHA, LWA_ALPHA);

    if (!SetWindowDisplayAffinity(window, EXCLUDE_FROM_CAPTURE_AFFINITY)) {
      BOOST_LOG(error) << "DeskLink privacy overlay could not be excluded from capture (requires Windows 10 2004 or later), error "sv << GetLastError();
      DestroyWindow(window);
      return nullptr;
    }

    ShowWindow(window, SW_SHOWNOACTIVATE);
    SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    UpdateWindow(window);

    return window;
  }

  void create_overlay_windows() {
    if (!overlay_windows.empty() || !register_overlay_class()) {
      return;
    }

    overlay_text = utf_utils::from_utf8(desklink::privacy::resolve_overlay_text(config::video.desklink_privacy_text));

    std::vector<RECT> monitor_rects;
    EnumDisplayMonitors(nullptr, nullptr, collect_monitor_rect, reinterpret_cast<LPARAM>(&monitor_rects));

    for (const RECT &monitor_rect : monitor_rects) {
      HWND window = create_overlay_window(monitor_rect);
      if (window) {
        overlay_windows.push_back(window);
      }
    }

    if (overlay_windows.size() < monitor_rects.size()) {
      BOOST_LOG(error) << "DeskLink privacy overlay covers "sv << overlay_windows.size() << " of "sv << monitor_rects.size() << " displays"sv;
    }
  }

  void destroy_overlay_windows() {
    for (HWND window : overlay_windows) {
      DestroyWindow(window);
    }

    overlay_windows.clear();
  }

  /**
   * 获取遮罩控制器，首次调用时启动遮罩线程并登记会话开关关闭时的立即隐藏。
   */
  desklink::privacy::overlay_controller_t &get_overlay_controller() {
    static overlay_thread_t *overlay_thread = new overlay_thread_t();
    static desklink::privacy::overlay_controller_t *controller = new desklink::privacy::overlay_controller_t(
      desklink::privacy::platform_hooks_t {
        []() {
          return overlay_thread->is_current_thread();
        },
        [](desklink::privacy::task_t task) {
          overlay_thread->post(std::move(task));
        },
        [](std::chrono::milliseconds delay, desklink::privacy::task_t task) {
          overlay_thread->post_after(delay, std::move(task));
        },
        [](std::uint32_t) {
          create_overlay_windows();
        },
        []() {
          destroy_overlay_windows();
        },
      },
      desklink::privacy::MAIN_THREAD_TIMEOUT,
      desklink::privacy::HIDE_GRACE_PERIOD
    );
    static bool is_hide_handler_registered = []() {
      desklink::privacy::set_hide_handler([]() {
        controller->hide_now();
      });
      return true;
    }();
    (void) is_hide_handler_registered;
    is_controller_created = true;

    return *controller;
  }
}  // namespace

void desklink_privacy_show_overlay_if_enabled() {
  if (!desklink::privacy::is_privacy_requested(config::video.desklink_privacy_mode)) {
    return;
  }

  if (!get_overlay_controller().show(0)) {
    BOOST_LOG(error) << "DeskLink privacy overlay thread did not respond, streaming without privacy overlay"sv;
  }
}

void desklink_privacy_schedule_hide_overlay() {
  if (!is_controller_created) {
    return;
  }

  get_overlay_controller().schedule_hide();
}
