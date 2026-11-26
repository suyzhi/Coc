# Windows 端一键编译、测试与发布脚本
param(
    [switch]$SelfContained,
    [switch]$Test,
    [switch]$SelfTest,
    [switch]$Run
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot

function Resolve-DotNet {
    $cmd = Get-Command dotnet -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $local = Join-Path $env:LOCALAPPDATA "Microsoft\dotnet\dotnet.exe"
    if (Test-Path $local) { return $local }
    throw "未找到 .NET 8 SDK。请运行 winget install Microsoft.DotNet.SDK.8 或使用官方 dotnet-install.ps1 安装。"
}

$dotnet = Resolve-DotNet
$env:DOTNET_ROOT = Split-Path -Parent $dotnet
Write-Host "Using dotnet: $dotnet ($(& $dotnet --version))"

# 1. 生成应用图标（若不存在）
$iconPath = Join-Path $Root "src\Coc.App\Resources\AppIcon.ico"
if (-not (Test-Path $iconPath)) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "make-icon.ps1") -OutPath $iconPath
}

# 2. 编译或发布
$appProj = Join-Path $Root "src\Coc.App\Coc.App.csproj"
$distDir = Join-Path $Root "dist\Coc-win-x64"

if ($SelfContained) {
    Write-Host "Publishing self-contained single-file Windows executable..."
    & $dotnet publish $appProj -c Release -r win-x64 --self-contained true `
        -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
        -p:EnableCompressionInSingleFile=true -o $distDir
} else {
    Write-Host "Building Release Windows executable..."
    & $dotnet build (Join-Path $Root "Coc.sln") -c Release
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $dotnet publish $appProj -c Release -r win-x64 --self-contained false -o $distDir
}

if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$exePath = Join-Path $distDir "Coc.exe"
Write-Host "Build succeeded -> $exePath"

# 3. 单元测试
if ($Test) {
    Write-Host "Running xUnit tests..."
    if ($SelfContained) {
        & $dotnet test (Join-Path $Root "tests\Coc.Tests\Coc.Tests.csproj") -c Release
    } else {
        & $dotnet test (Join-Path $Root "tests\Coc.Tests\Coc.Tests.csproj") -c Release --no-build
    }
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

# 4. 命令行自检
if ($SelfTest) {
    Write-Host "Running Coc.exe --selftest..."
    & $exePath --selftest | Out-Host
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

# 5. 启动
if ($Run) {
    Start-Process -FilePath $exePath
}
