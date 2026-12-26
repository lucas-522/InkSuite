InkSuite · Windows x64 测试版
================================

快速开始

按 F1 打开本机图文指南，或在本目录双击 ui\guide.html。说明和截图可离线阅读。
先打开 InkTeX.exe。用数位笔或鼠标写公式，停笔后在下方校对，按 Ctrl+Enter 加入作业。未加入的草稿不会导出到 PDF 或 TeX。左下角有可试用的示例作业。

InkBoard.exe 直接进入大黑板。它和 InkTeX 共享当前作业，再次打开只切换视图。
InkTutor.exe 打开置顶助教。第一次使用默认仅本机，联网辅导可选。

运行环境

面向 x64 版 Windows 10 22H2、Windows 11。需要 .NET Framework 4.8、Microsoft Edge WebView2 运行时和 Microsoft Visual C++ x64 运行库。建议使用最新系统更新。中文笔迹识别还需要 Windows 简体中文手写功能，未安装时仍可键入中文、用笔写数学公式。没有数位板也能用鼠标。无需另装 Python、Node、TeX 或 Codex。

WebView2 官方下载  https://developer.microsoft.com/microsoft-edge/webview2/
VC++ x64 官方下载  https://aka.ms/vc14/vc_redist.x64.exe

安装与迁移

安装包仅为当前用户安装，在开始菜单的 InkSuite 文件夹创建三个入口。升级前请先按 Ctrl+S 保存 JSON 副本，并关闭编辑器和助教。也可以把 ZIP 完整解压到较短的路径运行。不要在压缩包里启动程序，或单独移动三个 EXE。安装版和免安装版共用本机用户数据。不同版本不宜同时运行。

数据位置为 %LOCALAPPDATA%\InkSuite，草稿为 draft.json，跨作业草稿本为 scratch.json。上一次保存的内容保留为 .bak。文件损坏时会将原件和现存备份保留在 Recovery 子目录，再尝试恢复上次保存的版本。作业副本可经“打开”在 Mac 和 Windows 之间交换。草稿本需单独备份。安装升级和卸载均保留该目录。卸载前可在 AI 设置中删除 API Key。清理用户目录前请先备份需要保留的内容。

数位笔

按设备说明连接数位板，确认对应品牌的驱动能识别设备。点“数位笔”在试写区看输入类型、压力和按键。此处笔迹不保存。建议为 InkTeX.exe 启用驱动的 Windows Ink 功能。若只收到鼠标输入则不提供压感。勾选压力选项后每笔按平均压力调整粗细，公式识别仍使用标准线宽。关闭“允许手指书写”可以减少掌缘误触。支持报告为橡皮端的笔。程序不会修改驱动设置。

板键设置可选。在驱动中挑一个按键，将它设成常用组合键，如 Ctrl+Z。F10 或 Ctrl+/ 可打开板键示例。不同型号按需选择即可。

Ctrl+B     切换作业页与大黑板         Ctrl+D       打开或返回草稿本
Ctrl+J     打开辅导                    Ctrl+K       校对或切换抓手
Ctrl+Enter 确认并加入作业              Ctrl+Shift+N 新增题目
Ctrl+Z / Y 撤销 / 重做                P / E        画笔 / 擦除
Ctrl+S     保存作业副本或当前草稿本    R            立即识别或圈选
Ctrl+O     打开作业副本                Ctrl+P       导出 PDF
Ctrl+N     新建作业                    Ctrl+Shift+C 复制公式
F11        切换全屏                    Ctrl+0       显示全部草稿
草稿本中可按住空格拖动，用 Ctrl+滚轮放大或缩小，按 R 后圈选要识别的笔迹。

辅导与隐私

按 Ctrl+J 打开 InkTutor，点“AI 设置”选择一种接入方式。仅本机需要自己接入处理程序。订阅用户可点“检查状态”，按需登录 ChatGPT 后保存。API 用户可填写模型和自己的 API Key 后保存，API 费用另计。先用一句无敏感信息的问题测试。详细步骤见 F1 图文指南。

手写、公式识别、排版和导出在本机完成。仅本机模式会把文字或草稿查看图存入 Tutor 子目录，需要自备本地辅导程序处理。不会自动补发到线上。在线提问仅发送这次文字，“看一眼”只重绘草稿视口内的笔迹，不截取桌面或整个作业。请先移开无关的笔迹。订阅使用 Codex CLI 默认登录，API Key 使用当前 Windows 用户 DPAPI 加密保存。历史和本地队列可能包含个人内容。

自动点评默认关闭，需要每次确认。停笔约 3.6 秒后检查新笔迹，最短间隔 15 秒，每轮至多 12 次。关闭草稿本、更改设置、请求失败或退出助教后停止。在线操作可能计费或消耗订阅额度，即使没有显示新提示。请自行核对识别结果和辅导内容。

使用范围

内置 Screen2TeX Student 104M 模型限非商业用途。请阅读 LICENSE.txt 和 THIRD-PARTY.txt。
项目与反馈  https://github.com/lucas-522/InkSuite
