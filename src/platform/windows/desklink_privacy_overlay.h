/**
 * Windows 防窥遮罩的显示与隐藏入口，由抓屏循环在开始与结束时调用
 * 创建日期：2026-12-12
 * 修改日期：2026-12-12
 */
#pragma once

/**
 * 防窥开启时在全部显示器上显示不进入抓屏的遮罩，关闭时不做任何处理。
 */
void desklink_privacy_show_overlay_if_enabled();

/**
 * 排队宽限期后隐藏遮罩，抓屏重建时新的抓屏在宽限期内开始会保留遮罩。
 */
void desklink_privacy_schedule_hide_overlay();
