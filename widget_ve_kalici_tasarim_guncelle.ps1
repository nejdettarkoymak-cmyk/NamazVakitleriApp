$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "===================================================================" -ForegroundColor Cyan
Write-Host " Turkiye Namaz Vakitleri - 4x1 Widget & Renkli/Logolu Kalici Cubuk" -ForegroundColor Cyan
Write-Host "===================================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

$resBase     = "android\app\src\main\res"
$drawableDir = Join-Path $resBase "drawable"
$layoutDir   = Join-Path $resBase "layout"
$xmlDir      = Join-Path $resBase "xml"

New-Item -ItemType Directory -Force -Path $drawableDir | Out-Null
New-Item -ItemType Directory -Force -Path $layoutDir   | Out-Null
New-Item -ItemType Directory -Force -Path $xmlDir      | Out-Null

# 2. MainActivity'den paket adini oku
Write-Host "[1/4] Android paket bilgisi okunuyor..." -ForegroundColor Yellow
$mainAct = Get-ChildItem -Path "android\app\src\main\java" -Recurse -Include "MainActivity.java","MainActivity.kt" | Select-Object -First 1
if (-not $mainAct) {
    Write-Host "HATA: MainActivity.java veya MainActivity.kt bulunamadi!" -ForegroundColor Red
    exit 1
}

$mainText = [System.IO.File]::ReadAllText($mainAct.FullName)
$pkgMatch = [regex]::Match($mainText, '^\s*package\s+([a-zA-Z0-9_.]+)\s*;?', [System.Text.RegularExpressions.RegexOptions]::Multiline)
if (-not $pkgMatch.Success) {
    Write-Host "HATA: MainActivity icinde package satiri bulunamadi!" -ForegroundColor Red
    exit 1
}
$appPackage = $pkgMatch.Groups[1].Value
$pkgDir = $mainAct.DirectoryName
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
Write-Host "  -> Paket: $appPackage" -ForegroundColor Green

# 3. 4x1 Widget + Renkli Kalici Bildirim XML dosyalari
Write-Host "[2/4] 4x1 Kompakt Widget ve renkli kalici bildirim XML dosyalari olusturuluyor..." -ForegroundColor Yellow

# Kalici bildirim arka plani (lacivert -> turkuaz-zumrut gecisli)
$notifCardBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="0"
        android:startColor="#0B182E"
        android:centerColor="#0D2238"
        android:endColor="#0A2C2F" />
    <corners android:radius="14dp" />
    <stroke
        android:width="1dp"
        android:color="#5922D3EE" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "notif_card_bg.xml"), $notifCardBgXml, $utf8NoBom)

# Kalici bildirim canli sayac rozeti
$notifPillBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="0"
        android:startColor="#4006B6D4"
        android:endColor="#4010B981" />
    <corners android:radius="10dp" />
    <stroke
        android:width="1dp"
        android:color="#9922D3EE" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "notif_pill_bg.xml"), $notifPillBgXml, $utf8NoBom)

# Kalici bildirim renkli ilerleme cubugu (turkuaz -> zumrut -> altin)
$notifProgressXml = @'
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:id="@android:id/background">
        <shape android:shape="rectangle">
            <corners android:radius="4dp" />
            <solid android:color="#3D475569" />
        </shape>
    </item>
    <item android:id="@android:id/progress">
        <clip>
            <shape android:shape="rectangle">
                <corners android:radius="4dp" />
                <gradient
                    android:angle="0"
                    android:startColor="#22D3EE"
                    android:centerColor="#34D399"
                    android:endColor="#FBBF24" />
            </shape>
        </clip>
    </item>
</layer-list>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "notif_progress_bar.xml"), $notifProgressXml, $utf8NoBom)

# 4x1 Kompakt Widget metadata (bosluksuz 1 satir yukseklik)
$widgetInfoXml = @'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/widget_namaz"
    android:minWidth="250dp"
    android:minHeight="40dp"
    android:minResizeWidth="220dp"
    android:minResizeHeight="40dp"
    android:targetCellWidth="4"
    android:targetCellHeight="1"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="1800000"
    android:widgetCategory="home_screen" />
'@
[System.IO.File]::WriteAllText((Join-Path $xmlDir "namaz_widget_info.xml"), $widgetInfoXml, $utf8NoBom)

# 4x1 Kompakt Widget yerlesimi
$widgetLayoutXml = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center_vertical"
    android:orientation="vertical"
    android:paddingLeft="8dp"
    android:paddingTop="5dp"
    android:paddingRight="8dp"
    android:paddingBottom="5dp">

    <!-- Ust Kompakt Satir: Logo + Sehir/Takvim/Siradaki Vakit + Canli Sayac -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginBottom="4dp"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <ImageView
            android:id="@+id/widget_logo"
            android:layout_width="22dp"
            android:layout_height="22dp"
            android:layout_marginRight="6dp"
            android:contentDescription="Logo"
            android:scaleType="fitCenter"
            android:src="@mipmap/ic_launcher_round" />

        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:orientation="vertical"
            android:paddingRight="6dp">

            <TextView
                android:id="@+id/widget_city_cal"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="T&#xFC;rkiye Namaz Vakitleri"
                android:textColor="#CBD5E1"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_next_label"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="1dp"
                android:ellipsize="end"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Vakitleri y&#xFC;klemek i&#xE7;in dokunun"
                android:textColor="#67E8F9"
                android:textSize="11.5sp"
                android:textStyle="bold" />
        </LinearLayout>

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:background="@drawable/widget_badge_bg"
            android:gravity="center"
            android:orientation="horizontal"
            android:paddingLeft="8dp"
            android:paddingTop="3dp"
            android:paddingRight="8dp"
            android:paddingBottom="3dp">

            <Chronometer
                android:id="@+id/widget_chronometer"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:singleLine="true"
                android:textColor="#FFFFFF"
                android:textSize="13sp"
                android:textStyle="bold"
                android:typeface="monospace"
                android:visibility="gone" />

            <TextView
                android:id="@+id/widget_fallback_text"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#FFFFFF"
                android:textSize="13sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>

    <!-- Alt Satir: 6 Vakit Seridi (kompakt) -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:weightSum="6">

        <LinearLayout
            android:id="@+id/widget_box_imsak"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginRight="1.5dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;msak"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_gunes"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="G&#xFC;ne&#x15F;"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_ogle"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#xD6;&#x11F;le"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_ikindi"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;kindi"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_aksam"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Ak&#x15F;am"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_yatsi"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1.5dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/widget_lbl_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Yats&#x131;"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/widget_val_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>
</LinearLayout>
'@
[System.IO.File]::WriteAllText((Join-Path $layoutDir "widget_namaz.xml"), $widgetLayoutXml, $utf8NoBom)

# Kalici Bildirim - Daraltilmis (Kompakt, Renkli, Logolu, Ilerleme Cubuklu)
$notifCompactXml = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/notif_compact_root"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:background="@drawable/notif_card_bg"
    android:gravity="center_vertical"
    android:orientation="horizontal"
    android:paddingLeft="9dp"
    android:paddingTop="7dp"
    android:paddingRight="9dp"
    android:paddingBottom="7dp">

    <ImageView
        android:id="@+id/notif_logo"
        android:layout_width="38dp"
        android:layout_height="38dp"
        android:contentDescription="Logo"
        android:scaleType="fitCenter"
        android:src="@mipmap/ic_launcher_round" />

    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_weight="1"
        android:orientation="vertical"
        android:paddingLeft="9dp"
        android:paddingRight="8dp">

        <LinearLayout
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:gravity="center_vertical"
            android:orientation="horizontal">

            <TextView
                android:id="@+id/notif_next_title"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Vakit"
                android:textColor="#FCD34D"
                android:textSize="13sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/notif_city_label"
                android:layout_width="0dp"
                android:layout_height="wrap_content"
                android:layout_weight="1"
                android:ellipsize="end"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:paddingLeft="6dp"
                android:singleLine="true"
                android:text=""
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
                android:textStyle="bold" />
        </LinearLayout>

        <TextView
            android:id="@+id/notif_current_sub"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:layout_marginTop="2dp"
            android:ellipsize="end"
            android:includeFontPadding="false"
            android:maxLines="1"
            android:singleLine="true"
            android:text="Vakitleri y&#xFC;klemek i&#xE7;in dokunun"
            android:textColor="#67E8F9"
            android:textSize="10.5sp" />

        <ProgressBar
            android:id="@+id/notif_progress"
            style="?android:attr/progressBarStyleHorizontal"
            android:layout_width="match_parent"
            android:layout_height="5dp"
            android:layout_marginTop="5dp"
            android:max="100"
            android:progress="35"
            android:progressDrawable="@drawable/notif_progress_bar" />
    </LinearLayout>

    <LinearLayout
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:background="@drawable/notif_pill_bg"
        android:gravity="center"
        android:orientation="horizontal"
        android:paddingLeft="8dp"
        android:paddingTop="5dp"
        android:paddingRight="8dp"
        android:paddingBottom="5dp">

        <Chronometer
            android:id="@+id/notif_chronometer"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:includeFontPadding="false"
            android:singleLine="true"
            android:textColor="#FFFFFF"
            android:textSize="13sp"
            android:textStyle="bold"
            android:typeface="monospace"
            android:visibility="gone" />

        <TextView
            android:id="@+id/notif_fallback_timer"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:includeFontPadding="false"
            android:singleLine="true"
            android:text="--:--"
            android:textColor="#FFFFFF"
            android:textSize="13sp"
            android:textStyle="bold"
            android:typeface="monospace" />
    </LinearLayout>
</LinearLayout>
'@
[System.IO.File]::WriteAllText((Join-Path $layoutDir "notif_kalici_compact.xml"), $notifCompactXml, $utf8NoBom)

# Kalici Bildirim - Genisletilmis (Asagi ok'a basinca tum 6 vakit seridi de acilir)
$notifExpandedXml = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/notif_expanded_root"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:background="@drawable/notif_card_bg"
    android:orientation="vertical"
    android:paddingLeft="9dp"
    android:paddingTop="8dp"
    android:paddingRight="9dp"
    android:paddingBottom="8dp">

    <!-- Ust Ozet Satiri -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <ImageView
            android:id="@+id/notif_logo"
            android:layout_width="38dp"
            android:layout_height="38dp"
            android:contentDescription="Logo"
            android:scaleType="fitCenter"
            android:src="@mipmap/ic_launcher_round" />

        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:orientation="vertical"
            android:paddingLeft="9dp"
            android:paddingRight="8dp">

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:gravity="center_vertical"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/notif_next_title"
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content"
                    android:includeFontPadding="false"
                    android:maxLines="1"
                    android:singleLine="true"
                    android:text="Vakit"
                    android:textColor="#FCD34D"
                    android:textSize="13sp"
                    android:textStyle="bold" />

                <TextView
                    android:id="@+id/notif_city_label"
                    android:layout_width="0dp"
                    android:layout_height="wrap_content"
                    android:layout_weight="1"
                    android:ellipsize="end"
                    android:includeFontPadding="false"
                    android:maxLines="1"
                    android:paddingLeft="6dp"
                    android:singleLine="true"
                    android:text=""
                    android:textColor="#E2E8F0"
                    android:textSize="11.5sp"
                    android:textStyle="bold" />
            </LinearLayout>

            <TextView
                android:id="@+id/notif_current_sub"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:ellipsize="end"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Vakitleri y&#xFC;klemek i&#xE7;in dokunun"
                android:textColor="#67E8F9"
                android:textSize="10.5sp" />

            <ProgressBar
                android:id="@+id/notif_progress"
                style="?android:attr/progressBarStyleHorizontal"
                android:layout_width="match_parent"
                android:layout_height="5dp"
                android:layout_marginTop="5dp"
                android:max="100"
                android:progress="35"
                android:progressDrawable="@drawable/notif_progress_bar" />
        </LinearLayout>

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:background="@drawable/notif_pill_bg"
            android:gravity="center"
            android:orientation="horizontal"
            android:paddingLeft="8dp"
            android:paddingTop="5dp"
            android:paddingRight="8dp"
            android:paddingBottom="5dp">

            <Chronometer
                android:id="@+id/notif_chronometer"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:singleLine="true"
                android:textColor="#FFFFFF"
                android:textSize="13sp"
                android:textStyle="bold"
                android:typeface="monospace"
                android:visibility="gone" />

            <TextView
                android:id="@+id/notif_fallback_timer"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#FFFFFF"
                android:textSize="13sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>

    <!-- Alt 6 Vakit Seridi -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="7dp"
        android:orientation="horizontal"
        android:weightSum="6">

        <LinearLayout
            android:id="@+id/notif_box_imsak"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginRight="1.5dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;msak"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/notif_box_gunes"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="G&#xFC;ne&#x15F;"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/notif_box_ogle"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#xD6;&#x11F;le"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/notif_box_ikindi"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;kindi"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/notif_box_aksam"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1dp"
            android:layout_marginRight="1dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Ak&#x15F;am"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/notif_box_yatsi"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="1.5dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingTop="3dp"
            android:paddingBottom="3dp">

            <TextView
                android:id="@+id/notif_lbl_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Yats&#x131;"
                android:textColor="#94A3B8"
                android:textSize="9sp" />

            <TextView
                android:id="@+id/notif_val_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:includeFontPadding="false"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="10.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>
</LinearLayout>
'@
[System.IO.File]::WriteAllText((Join-Path $layoutDir "notif_kalici_expanded.xml"), $notifExpandedXml, $utf8NoBom)
Write-Host "  -> 4x1 Widget ve renkli kalici bildirim XML dosyalari yazildi." -ForegroundColor Green

# 4. NamazWidgetProvider.java ve PersistentPrayerNotification.java guncelle
Write-Host "[3/4] NamazWidgetProvider.java ve PersistentPrayerNotification.java guncelleniyor..." -ForegroundColor Yellow

$widgetJavaTemplate = @'
package __APP_PACKAGE__;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Build;
import android.os.SystemClock;
import android.view.View;
import android.widget.RemoteViews;
import org.json.JSONObject;
import java.util.Calendar;
import java.util.Locale;
import java.util.TimeZone;

public class NamazWidgetProvider extends AppWidgetProvider {

    public static final String PREFS_NAME = "NamazVakitleriWidgetPrefs";
    public static final String KEY_PAYLOAD = "widget_payload";
    public static final String ACTION_WIDGET_TICK = "__APP_PACKAGE__.ACTION_WIDGET_TICK";

    private static final String[] PRAYER_KEYS = {"imsak", "gunes", "ogle", "ikindi", "aksam", "yatsi"};
    private static final String[] PRAYER_NAMES = {
        "\u0130msak",
        "G\u00fcne\u015f",
        "\u00d6\u011fle",
        "\u0130kindi",
        "Ak\u015fam",
        "Yats\u0131"
    };
    private static final String[] MONTHS_TR = {
        "Oca", "\u015eub", "Mar", "Nis", "May", "Haz",
        "Tem", "A\u011fu", "Eyl", "Eki", "Kas", "Ara"
    };
    private static final String[] DAYS_TR = {
        "", "Paz", "Pzt", "Sal", "\u00c7ar", "Per", "Cum", "Cmt"
    };

    private static final int[] BOX_IDS = {
        R.id.widget_box_imsak, R.id.widget_box_gunes, R.id.widget_box_ogle,
        R.id.widget_box_ikindi, R.id.widget_box_aksam, R.id.widget_box_yatsi
    };
    private static final int[] LBL_IDS = {
        R.id.widget_lbl_imsak, R.id.widget_lbl_gunes, R.id.widget_lbl_ogle,
        R.id.widget_lbl_ikindi, R.id.widget_lbl_aksam, R.id.widget_lbl_yatsi
    };
    private static final int[] VAL_IDS = {
        R.id.widget_val_imsak, R.id.widget_val_gunes, R.id.widget_val_ogle,
        R.id.widget_val_ikindi, R.id.widget_val_aksam, R.id.widget_val_yatsi
    };

    @Override
    public void onUpdate(Context context, AppWidgetManager appWidgetManager, int[] appWidgetIds) {
        for (int widgetId : appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, widgetId);
        }
    }

    @Override
    public void onEnabled(Context context) {
        super.onEnabled(context);
        updateAllWidgets(context);
    }

    @Override
    public void onDisabled(Context context) {
        super.onDisabled(context);
        cancelScheduledTick(context);
    }

    @Override
    public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (intent == null || intent.getAction() == null) return;
        String action = intent.getAction();
        if (ACTION_WIDGET_TICK.equals(action)
                || Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)) {
            updateAllWidgets(context);
        }
    }

    public static void updateAllWidgets(Context context) {
        if (context == null) return;
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        ComponentName cn = new ComponentName(context, NamazWidgetProvider.class);
        int[] ids = manager.getAppWidgetIds(cn);
        if (ids == null || ids.length == 0) return;
        for (int id : ids) {
            updateSingleWidget(context, manager, id);
        }
    }

    private static int parseHHMMToSec(String hhmm) {
        if (hhmm == null) return -1;
        String[] parts = hhmm.trim().split(":");
        if (parts.length < 2) return -1;
        try {
            int h = Integer.parseInt(parts[0]);
            int m = Integer.parseInt(parts[1]);
            if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
            return h * 3600 + m * 60;
        } catch (Exception e) {
            return -1;
        }
    }

    private static int getImmutablePendingFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.FLAG_UPDATE_CURRENT;
    }

    private static void scheduleNextTick(Context context, long delayMs) {
        try {
            AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            if (am == null) return;
            Intent intent = new Intent(context, NamazWidgetProvider.class);
            intent.setAction(ACTION_WIDGET_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7701, intent, getImmutablePendingFlags());
            long triggerAt = System.currentTimeMillis() + Math.max(5000L, delayMs);

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (am.canScheduleExactAlarms()) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
            } else {
                am.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pi);
            }
        } catch (Exception ignored) {
        }
    }

    private static void cancelScheduledTick(Context context) {
        try {
            AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            if (am == null) return;
            Intent intent = new Intent(context, NamazWidgetProvider.class);
            intent.setAction(ACTION_WIDGET_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7701, intent, getImmutablePendingFlags());
            am.cancel(pi);
        } catch (Exception ignored) {
        }
    }

    private static void updateSingleWidget(Context context, AppWidgetManager manager, int widgetId) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.widget_namaz);

        Intent launchIntent = new Intent(context, MainActivity.class);
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent launchPi = PendingIntent.getActivity(context, 7700, launchIntent, getImmutablePendingFlags());
        views.setOnClickPendingIntent(R.id.widget_root, launchPi);

        TimeZone tz = TimeZone.getTimeZone("Europe/Istanbul");
        Calendar nowCal = Calendar.getInstance(tz);
        int year = nowCal.get(Calendar.YEAR);
        int month = nowCal.get(Calendar.MONTH);
        int day = nowCal.get(Calendar.DAY_OF_MONTH);
        int dow = nowCal.get(Calendar.DAY_OF_WEEK);
        int nowSecOfDay = nowCal.get(Calendar.HOUR_OF_DAY) * 3600
                + nowCal.get(Calendar.MINUTE) * 60
                + nowCal.get(Calendar.SECOND);

        String todayKey = String.format(Locale.US, "%04d-%02d-%02d", year, month + 1, day);
        String dateLabel = day + " " + MONTHS_TR[month] + " " + (dow >= 1 && dow <= 7 ? DAYS_TR[dow] : "");

        Calendar tomCal = (Calendar) nowCal.clone();
        tomCal.add(Calendar.DAY_OF_MONTH, 1);
        String tomorrowKey = String.format(Locale.US, "%04d-%02d-%02d",
                tomCal.get(Calendar.YEAR), tomCal.get(Calendar.MONTH) + 1, tomCal.get(Calendar.DAY_OF_MONTH));

        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(KEY_PAYLOAD, null);

        if (raw == null || raw.isEmpty()) {
            showFallbackState(views, "T\u00fcrkiye Namaz Vakitleri",
                    "Vakitleri y\u00fcklemek i\u00e7in dokunun");
            manager.updateAppWidget(widgetId, views);
            return;
        }

        try {
            JSONObject root = new JSONObject(raw);
            String city = root.optString("city", "Namaz Vakitleri");
            String calName = root.optString("calendar", "Diyanet");
            JSONObject daysObj = root.optJSONObject("days");
            JSONObject todayObj = (daysObj != null) ? daysObj.optJSONObject(todayKey) : null;
            JSONObject tomorrowObj = (daysObj != null) ? daysObj.optJSONObject(tomorrowKey) : null;

            views.setTextViewText(R.id.widget_city_cal, city + " \u2022 " + calName + " \u2022 " + dateLabel);

            if (todayObj == null) {
                showFallbackState(views, city + " \u2022 " + calName,
                        "Veriyi tazelemek i\u00e7in dokunun");
                manager.updateAppWidget(widgetId, views);
                return;
            }

            int[] prayerSecs = new int[6];
            for (int i = 0; i < 6; i++) {
                String t = todayObj.optString(PRAYER_KEYS[i], "--:--");
                prayerSecs[i] = parseHHMMToSec(t);
                views.setTextViewText(VAL_IDS[i], t);
            }

            int currentIdx = -1;
            for (int i = 0; i < 6; i++) {
                if (prayerSecs[i] >= 0 && nowSecOfDay >= prayerSecs[i]) {
                    currentIdx = i;
                }
            }

            int nextIdx;
            int remainingSec;
            if (currentIdx == -1) {
                currentIdx = 5;
                nextIdx = 0;
                remainingSec = (prayerSecs[0] >= 0) ? Math.max(1, prayerSecs[0] - nowSecOfDay) : 3600;
            } else if (currentIdx < 5) {
                nextIdx = currentIdx + 1;
                remainingSec = (prayerSecs[nextIdx] >= 0) ? Math.max(1, prayerSecs[nextIdx] - nowSecOfDay) : 3600;
            } else {
                nextIdx = 0;
                int tomImsakSec = -1;
                if (tomorrowObj != null) {
                    tomImsakSec = parseHHMMToSec(tomorrowObj.optString("imsak", ""));
                }
                if (tomImsakSec < 0) tomImsakSec = (prayerSecs[0] >= 0) ? prayerSecs[0] : (5 * 3600);
                remainingSec = (86400 - nowSecOfDay) + tomImsakSec;
            }

            for (int i = 0; i < 6; i++) {
                if (i == currentIdx) {
                    views.setInt(BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_active_bg);
                    views.setTextColor(LBL_IDS[i], Color.parseColor("#67E8F9"));
                    views.setTextColor(VAL_IDS[i], Color.parseColor("#FFFFFF"));
                } else if (i == nextIdx) {
                    views.setInt(BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_next_bg);
                    views.setTextColor(LBL_IDS[i], Color.parseColor("#FCD34D"));
                    views.setTextColor(VAL_IDS[i], Color.parseColor("#FEF3C7"));
                } else {
                    views.setInt(BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_idle_bg);
                    views.setTextColor(LBL_IDS[i], Color.parseColor("#94A3B8"));
                    views.setTextColor(VAL_IDS[i], Color.parseColor("#CBD5E1"));
                }
            }

            views.setTextViewText(R.id.widget_next_label,
                    PRAYER_NAMES[nextIdx] + " vaktine kalan (\u015eu An: " + PRAYER_NAMES[currentIdx] + ")");

            long remainingMs = Math.max(1000L, remainingSec * 1000L);
            long base = SystemClock.elapsedRealtime() + remainingMs;
            views.setViewVisibility(R.id.widget_chronometer, View.VISIBLE);
            views.setViewVisibility(R.id.widget_fallback_text, View.GONE);
            views.setChronometer(R.id.widget_chronometer, base, null, true);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                views.setChronometerCountDown(R.id.widget_chronometer, true);
            }

            long msUntilMidnight = ((86400L - nowSecOfDay) + 5L) * 1000L;
            long nextRefreshDelay = remainingMs + 2500L;
            if (msUntilMidnight > 4000L && msUntilMidnight < nextRefreshDelay) {
                nextRefreshDelay = msUntilMidnight;
            }
            scheduleNextTick(context, nextRefreshDelay);

        } catch (Exception e) {
            showFallbackState(views, "T\u00fcrkiye Namaz Vakitleri",
                    "Vakitleri yenilemek i\u00e7in dokunun");
        }

        manager.updateAppWidget(widgetId, views);
    }

    private static void showFallbackState(RemoteViews views, String header, String nextTxt) {
        views.setTextViewText(R.id.widget_city_cal, header);
        views.setTextViewText(R.id.widget_next_label, nextTxt);
        views.setViewVisibility(R.id.widget_chronometer, View.GONE);
        views.setViewVisibility(R.id.widget_fallback_text, View.VISIBLE);
        views.setTextViewText(R.id.widget_fallback_text, "--:--");
        for (int i = 0; i < 6; i++) {
            views.setInt(BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_idle_bg);
            views.setTextColor(LBL_IDS[i], Color.parseColor("#94A3B8"));
            views.setTextColor(VAL_IDS[i], Color.parseColor("#CBD5E1"));
            views.setTextViewText(VAL_IDS[i], "--:--");
        }
    }
}
'@
$widgetJavaCode = $widgetJavaTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "NamazWidgetProvider.java"), $widgetJavaCode, $utf8NoBom)

$persistentJavaTemplate = @'
package __APP_PACKAGE__;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.os.Build;
import android.os.SystemClock;
import android.view.View;
import android.widget.RemoteViews;
import org.json.JSONObject;
import java.util.Calendar;
import java.util.Locale;
import java.util.TimeZone;

public class PersistentPrayerNotification extends BroadcastReceiver {

    public static final String KEY_ENABLED = "persistent_notif_enabled";
    public static final String CHANNEL_ID = "kalici_vakit_cubugu";
    public static final int NOTIF_ID = 8841;
    public static final String ACTION_PERSISTENT_TICK = "__APP_PACKAGE__.ACTION_PERSISTENT_TICK";

    private static final String[] PRAYER_KEYS = {"imsak", "gunes", "ogle", "ikindi", "aksam", "yatsi"};
    private static final String[] PRAYER_NAMES = {
        "\u0130msak",
        "G\u00fcne\u015f",
        "\u00d6\u011fle",
        "\u0130kindi",
        "Ak\u015fam",
        "Yats\u0131"
    };

    private static final int[] N_BOX_IDS = {
        R.id.notif_box_imsak, R.id.notif_box_gunes, R.id.notif_box_ogle,
        R.id.notif_box_ikindi, R.id.notif_box_aksam, R.id.notif_box_yatsi
    };
    private static final int[] N_LBL_IDS = {
        R.id.notif_lbl_imsak, R.id.notif_lbl_gunes, R.id.notif_lbl_ogle,
        R.id.notif_lbl_ikindi, R.id.notif_lbl_aksam, R.id.notif_lbl_yatsi
    };
    private static final int[] N_VAL_IDS = {
        R.id.notif_val_imsak, R.id.notif_val_gunes, R.id.notif_val_ogle,
        R.id.notif_val_ikindi, R.id.notif_val_aksam, R.id.notif_val_yatsi
    };

    @Override
    public void onReceive(Context context, Intent intent) {
        if (context == null || intent == null || intent.getAction() == null) return;
        String action = intent.getAction();
        if (ACTION_PERSISTENT_TICK.equals(action)
                || Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)
                || Intent.ACTION_DATE_CHANGED.equals(action)) {
            refreshIfEnabled(context);
        }
    }

    public static boolean isEnabled(Context context) {
        if (context == null) return false;
        SharedPreferences prefs = context.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
        return prefs.getBoolean(KEY_ENABLED, false);
    }

    public static void setEnabled(Context context, boolean enabled) {
        if (context == null) return;
        SharedPreferences prefs = context.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
        prefs.edit().putBoolean(KEY_ENABLED, enabled).apply();
        if (enabled) {
            showOrUpdate(context);
        } else {
            cancel(context);
        }
    }

    public static void refreshIfEnabled(Context context) {
        if (isEnabled(context)) {
            showOrUpdate(context);
        }
    }

    public static void cancel(Context context) {
        if (context == null) return;
        cancelScheduledTick(context);
        try {
            NotificationManager nm = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm != null) {
                nm.cancel(NOTIF_ID);
            }
        } catch (Exception ignored) {
        }
    }

    private static void ensureChannel(Context context, NotificationManager nm) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(
                CHANNEL_ID,
                "Kal\u0131c\u0131 Vakit \u00c7ubu\u011fu",
                NotificationManager.IMPORTANCE_LOW
            );
            ch.setDescription("Kilit ekran\u0131nda ve \u00fcst panelde s\u0131radaki namaz vaktini ve kalan s\u00fcreyi sessizce g\u00f6sterir");
            ch.setShowBadge(false);
            ch.setSound(null, null);
            ch.enableVibration(false);
            ch.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
            nm.createNotificationChannel(ch);
        }
    }

    private static int parseHHMMToSec(String hhmm) {
        if (hhmm == null) return -1;
        String[] parts = hhmm.trim().split(":");
        if (parts.length < 2) return -1;
        try {
            int h = Integer.parseInt(parts[0]);
            int m = Integer.parseInt(parts[1]);
            if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
            return h * 3600 + m * 60;
        } catch (Exception e) {
            return -1;
        }
    }

    private static int getImmutablePendingFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            return PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
        }
        return PendingIntent.FLAG_UPDATE_CURRENT;
    }

    private static void scheduleNextTick(Context context, long delayMs) {
        try {
            AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            if (am == null) return;
            Intent intent = new Intent(context, PersistentPrayerNotification.class);
            intent.setAction(ACTION_PERSISTENT_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7721, intent, getImmutablePendingFlags());
            long triggerAt = System.currentTimeMillis() + Math.max(5000L, delayMs);

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (am.canScheduleExactAlarms()) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi);
            } else {
                am.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pi);
            }
        } catch (Exception ignored) {
        }
    }

    private static void cancelScheduledTick(Context context) {
        try {
            AlarmManager am = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
            if (am == null) return;
            Intent intent = new Intent(context, PersistentPrayerNotification.class);
            intent.setAction(ACTION_PERSISTENT_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7721, intent, getImmutablePendingFlags());
            am.cancel(pi);
        } catch (Exception ignored) {
        }
    }

    private static void populateHeader(RemoteViews rv, String nextTitle, String cityLabel, String currentSub, int progressPct, long remainingMs, boolean hasTimer) {
        rv.setImageViewResource(R.id.notif_logo, R.mipmap.ic_launcher_round);
        rv.setTextViewText(R.id.notif_next_title, nextTitle);
        rv.setTextViewText(R.id.notif_city_label, cityLabel);
        rv.setTextViewText(R.id.notif_current_sub, currentSub);
        rv.setProgressBar(R.id.notif_progress, 100, progressPct, false);

        if (hasTimer) {
            long base = SystemClock.elapsedRealtime() + Math.max(1000L, remainingMs);
            rv.setViewVisibility(R.id.notif_chronometer, View.VISIBLE);
            rv.setViewVisibility(R.id.notif_fallback_timer, View.GONE);
            rv.setChronometer(R.id.notif_chronometer, base, null, true);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                rv.setChronometerCountDown(R.id.notif_chronometer, true);
            }
        } else {
            rv.setViewVisibility(R.id.notif_chronometer, View.GONE);
            rv.setViewVisibility(R.id.notif_fallback_timer, View.VISIBLE);
            rv.setTextViewText(R.id.notif_fallback_timer, "--:--");
        }
    }

    public static void showOrUpdate(Context context) {
        if (context == null) return;
        NotificationManager nm = (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;
        ensureChannel(context, nm);

        Intent launchIntent = new Intent(context, MainActivity.class);
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent launchPi = PendingIntent.getActivity(context, 7720, launchIntent, getImmutablePendingFlags());

        Notification.Builder builder = (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                ? new Notification.Builder(context, CHANNEL_ID)
                : new Notification.Builder(context);

        builder.setSmallIcon(R.drawable.ic_stat_namaz)
                .setOngoing(true)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setContentIntent(launchPi);

        try {
            Bitmap logoBmp = BitmapFactory.decodeResource(context.getResources(), R.mipmap.ic_launcher_round);
            if (logoBmp != null) {
                builder.setLargeIcon(logoBmp);
            }
        } catch (Exception ignored) {
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            builder.setVisibility(Notification.VISIBILITY_PUBLIC);
            builder.setCategory(Notification.CATEGORY_STATUS);
            builder.setColor(Color.parseColor("#0891B2"));
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            builder.setPriority(Notification.PRIORITY_LOW);
        }

        RemoteViews compactViews = new RemoteViews(context.getPackageName(), R.layout.notif_kalici_compact);
        RemoteViews expandedViews = new RemoteViews(context.getPackageName(), R.layout.notif_kalici_expanded);

        SharedPreferences prefs = context.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(NamazWidgetProvider.KEY_PAYLOAD, null);

        if (raw == null || raw.isEmpty()) {
            populateHeader(compactViews, "T\u00fcrkiye Namaz Vakitleri", "", "Vakitleri y\u00fcklemek i\u00e7in dokunun", 0, 0, false);
            populateHeader(expandedViews, "T\u00fcrkiye Namaz Vakitleri", "", "Vakitleri y\u00fcklemek i\u00e7in dokunun", 0, 0, false);
            builder.setContentTitle("T\u00fcrkiye Namaz Vakitleri")
                    .setContentText("Vakitleri y\u00fcklemek i\u00e7in dokunun");
            applyCustomViews(builder, compactViews, expandedViews);
            try {
                nm.notify(NOTIF_ID, builder.build());
            } catch (Exception ignored) {
            }
            return;
        }

        TimeZone tz = TimeZone.getTimeZone("Europe/Istanbul");
        Calendar nowCal = Calendar.getInstance(tz);
        int nowSecOfDay = nowCal.get(Calendar.HOUR_OF_DAY) * 3600
                + nowCal.get(Calendar.MINUTE) * 60
                + nowCal.get(Calendar.SECOND);

        String todayKey = String.format(Locale.US, "%04d-%02d-%02d",
                nowCal.get(Calendar.YEAR), nowCal.get(Calendar.MONTH) + 1, nowCal.get(Calendar.DAY_OF_MONTH));
        Calendar tomCal = (Calendar) nowCal.clone();
        tomCal.add(Calendar.DAY_OF_MONTH, 1);
        String tomorrowKey = String.format(Locale.US, "%04d-%02d-%02d",
                tomCal.get(Calendar.YEAR), tomCal.get(Calendar.MONTH) + 1, tomCal.get(Calendar.DAY_OF_MONTH));

        try {
            JSONObject root = new JSONObject(raw);
            String city = root.optString("city", "Namaz Vakitleri");
            String calName = root.optString("calendar", "Diyanet");
            JSONObject daysObj = root.optJSONObject("days");
            JSONObject todayObj = (daysObj != null) ? daysObj.optJSONObject(todayKey) : null;
            JSONObject tomorrowObj = (daysObj != null) ? daysObj.optJSONObject(tomorrowKey) : null;

            if (todayObj == null) {
                populateHeader(compactViews, city, calName, "Vakitleri tazelemek i\u00e7in dokunun", 0, 0, false);
                populateHeader(expandedViews, city, calName, "Vakitleri tazelemek i\u00e7in dokunun", 0, 0, false);
                builder.setContentTitle(city + " \u2022 " + calName)
                        .setContentText("Vakitleri tazelemek i\u00e7in uygulamay\u0131 a\u00e7\u0131n");
                applyCustomViews(builder, compactViews, expandedViews);
                nm.notify(NOTIF_ID, builder.build());
                return;
            }

            int[] prayerSecs = new int[6];
            String[] prayerStrs = new String[6];
            for (int i = 0; i < 6; i++) {
                prayerStrs[i] = todayObj.optString(PRAYER_KEYS[i], "--:--");
                prayerSecs[i] = parseHHMMToSec(prayerStrs[i]);
                expandedViews.setTextViewText(N_VAL_IDS[i], prayerStrs[i]);
            }

            int currentIdx = -1;
            for (int i = 0; i < 6; i++) {
                if (prayerSecs[i] >= 0 && nowSecOfDay >= prayerSecs[i]) {
                    currentIdx = i;
                }
            }

            int nextIdx;
            int remainingSec;
            int spanSec;
            int elapsedSec;
            String nextTimeStr;
            if (currentIdx == -1) {
                currentIdx = 5;
                nextIdx = 0;
                nextTimeStr = prayerStrs[0];
                int yatsiSec = (prayerSecs[5] >= 0) ? prayerSecs[5] : (20 * 3600);
                int imsakSec = (prayerSecs[0] >= 0) ? prayerSecs[0] : (5 * 3600);
                remainingSec = Math.max(1, imsakSec - nowSecOfDay);
                spanSec = Math.max(1, (86400 - yatsiSec) + imsakSec);
                elapsedSec = (86400 - yatsiSec) + nowSecOfDay;
            } else if (currentIdx < 5) {
                nextIdx = currentIdx + 1;
                nextTimeStr = prayerStrs[nextIdx];
                int curS = (prayerSecs[currentIdx] >= 0) ? prayerSecs[currentIdx] : 0;
                int nxtS = (prayerSecs[nextIdx] >= 0) ? prayerSecs[nextIdx] : (curS + 3600);
                remainingSec = Math.max(1, nxtS - nowSecOfDay);
                spanSec = Math.max(1, nxtS - curS);
                elapsedSec = Math.max(0, nowSecOfDay - curS);
            } else {
                nextIdx = 0;
                String tomImsak = (tomorrowObj != null) ? tomorrowObj.optString("imsak", "") : "";
                int tomImsakSec = parseHHMMToSec(tomImsak);
                if (tomImsakSec >= 0) {
                    nextTimeStr = tomImsak;
                } else {
                    nextTimeStr = prayerStrs[0];
                    tomImsakSec = (prayerSecs[0] >= 0) ? prayerSecs[0] : (5 * 3600);
                }
                int yatsiSec = (prayerSecs[5] >= 0) ? prayerSecs[5] : (20 * 3600);
                remainingSec = (86400 - nowSecOfDay) + tomImsakSec;
                spanSec = Math.max(1, (86400 - yatsiSec) + tomImsakSec);
                elapsedSec = Math.max(0, nowSecOfDay - yatsiSec);
            }

            int pct = Math.max(2, Math.min(100, (int) Math.round((elapsedSec * 100.0) / spanSec)));
            long remainingMs = Math.max(1000L, remainingSec * 1000L);

            String nextTitle = PRAYER_NAMES[nextIdx] + " \u2022 " + nextTimeStr;
            String cityLabel = "\u2022 " + city;
            String currentSub = "\u015eu An: " + PRAYER_NAMES[currentIdx] + " \u2022 " + calName;

            populateHeader(compactViews, nextTitle, cityLabel, currentSub, pct, remainingMs, true);
            populateHeader(expandedViews, nextTitle, cityLabel, currentSub, pct, remainingMs, true);

            for (int i = 0; i < 6; i++) {
                if (i == currentIdx) {
                    expandedViews.setInt(N_BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_active_bg);
                    expandedViews.setTextColor(N_LBL_IDS[i], Color.parseColor("#67E8F9"));
                    expandedViews.setTextColor(N_VAL_IDS[i], Color.parseColor("#FFFFFF"));
                } else if (i == nextIdx) {
                    expandedViews.setInt(N_BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_next_bg);
                    expandedViews.setTextColor(N_LBL_IDS[i], Color.parseColor("#FCD34D"));
                    expandedViews.setTextColor(N_VAL_IDS[i], Color.parseColor("#FEF3C7"));
                } else {
                    expandedViews.setInt(N_BOX_IDS[i], "setBackgroundResource", R.drawable.widget_prayer_idle_bg);
                    expandedViews.setTextColor(N_LBL_IDS[i], Color.parseColor("#94A3B8"));
                    expandedViews.setTextColor(N_VAL_IDS[i], Color.parseColor("#CBD5E1"));
                }
            }

            builder.setContentTitle(PRAYER_NAMES[nextIdx] + " (" + nextTimeStr + ") \u2022 " + city)
                    .setContentText(currentSub);
            applyCustomViews(builder, compactViews, expandedViews);

            nm.notify(NOTIF_ID, builder.build());

            // Vakit girisinde, gece yarisinda veya ilerleme cubugu icin en gec 15 dk'da bir tazele
            long msUntilMidnight = ((86400L - nowSecOfDay) + 5L) * 1000L;
            long nextRefreshDelay = Math.min(remainingMs + 2500L, 15L * 60L * 1000L);
            if (msUntilMidnight > 4000L && msUntilMidnight < nextRefreshDelay) {
                nextRefreshDelay = msUntilMidnight;
            }
            scheduleNextTick(context, nextRefreshDelay);

        } catch (Exception ignored) {
        }
    }

    private static void applyCustomViews(Notification.Builder builder, RemoteViews compactViews, RemoteViews expandedViews) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setCustomContentView(compactViews);
            builder.setCustomBigContentView(expandedViews);
        } else {
            builder.setContent(compactViews);
        }
    }
}
'@
$persistentJavaCode = $persistentJavaTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "PersistentPrayerNotification.java"), $persistentJavaCode, $utf8NoBom)
Write-Host "  -> Java siniflari guncellendi." -ForegroundColor Green

# 5. Capacitor Android esitleme
Write-Host "[4/4] Android projesi esitleniyor (npx cap sync android)..." -ForegroundColor Yellow
npx cap sync android
if ($LASTEXITCODE -ne 0) {
    Write-Host "HATA: npx cap sync android basarisiz oldu." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "TAMAMLANDI! Simdi Android Studio'da Build -> Clean Project ve ardindan Run (Calistir) yapin." -ForegroundColor Green
Write-Host ""
