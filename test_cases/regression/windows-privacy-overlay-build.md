# Windows 防窥遮罩编译回归用例
> 创建日期：2026-12-13
> 修改日期：2026-12-13

## 问题
| 编号 | 问题 | 原因 |
| --- | --- | --- |
| R-01 | 防窥模式合并后 build-windows 在编译 `src/platform/windows/desklink_privacy_overlay.cpp` 时报 `cannot convert 'LPSTR' to 'LPCWSTR'`，Windows x64 便携包无法产出 | 构建没有定义 `UNICODE`，`IDC_ARROW` 展开为窄字符资源编号，传给宽字符版本的 `LoadCursorW` 类型不符；macOS 本机不编译该文件，合并前的 PR 检查不含 build-windows |

## 用例
| 编号 | 场景 | 期望 | 对应检查 |
| --- | --- | --- | --- |
| WPO-001 | build-windows 在 MSYS2 UCRT64 下编译遮罩文件 | 编译通过，便携包产出，PE 格式为 `pei-x86-64` | `.github/workflows/build-windows.yml` |

## 复现记录
修复前 feature/privacy-screen 的 build-windows 运行 49095762191 在第 268 行报上述错误。
