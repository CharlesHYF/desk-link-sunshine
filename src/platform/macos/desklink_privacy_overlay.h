/**
 * 防窥遮罩窗口的显示、隐藏与抓屏排除列表组装声明
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */
#pragma once

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>

/**
 * 按配置在指定显示器上显示全屏黑色遮罩，开关关闭或系统不支持时不做任何事。
 *
 * @param displayID 被抓取的物理显示器编号。
 * @return 遮罩已显示或开关关闭返回 YES，系统不支持或创建失败返回 NO。
 */
BOOL desklink_privacy_show_overlay_if_enabled(CGDirectDisplayID displayID);

/**
 * 立即隐藏并销毁遮罩窗口，等待完成，未显示时直接返回。
 */
void desklink_privacy_hide_overlay(void);

/**
 * 宽限期后隐藏遮罩窗口，立即返回不阻塞；宽限期内再次显示遮罩会取消隐藏，用于抓屏重建期间保持遮罩。
 * 遮罩未显示时直接返回，不访问主线程。
 */
void desklink_privacy_schedule_hide_overlay(void);

/**
 * 抓屏降级到无法排除窗口的后端时调用：防窥开关开启则记录错误并立即隐藏已显示的遮罩，避免控制端看到黑屏；关闭则无操作。
 */
void desklink_privacy_report_unprotected_capture(void);

/**
 * 获取抓屏过滤器需要排除的遮罩窗口，遮罩未显示时返回空数组。
 * 遮罩已显示但多次重试仍找不到窗口时隐藏遮罩并降级，避免控制端只看到黑屏。
 *
 * @return 需要排除的窗口数组。
 */
NSArray<SCWindow *> *desklink_privacy_copy_excluded_windows(void);
