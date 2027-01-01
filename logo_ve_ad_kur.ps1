$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host " Turkiye Namaz Vakitleri - Logo (PNG) ve Uygulama Adi Kurulumu" -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

$resBase = "android\app\src\main\res"

# 2. Hata veren .bak dosyalarini res klasorunden temizle
Write-Host "[1/5] res klasorundeki gecersiz .bak dosyalari temizleniyor..." -ForegroundColor Yellow
$bakFiles = Get-ChildItem -Path $resBase -Recurse -Filter "*.bak" -ErrorAction SilentlyContinue
if ($bakFiles) {
    foreach ($bf in $bakFiles) {
        Remove-Item $bf.FullName -Force
        Write-Host "  -> Silindi: $($bf.FullName)" -ForegroundColor Green
    }
} else {
    Write-Host "  -> Temiz, .bak dosyasi yok." -ForegroundColor DarkGreen
}

# 3. Logo PNG dosyasini bul (oncelik: logo.png -> en yeni .png -> logo.jpg)
$logoFile = $null
if (Test-Path "logo.png") {
    $logoFile = (Resolve-Path "logo.png").Path
}
if (-not $logoFile) {
    $foundPng = Get-ChildItem -Path "." -File | Where-Object { $_.Name -match '^(logo|watermarked_img|Gemini_Generated_Image).*\.png$' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($foundPng) {
        $logoFile = $foundPng.FullName
    }
}
if (-not $logoFile) {
    foreach ($c in @("logo.jpg", "logo.jpeg")) {
        if (Test-Path $c) {
            $logoFile = (Resolve-Path $c).Path
            break
        }
    }
}
if (-not $logoFile) {
    Write-Host "HATA: Logo resmi bulunamadi!" -ForegroundColor Red
    Write-Host "Lutfen yeni PNG logosunu NamazVakitleriApp ana klasorune 'logo.png' adiyla koyup tekrar calistirin." -ForegroundColor Yellow
    exit 1
}
Write-Host "[2/5] Logo dosyasi bulundu: $logoFile" -ForegroundColor Green

# 4. .NET System.Drawing ile tum Android mipmap ikonlarini uret
Write-Host "[3/5] Android uygulama ikonlari (tum ekran boyutlari) uretiliyor..." -ForegroundColor Yellow
Add-Type -AssemblyName System.Drawing

$srcImg = [System.Drawing.Image]::FromFile($logoFile)

function Save-ResizedIcon {
    param(
        [System.Drawing.Image]$Image,
        [int]$Size,
        [string]$OutPath,
        [double]$Scale = 1.0,
        [bool]$Round = $false
    )
    $bmp = New-Object System.Drawing.Bitmap($Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

    if ($Round) {
        $g.Clear([System.Drawing.Color]::Transparent)
        $path = New-Object System.Drawing.Drawing2D.GraphicsPath
        $path.AddEllipse(0, 0, $Size, $Size)
        $g.SetClip($path)
        $g.FillRectangle([System.Drawing.Brushes]::White, 0, 0, $Size, $Size)
    } else {
        $g.Clear([System.Drawing.Color]::White)
    }

    $drawSize = [int][Math]::Round($Size * $Scale)
    $offset = [int][Math]::Round(($Size - $drawSize) / 2.0)
    $g.DrawImage($Image, $offset, $offset, $drawSize, $drawSize)

    $dir = Split-Path -Parent $OutPath
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)

    $g.Dispose()
    $bmp.Dispose()
}

# Standart launcher boyutlari (ic_launcher & ic_launcher_round)
$launcherSizes = @{
    "mipmap-mdpi"    = 48
    "mipmap-hdpi"    = 72
    "mipmap-xhdpi"   = 96
    "mipmap-xxhdpi"  = 144
    "mipmap-xxxhdpi" = 192
}

# Adaptive icon foreground boyutlari (108dp bazli, guvenli alanda ortali)
$fgSizes = @{
    "mipmap-mdpi"    = 108
    "mipmap-hdpi"    = 162
    "mipmap-xhdpi"   = 216
    "mipmap-xxhdpi"  = 324
    "mipmap-xxxhdpi" = 432
}

foreach ($folder in $launcherSizes.Keys) {
    $sz = $launcherSizes[$folder]
    $dir = Join-Path $resBase $folder
    Save-ResizedIcon -Image $srcImg -Size $sz -OutPath (Join-Path $dir "ic_launcher.png") -Scale 0.94 -Round $false
    Save-ResizedIcon -Image $srcImg -Size $sz -OutPath (Join-Path $dir "ic_launcher_round.png") -Scale 0.90 -Round $true
}

foreach ($folder in $fgSizes.Keys) {
    $sz = $fgSizes[$folder]
    $dir = Join-Path $resBase $folder
    Save-ResizedIcon -Image $srcImg -Size $sz -OutPath (Join-Path $dir "ic_launcher_foreground.png") -Scale 0.70 -Round $false
}

$srcImg.Dispose()

# Adaptive icon arka plan rengini beyaz (#FFFFFF) yap
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$valuesDir = Join-Path $resBase "values"
New-Item -ItemType Directory -Force -Path $valuesDir | Out-Null
$bgColorXml = @'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#FFFFFF</color>
</resources>
'@
[System.IO.File]::WriteAllText((Join-Path $valuesDir "ic_launcher_background.xml"), $bgColorXml, $utf8NoBom)
Write-Host "  -> Tum mipmap ikonlari ve beyaz adaptive arka plan olusturuldu." -ForegroundColor Green

# 5. Uygulama adini "Turkiye Namaz Vakitleri" olarak guncelle (.bak olusturmadan!)
Write-Host "[4/5] Uygulama adi 'Turkiye Namaz Vakitleri' olarak guncelleniyor..." -ForegroundColor Yellow
$appNameTr = "T" + [char]0x00FC + "rkiye Namaz Vakitleri"

$stringsPath = Join-Path $valuesDir "strings.xml"
if (Test-Path $stringsPath) {
    $sText = [System.IO.File]::ReadAllText($stringsPath)
    $sText = [regex]::Replace($sText, '(<string\s+name="app_name"\s*>)[^<]*(</string>)', "`${1}$appNameTr`${2}")
    $sText = [regex]::Replace($sText, '(<string\s+name="title_activity_main"\s*>)[^<]*(</string>)', "`${1}$appNameTr`${2}")
    [System.IO.File]::WriteAllText($stringsPath, $sText, $utf8NoBom)
    Write-Host "  -> strings.xml guncellendi." -ForegroundColor Green
} else {
    Write-Host "  -> UYARI: strings.xml bulunamadi." -ForegroundColor Yellow
}

if (Test-Path "capacitor.config.json") {
    $capText = [System.IO.File]::ReadAllText("capacitor.config.json")
    $capNew = [regex]::Replace($capText, '("appName"\s*:\s*")[^"]*(")', "`${1}$appNameTr`${2}")
    [System.IO.File]::WriteAllText("capacitor.config.json", $capNew, $utf8NoBom)
    Write-Host "  -> capacitor.config.json guncellendi." -ForegroundColor Green
}

# 6. Capacitor Android esitleme
Write-Host "[5/5] Android projesi esitleniyor (npx cap sync android)..." -ForegroundColor Yellow
npx cap sync android
if ($LASTEXITCODE -ne 0) {
    Write-Host "HATA: npx cap sync android basarisiz oldu." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "TAMAMLANDI! Simdi Android Studio'da Build -> Clean Project ve ardindan Run (Calistir) yapin." -ForegroundColor Green
Write-Host ""
