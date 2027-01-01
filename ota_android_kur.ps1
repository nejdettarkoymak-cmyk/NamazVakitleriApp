$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host " Namaz Vakitleri - GitHub OTA (Kendi Kendini Guncelleme) Kurulumu" -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path "www\ota_updater.js")) {
    Write-Host "UYARI: www\ota_updater.js bulunamadi! Lutfen ota_updater.js dosyasini www klasorune koyun." -ForegroundColor Yellow
}

# 2. MainActivity dosyasini ve paket adini bul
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

# 3. OtaUpdaterPlugin.java olustur ve MainActivity'ye kaydet
Write-Host "[2/4] OtaUpdaterPlugin.java olusturuluyor ve MainActivity guncelleniyor..." -ForegroundColor Yellow

$otaJavaTemplate = @'
package __APP_PACKAGE__;

import android.content.Context;
import android.content.SharedPreferences;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

@CapacitorPlugin(name = "OtaUpdater")
public class OtaUpdaterPlugin extends Plugin {

    private static final String PREFS_NAME = "NamazVakitleriOtaPrefs";
    private static final String KEY_VERSION = "ota_current_version";

    @PluginMethod
    public void getCurrentVersion(PluginCall call) {
        SharedPreferences prefs = getContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String ver = prefs.getString(KEY_VERSION, "bundled");
        JSObject ret = new JSObject();
        ret.put("version", ver);
        call.resolve(ret);
    }

    @PluginMethod
    public void downloadAndApply(PluginCall call) {
        final String urlStr = call.getString("url", "");
        final String version = call.getString("version", "");
        if (urlStr == null || urlStr.isEmpty() || version == null || version.isEmpty()) {
            call.reject("Gecersiz guncelleme baglantisi veya surum bilgisi.");
            return;
        }

        new Thread(() -> {
            HttpURLConnection conn = null;
            try {
                URL url = new URL(urlStr);
                conn = (HttpURLConnection) url.openConnection();
                conn.setConnectTimeout(15000);
                conn.setReadTimeout(30000);
                conn.setInstanceFollowRedirects(true);
                conn.setRequestProperty("Cache-Control", "no-cache");

                int code = conn.getResponseCode();
                if (code < 200 || code >= 300) {
                    call.reject("Indirme hatasi: HTTP " + code);
                    return;
                }

                String safeVer = version.replaceAll("[^a-zA-Z0-9._-]", "_");
                File bundlesRoot = new File(getContext().getFilesDir(), "ota_bundles");
                File targetDir = new File(bundlesRoot, safeVer);
                if (targetDir.exists()) {
                    deleteRecursive(targetDir);
                }
                if (!targetDir.mkdirs()) {
                    call.reject("Hedef klasor olusturulamadi.");
                    return;
                }

                String canonicalTarget = targetDir.getCanonicalPath() + File.separator;
                try (InputStream is = new BufferedInputStream(conn.getInputStream());
                     ZipInputStream zis = new ZipInputStream(is)) {
                    ZipEntry entry;
                    byte[] buffer = new byte[8192];
                    while ((entry = zis.getNextEntry()) != null) {
                        String entryName = entry.getName();
                        if (entryName == null || entryName.isEmpty()) continue;
                        File outFile = new File(targetDir, entryName);
                        String canonicalOut = outFile.getCanonicalPath();
                        if (!canonicalOut.startsWith(canonicalTarget)) {
                            call.reject("Guvenlik hatasi: gecersiz zip yolu.");
                            return;
                        }
                        if (entry.isDirectory()) {
                            outFile.mkdirs();
                        } else {
                            File parent = outFile.getParentFile();
                            if (parent != null && !parent.exists()) {
                                parent.mkdirs();
                            }
                            try (FileOutputStream fos = new FileOutputStream(outFile)) {
                                int len;
                                while ((len = zis.read(buffer)) > 0) {
                                    fos.write(buffer, 0, len);
                                }
                            }
                        }
                        zis.closeEntry();
                    }
                }

                File indexFile = new File(targetDir, "index.html");
                if (!indexFile.exists() || indexFile.length() < 100) {
                    deleteRecursive(targetDir);
                    call.reject("Indirilen pakette index.html bulunamadi.");
                    return;
                }

                // Eski OTA klasorlerini temizle (yer kaplamasin)
                File[] oldDirs = bundlesRoot.listFiles();
                if (oldDirs != null) {
                    for (File d : oldDirs) {
                        if (!d.getName().equals(safeVer)) {
                            deleteRecursive(d);
                        }
                    }
                }

                SharedPreferences prefs = getContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
                prefs.edit().putString(KEY_VERSION, version).apply();

                final String finalPath = targetDir.getAbsolutePath();
                getActivity().runOnUiThread(() -> {
                    getBridge().setServerBasePath(finalPath);
                    JSObject ret = new JSObject();
                    ret.put("version", version);
                    ret.put("path", finalPath);
                    call.resolve(ret);
                });

            } catch (Exception e) {
                call.reject("Guncelleme uygulanamadi: " + e.getMessage());
            } finally {
                if (conn != null) {
                    conn.disconnect();
                }
            }
        }).start();
    }

    private static void deleteRecursive(File f) {
        if (f == null || !f.exists()) return;
        if (f.isDirectory()) {
            File[] children = f.listFiles();
            if (children != null) {
                for (File c : children) {
                    deleteRecursive(c);
                }
            }
        }
        f.delete();
    }
}
'@
$otaJavaCode = $otaJavaTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "OtaUpdaterPlugin.java"), $otaJavaCode, $utf8NoBom)

if ($mainText -notmatch 'OtaUpdaterPlugin') {
    Copy-Item $mainAct.FullName "$($mainAct.FullName).ota.bak" -Force
    if ($mainAct.Extension -eq ".java") {
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;)', "registerPlugin(OtaUpdaterPlugin.class);`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(OtaUpdaterPlugin.class);
        super.onCreate(savedInstanceState);
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    } else {
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\))', "registerPlugin(OtaUpdaterPlugin::class.java)`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage

import android.os.Bundle
import com.getcapacitor.BridgeActivity

class MainActivity : BridgeActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        registerPlugin(OtaUpdaterPlugin::class.java)
        super.onCreate(savedInstanceState)
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    }
    Write-Host "  -> MainActivity guncellendi (yedek: $($mainAct.Name).ota.bak)" -ForegroundColor Green
} else {
    Write-Host "  -> MainActivity zaten OtaUpdaterPlugin iceriyor." -ForegroundColor DarkGreen
}

# 4. GitHub Actions otomatik OTA paketleme is akisini olustur
Write-Host "[3/4] GitHub Actions OTA paketleyici (.github\workflows\ota_paketle.yml) olusturuluyor..." -ForegroundColor Yellow
$wfDir = ".github\workflows"
New-Item -ItemType Directory -Force -Path $wfDir | Out-Null

$workflowYaml = @'
name: OTA Web Paketi Olustur

on:
  push:
    branches: [ main ]
    paths:
      - 'www/index.html'
      - 'www/style.css'
      - 'www/*.js'
  workflow_dispatch:

permissions:
  contents: write

jobs:
  build-ota-bundle:
    runs-on: ubuntu-latest
    steps:
      - name: Repoyu cek
        uses: actions/checkout@v4

      - name: www dosyalarini zip paketine donustur
        run: |
          mkdir -p ota
          rm -f ota/www-bundle.zip
          (cd www && zip -r ../ota/www-bundle.zip . -x "data/sehirler/*" "*.DS_Store")
          VER=$(date -u +"%Y.%m.%d-%H%M")
          cat <<EOF > ota/version.json
          {
            "version": "${VER}",
            "url": "https://raw.githubusercontent.com/${{ github.repository }}/main/ota/www-bundle.zip",
            "updatedAt": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
          }
          EOF
          cat ota/version.json

      - name: OTA paketini repoya kaydet
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
          git add ota/www-bundle.zip ota/version.json
          if git diff --cached --quiet; then
            echo "Degisiklik yok."
          else
            git commit -m "OTA paketi guncellendi [skip ci]"
            git push
          fi
'@
[System.IO.File]::WriteAllText((Join-Path $wfDir "ota_paketle.yml"), $workflowYaml, $utf8NoBom)
Write-Host "  -> Olusturuldu: .github\workflows\ota_paketle.yml" -ForegroundColor Green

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
