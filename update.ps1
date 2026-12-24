# ===================================================================
#    Telegram Boost 自动化极速更新程序
#    作者: yueyingzxq
#    仓库: yueyingzxq/my-tdesktop-boost
# ===================================================================

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = "Telegram Boost 极速自动更新器"

$repo = "yueyingzxq/my-tdesktop-boost"
$tag = "latest-boost"
$installDir = $PSScriptRoot

Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host "               Telegram Boost 一键极速更新工具                    " -ForegroundColor Green
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host " 仓库地址: https://github.com/$repo" -ForegroundColor Gray
Write-Host " 当前目录: $installDir" -ForegroundColor Gray
Write-Host "==================================================================" -ForegroundColor Cyan
Write-Host ""

# 启用 TLS 1.2
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# 代理检测与配置：探测本地常用代理端口（首选 v2rayN 10808 / 10809，备选 Clash 7890）
$proxyUrl = $null
$candidatePorts = @(10808, 10809, 7890)
foreach ($p in $candidatePorts) {
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $connect = $tcp.BeginConnect("127.0.0.1", $p, $null, $null)
        $wait = $connect.AsyncWaitHandle.WaitOne(150, $false)
        if ($wait -and $tcp.Connected) {
            $tcp.EndConnect($connect)
            $proxyUrl = "http://127.0.0.1:$p"
            $tcp.Close()
            break
        }
        $tcp.Close()
    } catch {}
}

if ($proxyUrl) {
    Write-Host " [代理加速] 已检测到本地加速代理通道 ($proxyUrl)，开启极速下载！" -ForegroundColor Green
    $proxy = New-Object System.Net.WebProxy($proxyUrl)
    $env:HTTP_PROXY = $proxyUrl
    $env:HTTPS_PROXY = $proxyUrl
} else {
    Write-Host " [网络提示] 未检测到本地代理端口，正在使用系统默认网络通道..." -ForegroundColor Yellow
    $proxy = [System.Net.WebRequest]::GetSystemWebProxy()
    $proxy.Credentials = [System.Net.CredentialCache]::DefaultCredentials
}
[System.Net.WebRequest]::DefaultWebProxy = $proxy
Write-Host ""

Write-Host "[步骤 1/5] 正在检查 GitHub 云端最新版本..." -ForegroundColor Cyan

$release = $null
$apiUrl = "https://api.github.com/repos/$repo/releases/tags/$tag"
$apiUrlLatest = "https://api.github.com/repos/$repo/releases/latest"

try {
    $wc = New-Object System.Net.WebClient
    $wc.Proxy = $proxy
    $wc.Headers.Add("User-Agent", "Telegram-Boost-Updater")
    $json = $wc.DownloadString($apiUrl)
    $release = $json | ConvertFrom-Json
} catch {
    # 尝试 latest 接口
    try {
        $wc2 = New-Object System.Net.WebClient
        $wc2.Proxy = $proxy
        $wc2.Headers.Add("User-Agent", "Telegram-Boost-Updater")
        $json = $wc2.DownloadString($apiUrlLatest)
        $release = $json | ConvertFrom-Json
    } catch {
        Write-Host ""
        Write-Host "------------------------------------------------------------------" -ForegroundColor Yellow
        Write-Host "【提示】云端 Actions 正在打包编译中，暂未发布 Release 安装包。" -ForegroundColor Yellow
        Write-Host "       首次云端编译通常需要约 35 分钟。" -ForegroundColor Gray
        Write-Host "       您可以前往以下网址查看编译进度:" -ForegroundColor Gray
        Write-Host "       https://github.com/$repo/actions" -ForegroundColor Cyan
        Write-Host "       编译发布完成后，直接再次双击本脚本即可自动极速更新！" -ForegroundColor Yellow
        Write-Host "------------------------------------------------------------------" -ForegroundColor Yellow
        Write-Host ""
        Read-Host "按 Enter 回车键退出"
        exit 0
    }
}

if (-not $release -or -not $release.assets -or $release.assets.Count -eq 0) {
    Write-Host ""
    Write-Host "【提示】云端 Release 正在上传资产中，请稍候 2~3 分钟再试！" -ForegroundColor Yellow
    Write-Host ""
    Read-Host "按 Enter 回车键退出"
    exit 0
}

# 优先选择高效 Windows 压缩包 Telegram_x64_qt6.zip (约 80MB)，排除 macOS 压缩包，其次备选单个 exe
$targetAsset = $release.assets | Where-Object { 
    $_.name -like '*x64*.zip' -or ($_.name -like '*Telegram*.zip' -and $_.name -notlike '*macOS*')
} | Select-Object -First 1
if (-not $targetAsset) {
    $targetAsset = $release.assets | Where-Object { $_.name -eq 'Telegram.exe' } | Select-Object -First 1
}

if (-not $targetAsset) {
    Write-Host "【错误】未在云端 Release 中找到可用的 Telegram 安装文件。" -ForegroundColor Red
    Read-Host "按 Enter 回车键退出"
    exit 1
}

$downloadUrl = $targetAsset.browser_download_url
$remoteSize = $targetAsset.size
$remoteSizeMB = [Math]::Round($remoteSize / 1MB, 2)
$remoteDate = [DateTime]::Parse($targetAsset.updated_at).ToLocalTime().ToString("yyyy-MM-dd HH:mm:ss")
$isZip = $targetAsset.name.EndsWith(".zip")

Write-Host "   - 最新版本: $($release.name) ($($release.tag_name))" -ForegroundColor Green
Write-Host "   - 发布文件: $($targetAsset.name) ($remoteSizeMB MB)" -ForegroundColor Gray
Write-Host "   - 构建时间: $remoteDate" -ForegroundColor Gray
Write-Host ""

# 版本比对逻辑
$localExe = Join-Path $installDir "Telegram.exe"
$versionFile = Join-Path $installDir ".boost_version.json"
$needUpdate = $true

if (Test-Path $versionFile) {
    try {
        $savedVer = Get-Content $versionFile -Raw | ConvertFrom-Json
        if ($savedVer.asset_id -eq $targetAsset.id) {
            $needUpdate = $false
        }
    } catch {}
}

if (-not $needUpdate) {
    Write-Host "------------------------------------------------------------------" -ForegroundColor Green
    Write-Host "【恭喜】您当前运行的 Telegram Boost 已经是最新版本，无需重复更新！" -ForegroundColor Green
    Write-Host "------------------------------------------------------------------" -ForegroundColor Green
    Write-Host ""
    $choice = Read-Host "是否强制重新下载覆盖？(Y/N, 默认 N)"
    if ($choice -ne "Y" -and $choice -ne "y") {
        Write-Host "已取消更新。"
        Start-Sleep -Seconds 2
        exit 0
    }
}

Write-Host "[步骤 2/5] 正在极速下载最新加速包 ($remoteSizeMB MB)..." -ForegroundColor Cyan

$tempFile = if ($isZip) { Join-Path $installDir "_download_temp.zip" } else { Join-Path $installDir "_download_temp.exe" }
if (Test-Path $tempFile) { Remove-Item $tempFile -Force }

# 优先使用 Windows 内置高吞吐 curl.exe 进行下载（速度比 WebClient 快数倍且带原生传输进度）
$hasCurl = (Get-Command "curl.exe" -ErrorAction SilentlyContinue) -ne $null
$downloadSuccess = $false

if ($hasCurl) {
    $curlArgs = @("-L", "--progress-bar", "--fail", "--retry", "3", "--retry-delay", "1")
    if ($proxyUrl) {
        $curlArgs += @("-x", $proxyUrl)
    }
    $curlArgs += @($downloadUrl, "-o", $tempFile)
    
    & curl.exe @curlArgs
    if ($LASTEXITCODE -eq 0 -and (Test-Path $tempFile) -and ((Get-Item $tempFile).Length -gt 0)) {
        $downloadSuccess = $true
    }
}

# 若无 curl 或 curl 失败，使用 WebClient 进行流式保底下载
if (-not $downloadSuccess) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($downloadUrl)
        $req.Proxy = $proxy
        $req.UserAgent = "Telegram-Boost-Updater"
        $req.Timeout = 60000
        $resp = $req.GetResponse()
        $totalBytes = $resp.ContentLength
        $respStream = $resp.GetResponseStream()
        $fs = New-Object System.IO.FileStream($tempFile, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        
        $buffer = New-Object byte[] 65536
        $totalRead = 0
        $lastReport = -1
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        
        while (($read = $respStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $fs.Write($buffer, 0, $read)
            $totalRead += $read
            if ($totalBytes -gt 0) {
                $percent = [int](($totalRead * 100) / $totalBytes)
                if ($percent -ne $lastReport -and $percent % 5 -eq 0) {
                    $lastReport = $percent
                    $mbRead = [Math]::Round($totalRead / 1MB, 1)
                    $mbTotal = [Math]::Round($totalBytes / 1MB, 1)
                    $speed = [Math]::Round(($totalRead / 1MB) / [Math]::Max(0.1, $sw.Elapsed.TotalSeconds), 1)
                    $barLength = 30
                    $filled = [Math]::Round(($percent / 100) * $barLength)
                    $empty = $barLength - $filled
                    $bar = ("=" * $filled) + (">") + (" " * [Math]::Max(0, $empty - 1))
                    Write-Host "`r   [$bar] $percent% ($mbRead MB / $mbTotal MB - $speed MB/s)" -NoNewline -ForegroundColor Green
                }
            }
        }
        $fs.Close()
        $respStream.Close()
        $resp.Close()
        $downloadSuccess = $true
    } catch {
        Write-Host "`n[错误] 下载失败: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "请确保已启动代理工具 (v2rayN) 并正常连接网络。" -ForegroundColor Yellow
        Read-Host "按 Enter 退出"
        exit 1
    }
}

Write-Host "`n   [完成] 下载成功！" -ForegroundColor Green
Write-Host ""

# 辅助函数：检测文件是否已解除占用可独占写入
function Test-FileUnlocked {
    param([string]$FilePath)
    if (-not (Test-Path -LiteralPath $FilePath)) {
        return $true
    }
    try {
        $fs = [System.IO.File]::Open($FilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        $fs.Close()
        $fs.Dispose()
        return $true
    } catch {
        return $false
    }
}

# 辅助函数：获取当前安装目录下运行中的 Telegram / Updater / TelegramWidgetHelper 进程
function Get-InstallDirProcesses {
    param([string]$TargetDir)
    $normalizedDir = [System.IO.Path]::GetFullPath($TargetDir).TrimEnd('\') + '\'
    $all = Get-Process -Name "Telegram", "Updater", "TelegramWidgetHelper" -ErrorAction SilentlyContinue
    if (-not $all) {
        return @()
    }
    $matched = @()
    foreach ($proc in $all) {
        $procPath = $null
        try { $procPath = $proc.Path } catch {}
        if (-not $procPath -or $procPath.StartsWith($normalizedDir, [System.StringComparison]::OrdinalIgnoreCase)) {
            $matched += $proc
        }
    }
    return $matched
}

# 辅助函数：结束目标进程并等待内核句柄释放
function Stop-TelegramProcessesAndWait {
    param(
        [string]$TargetDir,
        [string]$TargetExe,
        [int]$TimeoutSeconds = 15
    )
    $updaterExe = Join-Path $TargetDir "Updater.exe"
    $helperExe = Join-Path $TargetDir "modules\x64\TelegramWidgetHelper.exe"
    $procs = Get-InstallDirProcesses -TargetDir $TargetDir
    $hadProcs = ($procs.Count -gt 0)
    if ($hadProcs) {
        Write-Host "   检测到 Telegram / Updater 正在运行，正在平稳关闭以替换程序文件..." -ForegroundColor Yellow
        foreach ($p in $procs) {
            try { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } catch {}
        }
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $remaining = Get-InstallDirProcesses -TargetDir $TargetDir
        if ($remaining) {
            foreach ($p in $remaining) {
                try { & taskkill.exe /F /T /PID $p.Id 2>$null | Out-Null } catch {}
            }
        }
        $exeUnlocked = Test-FileUnlocked -FilePath $TargetExe
        $updUnlocked = Test-FileUnlocked -FilePath $updaterExe
        $hlpUnlocked = Test-FileUnlocked -FilePath $helperExe
        if (-not $remaining -and $exeUnlocked -and $updUnlocked -and $hlpUnlocked) {
            if ($hadProcs) {
                Write-Host "   已成功关闭旧进程并释放文件占用。" -ForegroundColor Gray
            } else {
                Write-Host "   Telegram 未在运行，准备就绪。" -ForegroundColor Gray
            }
            return $true
        }
        Start-Sleep -Milliseconds 300
    }
    return $false
}

# 辅助函数：带占用重试的严格文件替换（失败返回错误信息而不伪造成功）
function Copy-FileStrictWithRetry {
    param(
        [string]$SourcePath,
        [string]$DestPath,
        [string]$TargetDir,
        [int]$MaxAttempts = 15
    )
    $lastError = $null
    for ($i = 1; $i -le $MaxAttempts; $i++) {
        if (Test-FileUnlocked -FilePath $DestPath) {
            try {
                Copy-Item -LiteralPath $SourcePath -Destination $DestPath -Force -ErrorAction Stop
                return @{ Success = $true; Error = $null }
            } catch {
                $lastError = $_.Exception.Message
            }
        } else {
            $lastError = "目标文件正被其他进程占用: $DestPath"
        }

        if ($i -lt $MaxAttempts) {
            $lingering = Get-InstallDirProcesses -TargetDir $TargetDir
            foreach ($p in $lingering) {
                try { & taskkill.exe /F /T /PID $p.Id 2>$null | Out-Null } catch {}
            }
            Start-Sleep -Milliseconds 500
        }
    }
    return @{ Success = $false; Error = $lastError }
}

# 步骤 3: 检查并平稳退出运行中的 Telegram
Write-Host "[步骤 3/5] 检测 Telegram 运行状态..." -ForegroundColor Cyan
$unlocked = Stop-TelegramProcessesAndWait -TargetDir $installDir -TargetExe $localExe -TimeoutSeconds 15
if (-not $unlocked) {
    Write-Host "   [警告] Telegram.exe 仍可能被其他进程或权限占用，稍后将尝试等待重试..." -ForegroundColor Yellow
}
Write-Host ""

# 步骤 4: 替换核心程序文件
Write-Host "[步骤 4/5] 正在安装并无缝替换主程序..." -ForegroundColor Cyan

if ($isZip) {
    $extractFolder = Join-Path $installDir "_extract_temp"
    if (Test-Path $extractFolder) { Remove-Item $extractFolder -Recurse -Force }
    
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($tempFile, $extractFolder)
    
    # 查找提取出来的 Telegram.exe
    $extractedExe = Get-ChildItem -Path $extractFolder -Recurse -Filter "Telegram.exe" | Select-Object -First 1
    if ($extractedExe) {
        $exeResult = Copy-FileStrictWithRetry -SourcePath $extractedExe.FullName -DestPath $localExe -TargetDir $installDir
        if ($exeResult.Success) {
            Write-Host "   [更新] Telegram.exe 已更新" -ForegroundColor Green
        } else {
            Write-Host "   [错误] 无法替换 Telegram.exe：$($exeResult.Error)" -ForegroundColor Red
            Write-Host "   请先完全退出正在运行的 Telegram（包括系统托盘），若曾以管理员权限运行请以管理员身份执行更新脚本后重试。" -ForegroundColor Yellow
            Remove-Item $extractFolder -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
            Read-Host "按 Enter 键退出"
            exit 1
        }
    } else {
        Write-Host "   [错误] 压缩包内未找到 Telegram.exe！更新中止。" -ForegroundColor Red
        Remove-Item $extractFolder -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
        Read-Host "按 Enter 键退出"
        exit 1
    }
    
    $extractedUpdater = Get-ChildItem -Path $extractFolder -Recurse -Filter "Updater.exe" | Select-Object -First 1
    if ($extractedUpdater) {
        $updDest = Join-Path $installDir "Updater.exe"
        $updResult = Copy-FileStrictWithRetry -SourcePath $extractedUpdater.FullName -DestPath $updDest -TargetDir $installDir -MaxAttempts 10
        if ($updResult.Success) {
            Write-Host "   [更新] Updater.exe 已更新" -ForegroundColor Green
        } else {
            Write-Host "   [警告] Updater.exe 替换失败（$($updResult.Error)），但不影响主程序使用。" -ForegroundColor Yellow
        }
    }

    $extractedHelper = Get-ChildItem -Path $extractFolder -Recurse -Filter "TelegramWidgetHelper.exe" | Select-Object -First 1
    if ($extractedHelper) {
        $helperDir = Join-Path $installDir "modules\x64"
        if (-not (Test-Path $helperDir)) { New-Item -ItemType Directory -Path $helperDir -Force | Out-Null }
        $helperDest = Join-Path $helperDir "TelegramWidgetHelper.exe"
        $helperResult = Copy-FileStrictWithRetry -SourcePath $extractedHelper.FullName -DestPath $helperDest -TargetDir $installDir -MaxAttempts 10
        if ($helperResult.Success) {
            Write-Host "   [更新] modules\x64\TelegramWidgetHelper.exe 已更新" -ForegroundColor Green
        } else {
            Write-Host "   [警告] TelegramWidgetHelper.exe 替换失败（$($helperResult.Error)）。" -ForegroundColor Yellow
        }
    }

    # 同步更新配套文档与 update.ps1 脚本（不覆盖正在等待返回偏移的 .bat 父脚本，非关键文件占用时不中断更新）
    foreach ($assetName in @("README.md", "新手使用指南.txt", "QuickStart_Guide.txt", "update.ps1")) {
        $extraFile = Get-ChildItem -Path $extractFolder -Recurse -Filter $assetName | Select-Object -First 1
        if ($extraFile) {
            Copy-Item -LiteralPath $extraFile.FullName -Destination (Join-Path $installDir $assetName) -Force -ErrorAction SilentlyContinue
        }
    }
    
    # 清理临时文件
    Remove-Item $extractFolder -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
} else {
    $exeResult = Copy-FileStrictWithRetry -SourcePath $tempFile -DestPath $localExe -TargetDir $installDir
    Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
    if ($exeResult.Success) {
        Write-Host "   [更新] Telegram.exe 已更新" -ForegroundColor Green
    } else {
        Write-Host "   [错误] 无法替换 Telegram.exe：$($exeResult.Error)" -ForegroundColor Red
        Write-Host "   请先完全退出正在运行的 Telegram（包括系统托盘）后重试。" -ForegroundColor Yellow
        Read-Host "按 Enter 键退出"
        exit 1
    }
}

# 保存更新记录
$versionData = @{
    asset_id = $targetAsset.id
    name = $release.name
    tag = $release.tag_name
    updated_at = $targetAsset.updated_at
} | ConvertTo-Json
Set-Content -Path $versionFile -Value $versionData -Encoding UTF8

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Green
Write-Host "           【更新成功】Telegram Boost 已成功更新！                " -ForegroundColor Green
Write-Host "       个人配置、登录凭据和聊天记录（tdata）100% 完整保留。        " -ForegroundColor Green
Write-Host "==================================================================" -ForegroundColor Green
Write-Host ""

# 步骤 5: 重启 Telegram
Write-Host "[步骤 5/5] 正在自动重新启动 Telegram..." -ForegroundColor Cyan
Start-Process -FilePath $localExe
Write-Host "   Telegram 已重新启动！" -ForegroundColor Green
Write-Host ""

Write-Host "本窗口将在 4 秒后自动退出..." -ForegroundColor Gray
Start-Sleep -Seconds 4
exit 0
