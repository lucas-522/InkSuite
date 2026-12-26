[CmdletBinding()]
param(
    [ValidateSet('Setup','Build','Test','Smoke','Package','Verify','Release')]
    [string]$Task = 'Build',
    [switch]$Offline,
    [string]$SigningThumbprint = ''
)
$ErrorActionPreference = 'Stop'
if (-not [Environment]::Is64BitOperatingSystem) { throw 'Windows x64 required.' }
$root = Split-Path -Parent $PSScriptRoot
$win = Join-Path $root '.build\win'
$cache = Join-Path $win 'downloads'
$python = Join-Path $win 'python\python.exe'

function Get-InkDependency([string]$Path, [string]$Url, [string]$Hash) {
    if ((Test-Path -LiteralPath $Path) -and (Get-FileHash -LiteralPath $Path).Hash -eq $Hash) { return }
    if ($Offline) { throw "Missing or damaged dependency: $Path" }
    Write-Host "Downloading $([IO.Path]::GetFileName($Path))"
    & curl.exe --proto '=https' --proto-redir '=https' -fLsS --connect-timeout 25 --max-time 900 --retry 3 -o "$Path.part" $Url
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath "$Path.part").Hash -ne $Hash) { throw "Failed download or SHA256 mismatch: $Url" }
    Move-Item -LiteralPath "$Path.part" -Destination $Path -Force
}

& {
    if ($Task -in @('Setup','Release')) {
        New-Item -ItemType Directory -Path $cache,"$root\.build\model" -Force | Out-Null
        foreach ($row in Get-Content -LiteralPath "$root\windows\dependencies.sha256") {
            $hash,$url = $row -split '\s+'
            $name = [IO.Path]::GetFileName($url)
            if ($name -in @('LICENSE','NOTICE')) { $name = "codex.$name" }
            $dest = Join-Path $cache $name
            Get-InkDependency $dest $url $hash
            if ($name -like 'python-*-embed-amd64.zip') { $archive = $dest }
        }
        $revision = '3319cbf24023f005d076999c6cc39e9e6ab71a3a'
        foreach ($row in Get-Content -LiteralPath "$root\scripts\model.sha256") {
            $hash,$name = $row -split '\s+'
            Get-InkDependency "$root\.build\model\$name" "https://huggingface.co/wei2hu0/screen2tex-student-104m/resolve/$revision/$name" $hash
        }
        if (-not $Offline) {
            & npm.cmd ci --prefix $root --include=dev --ignore-scripts --no-audit --no-fund --cache "$win\npm-cache"
            if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' }
        }
        if (-not (Test-Path -LiteralPath "$root\node_modules\katex\dist\katex.min.js")) { throw 'Run the online Setup first.' }
        if (-not (Test-Path -LiteralPath "$root\node_modules\marked\package.json")) { throw 'Missing Markdown compiler. Run the online Setup first.' }
        New-Item -ItemType Directory -Path "$win\python" -Force | Out-Null
        & tar.exe -xf $archive -C "$win\python"
        if ($LASTEXITCODE -ne 0) { throw 'Cannot extract embedded Python' }
        Set-Content -LiteralPath "$win\python\python313._pth" -Value @('python313.zip','.','../py','..','../tutor') -Encoding ASCII
    }
    if (-not (Test-Path -LiteralPath $python)) { throw 'Run scripts\windows.ps1 Setup first.' }
    & $python -I -B -X utf8 "$root\windows\build.py" $Task $SigningThumbprint
    if ($LASTEXITCODE -ne 0) { throw "Windows $Task failed (exit $LASTEXITCODE)" }
}
