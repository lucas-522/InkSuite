<p align="center">
  <img src="docs/icons/InkTeX.png" width="88" alt="InkTeX">
  <img src="docs/icons/InkBoard.png" width="88" alt="InkBoard">
  <img src="docs/icons/InkTutor.png" width="88" alt="InkTutor">
</p>

<h1 align="center">InkSuite</h1>
<p align="center">在 Mac 上手写推导、校对 LaTeX、整理作业。卡住时，把正在写的这几行交给助教看。</p>

| 应用 | 用途 | 快捷键 |
| --- | --- | --- |
| **InkTeX** | 分题整理公式、中文说明与插图，导出 TeX 和 PDF | ⌘S 保存副本，⌘P 导出 PDF |
| **InkBoard** | 直接进入大黑板，边写边预览公式，和作业页共用一份草稿 | ⌘B 切换视图，⌘D 打开草稿本 |
| **InkTutor** | 悬浮窗显示公式和提示，可发文字问题或请它看当前笔迹 | 在编辑器里按 ⌘J，或点草稿本的「辅导」 |

手写公式识别、中文识别、预览和排版都可以在本机完成。AI 辅导默认关闭，可单独启用。

## 安装测试版

[下载 InkSuite v1.0.0-beta.1 · Apple Silicon DMG](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.1/InkSuite-1.0.0-beta.1-arm64.dmg)　·　[发布说明与 SHA-256 校验文件](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.1)

1. 在 Apple Silicon Mac 上使用 macOS 14 或更高版本。打开 DMG，把 **InkSuite 整个文件夹** 拖到右侧「应用程序」，复制完成后推出磁盘映像。
2. 使用 [Homebrew](https://formulae.brew.sh/formula/python@3.13) 安装 Python 3.13（`brew install python@3.13`）。识别模型和 Python 依赖已经随包提供。若需导出 PDF，另装 [MacTeX](https://tug.org/mactex/)。
3. 在「应用程序 → InkSuite」中打开 InkTeX。测试版使用本地临时签名，未经 Apple 公证。首次打开可能被 macOS 拦截，请核对来源并参阅 [Apple 的安全提示](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

## 从源码安装

在 Apple Silicon Mac 上构建，需要 macOS 14 或更高版本、Xcode Command Line Tools、Homebrew Python 3.13、Node.js 22.12 或更新版。导出 PDF 还需安装 [MacTeX](https://tug.org/mactex/)，包含 XeLaTeX、ctex、Fandol 和 TikZ。

```sh
git clone https://github.com/lucas-522/InkSuite.git
cd InkSuite
brew install python@3.13 node
make setup
make build
open dist/InkSuite/InkTeX.app
```

首次运行 `make setup` 会从 npm、PyPI 和 Hugging Face 下载依赖。公式识别模型约 162 MB，按固定版本下载并逐文件校验 SHA-256。后续可以离线运行 `make build`。

构建产物在 `dist/InkSuite/`。三个应用要保持在同一文件夹，建议整目录移动。应用使用本地临时签名，没有 Apple 公证。运行时请保留 Homebrew 的 Python 3.13。

## 试写一道题

1. 打开 InkTeX，在左下角点「查看示例作业」，或直接在中间写下公式。
2. 按 **⌘B** 切到大黑板。停笔后核对识别结果，按 **⌘↩** 加入作业。双击公式可放大。
3. 按 **⌘D** 打开独立的草稿本。自由推演时只保存笔迹，按 **R** 圈选要识别的部分。
4. 按 **⌘J** 打开 InkTutor。选好接入方式，再点「看一眼」。只想提个问题时展开「提问」，输入文字后按回车。
5. 回作业页，按 **⌘S** 保存带笔迹的 JSON 副本，再导出 TeX 或 PDF。

更多操作见 [手写、数位板与排版指南](docs/InkTeX.md)。

## 选择辅导方式

点 InkTutor 右上角 **AI**。三种模式互斥，失败后不会切换服务、重试计费或补发之前的队列。

| 方式 | 如何启用 | 数据去向 |
| --- | --- | --- |
| 仅本机（默认） | 无需账号。需要另行运行[本地辅导程序](docs/InkTutor.md)才能得到回复 | 问题和手动查看请求进入本机队列 |
| ChatGPT 订阅 | 安装 [Codex CLI](https://developers.openai.com/codex/cli/)，在终端运行 `codex login`，选择 [ChatGPT 登录](https://developers.openai.com/codex/auth/)，再在小窗选择订阅 | 每次独立调用 `codex exec`，受账号权限和 Codex 额度限制 |
| OpenAI API Key | 输入自己的密钥和支持图像的模型，默认 [gpt-5.4-mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini) | 通过 [Responses API](https://developers.openai.com/api/docs/guides/images-vision) 发送，使用 API 账户单独计费 |

- 两个联网入口只在你操作后发送。「提问」发送本次文字，「看一眼」发送草稿本可见范围的笔迹图。关掉草稿本会阻止查看。每次提问相互独立。
- InkTutor 从保存的笔画重绘图片，无需录屏。它不会抓取其他窗口。联网前请移开无关的笔迹。
- API 密钥保存在 macOS 钥匙串中，可在同一设置页删除。订阅入口由 Codex CLI 管理登录，InkTutor 不读取账号令牌。
- 模型回复可能包含识别或推理错误。请对照原稿检查上下标、分式、符号以及推导的前提。

## 本机文件

数据在 `~/Library/Application Support/InkSuite/`。当前作业保存在 `draft.json`，跨作业的草稿本在 `scratch.json`，最近 24 条提示和本机队列在 `Tutor/`。切换作业前请先保存副本。套件使用独立目录，旧版 InkTeX 作业可通过 JSON 副本打开。

## 开发与验证

```sh
make test     # 源码测试、合成笔迹识别、离线服务模拟和 Swift 画布测试
make smoke    # 构建后验证签名、应用内模型和 Python 入口，有 XeLaTeX 时编译示例
make package  # 构建、验收并生成 dist/InkSuite-macOS.zip
make dmg      # 创建 Apple Silicon DMG，挂载检查并生成 dist/SHA256SUMS
```

- [InkTeX](apps/InkTeX) 使用 Swift、WebKit、Apple Vision、ONNX Runtime 和 KaTeX。
- [InkBoard](apps/InkBoard) 启动同目录的编辑器并请求黑板视图，避免两个进程同时写作业。
- [InkTutor](apps/InkTutor) 负责悬浮窗、笔迹裁切、AI 接入和本机队列。测试不要求登录，也不消耗模型额度。

## 许可与致谢

[Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 由 Wei Zhuo 提供，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 许可使用。模型有非商业限制，构建脚本会保留原始说明和许可。仓库不包含模型权重。

[KaTeX](https://github.com/KaTeX/KaTeX)、[ONNX Runtime](https://github.com/microsoft/onnxruntime) 与其他依赖保留各自的许可。项目自有源码暂未指定开源许可证。
