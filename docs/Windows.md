# InkSuite Windows 使用指南

用 **InkTeX** 整理作业，用 **InkBoard** 在大黑板上推演，用 **InkTutor** 提问。手写、识别公式、校对和导出都可以离线完成。没有数位板也能用鼠标或键盘。

[下载安装](#下载安装) · [连接数位板](#连接数位板) · [写第一道题](#写第一道题) · [接入助教](#接入助教) · [按题辅导与自动点评](#按题辅导与自动点评) · [常见问题](#常见问题) · [保存与升级](#保存与升级)

## 下载安装

面向 Windows 10 22H2 和 Windows 11 的 **x64** 电脑。在 [Windows 测试版发布页](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.8-win.1) 的 **Assets** 中选一个包。GitHub 自动生成的 Source code 供开发者使用。

| 选择 | 操作 |
| --- | --- |
| 安装版 · 推荐 | 下载 `-Setup.exe` 结尾的文件。运行后从开始菜单打开 **InkTeX**。只为当前用户安装。 |
| 免安装版 | 下载 `-Portable.zip`，将整个 InkSuite 文件夹解压到本机，再打开 `InkTeX.exe`。保留旁边的文件和文件夹。 |

> 本版安装程序和 InkSuite 应用尚未进行代码签名，Windows 可能提示未知发布者。请核对仓库所有者和文件摘要。若来源不明或校验不一致，请勿运行。

**校验下载**　在下载文件夹里打开 PowerShell，运行下面的命令。将结果与同一发布页的 `SHA256SUMS-Windows.txt` 中对应文件名的值逐字核对。下载 ZIP 时把文件名末尾的 `Setup.exe` 换成 `Portable.zip`。

```powershell
Get-FileHash -Algorithm SHA256 .\InkSuite-1.0.0-beta.8-win.1-x64-Setup.exe
```

应用自带公式模型和 Python。无需另装 Node.js、TeX 或 Codex。首次打开后，在作业页点 **?** 或在任意应用窗口按 **F1** 可在默认浏览器打开离线指南。

## 连接数位板

1. 按设备说明接入电脑，用对应品牌的官方驱动确认设备已连接。已有驱动且能正常书写时无需重装。若驱动提供 Windows Ink 选项，建议开启。
2. 打开 **InkTeX → 数位笔**，轻写、重写各一笔。读数随力度变化说明收到了压感。想让笔迹粗细变化，可勾选「按每笔平均压力调整粗细」。试写内容不会写入作业。
3. **板键可选。** 在驱动中选中一个板键，选择键盘快捷键功能，按下需要的组合键并保存。先试 `Ctrl+Z` 撤销、`Ctrl+B` 切换黑板或 `Ctrl+Enter` 加入作业即可。支持分应用配置时选择实际运行的 `InkTeX.exe`，黑板也用它。可在试写区按键核对显示的组合键。

各品牌按键数量和菜单名称不同，按个人习惯设置即可。**F10** 中的高漫 M6 布局仅供参考。鼠标兼容模式可以书写，但没有笔压。手掌误触时可关闭「允许手指书写」。

![数位笔试写窗口。右上角显示驱动传来的 Ctrl+B，下方可选压感和手指书写。](windows-images/tablet.png)

## 写第一道题

1. 打开 **InkTeX**，在「公式」画布写下 `x² + 1`，也可以直接在 LaTeX 校对框输入 `x^2+1`。需要更多空间时按 **Ctrl+B** 打开黑板，再按一次返回。
2. 等待识别，检查上下标和符号。可直接修改校对框，再按 **Ctrl+Enter** 加入当前题。右侧预览会出现新条目。写说明时切换到「中文说明」，画图时选「插图」保留原笔迹。
3. 按 **Ctrl+S** 保存含笔迹的 JSON 作业副本。确认各题没有待提交内容后，按 **Ctrl+P** 导出 A4 PDF，或点「导出 .tex」继续排版。

![InkTeX 中的导数与切线示例。左边管理题目，中间写字和校对，右边预览已加入的内容。](windows-images/sample-ui.png)

**只想打草稿**　按 **Ctrl+D** 打开独立草稿本。按住空格拖动画布，Ctrl 加滚轮缩放，Ctrl+0 找回全部笔迹。按 **R** 圈选需要识别的部分，核对结果和目标题目后按 **Ctrl+Enter** 加入。随手推演的笔迹不会自动进入作业。

| 常用操作 | 按键 |
| --- | --- |
| 画笔、整笔擦除、立即识别 | P、E、R |
| 撤销、重做笔迹 | Ctrl+Z、Ctrl+Y |
| 校对、添加下一题 | Ctrl+K、Ctrl+Shift+N |
| 新建作业、打开副本 | Ctrl+N、Ctrl+O |
| 切换全屏、打开助教 | F11、Ctrl+J |

在文字框中可以正常打字和撤销文字。要使用单字母快捷键，先让输入焦点离开文字框。草稿本里按 Ctrl+S 保存当前草稿本，另存整份作业请先返回作业页。

## 接入助教

按 **Ctrl+J** 打开 InkTutor。首次设置可选「稍后设置」，以后点 **AI 设置** 更改。默认仅本机，普通书写和识别都无需账号。

| 使用方式 | 适合谁 | 需要注意 |
| --- | --- | --- |
| 仅本机 | 有自己的本地辅导程序，或暂时不用 AI | 手动问题和查看图进入本机队列。未接入程序时没有回复。 |
| ChatGPT 订阅 | 已有可使用 Codex 的 ChatGPT 账号 | 使用随包的 Codex CLI 和账号对应额度。 |
| Google Antigravity 直连 | 已安装并登录 Google 官方 CLI | 由 InkTutor 主动请求，回复显示在悬浮窗，使用 CLI 账号额度。 |
| OpenAI、DeepSeek、Gemini API | 有相应服务的 API Key | 三家各自计费、各自保存密钥和模型。 |
| Gemini Desktop | 想在 Gemini 桌面应用自行发送 | 手动复制或另存后交给 Gemini，回复留在 Gemini。只支持手动操作。 |
| Antigravity MCP、Qoder 等助手 | 需要由外部对话接收问题 | 两个通道分别配对。外部助手可能使用云端模型和额度。 |

**发送范围**　「提问」发送本次文字，回车提交，Shift+Enter 换行。「看一眼」从草稿本当前视口重绘笔迹，包含被浮窗遮住的画布部分。应用不截取桌面。先按 Ctrl+D 打开草稿本，把无关笔迹移出视口。直接联网请求相互独立，勾选附题后另带所选材料。外部客户端可能保留上下文。

### ChatGPT 订阅

1. 选 **ChatGPT 订阅**，等待登录状态检查。已有默认 Codex 登录可以复用。
2. 未登录时点 **登录 ChatGPT**，在浏览器中完成授权。回到应用点 **检查状态**，确认后保存。
3. 先发一道不含私人信息的短问题。切回仅本机不会注销其他 Codex 客户端。详见 [Codex 身份验证](https://developers.openai.com/codex/auth/)。

![订阅接入，使用随包的 Codex 检查登录。](windows-images/tutor-subscription.png)

### Google Antigravity 直连

1. 通过 [Google 官方安装说明](https://antigravity.google/docs/getting-started/?tab=cli) 安装 Windows 版 CLI，在终端运行 `agy login` 并完成账号授权。安装包不附带 Google 程序或账号。
2. 在 AI 设置选 **Google Antigravity · 直连（CLI）**，点 **检查 CLI 签名** 后保存。程序检查当前用户的 `%LOCALAPPDATA%\agy\bin\agy.exe` 或 `%USERPROFILE%\.gemini\bin\agy.exe`，仅接受 Google LLC 的有效签名。签名通过不能确认登录、额度或模型权限。
3. 回到悬浮窗提问或看图。如果 ChatGPT 或 OpenAI API 请求失败，可点 **换用 Google 直连…**，核对并保存后再手动发送。应用不会自动把失败的问题转交其他服务。

![直连接入，可在保存前检查本机 Google CLI 签名。](windows-images/tutor-agy.png)

每次调用独立启动 [Antigravity CLI](https://antigravity.google/docs/cli/headless/)，选用 Gemini Neon (Medium)，会话请求关闭额外 AI 积分。看图时只准备该次笔迹 PNG，限定获准读取的文件，核对读图记录后接收回复。CLI 自身可能保留会话记录。账号和用量规则以 [Google 的设置与文档](https://antigravity.google/docs/cli/reference/) 为准。

### API 密钥

1. 选中服务，填写自己的密钥并确认模型 ID。看图需要账号可用的图像输入模型。服务端模型权限会变化，可以修改预设。
2. 保存后先发一句简短的文字，再试「看一眼」。保存成功只代表写入了本机配置，实际请求可能产生费用。
3. 密钥由 Windows 当前用户的 DPAPI 分别加密。切换选项会清空输入栏，留空可沿用该服务的已存密钥。移除时选中对应服务、勾选 **删除此服务的密钥并切回仅本机** 并保存。密钥疑似泄露时还需在服务平台撤销。

| 服务 | 本版预设 | 申请及说明 |
| --- | --- | --- |
| OpenAI | `gpt-5.4-mini` | [创建密钥](https://platform.openai.com/api-keys) · [Responses API](https://developers.openai.com/api/docs/guides/images-vision/) · [API 计费](https://openai.com/api/pricing/)，与 ChatGPT 订阅分开 |
| DeepSeek | `deepseek-flash` | [创建密钥](https://platform.deepseek.com/api_keys) · [图像理解](https://api-docs.deepseek.com/zh-cn/guides/vision/) |
| Gemini | `gemini-helium` | [Google AI Studio](https://aistudio.google.com/apikey) · [兼容接口](https://ai.google.dev/gemini-api/docs/openai) |

![API 接入，密钥栏为空。不要把密钥放进问题、模型栏、截图或 Issue。](windows-images/tutor-api.png)

### Gemini Desktop 手动交接

在 Windows 安装并登录 [Gemini 桌面应用](https://support.google.com/gemini/answer/18263854?hl=zh-Hans)。在 InkTutor 选择 **Gemini Desktop · 手动交接**，提问或点「看一眼」，先核对预览。点「复制问题」或「复制图片」后在 Gemini 中粘贴，也可点「另存附件」再添加该文件。请在 Gemini 确认发送并查看回复。剪贴板历史或另存的附件可能留有副本。此方式不附题、不启用自动点评。

### 配对 MCP 助手

1. 确认应用目录固定。选择 **Google Antigravity · 本机 MCP** 或 **Qoder 等助手 · 本机 MCP**，点 **复制 MCP 配置**。将 `inksuite` 条目合并到可信客户端的 `mcpServers` 中，保留原配置。路径改变后重新复制。可参考 [Antigravity MCP](https://antigravity.google/docs/mcp/) 或 [Qoder 连接器](https://docs.qoder.com/zh/qoder/connectors)。
2. 在目标助手对话中要求调用 `ink_pair`，只显示 10 位连接码。把码填回 InkTutor 并保存，重启或断开后重新配对。
3. 让目标对话调用 `ink_next` 等待，随后在 InkTutor 提问或点「看一眼」。助手通过 `ink_reply` 回写。等待超时需重新取件。结束时请助手调用 `ink_stop`。看图还要求客户端支持 MCP 图片结果。

![配对设置，按目标客户端选择对应通道。](windows-images/tutor-mcp.png)

仅在本机同一 Windows 用户下配对。连接码用于选择通道，不能证明对方身份。不要公开连接码、私有会话标识或配置截图。此方式只提供四项收发工具，不开放网络监听端口。

## 按题辅导与自动点评

点 **辅导设置 → 本机题库**。选择「＋ 新题目」，填写简称，可继续填写题干、目标、方法限制和教学偏好。最多保存 100 道。仅在需要时勾选附题并保存，悬浮窗会显示 **已附题**。最近 5 条进展可能包含提问或模型推断，请先核对。

![题库示例，勾选后才会附上本题资料。](windows-images/tutor-study.png)

切换题目需重新勾选。重新启动或打开 AI 设置会解除附题。清空进展或删除当前题目后要点保存，消息历史单独保留。「仅本机」和 Gemini Desktop 不附题。

### 停笔后点评

在 **辅导设置 → 自动点评与用量** 选择模式并保存。订阅、API、Antigravity 直连及已配对且在取件的 MCP 助手均可使用。按 Ctrl+D 打开草稿本，点悬浮窗的 **自动点评** 并确认，回到前台草稿本写下新笔迹。

| 模式 | 停笔等待 | 自动间隔 | 最近一小时上限 |
| --- | --- | --- | --- |
| 节省 | 10 秒 | 8 分钟 | 8 次 |
| 均衡（默认） | 8 秒，短笔画多等 4 秒 | 通常 3 分钟，纠错后 45 秒，连续静默时分别为 3、6、10 分钟 | 15 次 |
| 陪练 | 5 秒 | 1 分钟 | 30 次 |

- 只在保存成功且末笔可见时检查。移动画布、缩放或切走窗口会取消等待。手动请求后自动点评至少暂停 45 秒，均衡模式为 60 秒。
- 处理期间可排队一条手动请求。待发图取点击时的内容，关闭或替换草稿本会取消待发图。半秒内对同一画面的重复查看可合并。
- 没有值得提醒的内容时自动点评保持安静。重复提醒不会当作推导正确。可对最新回复点「采纳」或「忽略」。
- 开启后点「停止」、关闭草稿本、打开设置或退出悬浮窗可结束本轮。失败或次数耗尽也会停止，不会自动重试。已发出的请求不能撤回。
- **静默和失败仍可能消耗额度。** 按尝试计数，重启、重新开启和切换模式都沿用最近一小时记录。今日统计不等于服务商账单。

### 可选的多对话接入

普通安装无需登记。配有专用适配器时，先选择对话，提问按钮会启用。选中对话可以暂存手动问题，外部对话明确接入后才会接收。每个对话有自己的历史、题库、队列和统计，草稿本共用。专用对话自动查看需要外部允许并在应用中确认，只包括本轮新增的可见笔迹。连接冲突会暂停收发。请先在原对话结束辅导，才能切回「通用辅导」。详细约定见 [开发者指南](WindowsBuild.md)。

## 常见问题

| 现象 | 建议 |
| --- | --- |
| 安装器提示缺少组件 | 按提示安装或修复 [WebView2 Evergreen](https://developer.microsoft.com/microsoft-edge/webview2/)、[Visual C++ x64 运行库](https://aka.ms/vc14/vc_redist.x64.exe) 或 [.NET Framework 4.8](https://dotnet.microsoft.com/download/dotnet-framework/net48)，再重试。 |
| 能写字但没有压力值 | 先在驱动中试压，再检查 Windows Ink 及当前应用配置。仅上报鼠标或 WinTab 压力的配置无法在本版提供压感。 |
| 板键没反应或光标偏移 | 先用键盘试相同操作，再核对驱动里选中的程序和显示器。移动免安装目录后请重新选择程序路径。 |
| 数学公式正常，中文无法识别 | 在 Windows 中文（简体）的语言选项中安装「手写」，再重启应用。也可键入说明。混排时建议连续写两个以上汉字，与公式留出空隙。 |
| PDF 少了内容 | 先确认内容已加入右侧作业预览。草稿本不随作业导出。过宽的公式或超过 300 页的作业请拆分。 |
| 助教没有回复 | 检查是否仍为「仅本机」。订阅模式检查登录和额度。API 模式检查密钥、模型权限和用量限制。看图失败时先试文字问题。 |

## 保存与升级

作业和草稿本分别自动保存为 `%LOCALAPPDATA%\InkSuite\draft.json` 和 `scratch.json`。上一次保存有 `.bak` 备份。发生损坏时应用会先尝试将原件及现有备份复制到 `Recovery` 再恢复。助教历史保留最近 24 条，队列与历史位于同目录下的 `Tutor`。

**找回旧版本**　在作业页或草稿本中点 **快照**，也可以按 **Ctrl+Shift+H**。按文件名中的日期时间选择快照，核对后确认恢复。要找作业快照，请先退出草稿本。取消选择不会替换当前内容。

- 保存有改动的内容时，定时快照间隔至少 5 分钟。替换已有作业或清空草稿本前也会尝试保留旧稿。作业与草稿本各保留最近 12 份，分别位于数据目录的 `History\draft` 和 `History\scratch`。单份文档上限为 128 MiB。
- 题库和用量记录分别保存在 `Tutor\lessons.json` 和 `Tutor\activity.json`。快照、题库、历史和队列可能包含私人内容。备份或清理时请先退出应用。
- 换作业前按 Ctrl+S 保存 JSON 副本。草稿本跨作业共用，迁移时需单独备份 `scratch.json`。
- 更新前退出 InkTeX 和 InkTutor。安装版重新运行安装器即可。ZIP 版解压到新目录。两者共用本机用户数据。
- 在 Windows「设置 → 应用」卸载会保留草稿、历史和已加密的密钥。若不再使用，请先在应用内移除密钥。不要把用户数据目录当作故障附件公开提交。

## 版本与反馈

本版为 **Windows x64 公开预览版 1.0.0-beta.8-win.1**。内置 [Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 由 Wei Zhuo 提供，适用 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)，限非商业用途。请自行核对识别结果和助教建议。

[验收记录与已知限制](WindowsQA.md) · [源码构建及本机队列接口](WindowsBuild.md) · [第三方许可](../windows/THIRD-PARTY.txt) · [反馈问题](https://github.com/lucas-522/InkSuite/issues)

反馈时请附上版本、Windows 版本、安装方式和复现步骤。涉及数位板时可补充型号、驱动版本与试写区显示的输入类型。请遮挡账号、姓名、作业内容及密钥。
