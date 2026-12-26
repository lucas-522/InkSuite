# Run only on a clean Windows test account. Installs the release package per user.
[CmdletBinding()]
param([switch]$KeepInstalled)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$version = (Get-Content -LiteralPath "$root\windows\VERSION" -Raw).Trim()
$prefix = "InkSuite-$version-x64"
$setup = "$root\dist\$prefix-Setup.exe"
$base = "$env:LOCALAPPDATA\Programs\InkSuite"
$app = "$base\app"
$data = "$env:LOCALAPPDATA\InkSuite"
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'InkSuite'
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\InkSuite.Windows.x64'
$token = [Guid]::NewGuid().ToString('N')
$probe = Join-Path $data ("install-test-" + $token + ".txt")
foreach ($item in $base,$reg,$data,$menu) {
    if (Test-Path -LiteralPath $item) { throw "Refusing to touch a pre-existing installation or data: $item" }
}
if (Get-Process -Name InkTeX -ErrorAction SilentlyContinue) { throw 'An InkSuite editor is running' }
$hash = (Get-FileHash -LiteralPath $setup).Hash
if ((Get-Content -LiteralPath "$root\dist\SHA256SUMS-Windows.txt") -notcontains "$hash  $prefix-Setup.exe") {
    throw 'Unverified installer'
}
function Invoke-InkSetup([string]$Binary,[string]$Arguments,[int]$Expected=0) {
    $proc = Start-Process -FilePath $Binary -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    if (-not $proc.WaitForExit(180000)) { throw "Timed out: $Binary" }
    if ($proc.ExitCode -ne $Expected) { throw "Unexpected exit $($proc.ExitCode): $Binary" }
}
function Test-InkInstall {
    if ((Get-ItemProperty -LiteralPath $reg).InstallLocation -ne $base) {throw 'Incorrect install location'}
    if ((Get-ItemProperty -LiteralPath $reg).DisplayVersion -ne $version) {throw 'Version mismatch'}
    $shell = New-Object -ComObject WScript.Shell
    foreach ($exe in 'InkTeX','InkBoard','InkTutor') {
        $installed = "$app\$exe.exe"
        if ($shell.CreateShortcut("$menu\$exe.lnk").TargetPath -ne $installed) { throw "Bad shortcut $exe" }
        if ((Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath "$root\dist\InkSuite-Windows-x64\$exe.exe").Hash) {throw "Bad exe $exe"}
    }
    if (-not (Test-Path -LiteralPath "$app\.inksuite-install")) { throw 'No installation marker' }
    if (-not (Test-Path -LiteralPath "$app\Uninstall.exe")) { throw 'No uninstaller' }
    Invoke-InkSetup "$app\InkTeX.exe" '--check'
    Write-Host 'PASS version, registry, three shortcuts, binaries and WebView2'
}
Invoke-InkSetup $setup '/S'
Test-InkInstall
[IO.Directory]::CreateDirectory($data) | Out-Null
[IO.File]::WriteAllText($probe,$token)
try {
    $mutex = [Threading.Mutex]::new($false,'Local\InkSuite.Windows.Active')
    try { Invoke-InkSetup $setup '/S' 32 } finally { $mutex.Dispose() }
    Write-Host 'PASS refuses an upgrade during use'
    Invoke-InkSetup $setup '/S'
    Test-InkInstall
    if ([IO.File]::ReadAllText($probe) -ne $token) {throw 'Upgrade touched user data'}
    Write-Host 'PASS upgrade with data retention'
    if ((Resolve-Path -LiteralPath "$app\Uninstall.exe").Path -ne "$env:LOCALAPPDATA\Programs\InkSuite\app\Uninstall.exe") { throw 'Uninstaller path mismatch' }
    Invoke-InkSetup "$app\Uninstall.exe" '/S'
    $until = [DateTime]::UtcNow.AddSeconds(90)
    while (((Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath $app)) -and [DateTime]::UtcNow -lt $until) { Start-Sleep -Milliseconds 300 }
    foreach ($item in $app,$reg,$menu) { if (Test-Path -LiteralPath $item) {throw "Uninstall left $item"} }
    if ([IO.File]::ReadAllText($probe) -ne $token) {throw 'Uninstall touched user data'}
    Write-Host 'PASS uninstall clears program and registration while preserving application data'
    if ($KeepInstalled) {
        Invoke-InkSetup $setup '/S'
        Test-InkInstall
        Write-Host "PASS reinstalled in $app"
    }
} finally {
    if ((Test-Path -LiteralPath $probe) -and [IO.File]::ReadAllText($probe) -eq $token) { Remove-Item -LiteralPath $probe }
}
