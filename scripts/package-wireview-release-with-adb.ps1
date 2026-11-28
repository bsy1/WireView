[CmdletBinding()]
param(
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version = '2.0.2',
    [string]$BuildDirectory,
    [string]$PlatformToolsDirectory,
    [string]$AndroidApk,
    [switch]$SkipAndroidApk
)

# Builds the production release package with a bundled ADB. Unlike
# package-wireview-release.ps1 this is intended for "complete" offline packages:
# a Release-only build tree, the official platform-tools folder, and the APK.
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not $BuildDirectory) { $BuildDirectory = "build/windows-version-$Version" }
if (-not $PlatformToolsDirectory) { $PlatformToolsDirectory = Join-Path $repoRoot 'platform-tools' }
if (-not $AndroidApk) { $AndroidApk = Join-Path $repoRoot 'android/app/build/outputs/apk/release/app-release.apk' }

$buildRoot = if ([System.IO.Path]::IsPathRooted($BuildDirectory)) { $BuildDirectory } else { Join-Path $repoRoot $BuildDirectory }
$runtimeDirectory = Join-Path $buildRoot 'windows/host'
$releaseDirectory = Join-Path $repoRoot 'release'
$packageName = "WireView-$Version-Windows-x64"
$packageDirectory = Join-Path $releaseDirectory $packageName
$archivePath = Join-Path $releaseDirectory "$packageName.zip"
$webViewLicenseDirectory = Join-Path $repoRoot 'external/webview2/sdk'
$amfLicenseDirectory = Join-Path $repoRoot 'external/amf'

foreach ($required in @(
    (Join-Path $runtimeDirectory 'wireview_control.exe'),
    (Join-Path $runtimeDirectory 'wireview_control_legacy.exe'),
    (Join-Path $runtimeDirectory 'wireview_host.exe'),
    (Join-Path $runtimeDirectory 'wireview_session.exe'),
    (Join-Path $runtimeDirectory 'wireview_vdd_broker.exe'),
    (Join-Path $runtimeDirectory 'web/index.html'),
    (Join-Path $runtimeDirectory 'assets/ui/copy-screen.png'),
    (Join-Path $runtimeDirectory 'data/device-models/android-cn-mobile.tsv'),
    (Join-Path $webViewLicenseDirectory 'LICENSE.txt'),
    (Join-Path $webViewLicenseDirectory 'NOTICE.txt'),
    (Join-Path $amfLicenseDirectory 'LICENSE.txt'),
    (Join-Path $amfLicenseDirectory 'README.md'),
    (Join-Path $PlatformToolsDirectory 'adb.exe'),
    (Join-Path $PlatformToolsDirectory 'AdbWinApi.dll'),
    (Join-Path $PlatformToolsDirectory 'AdbWinUsbApi.dll')
)) {
    if (-not (Test-Path -LiteralPath $required)) {
        throw "发布前检查失败，缺少：$required"
    }
}
if (-not $SkipAndroidApk -and -not (Test-Path -LiteralPath $AndroidApk)) {
    throw "缺少 Android APK：$AndroidApk（可用 -SkipAndroidApk 只打包 Windows 端）"
}

# Production-only gate: never package a Debug build or debug symbols.
$cachePath = Join-Path $buildRoot 'CMakeCache.txt'
if (-not (Test-Path -LiteralPath $cachePath)) { throw "缺少 CMakeCache.txt：$cachePath" }
if (-not (Select-String -Path $cachePath -Pattern '^CMAKE_BUILD_TYPE:STRING=Release$' -Quiet)) {
    throw "构建目录不是 Release 生产版本：$buildRoot"
}
$debugArtifacts = Get-ChildItem -Path $runtimeDirectory -Recurse -Include '*.pdb','*.ilk' -File
if ($debugArtifacts) { throw "构建目录包含调试符号，拒绝打包：$($debugArtifacts[0].FullName)" }

$webIndex = Get-Content -Raw -LiteralPath (Join-Path $runtimeDirectory 'web/index.html') -Encoding UTF8
if ($webIndex -notmatch [regex]::Escape("版本 $Version")) {
    throw "Windows 控制中心版本与发布版本 $Version 不一致，请先重新构建 Windows。"
}

if (Test-Path -LiteralPath $packageDirectory) { Remove-Item -LiteralPath $packageDirectory -Recurse -Force }
if (Test-Path -LiteralPath $archivePath) { Remove-Item -LiteralPath $archivePath -Force }
New-Item -ItemType Directory -Path $packageDirectory -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_control.exe') -Destination $packageDirectory
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_control.exe') -Destination (Join-Path $packageDirectory 'WireView 控制中心.exe')
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_control_legacy.exe') -Destination $packageDirectory
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_host.exe') -Destination $packageDirectory
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_session.exe') -Destination $packageDirectory
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'wireview_vdd_broker.exe') -Destination $packageDirectory
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'web') -Destination (Join-Path $packageDirectory 'web') -Recurse
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'assets') -Destination (Join-Path $packageDirectory 'assets') -Recurse
Copy-Item -LiteralPath (Join-Path $runtimeDirectory 'data') -Destination (Join-Path $packageDirectory 'data') -Recurse

# Fully self-contained ADB: ship the official complete platform-tools so that
# <package>\platform-tools\adb.exe is found without any SDK installation.
Copy-Item -LiteralPath $PlatformToolsDirectory -Destination (Join-Path $packageDirectory 'platform-tools') -Recurse

Copy-Item -LiteralPath (Join-Path $repoRoot 'docs/RELEASE_WINDOWS.md') -Destination (Join-Path $packageDirectory 'README.md')
if (-not $SkipAndroidApk) {
    Copy-Item -LiteralPath $AndroidApk -Destination (Join-Path $releaseDirectory "WireView-$Version-release.apk") -Force
    Copy-Item -LiteralPath $AndroidApk -Destination (Join-Path $packageDirectory "WireView-$Version-release.apk")
}

$dependencyTarget = Join-Path $packageDirectory '安装依赖'
New-Item -ItemType Directory -Path $dependencyTarget -Force | Out-Null
$licenseTarget = Join-Path $packageDirectory 'licenses/WebView2'
New-Item -ItemType Directory -Path $licenseTarget -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $webViewLicenseDirectory 'LICENSE.txt') -Destination $licenseTarget
Copy-Item -LiteralPath (Join-Path $webViewLicenseDirectory 'NOTICE.txt') -Destination $licenseTarget
$amfLicenseTarget = Join-Path $packageDirectory 'licenses/AMD-AMF'
New-Item -ItemType Directory -Path $amfLicenseTarget -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $amfLicenseDirectory 'LICENSE.txt') -Destination $amfLicenseTarget
Copy-Item -LiteralPath (Join-Path $amfLicenseDirectory 'README.md') -Destination $amfLicenseTarget

@'
扩展屏幕需要预先安装 Parsec Virtual Display Driver；复制主屏不需要。
WireView 发布包不分发 ParsecVDisplay.exe 或 Parsec VDD 驱动安装器。

请到 Parsec VDD 管理工具项目查看驱动安装与版本兼容性说明：
https://github.com/nomi-san/parsec-vdd
下载页面：
https://github.com/nomi-san/parsec-vdd/releases

安装后，确认设备管理器中的 Parsec Virtual Display Adapter 工作正常，
再打开 WireView 控制中心使用“扩展屏幕”。请保留其他程序已创建的虚拟显示器。
'@ | Set-Content -LiteralPath (Join-Path $dependencyTarget 'Parsec VDD 下载说明.txt') -Encoding utf8

@'
本发布包已内置完整的 Android SDK Platform Tools，位置为：
platform-tools\adb.exe（同目录包含 AdbWinApi.dll 与 AdbWinUsbApi.dll）

WireView 会按以下顺序查找 adb：
1. 环境变量 WIREVIEW_ADB、ADB 或 ADB_PATH（可指向 adb.exe、platform-tools 目录或包含 platform-tools 的目录）
2. 程序目录下的 platform-tools\adb.exe
3. ANDROID_HOME / ANDROID_SDK_ROOT 下的 platform-tools\adb.exe
4. 系统 PATH 中的 adb.exe

无需另装 Android SDK；如需使用其他 adb 版本，设置 WIREVIEW_ADB 指向新的 platform-tools 目录即可。
'@ | Set-Content -LiteralPath (Join-Path $packageDirectory '安装依赖/Android Platform Tools 说明.txt') -Encoding utf8

$debugArtifacts = Get-ChildItem -Path $packageDirectory -Recurse -Include '*.pdb','*.ilk' -File
if ($debugArtifacts) { throw "发布包包含调试符号：$($debugArtifacts[0].FullName)" }

Compress-Archive -LiteralPath $packageDirectory -DestinationPath $archivePath -CompressionLevel Optimal

$hash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $(Split-Path -Leaf $archivePath)" | Set-Content -LiteralPath (Join-Path $releaseDirectory "WireView-$Version-SHA256SUMS.txt") -Encoding ascii

Write-Output "WindowsPackage=$archivePath"
Write-Output "WindowsPackageDirectory=$packageDirectory"
if (-not $SkipAndroidApk) { Write-Output "AndroidApk=$(Join-Path $releaseDirectory "WireView-$Version-release.apk")" }
Write-Output "SHA256=$hash"
