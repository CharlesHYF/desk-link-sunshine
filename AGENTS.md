# AGENTS.md
> 项目级 AI 指令文件。各主流 AI 编码工具(Claude Code / Codex / Cursor 等)进入项目时优先读取本文件。
>
> **本文件内联了硬约束原文，不是指针。** 无论主 agent 还是子 agent，动手写代码前必须读完本文件；不得以"稍后去读 skill"代替。完整细则见 charles-coding Skill 各分册，但下方清单即为交付红线。

## 0. 交付红线(必须满足，否则不算完成)
- **推送到 GitHub 前必须本机跑通 `make ci-local`**(规范校验、提交信息扫描、macOS 构建与单元测试)，远端 CI 失败会给仓库主人发通知邮件，不允许把失败留给远端 CI 发现；`pre-push` 钩子会自动执行它。
- 交付前必须跑 `make verify`(先规范校验 `scripts/check.sh`，再跑测试 `scripts/test.sh`)，**全绿才算完成**。
- 测试必须实跑并全部通过，禁止"看起来对"就交付。
- 每个任务一个 `feature/<任务>` 分支（只接收合并，用它对 `master` 开 PR）；AI 写的代码提交到 `agents/feature/<任务>-<n>`，禁止直接推 `master`，禁止任何 AI 联合署名；AI 可以审查与合并（含经 PR 合并到 `master`），但必须同时满足：CI 全绿、非作者且换模型的 agent 独立验证并附实跑证据、`master` 的 ruleset 已强制 `ci` 与 `independent-verification` 两项检查；任一条件不满足时只发起 PR，由项目负责人合并。
- **证据驱动**：凡事实或技术判断，先查实相关源码/文档/命令输出再作答，结论必须附依据(文件:行号、实跑输出、官方文档)；不确定就明说、点出缺口，绝不编造(简短交互如"继续"不在此列)。

## 1. 命名硬约束(高频踩坑，逐条对照)
- **Java / Kotlin / TS**：请求(入参) `XxxReqVO`、响应(出参) `XxxRespVO`、内部/跨服务 `XxxDTO`。细分：新增/保存 `XxxSaveReqVO`、分页 `XxxPageReqVO`。**禁止**裸 `XxxVO`、`XxxDTO` 直接当请求/响应暴露给前端。
- **Go**：请求 `XxxRequest`、响应 `XxxResponse`，内部 `XxxDTO`。
- **Python(FastAPI + Pydantic)**：`XxxCreate` / `XxxUpdate` / `XxxResponse` / `XxxFilter`。
- **变量/函数见名知义**：禁止单字母(`i`/`j` 仅限循环索引)、`tmp`/`data`/`obj`/`item1` 等无意义名；遍历用 `for (Order order : orders)` 而非 `for (Order o : orders)`。
- **函数名 = 动词 + 名词**，动词与注释里的中文动作词一一对应(获取 get / 查询 query / 校验 validate / 核验 verify / 组装 build / 解析 parse / 降级 fallback ...)，**同一动作全项目只用一个动词**(定了 `get` 就别在别处写 `fetch`/`obtain`)。
- **禁止隐喻或口语命名**：`envelope`/`box`/`stuff`/`thing`/`magic`/`doIt`/`doSomething`/`handleStuff`，以及编号凑数名 `data1`/`item2`；`scripts/check.sh` 检查四会拦截 `tmp`/`obj`/`foo`/`stuff`/`doIt` 这类占位名。
- **布尔用 `is`/`has`/`can`/`should` 前缀，集合用复数**；**禁止拼音混拼**(`shangpinList`/`getYonghu`)；同一概念全项目同名(不要 `productId`/`goodsId`/`itemId` 混用)。

## 2. 注释语法硬约束(高频踩坑，`scripts/check.sh` 会校验)
**多行注释一律用块/文档注释语法，禁止用连续多行 `//` 或 `#` 拼多行注释。** 单行注释才用 `//` / `#`。逐语言对照：

| 语言                                   | 多行 / 文档注释                     | 单行注释 |
| -------------------------------------- | ----------------------------------- | -------- |
| Java / Kotlin                          | `/** ... */`                        | `//`     |
| JS / TS / JSX / TSX / CSS / SCSS       | `/** ... */`(CSS 用 `/* ... */`)    | `//`     |
| Go                                     | `//`(Go doc 标准，文件头与声明级注释即使多行也用 `//`；文件头与 `package` 之间空一行) | `//` |
| Python                                 | `"""` docstring                     | `#`      |
| Vue SFC / HTML                         | `<!-- ... -->`                      | `<!-- ... -->` |
| SQL                                    | `/* ... */` 或整块 `--`             | `--`     |
| Shell / YAML / Dockerfile              | `#`(无块注释语法，唯一例外)         | `#`      |

- **块注释三段式**：`/**` 独占首行，正文每行以 ` * ` 开头，` */` 独占末行。禁止 `/** 正文 */` 挤成一行。
- **Python docstring 三段式**：`"""` 独占首行、**正文一律从第二行开始**、`"""` 独占末行(单行内容同理)。禁止 `"""摘要...` 这种正文跟 `"""` 挤在同一行的写法。统一双引号 `"""`，**禁止** `'''`。
- **禁止把单行说明写成三引号字符串**：那在 Python 里是 no-op 表达式不是注释。单行说明用 `#`。
- **说明性注释写在被说明对象的上一行**，禁止写在下方。
- **注释篇幅：正文默认 1-2 行，硬上限 3 行**(`@param` / `@return` 等标签行不计入)。禁止在注释里写背景推演、方案权衡、为什么不选另一种做法、故障复盘 -- 这些写进 `docs/modules/` 下的模块文档或 commit message。
- **一条注释一行写完**：禁止把一句话折断换行，行尾不得是逗号 / 顿号 / 分号(`scripts/check.sh` 检查六拦截)。写不下说明这条注释太长，删减或改成每行一句、各自完整。
- **注释语言**：一律中文。
- **注释措辞：动作 + 对象 + 必要条件**，一句话说清做什么。动作词全项目统一(获取 / 读取 / 查询 / 创建 / 更新 / 删除 / 校验 / 核验 / 检查 / 过滤 / 转换 / 组装 / 解析 / 保存 / 限制 / 截取 / 降级 / 跳过 / 计算 / 汇总 / 对比 / 记录)，同一行为不得换着说法写。
- **禁止隐喻黑话**(信封 / 盒子 / 塞进 / 拆出 / 压成 / 喂给 / 吐出 / 搬运 / 留给下游 / 拼起来 / 灌进去 / 形状不符 / 收口 等)，`scripts/check.sh` 检查七直接 fail；落盘 / 口径 / 兜底 / 水位 / 通道 / 打包 等词非项目正式术语时也须改写。
- **抽象表达必须改成具体职责**：落一条 / 拍快照 / 种入 / 一路事件 / 人话字段 / 就地打进去 / 空转 / 吃一个报错 / 一等公民 / 哨兵 / 守门员 / 胶水层 / 承载器 / 分发器 / 魔法 / 仪式 / 管家 / 护城河 等词不得代替位置、输入、输出和行为影响；确属正式技术术语或业务术语时除外。
- **同一套措辞适用于日志文案、异常消息、用户可见提示与降级文案**，不做无谓中英混杂(`正在 live 核验` 写成 `正在核验`)。
- **删掉零信息注释**：只复述代码的注释(`// 获取 service`、`# 返回结果`)一律删除，留下的注释要说清"为什么"(为何降级 / 为何限制数量 / 为何覆盖字段)。

## 3. 文件头注释块(每个源码文件必须有)
每个源码文件顶部必须含以下三行(按上表的注释语法适配)，`scripts/check.sh` 全部校验：

```
<一到两句话说明本文件职责>
创建日期：YYYY-MM-DD
修改日期：YYYY-MM-DD
```

- **第一行直接写作用描述**：使用一到两句自然、具体的中文说明核心职责，不加"文件作用："、"文件职责："、"作用："等前缀标签，句尾不加句号。
- **描述必须准确具体**：不得只写"品牌"、"工具类"、"公共组件"等宽泛名词；不得罗列分页、创建、更新、删除、上传等全部能力；不得写架构角色、实现步骤、设计原因、修改历史、Bug 排查过程或本次变更内容。
- **日期行的冒号必须是中文全角**，禁止半角冒号。
- **已知日期必须严格使用 `YYYY-MM-DD`**；创建日期没有可靠依据时允许留空并在交付说明中列出，禁止编造。
- **创建日期只在新建文件时写入**，此后任何重构(含成批改注释)都不得改动；**修改日期**在本次真改了文件时(只改注释也算)更新为当天，未改动的文件不更新。
- 文件头**只写作用，不写实现**：禁止写实现细节、设计推演、查证结论。
- Java / Kotlin 的文件头 Javadoc/KDoc 放在**类声明上方**(文件物理顶部是 `package`/`import`)；类上有注解时放在**注解之上**。
- Python 文件首行加 `# -*- coding: utf-8 -*-`，置于文件头注释块之前。
- **C / C++ / Objective-C++**：本分支新增的源码文件用 `/** ... */` 文件头，首行写作用描述，再写两行日期；`scripts/check.sh` 不校验这些扩展名，靠人工遵守。上游已有文件不补文件头，见第 10.4 节。
- **例外：`.css` / `.scss` 文件不写文件头**，它们不写任何注释，见第 5 节的样式规则。
- **描述只写核心职责，禁止用 `--` 追加功能说明**：写 `用户登录页`，不写 `用户登录页 -- 用户名密码输入、前端校验与提交`。功能会变，描述跟着过期。`scripts/check.sh` 会拦。

## 4. 禁用字符(纯文本规则，`scripts/check.sh` 会校验)
- **禁止**弯角引号(中文弯引号)，统一用半角 `"` / `'` 或不加引号。
- **禁止**中文长破折号(EM DASH)，统一用半角双连字符 `--`。
- **禁止** Emoji 出现在代码、注释、文档、提交信息中；需图标用 SVG 或 icon 字体。

## 5. 结构与格式硬约束
- **分层架构**：对外提供 HTTP/RPC 接口且有持久化的服务强制三层架构，Controller -> Service -> Repository，禁止跨层(Controller 不直接调 Repository)；CLI、定时任务、数据处理脚本豁免。
- **强制大括号**：所有 `if`/`else`/`for`/`while`/函数体，即使只有一行也要 `{}`；完整代码块与相邻同级语句之间留空行(`} else {` 等续接行、块内首末行不要求)。
- **常量按需提取**：含义不直观(阈值、超时、重试次数、业务限额)、多处复用或属于可调配置的数字才提为具名常量(`MAX_RETRY_COUNT` 等)；`0`/`1`、下标、含义自明且只用一次的数字直接写。
- **键值/元素独占一行**：对象字面量每个键值一行带尾逗号；HTML/JSX 每个元素一行；禁止并排。
- **缩进**：默认 Tab；Python / Kotlin / Rust 4 空格、SQL / YAML / JSON 2 空格(见 `.editorconfig`)。行尾统一 LF。
- **样式不写注释**：`.css` / `.scss` 文件与 Vue SFC 的 `<style>` 块内禁止出现任何注释，含文件头；样式意图由 class 名与 CSS 自定义属性命名表达，设计决策写进模块文档。`scripts/check.sh` 检查九会拦。
- **import 排版**：顺序固定为第三方值 import、项目内值 import、全部 type import、常量与其余代码，组间空一行；type 一律用 `import type`，**禁止把 type import 混进值 import 中间**。`scripts/check.sh` 检查十会拦。
- **元素多行书写**：模板里所有元素属性各占一行、文本单独占一行、结束的 `>` 或 `/>` 单独占一行，同一父元素下相邻子元素之间空一行；只有组件自闭合，`div`、`span`、`iframe`、`button` 等原生标签永远成对出现。TS/JS 里同一数组的相邻元素之间空一行，对象内部键值对不空行。排版只改格式，不动顺序、命名、属性与业务逻辑。
- **测试代码放各生态标准位置**：构建工具不强制的语言（前端、Python、Node）集中放所在应用的 `tests/`（多应用仓库为 `apps/<应用名>/tests/`），禁止 `src/utils/foo.test.ts` 这种就近放置。例外只有 Go(`xxx_test.go` 必须同目录)、Java/Kotlin(构建工具固定读 `src/test`)与 Rust(单元测试写在源码末尾的 `#[cfg(test)]` 模块，集成测试放 `tests/`)。`scripts/check.sh` 检查十一会拦。
- **目录结构**：新项目单应用根目录即应用，按语言生态标准布局；多应用用 `apps/<应用名>/` + `packages/<库名>/`；已有项目保持原目录。
- **Rust**：迭代器适配器链按语言惯例允许，一条链只做一件事；非测试代码禁止 `.unwrap()`，`unsafe` 块上方写 `// SAFETY:` 说明，交付前 `cargo fmt --check` 与 `cargo clippy --all-targets -- -D warnings` 通过。`scripts/check.sh` 检查十五会拦 unwrap。
- **压测分级**：新增或改动对外接口、写操作、批量导入导出时必须提供压测脚本和压测报告，脚本放 `test_cases/stress/`，报告放 `test_cases/stress/report.md`；其余情况在 `test_cases/stress/README.md` 写明 '压测：不适用' 及理由。阈值写进脚本由 k6 自动判定。项目存在 `test_cases/` 即检查，`scripts/check.sh` 检查十二会拦。
- **前端 index 化**(只约束本分支新增的独立前端模块，上游 Web 界面 `src_assets/common/assets/web` 保持上游结构)：`types` / `store` / `constants` 一律 `index.ts` 做再导出、实体放 `modules/`；`permission` 放 `src/` 下；`src/components` 下的全局组件全部在 `main.ts` 注册。
- **单一入口**：一项能力对外只暴露一个入口模块，底层实现不许被入口之外的地方直接 import(例如认证只能经由 `composables/useAuth`，不许直接引 `utils/auth`；Controller 不许直接引 Mapper)。受保护关系写在项目根 `.import-boundaries`，`scripts/check.sh` 检查八会拦。绕过入口的调用通常也能跑通，但入口层的缓存、鉴权刷新、错误处理会对它全部失效。
- **集合处理一律显式循环**：禁止 Python 推导式与生成器表达式、`map()` / `filter()` / `reduce()`、海象运算符；禁止 Java Stream、`forEach` 回调与 `Optional` 链；禁止 Kotlin 集合函数链(`Flow` 操作符除外)与 JS/TS 的 `map` / `filter` / `flatMap` / `reduce` / `forEach`(JSX 渲染列表时单独一次 `.map` 除外)；禁止 Go 自写泛型 `Map` / `Filter` 与 `samber/lo`；禁止嵌套三元。不合规的数据用 `continue` 提前跳过，清洗后的值先存变量再判断。查找类单次调用(`find` / `some` / `any` / `first`)与排序的 key lambda 允许。`scripts/check.sh` 检查十三会拦。
- **Python 类型注解**：所有函数的参数与返回类型都要写(`self` / `cls` 除外)，没有返回值写 `-> None`，`__init__` 也不例外。`scripts/check.sh` 检查十四会拦。

## 6. 代码编写与组织规范
以下规则默认适用于所有新写和修改的源码，不需要用户另行提出"整理代码"。

- 静态 import 位于语言允许的顶部区域；动态 `import()` 保留在实际加载位置。
- 同类类型、常量、状态和配置优先集中定义，但不得改变初始化顺序、顶层副作用和注册顺序。
- 文件按文件头、package/静态 import、类型、常量与配置、组件或类定义、状态、派生状态、初始化与生命周期、业务方法、最终提交或保存操作的顺序组织。
- 业务方法按页面展示顺序或执行流程排列；`submit`、`save`、`launch` 等最终操作放在相关流程之后。
- Vue `<script setup>` 优先按静态 import、类型、常量、组件定义、状态、computed、生命周期、业务流程方法、最终提交方法排列。
- 函数参数列表、调用参数、对象字面量、数组字面量和返回对象内部不得插入大段解释性注释。
- 删除历史 Bug、调试过程、实测记录和零信息注释；有业务含义的常量、类型和字段按需注释，不机械补注释。
- 修改已有代码时，无法证明移动前后行为一致就保留原位置。
- 用户只要求整理代码或统一注释时，禁止修改业务逻辑、接口调用、数据结构、返回值、字段名、函数名、变量名、API 参数和组件交互；禁止借机合并函数、抽取工具函数、删除业务代码或修复未获授权的 Bug。
- 委派实现任务时，任务说明必须内联代码组织规则；整理已有代码时还要内联允许修改项、禁止修改项和验证要求。
- 完成后检查 diff，并实跑格式化、规范校验和相关测试。

## 7. 开发交流
- 默认使用自然、专业的简体中文；代码、命令、API、文件路径和正式技术术语保持原样。
- 先说结果，再提供必要原因、证据和影响；同一个结论只说一次，不复述用户需求。
- 减少"让我先看看""接下来我将"等准备动作播报，子任务进度按第 7.2 节发送。
- 不使用"一等公民""守门员""胶水层"等抽象或比喻表达代替具体职责，改为说明位置、输入、输出和行为影响。
- 结果汇报与进度使用下方模板；审视规范、代码审查、方案讨论在有两个以上问题或需要用户决定时，使用 "问题描述 / 存在的隐患 / 解决方案" 三段式编号列表，每个问题占一个编号；日常问答使用自然段。
- 不展示工具名、执行器标签、内部状态和推理过程。
- 需求清晰、修改可逆且没有真实产品取舍时直接执行；产品、架构、兼容性、破坏性操作或权限扩张仍须确认。
- 执行任务前，需要按照下面的格式进行答复：

  ```json
  任务列表如下：
  
  开发中：
  - xxxx：xxxxx
  - xxxx：xxxx
  
  待开发：
  - xxx：xxx
  - xxx：xxxxx
  
  已完成：
  - xxx：xxx
  ```
- 排查问题的答复时，需要按照下面的格式进行答复：

  ```json
  一句话总结.... 具体如下：
  
  ---------------------------------------
  
  问题描述：xxxxx
  存在的隐患：xxxxxx
  解决方案：xxxxx
  
  ---------------------------------------
  
  问题描述：xxxxx
  存在的隐患：xxxxxx
  解决方案：xxxxx
  ```

### 7.1 固定状态词
工作或检查状态只用以下 10 个词，每个状态必须对应明确范围，不得用 "已" 加其他动词替代。

- 已完成：所述范围的动作全部结束，没有已知结果否定完成；不代表已验证。
- 部分完成：只完成一部分，必须列出未执行和执行失败的部分。
- 未开始：所述范围内尚未执行任何动作。
- 进行中：动作已经开始，尚未结束。
- 已验证：指定检查实际执行并通过，写明方法、结果与范围。
- 未验证：明确知道指定检查未执行，写明原因。
- 失败：动作或检查的结果不符合要求，引用关键失败输出。
- 跳过：有意不执行，写明原因。
- 阻塞：缺少条件而无法继续，写明缺少的条件。
- 未确认：事实、检查记录或结果证据不足，写明确认方法。

工作状态与验证状态分开表述。必需检查未执行或失败时，不得写整项任务 "已完成"。同一对象存在已知失败时，必须写明失败及其影响，不得用 "已完成，未验证" 覆盖。只有明确知道检查未执行时写 "未验证"，缺少记录时写 "未确认"。

### 7.2 子任务进度
任务清单一项完成、一次验证跑完或遇到阻塞时，写一行进度，状态词按实际情况选择：

```text
<状态词>：<动作><对象>。
```

### 7.3 整个任务的结果汇报
首句写状态、完成范围与结果。无内容的节删除，验证只保留实际适用的行，节名固定：

```markdown
<状态词>：<完成范围与结果>。

**改动**

- <一条改动一行，写 `路径`>。

**验证**

- 已验证：<检查方法与范围> -- <结果>。
- 未验证：<未执行的检查与范围> -- <原因>。
- 失败：<检查方法与范围> -- <关键失败输出原文>。
- 未确认：<缺少证据的检查或结果> -- <确认方法>。

**未做**

- <范围内没有执行的事> -- <原因>。

**待确认**

- <由用户决定的事项或来源缺少的事实，一条一行>。
```

检查未执行或失败写在 "验证"，其他未执行事项写在 "未做"。代码证据写 `路径:行号`，提交证据写提交号，命令证据写完整命令。读取资料不代表运行验证，不编造事实或结果。

### 7.4 分析三段式
仅在审视规范、代码审查、方案讨论有两个以上问题或需要用户决定时使用，每个问题按以下三段写在同一编号内：

1. **问题描述**：具体问题及可定位依据。

   **存在的隐患**：不修改会导致的具体后果。

   **解决方案**：修改动作与位置；需要用户选择时列编号选项，每项写动作与后果，推荐项放第一并标 "（推荐）"。

## 8. 变更类型闸门(动手前先判定本次属于哪一类)

| 变更类型 | 模块文档 | 测试要求 | 编码前置 |
| --- | --- | --- | --- |
| 新模块 / 新功能 | **必写**模块文档（单应用 `docs/modules/<模块>.md`、多应用 `docs/modules/<应用名>/<模块>.md`），评审通过后再编码 | 用例文档 + 实跑全绿 + 按第 5 节提供压测脚本或不适用说明 | 需求边界、入参出参、异常场景逐个问清，没问清不许开写 |
| 需求变更 | **改已有文档**对应小节，失效行为标注作废 | 改用例 + 全量回归 | 确认影响面、上下游依赖与兼容性 |
| Bug 修复 | 不写；文档与实现不符时回改 | **先写复现测试并确认它失败，再改实现**；复现测试代码放该生态标准测试位置，用例说明写进 `test_cases/regression/`（多应用为 `test_cases/<应用名>/regression/`） | 定位根因，禁止只治症状 |
| 重构 | 不动 | 现有测试全绿，**禁止修改断言、删用例、放宽阈值** | 证明改动前后行为等价 |
| 依赖升级 / 配置 | 不写 | 冒烟通过 | 记录版本变化与已知风险 |

- 判定不了就按更严格的一档执行。
- 编码前检查 CI：项目里没有 CI 配置(`.github/workflows/`、`.gitlab-ci.yml`、`Jenkinsfile` 等)且本文件没有 `CI：不需要` 这一行时，先问用户是否需要 CI；用户答不需要就立刻在本文件写一行 `CI：不需要（确认日期：YYYY-MM-DD）`，之后的会话不再询问。
- 任务分支一律 `feature/<任务>`，写代码一律在 `agents/feature/<任务>-<n>`，变更类型只决定闸门，不决定分支名。

## 8.1 提交粒度
- **一个任务交付时整理为一个 commit**，多个不相干的改动不许塞进同一次提交。
- 重构与功能修改分开提交；纯格式化的批量改动单独一个提交并注明"仅格式化，无行为变更"。
- 判据：提交信息需要用"同时还"、"顺便"连接，说明应该拆开。

## 9. 常用命令
```bash
make ci-local    # 推送前必跑：本机复现 GitHub CI(规范校验、提交信息扫描、macOS 构建与单元测试)，pre-push 钩子自动执行
make verify      # 交付前总闸门：增量规范校验 + 测试(全绿才算完成)
make verify-all  # 全量闸门：全量规范校验 + 测试；存量违规清零前不会通过，只用于观察
make lint        # 仅规范校验，只查相对已合入上游提交的改动，并校验 workflow 清单(禁用字符/文件头/注释语法/注释篇幅/注释黑话/必需文件/命名/模块边界/样式注释/import 排版/测试位置/压测/集合写法/类型注解/错误处理)
make lint-all    # 仅规范校验，全量扫描
make check       # 仅跑测试：Vitest + macOS 原生构建(cmake-build-ci/) + test_sunshine
```

> 克隆后执行一次 `git config core.hooksPath scripts/hooks` 启用 `pre-push` 钩子：推送任何分支都先跑 `make ci-local`。云端 CI 是二次确认，本地钩子才是拦截点。
> CI：`.github/workflows/verify.yml`，汇总 job 名为 `ci`；独立验证 workflow 的检查名为 `independent-verification`。

## 10. 项目概况
### 10.1 定位
本仓库是 DeskLink 维护的 Sunshine 分支(fork 自 SunshineStream/Sunshine，许可证 GPL-3.0)，用于 macOS 被控端延迟优化(DeskLink `docs/prd.md` 3.12)与 macOS 防窥模式(`docs/prd.md` 3.10)。它以独立实例 `desk-link-sunshine` 运行，只监听 127.0.0.1，由 DeskLink 的 desk-link 服务管理。需求与取舍以 DeskLink 仓库的 `docs/prd.md`、`docs/decisions.md`、`docs/notes.md` 为准，模块文档见 `docs/modules/`。

### 10.2 默认分支与上游同步
- 默认分支 `master`；远端 `origin` 为 CharlesHYF/desk-link-sunshine，`upstream` 为 SunshineStream/Sunshine。
- 同步上游：只合并上游 `master` 上的提交或发布标签，走正常任务流程：在 `agents/feature/upstream-sync-<版本>-<n>` 上 `git merge <上游标签>`，验证后合并进 `feature/upstream-sync-<版本>`，再对 `master` 开 PR。禁止 rebase `master`，禁止 squash 上游提交。
- 冲突处理：`AGENTS.md`、`Makefile`、`scripts/`、`.github/workflows/`、`.editorconfig` 以本分支为准；`.gitattributes`、`.gitignore` 保留上游内容后再保留本分支追加的段落；本分支删除的上游 workflow 保持删除；上游新增的 workflow 一律删除，`make lint` 的 workflow 清单检查会拦截遗漏。
- 改动保持小而隔离：新逻辑优先放进本分支新增、命名清晰的文件(如 `src/platform/macos/desklink_*.mm`)，上游文件里只保留最少的调用点；每处上游文件改动登记在对应模块文档里，同步上游时逐项核对。
- 准备回馈上游的改动按上游约定编写(第 10.4 节)，与只属于本分支的改动分开提交。

### 10.3 构建与测试
- 交付闸门只覆盖 macOS：`make ci-local`、`make verify` 与 `verify.yml` 只在 macOS 上构建与测试；Linux、FreeBSD 构建不在本分支范围内。
- Windows 只产出 DeskLink 内置组件：`build-windows.yml` 在 windows-2022 上用 MSYS2 UCRT64 构建 x64 lite 便携目录(根目录 `sunshine.exe`，`tools/sunshinesvc.exe`)，上传为 artifact `desk-link-sunshine-windows-amd64-lite`，不跑单元测试，不属于 `ci` 检查，做法见 `docs/modules/windows-build.md`。
- 交付标记：构建产出 `desklink-sunshine.json`(Windows 在 `sunshine.exe` 同级，macOS 在 `Sunshine.app/Contents/Resources/`)，记录来源、完整提交哈希与已带上的功能；功能列表集中维护在 `cmake/packaging/desklink_marker.cmake` 的 `DESKLINK_SUNSHINE_FEATURES`。
- Homebrew 依赖：`boost ccache cmake icu4c@78 miniupnpc ninja openssl@4 opus pkgconf qtbase qtsvg`；Node.js 24 与 npm。
- `scripts/test.sh`(即 `make check`)：先跑 Web 界面 Vitest(`npm test`)，再按上游 `ci-macos.yml` 的参数用 Ninja 配置并构建到 `cmake-build-ci/`(`BUILD_DOCS=OFF`、`BUILD_TESTS=ON`、`BUILD_WERROR=ON`、Release，装了 ccache 时自动启用)，最后运行 `cmake-build-ci/tests/test_sunshine`。
- 本机首次全量配置与构建约 5 分钟(10 核 Apple Silicon，含下载上游预编译 FFmpeg)，之后靠 Ninja 增量构建与 ccache 缩短。
- `test_sunshine` 的托盘截图用例需要屏幕录制权限：CI 用 LizardByte/tray 的 `configure-macos-screen-recording` action 配置，本机首次运行时按系统提示授权终端。
- 本机装有 Homebrew `ffmpeg` 也可以直接构建：`cmake/compile_definitions/common.cmake` 把 Boost 的 include 目录放在预编译 FFmpeg 目录之后，回归用例 `tests/unit/test_ffmpeg_headers.cpp` 校验头文件与静态库主版本一致。

### 10.4 上游代码约定(修改上游文件时遵守，摘自上游 AGENTS.md)
- C/C++/Objective-C++ 遵循 `.clang-format`；改完原生代码后执行 `uv sync --locked` 与 `uv run --locked lb-update-clang-format`，只保留与本次改动相关的格式变化，禁止整仓格式化。
- 上游文件里的声明用 doxygen 注释(`@brief` / `@param` / `@return`，行内注释用 `///<`)，注释语言跟随所在文件(上游文件用英文)，便于回馈上游；本分支新增文件按本文件第 2、3 节写中文注释与文件头。
- 原生测试用 GoogleTest：测试文件引用 `tests/tests_common.h`，不直接引用 `<gtest/gtest.h>`；include 依次分组为 test、standard、lib、local，组间空一行；新增或修改的方法补回归测试，放在 `tests/unit/` 对应位置。
- 本地化只改 `en`，不改其他语言。
- 上游 AGENTS.md 要求在 issue 与 PR 里写 AI 署名，本分支不采用，以第 0 节的禁止 AI 署名为准。

### 10.5 CI 与合并条件
- CI：需要，只在 macOS 上构建与测试(确认日期：2026-12-05)。`verify.yml` 的规范校验与提交信息扫描跑在 ubuntu-latest，构建与单元测试跑在 macos-15，汇总 job 名为 `ci`；独立验证 workflow 的检查名为 `independent-verification`。
- CI 各 job 与 `make ci-local` 调用同一个 `scripts/ci-local.sh` 的对应步骤：规范校验只查相对已合入上游提交(`git merge-base HEAD upstream/master`)的改动，提交信息扫描排除目标分支与上游已有的提交。
- 允许存在的 workflow：`verify.yml`、`independent-verification.yml`、`ci-macos.yml`、`build-windows.yml`。`build-windows.yml` 是本分支新增的 Windows 组件构建，推送 `master`、`feature/**`、`agents/**` 或手动触发时运行。`ci-macos.yml` 是上游文件，只有 `workflow_call` 触发且没有调用方，不会运行；保留它是因为 `tests/CMakeLists.txt` 与 `tests/integration/test_boost_version_consistency.cpp` 读取它。
- 已删除的上游 workflow(26 个)：`_codeql.yml`、`_common-lint.yml`、`_release-notifier.yml`、`_top-issues.yml`、`_update-changelog.yml`、`_update-docs.yml`、`_update-flathub-repo.yml`、`_update-homebrew-repo.yml`、`_update-pacman-repo.yml`、`_update-winget-repo.yml`、`ci-alpine.yml`、`ci-archlinux.yml`、`ci-cloudsmith.yml`、`ci-copr.yml`、`ci-flatpak.yml`、`ci-freebsd.yml`、`ci-homebrew.yml`、`ci-linux.yml`、`ci-powershell.yml`、`ci-release.yml`、`ci-web.yml`、`ci-windows.yml`、`ci.yml`、`localize.yml`、`publish-artifacts.yml`、`publish-screenshots.yml`。
- Ruleset：仓库是公开仓库，可以使用 ruleset。GitHub Actions 在本 fork 上目前处于禁用状态；启用 Actions 与配置 `master` 的 ruleset(`tools/team/setup_github.sh CharlesHYF/desk-link-sunshine --apply`，required checks 为 `ci` 与 `independent-verification`)由项目负责人审核后执行。未配置前 AI 只发起 PR，不合并 `master`。

### 10.6 存量违规基线
- 接入前全量校验 236 处，接入提交后 206 处，分布与收敛计划见 `docs/charles-coding-baseline.md`。
- 增量闸门不阻塞上游文件的存量违规；改到上游文件时，能顺手修正的注释违规随改动修正，不能改的把该文件加进 `.checkignore`，并在提交信息里写明"上游文件，保持上游风格以便合并上游版本"。
- 本分支新增的文件必须零违规。

---
> 硬约束以本文件为准；未覆盖的细则(各语言格式化工具、测试框架、SQL/日志/DevOps 规范等)见 charles-coding Skill 的 `skills/charles-coding/` 下 `rules/`、`languages/`、`stacks/`、`domains/` 分册。
