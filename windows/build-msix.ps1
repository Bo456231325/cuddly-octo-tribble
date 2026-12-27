[CmdletBinding()]
param(
    [string]$Configuration = 'Release',
    [string]$Version = '1.1.0.0',
    [switch]$SelfSign,
    [string]$CertPath,
    [string]$CertPassword
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$windowsDir = $PSScriptRoot
$root = Split-Path -Parent $windowsDir
$project = Join-Path $windowsDir 'CrystalAtlas\CrystalAtlas.csproj'
$assets = Join-Path $windowsDir 'Package\Assets'
$manifestTemplate = Join-Path $windowsDir 'Package\AppxManifest.xml'
$outDir = Join-Path $windowsDir 'out'
$stageDir = Join-Path $outDir 'pkg'
$msixPath = Join-Path $outDir ("CrystalAtlas_{0}_x64.msix" -f $Version)

if ($Version -notmatch '^\d+\.\d+\.\d+\.\d+$') {
    throw "版本号必须是四段式数字，例如 1.1.0.0；当前为：$Version"
}

$requiredFiles = @(
    (Join-Path $root 'index.html'),
    (Join-Path $root 'manifest.webmanifest'),
    (Join-Path $root 'icons\icon-192.png'),
    $project,
    $manifestTemplate
)
foreach ($required in $requiredFiles) {
    if (-not (Test-Path $required)) {
        throw "缺少文件：$required"
    }
}

Write-Host '== 1/6 生成 MSIX 图标 =='
& (Join-Path $windowsDir 'make-assets.ps1')

Write-Host '== 2/6 编译 CrystalAtlas.exe =='
$dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
if (-not $dotnet) {
    throw '未找到 dotnet。请安装 .NET SDK 8（或在 GitHub Actions 中运行本脚本）。'
}
& $dotnet.Source restore $project
if ($LASTEXITCODE -ne 0) {
    throw "dotnet restore 失败（退出码 $LASTEXITCODE）。"
}
& $dotnet.Source build $project -c $Configuration --no-restore
if ($LASTEXITCODE -ne 0) {
    throw "dotnet build 失败（退出码 $LASTEXITCODE）。"
}

$binDir = Join-Path $windowsDir "CrystalAtlas\bin\$Configuration\net48"
if (-not (Test-Path (Join-Path $binDir 'CrystalAtlas.exe'))) {
    throw "编译输出不完整：$binDir"
}

Write-Host '== 3/6 组装包内容 =='
if (Test-Path $stageDir) {
    Remove-Item -LiteralPath $stageDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir 'Assets') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir 'www') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $stageDir 'www\icons') | Out-Null

Get-ChildItem $binDir -File |
    Where-Object { $_.Extension -in @('.exe', '.dll', '.config') } |
    Copy-Item -Destination $stageDir -Force

$loader = Get-ChildItem $binDir -Recurse -File -Filter 'WebView2Loader.dll' -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $loader) {
    $nugetRoot = Join-Path $env:USERPROFILE '.nuget\packages'
    if ($env:NUGET_PACKAGES) {
        $nugetRoot = $env:NUGET_PACKAGES
    }
    $nugetLoader = Join-Path $nugetRoot 'microsoft.web.webview2\1.0.4370.26\runtimes\win-x64\native\WebView2Loader.dll'
    if (Test-Path $nugetLoader) {
        $loader = Get-Item $nugetLoader
    }
}
if (-not $loader) {
    throw '未找到 WebView2Loader.dll，WebView2 包可能未正确还原。'
}
Copy-Item $loader.FullName (Join-Path $stageDir 'WebView2Loader.dll') -Force

Copy-Item (Join-Path $assets '*') (Join-Path $stageDir 'Assets') -Force

[xml]$manifestXml = [System.IO.File]::ReadAllText($manifestTemplate, [System.Text.Encoding]::UTF8)
$namespaceManager = New-Object System.Xml.XmlNamespaceManager -ArgumentList $manifestXml.NameTable
$namespaceManager.AddNamespace('appx', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
$identityNode = $manifestXml.SelectSingleNode('/appx:Package/appx:Identity', $namespaceManager)
if (-not $identityNode) {
    throw 'AppxManifest.xml 中找不到 Identity 节点。'
}
$identityNode.SetAttribute('Version', $Version)
$manifestXml.Save((Join-Path $stageDir 'AppxManifest.xml'))

Copy-Item (Join-Path $root 'index.html') (Join-Path $stageDir 'www\index.html') -Force
Copy-Item (Join-Path $root 'manifest.webmanifest') (Join-Path $stageDir 'www\manifest.webmanifest') -Force
if (Test-Path (Join-Path $root 'privacy.html')) {
    Copy-Item (Join-Path $root 'privacy.html') (Join-Path $stageDir 'www\privacy.html') -Force
}
Copy-Item (Join-Path $root 'icons\*') (Join-Path $stageDir 'www\icons') -Recurse -Force

# 原生包不需要 Service Worker，避免 https://crystal.local 上缓存旧内容。
$entryPath = Join-Path $stageDir 'www\index.html'
$entry = [System.IO.File]::ReadAllText($entryPath)
$entry = $entry.Replace(
    "if ('serviceWorker' in navigator && /^https?:$/.test(location.protocol)) {",
    'if (false) {')
if ($entry.Contains("if ('serviceWorker' in navigator")) {
    throw '未能禁用 Service Worker：index.html 中的注册语句已变化，请更新 build-msix.ps1 的替换规则。'
}
[System.IO.File]::WriteAllText($entryPath, $entry, [System.Text.UTF8Encoding]::new($false))

Write-Host '== 4/6 查找 MakeAppx =='
$makeappx = $null
$kitsRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
if (Test-Path $kitsRoot) {
    $makeappx = Get-ChildItem $kitsRoot -Recurse -File -Filter 'makeappx.exe' -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '\\x64\\makeappx\.exe$' } |
        Sort-Object FullName -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $makeappx) {
    $command = Get-Command makeappx.exe -ErrorAction SilentlyContinue
    if ($command) {
        $makeappx = $command.Source
    }
}
if (-not $makeappx) {
    throw '未找到 makeappx.exe。请安装 Windows 10/11 SDK（或在 GitHub Actions 中运行本脚本）。'
}

Write-Host '== 5/6 打包 MSIX =='
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
& $makeappx pack /d $stageDir /p $msixPath /o
if ($LASTEXITCODE -ne 0) {
    throw "MakeAppx 打包失败（退出码 $LASTEXITCODE）。"
}

Write-Host '== 6/6 签名 =='
if ($SelfSign) {
    $password = 'CrystalAtlas-' + [Guid]::NewGuid().ToString('N').Substring(0, 10)
    $certificate = New-SelfSignedCertificate `
        -Type Custom `
        -Subject 'CN=2F063006-41D8-4813-8F90-78BD97F62E98' `
        -KeyUsage DigitalSignature `
        -KeyExportPolicy Exportable `
        -FriendlyName 'Crystal Atlas MSIX test signing' `
        -CertStoreLocation 'Cert:\CurrentUser\My' `
        -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3')

    $pfx = Join-Path $outDir 'CrystalAtlas-test.pfx'
    $securePassword = ConvertTo-SecureString -String $password -Force -AsPlainText
    Export-PfxCertificate -Cert $certificate -FilePath $pfx -Password $securePassword | Out-Null
    Export-Certificate -Cert $certificate -FilePath (Join-Path $outDir 'CrystalAtlas-test.cer') | Out-Null

    $CertPath = $pfx
    $CertPassword = $password
}

if ($CertPath) {
    if (-not (Test-Path $CertPath)) {
        throw "找不到证书：$CertPath"
    }

    $signtool = $null
    if (Test-Path $kitsRoot) {
        $signtool = Get-ChildItem $kitsRoot -Recurse -File -Filter 'signtool.exe' -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
            Sort-Object FullName -Descending |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $signtool) {
        $command = Get-Command signtool.exe -ErrorAction SilentlyContinue
        if ($command) {
            $signtool = $command.Source
        }
    }
    if (-not $signtool) {
        throw '未找到 signtool.exe，无法签名。'
    }

    & $signtool sign /fd SHA256 /f $CertPath /p $CertPassword $msixPath
    if ($LASTEXITCODE -ne 0) {
        throw "SignTool 签名失败（退出码 $LASTEXITCODE）。"
    }
    Write-Host "已签名：$msixPath"
}
else {
    Write-Host '未签名（可直接上传到 Microsoft Store，商店会重新签名）。'
}

$hash = Get-FileHash -Path $msixPath -Algorithm SHA256
$size = (Get-Item $msixPath).Length
Write-Host ''
Write-Host "完成：$msixPath"
Write-Host ("大小：{0:N0} 字节" -f $size)
Write-Host ("SHA256：{0}" -f $hash.Hash)
