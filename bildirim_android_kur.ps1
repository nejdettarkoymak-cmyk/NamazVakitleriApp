$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host " Namaz Vakitleri - Android Bildirim ve Ses Kisayolu Kurulumu" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Dogru klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

# 2. Capacitor ana surumune uyumlu @capacitor/local-notifications kurulumu
$pkg = Get-Content "package.json" -Raw | ConvertFrom-Json
$capCoreVer = ""
if ($pkg.dependencies.'@capacitor/core') {
    $capCoreVer = ($pkg.dependencies.'@capacitor/core' -replace '[^\d.]', '').Split('.')[0]
}
$pluginPkg = if ($capCoreVer) { "@capacitor/local-notifications@$capCoreVer" } else { "@capacitor/local-notifications" }
Write-Host "[1/4] Eklenti kuruluyor: $pluginPkg ..." -ForegroundColor Yellow
npm install $pluginPkg
if ($LASTEXITCODE -ne 0) {
    Write-Host "HATA: npm install basarisiz oldu. Internet baglantinizi kontrol edin." -ForegroundColor Red
    exit 1
}

# 3. MainActivity dosyasini bul ve NotificationSettingsPlugin.java olustur
Write-Host "[2/4] Android ses ayari kisayol eklentisi ekleniyor..." -ForegroundColor Yellow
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

$pluginJavaPath = Join-Path $pkgDir "NotificationSettingsPlugin.java"
$pluginJavaCode = @"
package $appPackage;

import android.content.Intent;
import android.os.Build;
import android.provider.Settings;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "NotificationSettings")
public class NotificationSettingsPlugin extends Plugin {

    @PluginMethod
    public void openNotificationSettings(PluginCall call) {
        String channelId = call.getString("channelId", "");
        String pkg = getContext().getPackageName();
        Intent intent = new Intent();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && channelId != null && !channelId.isEmpty()) {
            intent.setAction(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS);
            intent.putExtra(Settings.EXTRA_APP_PACKAGE, pkg);
            intent.putExtra(Settings.EXTRA_CHANNEL_ID, channelId);
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            intent.setAction(Settings.ACTION_APP_NOTIFICATION_SETTINGS);
            intent.putExtra(Settings.EXTRA_APP_PACKAGE, pkg);
        } else {
            intent.setAction("android.settings.APP_NOTIFICATION_SETTINGS");
            intent.putExtra("app_package", pkg);
            intent.putExtra("app_uid", getContext().getApplicationInfo().uid);
        }

        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            getContext().startActivity(intent);
            call.resolve();
        } catch (Exception e) {
            try {
                Intent fallback = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS);
                fallback.putExtra(Settings.EXTRA_APP_PACKAGE, pkg);
                fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                getContext().startActivity(fallback);
                call.resolve();
            } catch (Exception ex) {
                call.reject("Bildirim ayarlari acilamadi: " + ex.getMessage());
            }
        }
    }
}
"@

[System.IO.File]::WriteAllText($pluginJavaPath, $pluginJavaCode, $utf8NoBom)
Write-Host "  -> Olusturuldu: $pluginJavaPath" -ForegroundColor Green

# MainActivity icinde eklentiyi kaydet (yedek alarak ve tekrar calistirmaya dayanikli)
if ($mainText -notmatch 'NotificationSettingsPlugin') {
    Copy-Item $mainAct.FullName "$($mainAct.FullName).bak" -Force
    if ($mainAct.Extension -eq ".java") {
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;)', "registerPlugin(NotificationSettingsPlugin.class);`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(NotificationSettingsPlugin.class);
        super.onCreate(savedInstanceState);
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    } else {
        # Kotlin MainActivity.kt
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\))', "registerPlugin(NotificationSettingsPlugin::class.java)`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage

import android.os.Bundle
import com.getcapacitor.BridgeActivity

class MainActivity : BridgeActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        registerPlugin(NotificationSettingsPlugin::class.java)
        super.onCreate(savedInstanceState)
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    }
    Write-Host "  -> MainActivity guncellendi (yedek: $($mainAct.Name).bak)" -ForegroundColor Green
} else {
    Write-Host "  -> MainActivity zaten guncel." -ForegroundColor DarkGreen
}

# 4. AndroidManifest.xml izinlerini ekle
Write-Host "[3/4] AndroidManifest.xml bildirim ve tam zamanli alarm izinleri kontrol ediliyor..." -ForegroundColor Yellow
$manifestPath = "android\app\src\main\AndroidManifest.xml"
if (Test-Path $manifestPath) {
    $mText = [System.IO.File]::ReadAllText($manifestPath)
    $permsToAdd = @(
        'android.permission.POST_NOTIFICATIONS',
        'android.permission.SCHEDULE_EXACT_ALARM',
        'android.permission.RECEIVE_BOOT_COMPLETED'
    )
    $addedLines = @()
    foreach ($perm in $permsToAdd) {
        if ($mText -notmatch [regex]::Escape($perm)) {
            $addedLines += "    <uses-permission android:name=`"$perm`" />"
        }
    }
    if ($addedLines.Count -gt 0) {
        Copy-Item $manifestPath "$manifestPath.bak" -Force
        $block = ($addedLines -join "`r`n") + "`r`n</manifest>"
        $mText = $mText -replace '</manifest>', $block
        [System.IO.File]::WriteAllText($manifestPath, $mText, $utf8NoBom)
        Write-Host "  -> Izinler eklendi: $($addedLines.Count) adet" -ForegroundColor Green
    } else {
        Write-Host "  -> Tum izinler zaten mevcut." -ForegroundColor DarkGreen
    }
}

# 5. Capacitor Android esitleme
Write-Host "[4/4] Android projesi esitleniyor (npx cap sync android)..." -ForegroundColor Yellow
npx cap sync android
if ($LASTEXITCODE -ne 0) {
    Write-Host "HATA: npx cap sync android basarisiz oldu." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "TAMAMLANDI! Simdi Android Studio'da yesil Run (Calistir) butonuna basabilirsiniz." -ForegroundColor Green
Write-Host ""
