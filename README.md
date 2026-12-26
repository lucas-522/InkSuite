<p align="center">
  <img src="docs/icons/InkTeX.png" width="88" alt="InkTeX">
  <img src="docs/icons/InkBoard.png" width="88" alt="InkBoard">
  <img src="docs/icons/InkTutor.png" width="88" alt="InkTutor">
</p>

<h1 align="center">InkSuite</h1>
<p align="center">在 Mac 或 Windows 上手写推导、校对 LaTeX、整理作业。卡住时，把正在写的这几行交给助教看。</p>

> **Windows x64 · beta.8 公开预览版**　[安装包 EXE](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8-win.1/InkSuite-1.0.0-beta.8-win.1-x64-Setup.exe) · [免安装 ZIP](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8-win.1/InkSuite-1.0.0-beta.8-win.1-x64-Portable.zip) · [发布说明与 SHA-256 校验](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.8-win.1)
>
> [Windows 图文指南](https://github.com/lucas-522/InkSuite/blob/v1.0.0-beta.8-win.1/docs/Windows.md) 介绍数位板试写、AI 接入、按题辅导和快照恢复。程序内按 **F1** 也能查看。安装包尚未签名，请先校验文件。Windows 代码在 [windows 分支](https://github.com/lucas-522/InkSuite/tree/windows) 独立维护，下文介绍 macOS 版。

| 应用 | 用途 | 快捷键 |
| --- | --- | --- |
| **InkTeX** | 分题整理公式、中文说明与插图，导出 TeX 和 PDF | ⌘S 保存副本，⌘P 导出 PDF |
| **InkBoard** | 直接进入大黑板，边写边预览公式，和作业页共用一份草稿 | ⌘B 切换视图，⌘D 打开草稿本 |
| **InkTutor** | 悬浮窗显示公式和提示，可发文字问题或请它看当前笔迹 | 在编辑器里按 ⌘J，或点草稿本的「辅导」 |

手写公式识别、中文识别、预览和排版都可以在本机完成。AI 辅导默认关闭，可单独启用。

## 安装测试版

**1.0.0-beta.8 测试版。** 本版修复选择对话后「提问」按钮仍为灰色的问题。新版支持 Antigravity CLI 主动看图、文字回复和停笔点评。ChatGPT 额度不足时可手动切换。三款应用须整套更新。

[下载 InkSuite v1.0.0-beta.8 · Apple Silicon DMG](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8/InkSuite-1.0.0-beta.8-arm64.dmg)　·　[发布说明与 SHA-256 校验文件](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.8)

1. 在 Apple Silicon Mac 上使用 macOS 14 或更高版本。打开 DMG，把 **InkSuite 整个文件夹** 拖到右侧「应用程序」，复制完成后推出磁盘映像。
2. 无需另装 Python、MacTeX 或 Codex CLI。打开 InkTeX 就能离线手写、识别和导出 PDF。升级前请退出旧版并保存 JSON 副本。
3. 在「应用程序 → InkSuite」中打开 InkTeX。测试版使用本地临时签名，未经 Apple 公证。首次打开可能被 macOS 拦截，请核对来源并参阅 [Apple 的安全提示](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

## 从源码构建（仅开发者需要）

在 Apple Silicon Mac 上构建，需要 macOS 14 或更高版本、Xcode Command Line Tools、Homebrew Python 3.13、Node.js 22.12 或更新版。

```sh
git clone https://github.com/lucas-522/InkSuite.git
cd InkSuite
brew install python@3.13 node
make setup
make build
open dist/InkSuite/InkTeX.app
```

首次运行 `make setup` 会从 npm、PyPI、GitHub 和 Hugging Face 下载依赖。公式识别模型、独立 Python 和 Codex CLI 按固定版本下载并校验 SHA-256。后续可以离线运行 `make build`。

构建产物在 `dist/InkSuite/`。三个应用要保持在同一文件夹，建议整目录移动。应用使用本地临时签名，没有 Apple 公证。

## 试写一道题

1. 打开 InkTeX，在左下角点「查看示例作业」，或直接在中间写下公式。
2. 按 **⌘B** 切到大黑板。停笔后核对识别结果，按 **⌘↩** 加入作业。双击公式可放大。
3. 按 **⌘D** 打开独立的草稿本。自由推演时只保存笔迹，按 **R** 圈选要识别的部分。
4. 按 **⌘J** 打开 InkTutor。选好接入方式，再点「看一眼」。只想提个问题时展开「提问」，输入文字后按回车。
5. 回作业页，按 **⌘S** 保存带笔迹的 JSON 副本，再导出 TeX 或 PDF。

更多操作见 [手写、数位板与排版指南](docs/InkTeX.md)。

## 选择辅导方式

首次启动 InkTutor 会弹出配置窗口，也可以点右上角 **AI** 修改。各接入方式互斥，失败后不会自动切换服务或补发本机队列。

| 方式 | 如何启用 | 数据去向 |
| --- | --- | --- |
| 仅本机（默认） | 无需账号。需要另行运行[本地辅导程序](docs/InkTutor.md)才能得到回复 | 问题和手动查看请求进入本机队列 |
| ChatGPT 订阅 | 选择订阅，点击「登录 ChatGPT」，按[登录说明](https://developers.openai.com/codex/auth/)在浏览器完成授权。已有默认 Codex 登录可复用 | 每次独立调用 `codex exec`，受账号权限和 Codex 额度限制 |
| OpenAI API Key | 输入自己的密钥和支持图像的模型，默认 [gpt-5.4-mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini) | 通过 [Responses API](https://developers.openai.com/api/docs/guides/images-vision) 发送，使用 API 账户单独计费 |
| DeepSeek API | 输入 DeepSeek 密钥，默认 [deepseek-flash](https://api-docs.deepseek.com/zh-cn/guides/vision/) | 直接发送给 DeepSeek，按该服务计费 |
| Gemini API | 输入 Gemini API 密钥，默认 [gemini-helium](https://ai.google.dev/gemini-api/docs/openai) | 直接发送给 Google，按 API 账户计费 |
| Gemini Desktop | 安装 Google Gemini Mac，点「看一眼」或提问 | 交给桌面应用，需在 Gemini 确认发送，回复留在 Gemini。仅限手动，不附题 |
| Google Antigravity · 直连（CLI） | 安装并登录 [Google 官方 CLI](https://antigravity.google/docs/cli/headless/)，选择直连并保存 | InkTutor 主动提交给 Google 并接收回复，使用 CLI 账号额度，关闭额外 AI 积分 |
| Google Antigravity · 本机 MCP | 在目标客户端配置 [本机 MCP 并配对](docs/InkTutor.md#gemini-desktop-和本机助手) | 助手主动接收并回写，可能使用云端模型 |
| Qoder 等助手 | 选择对应入口复制配置并配对 | 需支持 stdio MCP、图片和主动取件，配对独立于 Antigravity |

- ChatGPT 订阅或 OpenAI API 请求失败时，点「换用 Google 直连…」可进入备用设置。不会自动重发。详见[切换说明](docs/InkTutor.md#chatgpt-额度不足时换用-google)。
- 自动辅导默认关闭。「提问」发送本次文字，「看一眼」发送草稿本可见范围的笔迹图。关掉草稿本会阻止查看。API 和订阅请求默认相互独立，外部助手可能保留上下文。可在「辅导设置」建立题目，勾选后同一题的目标、限制、教学偏好和最近 5 条摘要会随联网请求发送。
- InkTutor 从保存的笔画重绘图片，无需录屏。它不会抓取其他窗口。联网前请移开无关的笔迹。
- API 密钥按服务分别保存在 macOS 钥匙串中，可在同一设置页删除。订阅入口由 Codex CLI 管理登录，InkTutor 不读取账号令牌。
- 模型回复可能包含识别或推理错误。请对照原稿检查上下标、分式、符号以及推导的前提。

### 停笔时自动点评

1. 选好订阅、Antigravity 直连、API Key 或正在接收请求的 MCP 助手。按 **⌘D** 打开草稿本，再点悬浮窗的「自动」并确认。
2. 在前台草稿窗口写一段。默认「均衡」停笔约 8 秒后检查，按纠错及连续静默调整间隔，每小时最多 15 次。另有「节省」与「陪练」。切换模式、重启或重新开启会沿用最近一小时用量。平移、缩放和切走窗口会取消等待。
3. 没有值得提醒的地方时自动点评会保持安静，手动「看一眼」会给出反馈。半秒内的重复查看可合并。**自动请求即使没有显示新提示，也可能产生费用或消耗订阅额度。**
4. 点「停止」或关闭草稿本可结束本轮。切换设置、请求失败或用完次数也会停止。已发出的请求无法撤回。更多说明见 [InkTutor 指南](docs/InkTutor.md)。

## 可选的本机对话

独立安装默认使用通用辅导。配置了本机对话适配器的用户可以在同一个悬浮窗切换各自的历史、队列、题库和统计。接入由外部对话明确启动，接管期间不调用订阅或 API。注册文件、账号和历史不会随发布包分发。详见 [辅导设置](docs/InkTutor.md)。

## 本机文件

数据在 `~/Library/Application Support/InkSuite/`。当前作业保存在 `draft.json`，跨作业的草稿本在 `scratch.json`，最近 24 条提示和本机队列在 `Tutor/`。「文件」菜单可恢复作业和草稿本快照，各保留最近 12 份。题库和统计保存在 `Tutor/lessons.json` 和 `Tutor/activity.json`。重要作业请另存副本。套件使用独立目录，旧版 InkTeX 作业可通过 JSON 副本打开。

## 开发与验证

```sh
make test     # 源码测试、合成笔迹识别、离线服务模拟和 Swift 画布测试
make smoke    # 检查签名和原生依赖，用内置运行环境验证识别、TeX 和多页 PDF
make package  # 构建、验收并生成 dist/InkSuite-macOS.zip
make dmg      # 创建 Apple Silicon DMG，挂载检查并生成 dist/SHA256SUMS
```

- [InkTeX](apps/InkTeX) 使用 Swift、WebKit、Apple Vision、ONNX Runtime 和 KaTeX。
- [InkBoard](apps/InkBoard) 启动同目录的编辑器并请求黑板视图，避免两个进程同时写作业。
- [InkTutor](apps/InkTutor) 负责悬浮窗、笔迹裁切、AI 接入和本机队列。测试不要求登录，也不消耗模型额度。

### PDF 和 TeX

内置 PDF 排版使用 [KaTeX 支持的数学命令](https://katex.org/docs/supported)、macOS WebKit 和 PDFKit，支持中文、公式、矢量插图和 A4 分页。公式超宽或单块内容超高时会提示拆分。另行导出的 TeX 源文件可交给 XeLaTeX 编译，字体、间距和分页可能有所不同。

## 许可与致谢

`lucas-522` 的原创部分采用 [MIT + NO CLAUDE（MITNC-1.0）](LICENSE)。该许可排除 Anthropic 及第 2 条所列的其他主体，允许其余使用者在遵守条款的前提下商用这些原创部分。第三方组件和模型各自适用原有许可。

[Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 由 Wei Zhuo 提供，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 许可使用。模型有非商业限制，构建脚本会保留原始说明和许可。仓库不包含模型权重。

发布包内置 [CPython 3.13.18](https://github.com/astral-sh/python-build-standalone/releases/tag/20261215) 和 [Codex CLI 0.179.0](https://github.com/openai/codex/releases/tag/rust-v0.179.0)。Python 依赖许可在应用内 `Contents/Resources/python/licenses`，Codex 的 Apache-2.0 许可和声明位于 InkTutor 的 `Contents/Resources/codex.LICENSE` 和 `codex.NOTICE`。

[KaTeX](https://github.com/KaTeX/KaTeX)、[ONNX Runtime](https://github.com/microsoft/onnxruntime) 与其他依赖保留各自的许可。
