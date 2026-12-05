# charles-coding 存量违规基线
> 记录接入 charles-coding 规范时上游代码的存量违规，作为分批收敛与增量闸门的依据
> 统计日期：2026-12-05
> 统计对象：fork 默认分支 master 的提交 90a05dca(与上游 SunshineStream/Sunshine master 一致)
> 校验器：charles-coding `tools/check.sh`(修改日期 2026-12-02)，命令 `bash scripts/check.sh --all`

## 总数
| 时点 | 违规总数 | 说明 |
| ---- | -------- | ---- |
| 接入前(未改任何文件) | 236 | 含缺少 `.editorconfig`、`docs/modules/`、`test_cases/` 3 项 |
| 接入提交后 | 206 | 删除 26 个上游 workflow 减少 26 项文件头违规，补齐必需文件减少 3 项，删除的 workflow 里还有 1 项注释篇幅违规 |

## 按检查项分布
| 检查项 | 接入前 | 接入后 | 主要来源 |
| ------ | ------ | ------ | -------- |
| 一 禁用字符(引号 / 破折号 / Emoji) | 44 | 44 | `src_assets/common/assets/web/public/assets/locale/*.json` 翻译文本 20 项，C++ 源码 10 项，README 等 Markdown 6 项 |
| 二 文件头注释块 | 109 | 83 | Vue 与 JS 64 项，上游 workflow 等 YAML(接入前 34 项)，Shell 6 项 |
| 三 必需文件 | 3 | 0 | 接入提交补齐 |
| 五 注释语法 | 4 | 4 | Vue 与 JS |
| 六 注释篇幅与折行 | 57 | 56 | C++ 与 Objective-C++ 的 doxygen 注释 52 项 |
| 九 样式注释 | 3 | 3 | CSS 与 Vue style 块 |
| 十三 集合写法 | 16 | 16 | Web 界面 JS 与 Vue、`tests/web` |
| 其余检查项 | 0 | 0 | - |

## 接入后按目录分布
| 目录 | 违规数 |
| ---- | ------ |
| `src_assets/common/assets/web` | 87 |
| `src/platform`(不含 macOS) | 26 |
| `src`(根目录源码) | 19 |
| `tests/web` | 19 |
| 根目录与其他配置文件 | 17 |
| `docs` | 9 |
| `tests/unit` | 9 |
| `packaging` | 5 |
| `src/platform/macos` | 5 |
| `.github`、`scripts`、`cmake`、`tests` 其余 | 10 |

`src/platform/macos` 的 5 项都是注释折行，位于 `av_audio.h`、`av_audio.mm`、`coreaudio_helpers.h`、`misc.mm`、`publish.cpp`；本分支计划改动的 `sc_capture.mm`、`vt_encoder.mm`、`display.mm`、`input.cpp` 没有存量违规。

## 收敛计划
上游代码由上游维护，本分支不批量改写上游文件，否则每次合并上游版本都会产生大量冲突。处理方式：
1. 增量闸门只检查本分支相对已合入上游提交的改动(`scripts/ci-local.sh lint`)，上游文件的存量违规不阻塞交付。
2. 改动某个上游文件后，该文件的存量违规会出现在增量检查里：只改注释的违规随本次改动修正；不能改的(上游 doxygen 风格、翻译文本)把该文件加进 `.checkignore`，并在提交信息里写明"上游文件，保持上游风格以便合并上游版本"。
3. 本分支新增的文件(脚本、文档、新的源码文件)必须零违规。
4. 本文件在每次合并上游版本后重新统计一次总数，数字只用于观察趋势，不设清零目标。
