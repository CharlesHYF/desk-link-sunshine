/**
 * 未启用系统托盘时在主线程运行事件循环，使防窥遮罩能在主线程创建
 * 创建日期：2026-12-12
 * 修改日期：2026-12-12
 */
#pragma once

// standard includes
#include <functional>

/**
 * 在主线程运行 RunLoop 处理主队列任务，直到 should_stop 返回真。
 *
 * @param should_stop 每次 RunLoop 返回后检查的退出条件。
 */
void desklink_run_main_loop_until(const std::function<bool()> &should_stop);
