# InkSuite Windows 使用指南

用 **InkTeX** 整理作业，用 **InkBoard** 在大黑板上推演，用 **InkTutor** 提问。手写、识别公式、校对和导出都可以离线完成。没有数位板也能用鼠标或键盘。

[下载安装](#下载安装) · [连接数位板](#连接数位板) · [写第一道题](#写第一道题) · [接入助教](#接入助教) · [常见问题](#常见问题)

## 下载安装

面向 Windows 10 22H2 和 Windows 11 的 **x64** 电脑。在 [Windows 测试版发布页](https://github.com/lucas-522/InkSuite/releases/tag/v1.0.0-beta.2-win.2) 的 **Assets** 中选一个包。GitHub 自动生成的 Source code 供开发者使用。

| 选择 | 操作 |
| --- | --- |
| 安装版 · 推荐 | 下载 `-Setup.exe` 结尾的文件。运行后从开始菜单打开 **InkTeX**。只为当前用户安装。 |
| 免安装版 | 下载 `-Portable.zip`，将整个 InkSuite 文件夹解压到本机，再打开 `InkTeX.exe`。保留旁边的文件和文件夹。 |

> 本版安装程序和 InkSuite 应用尚未进行代码签名，Windows 可能提示未知发布者。请核对仓库所有者和文件摘要。若来源不明或校验不一致，请勿运行。

**校验下载**　在下载文件夹里打开 PowerShell，运行下面的命令。将结果与同一发布页的 `SHA256SUMS-Windows.txt` 中对应文件名的值逐字核对。下载 ZIP 时把文件名末尾的 `Setup.exe` 换成 `Portable.zip`。

```powershell
Get-FileHash -Algorithm SHA256 .\InkSuite-1.0.0-beta.2-win.2-x64-Setup.exe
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

按 **Ctrl+J** 打开 InkTutor。第一次会弹出「选择辅导方式」，以后点右上角 **AI 设置** 即可更改。只想写作业时选「稍后设置」，联网辅导默认关闭。

| 方式 | 适用情况 | 数据与费用 |
| --- | --- | --- |
| 仅本机 | 自己运行了本地辅导程序，或暂时不用 AI | 问题进入本机队列。没有接入处理程序时会一直等待，应用没有内置离线问答模型。 |
| ChatGPT 订阅 | 有可使用 Codex 的 ChatGPT 账号 | 通过随包的 Codex CLI 请求，使用账号对应的 Codex 额度。 |
| OpenAI API Key | 使用自己的 OpenAI API 项目 | 通过 [Responses API](https://developers.openai.com/api/docs/guides/images-vision/) 请求，按 API 用量计费，和 ChatGPT 订阅分开。 |

### 使用 ChatGPT 订阅

1. 选择 **ChatGPT 订阅**，点「检查状态」。如果已使用 ChatGPT 登录，可直接保存。
2. 尚未登录时点「登录 ChatGPT」，在浏览器中完成授权。回到 InkTutor，再点「检查状态」，确认成功后点「保存」。
3. 在提问框输入一句短问题，例如「为什么求导要取极限？」按回车发送，Shift+Enter 换行。请先确认当前账号有可用额度。

![订阅接入界面，显示检查状态、登录 ChatGPT 和保存按钮。](windows-images/tutor-subscription.png)

订阅模式使用当前用户的默认 Codex 登录。切回「仅本机」会停止使用此接入方式，但不会注销其他 Codex 客户端。登录与账号权限可参考 [Codex 身份验证](https://developers.openai.com/codex/auth/)。

### 使用 OpenAI API Key

1. 在 [OpenAI Platform](https://platform.openai.com/api-keys) 的项目中创建自己的密钥，并确认项目已启用计费、有可用额度。密钥只粘贴到应用的 **API Key** 栏，切勿放在问题、截图或 GitHub Issue 中。
2. 选择 **OpenAI API Key**，粘贴密钥。默认模型是 [gpt-5.4-mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini)。也可填写账号可用的模型 ID，使用「看一眼」时模型需支持图像输入。点「保存」。
3. 先发一个不含个人信息的文字问题验证。保存成功只代表配置已写入本机，实际请求可能产生费用。详见 [API 计费](https://openai.com/api/pricing/)。

![API 接入界面，模型栏显示默认模型，密钥栏为空。](windows-images/tutor-api.png)

密钥由当前 Windows 用户的 DPAPI 加密保存。要移除本机副本，选「仅本机」，勾选「删除已保存的 API Key」后保存。如怀疑密钥泄露，还应在 OpenAI Platform 撤销该密钥。

### 让助教看草稿

- **提问**只把你当次输入的文字作为题目发送。每次请求独立，不会自动附带先前的问答。
- **看一眼**需要先按 Ctrl+D 打开草稿本。移到要问的推导处，再点「看一眼」。应用只从当前草稿视口重绘笔迹图，不截取桌面。请先把无关笔迹移出视口。
- **自动点评**仅供在线方式使用。每次开启都要确认。在前台草稿本写下新笔迹并停笔约 3.6 秒后，应用可发出一次查看请求。最短间隔 15 秒，每轮最多 12 次。切换窗口、平移或缩放会取消等待。
- 点「停止」或关闭草稿本即可结束本轮。已经发出的请求不能撤回，即使没有显示提示也可能消耗额度。请求失败后不会自动换服务或补发本机队列。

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

- 换作业前按 Ctrl+S 保存 JSON 副本。草稿本跨作业共用，迁移时需单独备份 `scratch.json`。
- 更新前退出 InkTeX 和 InkTutor。安装版重新运行安装器即可。ZIP 版解压到新目录。两者共用本机用户数据。
- 在 Windows「设置 → 应用」卸载会保留草稿、历史和已加密的密钥。若不再使用，请先在应用内移除密钥。不要把用户数据目录当作故障附件公开提交。

## 版本与反馈

本版为 **Windows x64 公开预览版**。内置 [Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 由 Wei Zhuo 提供，适用 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)，限非商业用途。请自行核对识别结果和助教建议。

[验收记录与已知限制](WindowsQA.md) · [源码构建及本机队列接口](WindowsBuild.md) · [第三方许可](../windows/THIRD-PARTY.txt) · [反馈问题](https://github.com/lucas-522/InkSuite/issues)

反馈时请附上版本、Windows 版本、安装方式和复现步骤。涉及数位板时可补充型号、驱动版本与试写区显示的输入类型。请遮挡账号、姓名、作业内容及密钥。
