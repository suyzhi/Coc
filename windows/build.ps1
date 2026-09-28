<#
.SYNOPSIS
    Coc 翻译（Windows 版）构建脚本 —— 对应 macOS 版的 scripts/build.sh。

.EXAMPLE
    .\build.ps1                  # 编译 Debug 版本
    .\build.ps1 -Run             # 编译并启动
    .\build.ps1 -SelfTest        # 编译并跑自检（不启动界面）
    .\build.ps1 -Publish                # 发布到 dist\（依赖已安装的 .NET 10 桌面运行时，约 25 MB）
    .\build.ps1 -Publish -SelfContained  # 发布自包含单文件（约 173 MB，目标机器无需装 .NET）
#>
[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')] [string] $Configuration = 'Debug',
    [switch] $Run,
    [switch] $SelfTest,
    [switch] $Publish,
    [switch] $SelfContained,
    [string] $OutputDir
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$project = Join-Path $root 'Coc.Windows\Coc.Windows.csproj'

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw '未找到 dotnet。请先安装 .NET 10 SDK：https://dotnet.microsoft.com/download'
}
$sdk = (dotnet --list-sdks | Select-Object -Last 1)
Write-Host "使用 SDK：$sdk" -ForegroundColor DarkGray

function Get-ExePath([string] $dir) {
    $exe = Join-Path $dir 'Coc.exe'
    if (-not (Test-Path $exe)) { throw "没有找到可执行文件：$exe" }
    return $exe
}

# ---------- 发布 ----------
if ($Publish) {
    if (-not $OutputDir) { $OutputDir = Join-Path $root 'dist' }
    $selfContained = [bool]$SelfContained

    Write-Host ("
发布 Release" + $(if ($selfContained) { '（自包含单文件，目标机器无需装 .NET）' } else { '（依赖已安装的 .NET 10 桌面运行时）' })) -ForegroundColor Cyan

    if (Test-Path $OutputDir) { Remove-Item $OutputDir -Recurse -Force }

    # 注意：不要用 $args 这个 PowerShell 自动变量名
    $dotnetArgs = @(
        'publish', $project,
        '-c', 'Release',
        '-r', 'win-x64',
        '--self-contained', $(if ($selfContained) { 'true' } else { 'false' }),
        '-p:DebugType=none',
        '-o', $OutputDir,
        '--nologo', '-v', 'q'
    )
    if ($selfContained) {
        $dotnetArgs += @('-p:PublishSingleFile=true', '-p:IncludeNativeLibrariesForSelfExtract=true')
    }
    & dotnet @dotnetArgs
    if ($LASTEXITCODE -ne 0) { throw "发布失败（exit $LASTEXITCODE）" }

    $exe = Get-ExePath $OutputDir
    $size = [Math]::Round((Get-ChildItem $OutputDir -File | Measure-Object Length -Sum).Sum / 1MB, 1)
    $fileCount = (Get-ChildItem $OutputDir -File).Count
    if (-not $selfContained) {
        Write-Host '  提示：运行目标机器需要 .NET 10 桌面运行时；想免依赖请加 -SelfContained。' -ForegroundColor DarkYellow
    }
    Write-Host ("
完成：$exe") -ForegroundColor Green
    Write-Host ("  输出目录 $fileCount 个文件，共 $size MB") -ForegroundColor Green
    if ($SelfTest) {
        Write-Host '运行自检…' -ForegroundColor DarkGray
        & $exe --selftest | Out-Null
        Write-Host "自检退出码：$LASTEXITCODE"
        Get-Content (Join-Path $env:APPDATA 'Coc\selftest.txt') -ErrorAction SilentlyContinue
    }
    if ($Run) { Start-Process $exe }
    return
}

# ---------- 编译 ----------
Write-Host "
编译 $Configuration…" -ForegroundColor Cyan
& dotnet build $project -c $Configuration --nologo -v q
if ($LASTEXITCODE -ne 0) { throw "编译失败（exit $LASTEXITCODE）" }

$tfm = 'net10.0-windows10.0.19041.0'
$outDir = Join-Path $root "Coc.Windows\bin\$Configuration\$tfm"
$exe = Get-ExePath $outDir
Write-Host "完成：$exe" -ForegroundColor Green

if ($SelfTest) {
    Write-Host "
运行自检（不启动界面）…
" -ForegroundColor Cyan
    & $exe --selftest | Out-Null
    $code = $LASTEXITCODE
    $report = Join-Path $env:APPDATA 'Coc\selftest.txt'
    if (Test-Path $report) { Get-Content $report } else { Write-Warning '没有生成自检报告' }
    Write-Host "自检退出码：$code"
    exit $code
}

if ($Run) {
    Write-Host '启动 Coc…' -ForegroundColor Cyan
    Start-Process $exe
}
