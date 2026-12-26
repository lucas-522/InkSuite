<p align="center">
  <img src="docs/icons/InkTeX.png" width="88" alt="InkTeX">
  <img src="docs/icons/InkBoard.png" width="88" alt="InkBoard">
  <img src="docs/icons/InkTutor.png" width="88" alt="InkTutor">
</p>

<h1 align="center">InkSuite</h1>
<p align="center">在 Windows 上手写推导、校对 LaTeX、整理作业。卡住时，把正在写的这几行交给助教看。</p>

## 下载

| 系统 | 安装文件 | 说明 |
| --- | --- | --- |
| Windows x64 | [安装包 EXE](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8-win.1/InkSuite-1.0.0-beta.8-win.1-x64-Setup.exe) · [免安装 ZIP](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8-win.1/InkSuite-1.0.0-beta.8-win.1-x64-Portable.zip) | [图文指南](docs/Windows.md) · [发布说明和校验值](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.8-win.1) |

本分支维护基于 [v1.0.0-beta.8](https://github.com/lucas-522/InkSuite/tree/v1.0.0-beta.8) 的 Windows 公开预览版。两个平台独立更新，[macOS 版下载与说明请看主分支](https://github.com/lucas-522/InkSuite/tree/main)。

公式模型限非商业用途。手写、识别、预览和导出在本机完成，联网助教由你选择开启。

## Windows 快速开始

面向 Windows 10 22H2 和 Windows 11 的 x64 电脑。**本版尚未进行代码签名。** 下载时请核对文件名和 [SHA-256](https://github.com/lucas-522/InkSuite/releases/download/v1.0.0-beta.8-win.1/SHA256SUMS-Windows.txt)。

1. 安装后从开始菜单打开 **InkTeX**，或完整解压 ZIP 后运行 `InkTeX.exe`。按 **F1** 可随时打开离线图文指南。
2. [连接数位板](docs/Windows.md#连接数位板)后，在「数位笔」里试写。支持 Windows Ink 笔输入，也能用鼠标或键盘。板键按需设置即可。
3. 按 **Ctrl+B** 打开黑板，写完校对后按 **Ctrl+Enter** 加入作业。**Ctrl+D** 打开独立草稿本。在作业页按 **Ctrl+S** 保存副本，**Ctrl+P** 导出 PDF。
4. 需要提示时按 **Ctrl+J** 打开 InkTutor。默认仅本机，需另接本地处理程序。[接入指南](docs/Windows.md#接入助教)介绍了 ChatGPT 订阅、三家 API、Google Antigravity 直连、Gemini Desktop 手动交接和两种 MCP 通道。联网使用可能消耗额度。

## beta.8 更新

- **找回旧稿**　按 Ctrl+Shift+H 打开[快照](docs/Windows.md#保存与升级)。作业和草稿本各保留最近 12 份。
- **按题辅导**　用本机题库保存题干、学习目标和方法限制。需要时勾选附题，把选中的资料和近期进展带入请求。
- **停笔后点评**　可选节省、均衡、陪练三档，查看今日用量并标记建议是否有用。每次开启均需确认。[查看触发条件与次数限制](docs/Windows.md#按题辅导与自动点评)
- **专用对话**　另接 Windows 本机适配器后可以为不同对话分开管理历史、题库和队列。草稿本共用。

![InkTeX Windows 作业页，左侧管理题目，中间手写与校对，右侧预览导数与切线示例。](docs/windows-images/sample-ui.png)

[使用与排错](docs/Windows.md) · [Windows 构建和本机队列](docs/WindowsBuild.md) · [验收范围](docs/WindowsQA.md) · [Windows 第三方声明](windows/THIRD-PARTY.txt)

## 许可与致谢

`lucas-522` 的原创部分采用 [MIT + NO CLAUDE（MITNC-1.0）](LICENSE)。该许可排除 Anthropic 及第 2 条所列的其他主体，允许其余使用者在遵守条款的前提下商用这些原创部分。第三方组件和模型各自适用原有许可。

[Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 由 Wei Zhuo 提供，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 许可使用。模型有非商业限制，构建脚本会保留原始说明和许可。仓库不包含模型权重。

Windows 发布包使用 CPython 3.13.17 嵌入版、WebView2 和 Codex CLI 0.179.0。[Windows 第三方声明](windows/THIRD-PARTY.txt) 列出随包的许可文件和各自位置。

[KaTeX](https://github.com/KaTeX/KaTeX)、[ONNX Runtime](https://github.com/microsoft/onnxruntime) 与其他依赖保留各自的许可。
