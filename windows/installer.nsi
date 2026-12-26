Unicode true
RequestExecutionLevel user
ManifestDPIAware true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
!include "${BUILD}\payload.nsh"
!define PRODUCT "InkSuite"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\InkSuite.Windows.x64"
!define DISPLAY "InkSuite ${VERSION} (x64)"
Name "${DISPLAY}"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\InkSuite"
SetCompressor /SOLID lzma
SetCompressorDictSize 16
SetDatablockOptimize on
!ifdef SIGN_CERT
    !uninstfinalize 'signtool.exe sign /sha1 ${SIGN_CERT} /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 "%1"' = 0
!endif
ShowInstDetails nevershow
ShowUninstDetails nevershow
VIProductVersion "1.0.0.8"
VIAddVersionKey "ProductName" "InkSuite"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "InkSuite Windows x64 安装程序"
VIAddVersionKey "LegalCopyright" "Copyright © 2026 lucas-522"
VIAddVersionKey "CompanyName" "lucas-522"
!define MUI_ICON "${BUILD}\InkTeX.ico"
!define MUI_UNICON "${BUILD}\InkTeX.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "安装 InkSuite"
!define MUI_WELCOMEPAGE_TEXT "包含 InkTeX 手写作业、InkBoard 大黑板和 InkTutor 数学助教。$\r$\n$\r$\n仅为当前用户安装到 $INSTDIR。不会修改数位板驱动。请先退出旧版，升级和卸载均保留本机草稿。$\r$\n$\r$\n公式识别模型由 Wei Zhuo 提供，采用 CC BY-NC-SA 4.0，限非商业用途。联网辅导默认关闭。"
!insertmacro MUI_PAGE_WELCOME
!define MUI_LICENSEPAGE_TEXT_TOP "请阅读 InkSuite 原创代码及所附第三方组件的使用条款。"
!define MUI_LICENSEPAGE_BUTTON "安装"
!insertmacro MUI_PAGE_LICENSE "${BUILD}\notice.txt"
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\app\InkTeX.exe"
!define MUI_FINISHPAGE_RUN_TEXT "打开 InkTeX"
!define MUI_FINISHPAGE_TEXT "已添加三个开始菜单入口。$\r$\n按 F1 打开离线图文指南。点「数位笔」试写，按 F10 查看板键示例。$\r$\n$\r$\n本机作业和辅导记录保存在 $LOCALAPPDATA\InkSuite。"
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "将移除程序和开始菜单入口。草稿、偏好、已加密的密钥和辅导记录保留在 $LOCALAPPDATA\InkSuite。若要删除密钥，请先在 InkTutor 的 AI 设置中删除。"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Var Staged
Var Previous
Var InstallLock

!macro StopIfBusy
    System::Call 'kernel32::CreateMutexW(p0, i0, w "Local\InkSuite.Windows.Setup") p.r0 ?e'
    Pop $1
    StrCpy $InstallLock $0
    ${If} $1 = 183
        MessageBox MB_ICONEXCLAMATION|MB_OK "另一个 InkSuite 安装程序正在运行。" /SD IDOK
        SetErrorLevel 32
        Abort
    ${EndIf}
    System::Call 'kernel32::OpenMutexW(i 0x00100000, i0, w "Local\InkSuite.Windows.Active") p.r0'
    ${If} $0 != 0
        System::Call 'kernel32::CloseHandle(p r0)'
        MessageBox MB_ICONEXCLAMATION|MB_OK "请先退出 InkTeX 和 InkTutor，再重试。" /SD IDOK
        SetErrorLevel 32
        Abort
    ${EndIf}
!macroend

Function .onInit
    SetShellVarContext current
    SetRegView 64
    !insertmacro StopIfBusy
    ReadRegStr $0 HKLM "SOFTWARE\Microsoft\Windows NT\CurrentVersion" "CurrentBuildNumber"
    ${IfNot} ${IsNativeAMD64}
    ${OrIf} $0 < 19045
        MessageBox MB_ICONSTOP|MB_OK "此版本需要 Windows 10 22H2 或更新版本，使用 x64 处理器。" /SD IDOK
        SetErrorLevel 10
        Abort
    ${EndIf}
    ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
    ${If} $0 < 528040
        MessageBox MB_ICONSTOP|MB_OK "请先安装 Microsoft .NET Framework 4.8 或更高版本。" /SD IDOK
        SetErrorLevel 11
        Abort
    ${EndIf}
    ReadRegStr $0 HKCU "${REGKEY}" "InstallLocation"
    ${If} $0 != ""
    ${AndIf} $0 != $INSTDIR
        MessageBox MB_ICONSTOP|MB_OK "已在其他目录安装 InkSuite，请先卸载旧版。" /SD IDOK
        SetErrorLevel 12
        Abort
    ${EndIf}
    IfFileExists "$INSTDIR\app\*.*" 0 directory_ok
    IfFileExists "$INSTDIR\app\.inksuite-install" directory_ok
    MessageBox MB_ICONSTOP|MB_OK "目标目录已有其他内容，安装已取消。" /SD IDOK
    SetErrorLevel 13
    Abort
    directory_ok:
FunctionEnd

Function un.onInit
    SetRegView 64
    SetShellVarContext current
    !insertmacro StopIfBusy
    ; The registered uninstaller lives inside the stable app directory.
    IfFileExists "$INSTDIR\.inksuite-install" recognized
    SetErrorLevel 14
    Abort
    recognized:
FunctionEnd

Section "InkSuite"
    ClearErrors
    CreateDirectory "$INSTDIR"
    IfErrors stage_error
    GetTempFileName $Staged "$INSTDIR"
    IfErrors stage_error
    Delete "$Staged"
    IfErrors stage_error
    CreateDirectory "$Staged"
    IfErrors stage_error
    SetOutPath "$Staged"
    IfErrors stage_error
    SetOverwrite on
    File /r "${PAYLOAD}\*.*"
    WriteUninstaller "$Staged\Uninstall.exe"
    FileOpen $1 "$Staged\.inksuite-install" w
    FileWrite $1 "InkSuite Windows ${VERSION}"
    FileClose $1
    IfErrors payload_error
    SetOutPath "$INSTDIR"
    ClearErrors
    ExecWait '"$Staged\InkTeX.exe" --check' $0
    IfErrors webview_error
    StrCmp $0 0 webview_ok
    webview_error:
    MessageBox MB_ICONSTOP|MB_OK "请先安装 Microsoft Edge WebView2 运行时。下载地址见使用说明。" /SD IDOK
    SetErrorLevel 21
    Goto failed
    webview_ok:
    ClearErrors
    nsExec::ExecToStack /TIMEOUT=60000 '"$Staged\resources\python\python.exe" -I -B -X utf8 "$Staged\resources\runtime_check.py"'
    Pop $0
    Pop $1
    StrCmp $0 0 runtime_ok
    MessageBox MB_ICONSTOP|MB_OK "无法加载离线识别环境。请先安装或修复 Microsoft Visual C++ x64 运行库后重试。" /SD IDOK
    SetErrorLevel 22
    Goto failed
    runtime_ok:
    StrCpy $Previous ""
    IfFileExists "$INSTDIR\app\.inksuite-install" 0 activate
    ClearErrors
    GetTempFileName $Previous "$INSTDIR"
    IfErrors locked
    Delete "$Previous"
    IfErrors locked
    ClearErrors
    Rename "$INSTDIR\app" "$Previous"
    IfErrors locked
    activate:
    ClearErrors
    Rename "$Staged" "$INSTDIR\app"
    IfErrors rollback
    SetOutPath "$INSTDIR\app"
    CreateDirectory "$SMPROGRAMS\InkSuite"
    CreateShortCut "$SMPROGRAMS\InkSuite\InkTeX.lnk" "$INSTDIR\app\InkTeX.exe"
    CreateShortCut "$SMPROGRAMS\InkSuite\InkBoard.lnk" "$INSTDIR\app\InkBoard.exe"
    CreateShortCut "$SMPROGRAMS\InkSuite\InkTutor.lnk" "$INSTDIR\app\InkTutor.exe"
    WriteRegStr HKCU "${REGKEY}" "DisplayName" "InkSuite (x64)"
    WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "${VERSION}"
    WriteRegStr HKCU "${REGKEY}" "Publisher" "lucas-522"
    WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\app\InkTeX.exe"
    WriteRegStr HKCU "${REGKEY}" "URLInfoAbout" "https://github.com/lucas-522/InkSuite"
    WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\app\Uninstall.exe"'
    WriteRegStr HKCU "${REGKEY}" "QuietUninstallString" '"$INSTDIR\app\Uninstall.exe" /S'
    WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
    WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
    WriteRegDWORD HKCU "${REGKEY}" "EstimatedSize" ${SIZE_KB}
    ${If} $Previous != ""
        !insertmacro RemoveOwned "$Previous"
    ${EndIf}
    SetErrorLevel 0
    Goto done
    stage_error:
    MessageBox MB_ICONSTOP|MB_OK "无法创建临时安装目录，请检查磁盘空间和目录权限。" /SD IDOK
    SetErrorLevel 24
    Abort
    payload_error:
    MessageBox MB_ICONSTOP|MB_OK "无法完整写入程序文件，请检查磁盘空间和目录权限。" /SD IDOK
    SetErrorLevel 25
    Goto failed
    rollback:
    ${If} $Previous != ""
        Rename "$Previous" "$INSTDIR\app"
    ${EndIf}
    locked:
    MessageBox MB_ICONSTOP|MB_OK "无法切换安装目录，请先退出旧版并检查文件权限。" /SD IDOK
    SetErrorLevel 23
    failed:
    !insertmacro RemoveOwned "$Staged"
    Abort
    done:
SectionEnd

Section "Uninstall"
    SetOutPath "$TEMP"
    Delete "$SMPROGRAMS\InkSuite\InkTeX.lnk"
    Delete "$SMPROGRAMS\InkSuite\InkBoard.lnk"
    Delete "$SMPROGRAMS\InkSuite\InkTutor.lnk"
    RMDir "$SMPROGRAMS\InkSuite"
    DeleteRegKey HKCU "${REGKEY}"
    !insertmacro RemoveOwned "$INSTDIR"
    ${GetParent} "$INSTDIR" $0
    RMDir "$0"
    SetErrorLevel 0
SectionEnd
