# ==========================================
# VS Code Portable (Parent Dir Install Ver)
# ==========================================

# [1. 사용자 설정]
# 설치될 폴더 이름 (날짜 자동 생성)
$DateString = Get-Date -Format "yyyyMMdd"
$TargetFolderName = "vscode_portable_$DateString" 

# [2. 기본 설정]
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# ------------------------------------------
# [경로 설정 로직 - 핵심 변경 사항]
# ------------------------------------------
# 1) 입력(Input): 스크립트와 설정 파일이 있는 곳
$ScriptDir = $PSScriptRoot

# 2) 출력(Output): 설치가 진행될 곳 (스크립트의 상위 폴더)
#    예) C:\Users\test1\Documents\vscode_portable_setup -> C:\Users\test1\Documents
$InstallBaseDir = Split-Path -Parent $ScriptDir

# 3) 최종 경로 조립
$InstallDir = Join-Path -Path $InstallBaseDir -ChildPath $TargetFolderName
$ResultZipPath = Join-Path -Path $InstallBaseDir -ChildPath "$TargetFolderName.zip"
$DownloadCachePath = Join-Path -Path $InstallBaseDir -ChildPath "vscode_setup_cache.zip"

# 설정 파일은 스크립트 옆에 있는 것을 읽음
$ListFilePath = Join-Path -Path $ScriptDir -ChildPath "extensions_list.txt"
$VSCodeUrl = "https://update.code.visualstudio.com/latest/win32-x64-archive/stable"

# ------------------------------------------
# [UI 함수들]
# ------------------------------------------
function Watch-Download {
    param($Job, $DestPath, $TotalSize)
    $SimbolFull, $SimbolEmpty, $BarWidth = "█", "░", 30
    while ($Job.State -eq 'Running') {
        $CurrentSize = 0; if (Test-Path $DestPath) { $CurrentSize = (Get-Item $DestPath).Length }
        $Percent = 0; if ($TotalSize -gt 0) { $Percent = [math]::Min(100, [math]::Round(($CurrentSize / $TotalSize) * 100)) }
        $Filled = [math]::Floor(($Percent / 100) * $BarWidth)
        $Bar = ($SimbolFull * $Filled) + ($SimbolEmpty * ($BarWidth - $Filled))
        $CurMB = "{0:N1}" -f ($CurrentSize / 1MB); $TotMB = "{0:N1}" -f ($TotalSize / 1MB)
        Write-Host -NoNewline "`r  [$Bar] $Percent% ($CurMB / $TotMB MB) "
        Start-Sleep -Milliseconds 200
    }
    Write-Host ""; Receive-Job $Job -Wait | Out-Null
}
function Watch-Zip {
    param($Job, $ZipPath, $SourceSize)
    $SimbolFull, $SimbolEmpty, $BarWidth = "▒", "░", 30
    while ($Job.State -eq 'Running') {
        $CurrentSize = 0; if (Test-Path $ZipPath) { $CurrentSize = (Get-Item $ZipPath).Length }
        $Percent = 0; if ($SourceSize -gt 0) { $Percent = [math]::Round(($CurrentSize / $SourceSize) * 100) }
        $DisplayPercent = [math]::Min(100, $Percent)
        $Filled = [math]::Floor(($DisplayPercent / 100) * $BarWidth)
        $Bar = ($SimbolFull * $Filled) + ($SimbolEmpty * ($BarWidth - $Filled))
        $CurMB = "{0:N1}" -f ($CurrentSize / 1MB)
        Write-Host -NoNewline "`r  [$Bar] $Percent% (압축중: $CurMB MB) "
        Start-Sleep -Milliseconds 200
    }
    $FullBar = $SimbolFull * $BarWidth; Write-Host "`r  [$FullBar] 100% (압축 완료!)             " -ForegroundColor Green
    Receive-Job $Job -Wait | Out-Null
}
function Watch-Spinner {
    param($Job, $Message)
    $Frames = @("-", "\", "|", "/")
    $i = 0
    while ($Job.State -eq 'Running') {
        Write-Host -NoNewline "`r  $Message... $($Frames[$i]) "
        Start-Sleep -Milliseconds 100
        $i = ($i + 1) % $Frames.Count
    }
    Write-Host -NoNewline "`r  $Message... 완료!    `n"; Receive-Job $Job -Wait | Out-Null
}

Clear-Host
Write-Host "=========================================="
Write-Host "   VS Code Portable (상위 폴더 설치)"
Write-Host "=========================================="
Write-Host " [설정 위치] $ScriptDir" -ForegroundColor DarkGray
Write-Host " [설치 위치] $InstallDir" -ForegroundColor White

# 1. 설정 파일 확인
Write-Host "`n[1/6] 설정 파일 확인 (extensions_list.txt)" -ForegroundColor Cyan
if (-not (Test-Path $ListFilePath)) {
    $DefaultContent = @"
# [VS Code 확장 프로그램 목록]
MS-CEINTL.vscode-language-pack-ko
esbenp.prettier-vscode
ms-python.python
"@
    Set-Content -Path $ListFilePath -Value $DefaultContent -Encoding UTF8
    Write-Host "  -> 기본 목록 파일 생성됨." -ForegroundColor Yellow
}
$Extensions = Get-Content $ListFilePath | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" -and $_ -notmatch "^#" }
Write-Host "  -> 설치할 확장: $($Extensions.Count)개"

# 2. 클라이언트 다운로드
Write-Host "`n[2/6] 클라이언트 다운로드 (상위 폴더에 저장)" -ForegroundColor Cyan
$NeedDownload = $true
if (Test-Path $DownloadCachePath) {
    $CachedSize = (Get-Item $DownloadCachePath).Length
    if ($CachedSize -gt 50000000) {
        Write-Host "  -> [캐시 사용] 파일 있음 ($("{0:N1}" -f ($CachedSize / 1MB)) MB)" -ForegroundColor Green
        $NeedDownload = $false
    }
}

if ($NeedDownload) {
    try {
        $Req = Invoke-WebRequest -Uri $VSCodeUrl -Method Head -UseBasicParsing
        $TotalSize = $Req.Headers["Content-Length"]
    } catch { $TotalSize = 120000000 }

    $Job = Start-Job -ScriptBlock {
        param($Url, $Path); $ProgressPreference = 'SilentlyContinue'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Url -OutFile $Path
    } -ArgumentList $VSCodeUrl, $DownloadCachePath
    Watch-Download -Job $Job -DestPath $DownloadCachePath -TotalSize $TotalSize
}

# 3. 압축 해제
Write-Host "`n[3/6] 압축 해제 및 설정" -ForegroundColor Cyan
if (-not (Test-Path -Path $InstallDir)) { New-Item -Path $InstallDir -ItemType Directory -Force | Out-Null }

$Job = Start-Job -ScriptBlock {
    param($Zip, $Dest); $ProgressPreference = 'SilentlyContinue'
    Expand-Archive -Path $Zip -DestinationPath $Dest -Force
} -ArgumentList $DownloadCachePath, $InstallDir
Watch-Spinner -Job $Job -Message "  -> 파일 압축 푸는 중"

New-Item -Path "$InstallDir\data" -ItemType Directory -Force | Out-Null
New-Item -Path "$InstallDir\data\tmp" -ItemType Directory -Force | Out-Null

# 4. 확장 설치
Write-Host "`n[4/6] 확장 프로그램 설치" -ForegroundColor Cyan
$CodeBin = "$InstallDir\bin\code.cmd"
if (($Extensions.Count -gt 0) -and (Test-Path $CodeBin)) {
    foreach ($Ext in $Extensions) {
        $Job = Start-Job -ScriptBlock {
            param($Bin, $TargetExt); $ProgressPreference = 'SilentlyContinue'
            & $Bin --install-extension $TargetExt --force
        } -ArgumentList $CodeBin, $Ext
        Watch-Spinner -Job $Job -Message "  -> 설치 중: $Ext"
    }
}

# 5. 서버 파일 다운로드
Write-Host "`n[5/6] VS Code 서버 파일 준비 (Remote용)" -ForegroundColor Cyan
$ProductJsonPath = "$InstallDir\resources\app\product.json"
if (Test-Path $ProductJsonPath) {
    $JsonContent = Get-Content $ProductJsonPath -Raw | ConvertFrom-Json
    $CommitId = $JsonContent.commit
    Write-Host "  -> 버전 감지: $CommitId" -ForegroundColor Yellow

    $ServerBinDir = "$InstallDir\server_bin"
    if (-not (Test-Path $ServerBinDir)) { New-Item -Path $ServerBinDir -ItemType Directory -Force | Out-Null }
    
    $ServerTarPath = "$ServerBinDir\vscode-server-linux-x64.tar.gz"
    $ServerUrl = "https://update.code.visualstudio.com/commit:$CommitId/server-linux-x64/stable"

    try {
        $Req = Invoke-WebRequest -Uri $ServerUrl -Method Head -UseBasicParsing
        $SrvTotalSize = $Req.Headers["Content-Length"]
    } catch { $SrvTotalSize = 50000000 }

    $Job = Start-Job -ScriptBlock {
        param($Url, $Path); $ProgressPreference = 'SilentlyContinue'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $Url -OutFile $Path
    } -ArgumentList $ServerUrl, $ServerTarPath
    Watch-Download -Job $Job -DestPath $ServerTarPath -TotalSize $SrvTotalSize
} else { Write-Host "  -> [오류] product.json 없음." -ForegroundColor Red }

# 6. 백업
Write-Host "`n[6/6] 마무리" -ForegroundColor Cyan
$ZipChoice = Read-Host "  >> '$TargetFolderName' 폴더를 압축하시겠습니까? (y/n)"
if ($ZipChoice -eq 'y') {
    if (Test-Path $ResultZipPath) { Remove-Item $ResultZipPath -Force }
    Write-Host "  -> 용량 계산 중..." -NoNewline
    $SourceStats = Get-ChildItem -Path $InstallDir -Recurse | Measure-Object -Property Length -Sum
    $SourceSize = $SourceStats.Sum
    Write-Host " 완료!" -ForegroundColor Gray

    $Job = Start-Job -ScriptBlock {
        param($Src, $Dst); $ProgressPreference = 'SilentlyContinue'
        Compress-Archive -Path "$Src\*" -DestinationPath $Dst -CompressionLevel Optimal
    } -ArgumentList $InstallDir, $ResultZipPath
    Watch-Zip -Job $Job -ZipPath $ResultZipPath -SourceSize $SourceSize
    Write-Host "  -> 저장 위치: $ResultZipPath" -ForegroundColor White
}

Write-Host "`n=========================================="
Write-Host " 작업 완료! (엔터: 종료)" -ForegroundColor Cyan
Write-Host "=========================================="
Read-Host