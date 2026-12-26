# Windows 构建与本机队列

[使用指南](Windows.md) · [验收记录](WindowsQA.md)

## 运行环境与构建

运行依赖 .NET Framework 4.8、[Microsoft Edge WebView2 Evergreen](https://developer.microsoft.com/microsoft-edge/webview2/) 和 [Visual C++ x64 运行库](https://aka.ms/vc14/vc_redist.x64.exe)。WebView2 最低 109，建议更新至受支持版本。应用不安装或更改数位板驱动。无需全局 Python、Node、TeX 和独立的 Codex CLI。

构建推荐使用 x64 PowerShell 7，另需 Windows 自带 .NET Framework C# 编译器、Microsoft.Ink、curl、tar 和 Node.js 22.12 以上。如脚本执行受限，请使用符合组织策略的 PowerShell 7 环境。日常书写无需 PowerShell。可选的 Google Antigravity 直连用系统自带的 Windows PowerShell 检查 CLI 的 Authenticode 签名。首次准备从固定网址获取依赖，核对 SHA-256，npm 使用项目锁文件并禁用安装脚本。详情见 `windows/dependencies.sha256` 和 `scripts/model.sha256`。

```powershell
git clone --branch windows https://github.com/lucas-522/InkSuite.git
Set-Location InkSuite
# 复现本次发布时固定到以下标签。开发最新版时可跳过此行。
git checkout v1.0.0-beta.8-win.1
.\scripts\windows.ps1 Setup
.\scripts\windows.ps1 Build
.\scripts\windows.ps1 Test
.\scripts\windows.ps1 Smoke
.\scripts\windows.ps1 Package
.\scripts\windows.ps1 Verify
```

- Build 生成 `dist\InkSuite-Windows-x64\`。Test 包含原项目的 JS、Python、合成笔迹和离线辅导测试。Smoke 需安装简体中文手写功能并先执行 Test 和 Build。请关闭其他 InkSuite 窗口再运行，避免与启动器互相干扰。测试在可交互桌面中运行隐藏的 WebView2 窗口，数据使用独立测试目录，结果目录记录在 `.build\win\last-smoke.txt`。装有 Poppler 时还会验证 PDF 文本并渲染首页。
- Package 直接从已校验的归档在空目录组装，生成 x64 EXE 安装器、ZIP、单文件 HTML 指南和 `dist\SHA256SUMS-Windows.txt`。Verify 对照散列校验包和 ZIP 每一个成员。准备完依赖后可运行 `.\scripts\windows.ps1 Release -Offline` 串行执行整个流程。
- 在干净的 Windows 测试账号里运行 `.\windows\tests\installer.ps1` 验证安装、占用保护、覆盖升级和卸载。此测试会真实写入当前用户的安装目录、开始菜单和卸载注册表项，并在结束时卸载刚装的测试版。已存在用户数据或安装时会拒绝运行。
- 离线手册直接从 `docs/Windows.md` 和 `docs/windows-images/` 中的应用截图生成。修改文档后可单独执行 `node windows/guide.mjs .build/win/guide.html` 检查排版。依赖 marked 只在构建期使用，输出不执行脚本。
- 完整构建可复用经校验的下载缓存，编译时间、签名和 ZIP 元数据可能使两次打包的字节不同。散列清单仅对应同次构建的文件。
- 有正式代码签名证书的发布者可在 Windows SDK 签名工具可用的环境下传入 `-SigningThumbprint`。发布前核验程序、卸载器和安装器的签名、时间戳及来源。签名证书不应放入仓库。

## 本机队列接口

在安装目录的 PowerShell 中测试本机队列。历史保留最近 24 条。请勿将队列、助教截图或密钥提交到仓库。

```powershell
$python = '.\resources\python\python.exe'
& $python -I -B -X utf8 .\resources\tutor\bridge.py check 5
# 将 ID 替换为上一步输出的实际请求 ID
& $python -I -B -X utf8 .\resources\tutor\bridge.py ok look-1700000000000-ABCDEF01
$OutputEncoding = [Text.UTF8Encoding]::new($false)
'先检查换元后的积分上下限。' | & $python -I -B -X utf8 .\resources\tutor\bridge.py send '换元法' q-1700000000000-ABCDEF01
```

## beta.8 助教与隔离测试

九种选择共用一个悬浮窗。订阅、OpenAI、DeepSeek、Gemini API 和 Google 直连通过独立的 Python 工作进程处理。Windows 版 Gemini Desktop 提供本地预览、剪贴板及手动另存。订阅登录和 Google 登录由各自客户端管理。三个 API 的密钥分别由当前用户 DPAPI 保护。接口测试使用模拟回复、虚构密钥和临时用户目录，不要求登录。

两路 MCP 均使用标准输入输出。推荐从 AI 设置直接复制含绝对路径的配置。下例用于检查启动参数，在安装目录运行后等待客户端发来 JSON-RPC。最后一个参数可取 `mcp` 或 `antigravity`，两路连接码互不通用。

```powershell
.\resources\python\python.exe -I -B -X utf8 -u .\resources\tutor\ink_mcp.py mcp
```

与悬浮窗之间使用当前用户范围的 Windows 命名管道，拒绝远程连接。同一用户下的进程仍需相互信任。会话依次使用 `ink_pair`、`ink_next`、`ink_reply`，结束时用 `ink_stop`。完整的文字、图像与结束流程见 [PackagedMcp.cs](../windows/tests/PackagedMcp.cs)。[Beta8.cs](../windows/tests/Beta8.cs) 另含题库、请求排队、计数、凭据、快照和专用对话的集成用例。

## 可选的 Windows 专用对话适配器

通常只需要上面的本机队列或 MCP。以下约定供实现多个对话的本机适配器时使用。应用不随包提供私人注册文件、账号或已运行的接收端。实现见 [LocalBridge.cs](../windows/host/LocalBridge.cs)。

### 注册与目录

适配器在启动 InkTutor 前准备 `%LOCALAPPDATA%\InkSuite\LocalBridge.json` 和对话目录。下例在含 `InkTeX.exe` 的目录运行，只打印示例配置，不修改本机。

```powershell
$root = Join-Path $env:LOCALAPPDATA 'InkSuite\Conversations'
@{
  schema = 1
  installation = (Get-Location).Path.TrimEnd('\')
  sessionRoot = $root
  switchRoot = $root
  profiles = @(
    @{key = 'math'; title = '数学辅导'; folder = (Join-Path $root 'chat-math')}
  )
} | ConvertTo-Json -Depth 4
```

- 使用 UTF-8、完整绝对路径和现有目录。配置上限 64 KiB。注册 1 至 24 个对话，唯一键须匹配 `^[a-z][a-z0-9_-]{0,47}$`，保留 `standard`。标题非空，最长 24 个 UTF-16 代码单元。目录必须为根目录下的 `chat-<key>`。
- 注册文件、根目录和各对话目录必须由当前用户拥有，允许访问的主体仅限当前用户、SYSTEM 和内置管理员组。不要用目录联接或符号链接。适配器应在私有目录内原子替换文件。运行中更改配置需要重启应用。注册不合法或归属冲突时会暂停收发。
- 没有注册文件时默认通用辅导。有注册且未接管时先选择对话，手动操作即可暂存。选择通用辅导需确认。仅外部适配器可发起接管。

### 交接、取件与回复

1. 切换时以读写方式独占打开根目录下的 `switch.lock`（`FileShare.None`）。在锁内核对目前的归属，更新根目录 `session.json` 及唯一接收目录下的 `pulse` 文件后释放。示例状态为 `{"schema":1,"owner":"math","generation":"69538a9dedbb4472b934d32cdb167a61","automatic":false}`。每轮使用新的 32 位小写十六进制标识。退出时持同一把锁核对并移除本轮的两个标记。客户端需自行清理过期会话。
2. 只取当前接管目录的请求。手动问题位于 `questions/<毫秒时间戳>-<8位大写十六进制>.txt`，查看图位于 `reviews/look-<同格式标识>.png`。同名 `.context` 可带授权的 `id` 和 `lesson`，同名 `.stamp` 可带源文件摘要。以主文件就绪为准。接收方负责去重、确认和清理已消费的请求与附件。
3. 自动查看还需适配器声明 `automatic: true` 并由用户在 InkTutor 确认。对话目录的 `candidate.json` 含 `generation`、`session`、`id`、`source`、`time`（Unix 秒）、`png`（Base64）和可选 `context`（Base64 编码的 UTF-8 JSON）。取件前重新核对会话、草稿摘要及文件仍然有效，丢弃超过 120 秒的请求。仅处理本轮新增的可见笔迹，不要重新截取屏幕。停止会尝试撤回尚未取走的候选图。
4. 回复写入对话目录的 `notes.json`，格式如 `{"items":[{"title":"提示","body":"再检查积分上下限。","request_id":"reply-1"}]}`。按时间顺序最多保留 24 条，参考 [history.py](../apps/InkTutor/history.py)。另将结果原子写入 `events/<唯一标识>.json`，如 `{"id":"reply-1","automatic":false,"status":"posted","correction":true,"seconds":1.2}`。标识限 1 至 90 位英文字母、数字、下划线或连字符。状态可用 `posted`、`quiet`、`duplicate`、`failed`。若本轮已获附题授权，可另附 `lesson`（题目 ID）、`question` 和 `summary`。每个事件只能对应一个结果，应用处理后删除，最近 80 个事件 ID 用于防止重复计数。

## 分发边界

原创代码见 [LICENSE](../LICENSE)。内置 [Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 权重由 Wei Zhuo 提供，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 使用，限非商业用途。依赖清单、模型说明和第三方许可随应用分发。详见 [第三方声明](../windows/THIRD-PARTY.txt)。
