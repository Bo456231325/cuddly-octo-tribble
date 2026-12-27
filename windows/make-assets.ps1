[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'icons\icon-1024.png'
$assets = Join-Path $PSScriptRoot 'Package\Assets'
$iconDir = Join-Path $PSScriptRoot 'CrystalAtlas'

if (-not (Test-Path $source)) {
    throw "找不到图标源文件：$source"
}

New-Item -ItemType Directory -Force -Path $assets | Out-Null

function Save-ResizedPng {
    param(
        [int]$Size,
        [string]$Path
    )

    $bitmap = New-Object System.Drawing.Bitmap -ArgumentList $Size, $Size
    try {
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $graphics.DrawImage($image, 0, 0, $Size, $Size)
        }
        finally {
            $graphics.Dispose()
        }
        $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $bitmap.Dispose()
    }
}

$image = [System.Drawing.Image]::FromFile($source)
try {
    Save-ResizedPng -Size 50 -Path (Join-Path $assets 'StoreLogo.png')
    Save-ResizedPng -Size 44 -Path (Join-Path $assets 'Square44x44Logo.png')
    Save-ResizedPng -Size 150 -Path (Join-Path $assets 'Square150x150Logo.png')

    $tmpPng = Join-Path $env:TEMP 'crystal-atlas-icon-256.png'
    Save-ResizedPng -Size 256 -Path $tmpPng

    $png = [System.IO.File]::ReadAllBytes($tmpPng)
    $stream = New-Object System.IO.MemoryStream
    try {
        $writer = New-Object System.IO.BinaryWriter -ArgumentList $stream
        try {
            $writer.Write([UInt16]0)
            $writer.Write([UInt16]1)
            $writer.Write([UInt16]1)
            $writer.Write([Byte]0)
            $writer.Write([Byte]0)
            $writer.Write([Byte]0)
            $writer.Write([Byte]0)
            $writer.Write([UInt16]1)
            $writer.Write([UInt16]32)
            $writer.Write([UInt32]$png.Length)
            $writer.Write([UInt32]22)
            $writer.Write($png)
            $writer.Flush()

            [System.IO.File]::WriteAllBytes((Join-Path $iconDir 'app.ico'), $stream.ToArray())
        }
        finally {
            $writer.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}
finally {
    $image.Dispose()
}

Write-Host 'MSIX assets:'
Get-ChildItem $assets | Select-Object Name, Length
Write-Host ('app.ico: ' + (Join-Path $iconDir 'app.ico'))
