# 生成 Windows 多分辨率应用图标 AppIcon.ico（与 macOS make-icon.swift 设计一致）
param(
    [string]$OutPath = "$PSScriptRoot\..\src\Coc.App\Resources\AppIcon.ico"
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

function New-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

function Render-CocPng([int]$px) {
    $bmp = New-Object System.Drawing.Bitmap($px, $px, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([System.Drawing.Color]::Transparent)

    $s = [float]$px
    $inset = [float]($s * 0.06)
    $side = [float]($s - $inset * 2.0)
    $rect = New-Object System.Drawing.RectangleF($inset, $inset, $side, $side)
    $path = New-RoundedRectPath $rect.X $rect.Y $rect.Width $rect.Height ($rect.Width * 0.24)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        $rect,
        [System.Drawing.Color]::FromArgb(255, 92, 107, 250),
        [System.Drawing.Color]::FromArgb(255, 158, 84, 237),
        135.0
    )
    $g.FillPath($grad, $path)
    $grad.Dispose()
    $path.Dispose()

    $bx = $rect.Left + $rect.Width * 0.16
    $by = $rect.Top + $rect.Height * 0.18
    $bw = $rect.Width * 0.68
    $bh = $rect.Height * 0.56
    $bPath = New-RoundedRectPath $bx $by $bw $bh ($rect.Width * 0.14)
    $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(248, 255, 255, 255))
    $g.FillPath($whiteBrush, $bPath)
    $tail = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(($rect.Left + $rect.Width * 0.30), ($rect.Top + $rect.Height * 0.72))),
        (New-Object System.Drawing.PointF(($rect.Left + $rect.Width * 0.24), ($rect.Top + $rect.Height * 0.87))),
        (New-Object System.Drawing.PointF(($rect.Left + $rect.Width * 0.44), ($rect.Top + $rect.Height * 0.72)))
    )
    $g.FillPolygon($whiteBrush, $tail)
    $bPath.Dispose()
    $whiteBrush.Dispose()

    $font = New-Object System.Drawing.Font("Microsoft YaHei UI", ($rect.Height * 0.34), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $textBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 115, 92, 242))
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $textRect = New-Object System.Drawing.RectangleF($bx, ($by + $rect.Height * 0.02), $bw, $bh)
    $g.DrawString("译", $font, $textBrush, $textRect, $sf)
    $font.Dispose()
    $textBrush.Dispose()
    $sf.Dispose()
    $g.Dispose()

    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $bytes = $ms.ToArray()
    $ms.Dispose()
    return ,$bytes
}

$sizes = @(16, 24, 32, 48, 64, 128, 256)
$pngs = @()
foreach ($sz in $sizes) {
    $pngs += ,(Render-CocPng $sz)
}

$outDir = Split-Path -Parent $OutPath
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }

$fs = [System.IO.File]::Create($OutPath)
$bw = New-Object System.IO.BinaryWriter($fs)
# ICONDIR header
$bw.Write([uint16]0)
$bw.Write([uint16]1)
$bw.Write([uint16]$sizes.Count)

$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $sz = $sizes[$i]
    $data = $pngs[$i]
    $bw.Write([byte]($(if ($sz -ge 256) { 0 } else { $sz })))
    $bw.Write([byte]($(if ($sz -ge 256) { 0 } else { $sz })))
    $bw.Write([byte]0)
    $bw.Write([byte]0)
    $bw.Write([uint16]1)
    $bw.Write([uint16]32)
    $bw.Write([uint32]$data.Length)
    $bw.Write([uint32]$offset)
    $offset += $data.Length
}
foreach ($data in $pngs) {
    $bw.Write($data)
}
$bw.Flush()
$bw.Dispose()
$fs.Dispose()
Write-Host "Generated Windows icon -> $OutPath"
