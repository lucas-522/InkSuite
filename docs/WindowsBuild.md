# Windows 构建与本机队列

[使用指南](Windows.md) · [验收记录](WindowsQA.md)

## 运行环境与构建

运行依赖 .NET Framework 4.8、[Microsoft Edge WebView2 Evergreen](https://developer.microsoft.com/microsoft-edge/webview2/) 和 [Visual C++ x64 运行库](https://aka.ms/vc14/vc_redist.x64.exe)。WebView2 最低 109，建议更新至受支持版本。应用不安装或更改数位板驱动。无需全局 Python、Node、TeX 和独立的 Codex CLI。

构建推荐使用 x64 PowerShell 7，另需 Windows 自带 .NET Framework C# 编译器、Microsoft.Ink、curl、tar 和 Node.js 22.12 以上。如脚本执行受限，请使用符合组织策略的 PowerShell 7 环境。安装版和 ZIP 版运行时无需 PowerShell。首次准备从固定网址获取依赖，核对 SHA-256，npm 使用项目锁文件并禁用安装脚本。详情见 `windows/dependencies.sha256` 和 `scripts/model.sha256`。

```powershell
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

## 分发边界

原创代码见 [LICENSE](../LICENSE)。内置 [Screen2TeX Student 104M](https://huggingface.co/wei2hu0/screen2tex-student-104m) 权重由 Wei Zhuo 提供，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 使用，限非商业用途。依赖清单、模型说明和第三方许可随应用分发。详见 [第三方声明](../windows/THIRD-PARTY.txt)。
