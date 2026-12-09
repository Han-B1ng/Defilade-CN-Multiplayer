param(
    [Parameter(Mandatory=$true)][ValidateSet("Install","Uninstall")][string]$Action,
    [string]$GameDir = ""
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

function Find-DefiladeDir {
    $libs = @()
    $steamPath = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (-not $steamPath) {
        $steamPath = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -ErrorAction SilentlyContinue).InstallPath
    }
    if ($steamPath) {
        $steamPath = $steamPath -replace '/', '\'
        $libs += $steamPath
        $vdf = Join-Path $steamPath 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            Get-Content $vdf | Select-String '"path"\s+"([^"]+)"' | ForEach-Object {
                $p = $_.Matches[0].Groups[1].Value -replace '\\\\', '\'
                if ($libs -notcontains $p) { $libs += $p }
            }
        }
    }
    foreach ($lib in $libs) {
        $candidate = Join-Path $lib 'steamapps\common\Defilade Demo'
        if (Test-Path (Join-Path $candidate 'Defilade.exe')) {
            return $candidate
        }
    }
    return $null
}

try {
    $proc = Get-Process -Name 'Defilade' -ErrorAction SilentlyContinue
    if ($proc) {
        throw "检测到《Defilade Demo》正在运行（PID: $($proc.Id)），请先关闭游戏再重试。"
    }

    if (-not $GameDir) {
        $GameDir = Find-DefiladeDir
    }
    if (-not $GameDir) {
        Write-Host "未自动检测到 Defilade Demo 目录。" -ForegroundColor Yellow
        Write-Host "请在 Steam 右键 Defilade Demo -> 管理 -> 浏览本地文件，然后把文件夹路径复制粘贴到这里："
        $GameDir = (Read-Host "游戏目录路径").Trim('"').Trim()
    }
    if (-not (Test-Path (Join-Path $GameDir 'Defilade.exe'))) {
        throw "该目录下找不到 Defilade.exe：$GameDir"
    }

    Write-Host "已定位游戏目录：$GameDir" -ForegroundColor Cyan
    $dllPath  = Join-Path $GameDir 'libsentry.windows.release.x86_64.dll'
    $origPath = Join-Path $GameDir 'libsentry_orig.dll'
    $modsDir  = Join-Path $GameDir 'mods'
    $modsList = @('DefiladeSE', 'defilade_zh_plus', 'defilade_multiplayer_sauelw', 'defilade_1v1_sauelw', 'defilade_extra_maps')

    if ($Action -eq 'Install') {
        if (-not (Test-Path $origPath)) {
            if (Test-Path $dllPath) {
                $len = (Get-Item $dllPath).Length
                if ($len -ge 500000) {
                    Rename-Item -Path $dllPath -NewName 'libsentry_orig.dll'
                    Write-Host "[1/3] 已备份原版 DLL -> libsentry_orig.dll" -ForegroundColor Green
                } else {
                    Write-Host "[1/3] 检测到 DLL 已是 DefiladeSE 版本，跳过备份。" -ForegroundColor Yellow
                }
            }
        } else {
            Write-Host "[1/3] 已存在原版备份 libsentry_orig.dll，保留原备份。" -ForegroundColor Green
        }

        Copy-Item (Join-Path $repoRoot 'payload\libsentry.windows.release.x86_64.dll') $dllPath -Force
        Write-Host "[2/3] 已部署前置加载器 (DefiladeSE)" -ForegroundColor Green

        New-Item -ItemType Directory -Force -Path $modsDir | Out-Null
        foreach ($m in $modsList) {
            $dst = Join-Path $modsDir $m
            if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
            Copy-Item (Join-Path $repoRoot "mods\$m") $modsDir -Recurse -Force
        }
        Write-Host "[3/3] 已部署全中文汉化增强 + 联机 Mod（合作打AI / 1v1 / 额外地图）" -ForegroundColor Green
        Write-Host "`n安装完成！请通过 Steam 启动《Defilade Demo》：" -ForegroundColor Cyan
        Write-Host "  - 按 F9：打开 Mod 管理器（检查 4 个 Mod 是否均显示已加载）"
        Write-Host "  - 按 F7：打开联机面板（房主点【创建房间】，客机点【加入房间】输入 IP:24650）"
        Write-Host "  - 按 F8：打开隐藏额外地图（沙漠/沙漠河谷/冬日首都/写实秋日）"
    }
    else {
        foreach ($m in $modsList) {
            $dst = Join-Path $modsDir $m
            if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
        }
        if (Test-Path $origPath) {
            if (Test-Path $dllPath) { Remove-Item $dllPath -Force }
            Rename-Item -Path $origPath -NewName 'libsentry.windows.release.x86_64.dll'
            Write-Host "已还原原版 DLL 并清理全部汉化与联机 Mod。" -ForegroundColor Green
        } else {
            Write-Host "已清理全部 Mod 目录。如游戏异常请在 Steam 中验证游戏文件完整性。" -ForegroundColor Yellow
        }
    }
}
catch {
    Write-Host "`n操作失败：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
