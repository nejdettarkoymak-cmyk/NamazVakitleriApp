$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "=========================================================" -ForegroundColor Cyan
Write-Host " Namaz Vakitleri - Android Ana Ekran Widget Kurulumu" -ForegroundColor Cyan
Write-Host "=========================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path "www\widget_bridge.js")) {
    Write-Host "UYARI: www\widget_bridge.js bulunamadi! Lutfen widget_bridge.js dosyasini www klasorune koyun." -ForegroundColor Yellow
}

# 2. MainActivity dosyasini bul
Write-Host "[1/5] Android paket bilgisi okunuyor..." -ForegroundColor Yellow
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

# 3. Drawable, Layout ve XML kaynak dosyalarini olustur
Write-Host "[2/5] Widget tasarim dosyalari (XML) olusturuluyor..." -ForegroundColor Yellow
$resBase = "android\app\src\main\res"
$drawableDir = Join-Path $resBase "drawable"
$layoutDir   = Join-Path $resBase "layout"
$xmlDir      = Join-Path $resBase "xml"

New-Item -ItemType Directory -Force -Path $drawableDir | Out-Null
New-Item -ItemType Directory -Force -Path $layoutDir   | Out-Null
New-Item -ItemType Directory -Force -Path $xmlDir      | Out-Null

$widgetBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <gradient
        android:angle="270"
        android:startColor="#F00F172A"
        android:centerColor="#F20A1326"
        android:endColor="#F5020617" />
    <corners android:radius="18dp" />
    <stroke
        android:width="1dp"
        android:color="#4D38BDF8" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "widget_bg.xml"), $widgetBgXml, $utf8NoBom)

$widgetActiveBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#3806B6D4" />
    <corners android:radius="10dp" />
    <stroke
        android:width="1.2dp"
        android:color="#B322D3EE" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "widget_prayer_active_bg.xml"), $widgetActiveBgXml, $utf8NoBom)

$widgetNextBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#26F59E0B" />
    <corners android:radius="10dp" />
    <stroke
        android:width="1dp"
        android:color="#80FBBF24" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "widget_prayer_next_bg.xml"), $widgetNextBgXml, $utf8NoBom)

$widgetIdleBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#660F172A" />
    <corners android:radius="10dp" />
    <stroke
        android:width="0.6dp"
        android:color="#2E475569" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "widget_prayer_idle_bg.xml"), $widgetIdleBgXml, $utf8NoBom)

$widgetBadgeBgXml = @'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#2906B6D4" />
    <corners android:radius="12dp" />
    <stroke
        android:width="1dp"
        android:color="#8022D3EE" />
</shape>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "widget_badge_bg.xml"), $widgetBadgeBgXml, $utf8NoBom)

$widgetLayoutXml = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center_vertical"
    android:orientation="vertical"
    android:paddingLeft="12dp"
    android:paddingTop="10dp"
    android:paddingRight="12dp"
    android:paddingBottom="10dp">

    <!-- Ust Satir: Sehir, Takvim ve Tarih -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <TextView
            android:id="@+id/widget_city_cal"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:ellipsize="end"
            android:maxLines="1"
            android:singleLine="true"
            android:text="&#x1F54C; Namaz Vakitleri"
            android:textColor="#F8FAFC"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_date"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:maxLines="1"
            android:paddingLeft="8dp"
            android:singleLine="true"
            android:text=""
            android:textColor="#94A3B8"
            android:textSize="11sp" />
    </LinearLayout>

    <!-- Orta Satir: Siradaki Vakit ve Canli Geri Sayim -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:layout_marginBottom="8dp"
        android:gravity="center_vertical"
        android:orientation="horizontal">

        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:orientation="vertical"
            android:paddingRight="8dp">

            <TextView
                android:id="@+id/widget_current_label"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Vakitleri y&#xFC;klemek i&#xE7;in dokunun"
                android:textColor="#94A3B8"
                android:textSize="10.5sp" />

            <TextView
                android:id="@+id/widget_next_label"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:ellipsize="end"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Uygulamay&#x131; A&#xE7;"
                android:textColor="#67E8F9"
                android:textSize="13sp"
                android:textStyle="bold" />
        </LinearLayout>

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:background="@drawable/widget_badge_bg"
            android:gravity="center"
            android:orientation="horizontal"
            android:paddingLeft="10dp"
            android:paddingTop="5dp"
            android:paddingRight="10dp"
            android:paddingBottom="5dp">

            <Chronometer
                android:id="@+id/widget_chronometer"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:singleLine="true"
                android:textColor="#FFFFFF"
                android:textSize="15.5sp"
                android:textStyle="bold"
                android:typeface="monospace"
                android:visibility="gone" />

            <TextView
                android:id="@+id/widget_fallback_text"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#FFFFFF"
                android:textSize="15.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>

    <!-- Alt Satir: 6 Vakit Seridi -->
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="horizontal"
        android:weightSum="6">

        <LinearLayout
            android:id="@+id/widget_box_imsak"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginRight="2dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;msak"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_imsak"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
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
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="G&#xFC;ne&#x15F;"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_gunes"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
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
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#xD6;&#x11F;le"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_ogle"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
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
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="&#x130;kindi"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_ikindi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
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
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Ak&#x15F;am"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_aksam"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>

        <LinearLayout
            android:id="@+id/widget_box_yatsi"
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_marginLeft="2dp"
            android:layout_weight="1"
            android:background="@drawable/widget_prayer_idle_bg"
            android:gravity="center"
            android:orientation="vertical"
            android:paddingLeft="1dp"
            android:paddingTop="5dp"
            android:paddingRight="1dp"
            android:paddingBottom="5dp">

            <TextView
                android:id="@+id/widget_lbl_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:singleLine="true"
                android:text="Yats&#x131;"
                android:textColor="#94A3B8"
                android:textSize="9.5sp" />

            <TextView
                android:id="@+id/widget_val_yatsi"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:maxLines="1"
                android:singleLine="true"
                android:text="--:--"
                android:textColor="#E2E8F0"
                android:textSize="11.5sp"
                android:textStyle="bold"
                android:typeface="monospace" />
        </LinearLayout>
    </LinearLayout>
</LinearLayout>
'@
[System.IO.File]::WriteAllText((Join-Path $layoutDir "widget_namaz.xml"), $widgetLayoutXml, $utf8NoBom)

$widgetInfoXml = @'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/widget_namaz"
    android:minWidth="250dp"
    android:minHeight="110dp"
    android:minResizeWidth="220dp"
    android:minResizeHeight="95dp"
    android:targetCellWidth="4"
    android:targetCellHeight="2"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="1800000"
    android:widgetCategory="home_screen" />
'@
[System.IO.File]::WriteAllText((Join-Path $xmlDir "namaz_widget_info.xml"), $widgetInfoXml, $utf8NoBom)
Write-Host "  -> XML tasarim ve yapilandirma dosyalari olusturuldu." -ForegroundColor Green

# 4. PrayerWidgetPlugin.java ve NamazWidgetProvider.java olustur
Write-Host "[3/5] Android widget Java siniflari olusturuluyor..." -ForegroundColor Yellow

$pluginTemplate = @'
package __APP_PACKAGE__;

import android.content.Context;
import android.content.SharedPreferences;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "PrayerWidget")
public class PrayerWidgetPlugin extends Plugin {

    @PluginMethod
    public void updateWidgetData(PluginCall call) {
        String payload = call.getString("payload", "");
        if (payload == null || payload.isEmpty()) {
            call.reject("Bos widget verisi");
            return;
        }
        try {
            Context ctx = getContext();
            SharedPreferences prefs = ctx.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
            prefs.edit().putString(NamazWidgetProvider.KEY_PAYLOAD, payload).apply();
            NamazWidgetProvider.updateAllWidgets(ctx);
            call.resolve();
        } catch (Exception e) {
            call.reject("Widget guncellenemedi: " + e.getMessage());
        }
    }
}
'@
$pluginCode = $pluginTemplate.Replace('__APP_PACKAGE__', $appPackage)
$pluginPath = Join-Path $pkgDir "PrayerWidgetPlugin.java"
[System.IO.File]::WriteAllText($pluginPath, $pluginCode, $utf8NoBom)

$providerTemplate = @'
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

        // Karta dokununca ana uygulamayi ac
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
        views.setTextViewText(R.id.widget_date, dateLabel);

        Calendar tomCal = (Calendar) nowCal.clone();
        tomCal.add(Calendar.DAY_OF_MONTH, 1);
        String tomorrowKey = String.format(Locale.US, "%04d-%02d-%02d",
                tomCal.get(Calendar.YEAR), tomCal.get(Calendar.MONTH) + 1, tomCal.get(Calendar.DAY_OF_MONTH));

        SharedPreferences prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(KEY_PAYLOAD, null);

        if (raw == null || raw.isEmpty()) {
            showFallbackState(views, "\uD83D\uDD4C Namaz Vakitleri",
                    "Vakitleri y\u00fcklemek i\u00e7in dokunun",
                    "Uygulamay\u0131 A\u00e7");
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

            views.setTextViewText(R.id.widget_city_cal, "\uD83D\uDD4C " + city + " \u2022 " + calName);

            if (todayObj == null) {
                showFallbackState(views, "\uD83D\uDD4C " + city + " \u2022 " + calName,
                        "Veriyi tazelemek i\u00e7in dokunun",
                        "Uygulamay\u0131 A\u00e7");
                manager.updateAppWidget(widgetId, views);
                return;
            }

            int[] prayerSecs = new int[6];
            String[] prayerStrs = new String[6];
            for (int i = 0; i < 6; i++) {
                String t = todayObj.optString(PRAYER_KEYS[i], "--:--");
                prayerStrs[i] = t;
                prayerSecs[i] = parseHHMMToSec(t);
                views.setTextViewText(VAL_IDS[i], t);
            }

            // Aktif ve siradaki vakti bul
            int currentIdx = -1;
            for (int i = 0; i < 6; i++) {
                if (prayerSecs[i] >= 0 && nowSecOfDay >= prayerSecs[i]) {
                    currentIdx = i;
                }
            }

            int nextIdx;
            int remainingSec;
            if (currentIdx == -1) {
                currentIdx = 5; // Gece yarisi - Imsak arasi (Yatsi vakti)
                nextIdx = 0;
                remainingSec = (prayerSecs[0] >= 0) ? Math.max(1, prayerSecs[0] - nowSecOfDay) : 3600;
            } else if (currentIdx < 5) {
                nextIdx = currentIdx + 1;
                remainingSec = (prayerSecs[nextIdx] >= 0) ? Math.max(1, prayerSecs[nextIdx] - nowSecOfDay) : 3600;
            } else {
                nextIdx = 0; // Yatsi sonrasi -> Yarinin Imsak vakti
                int tomImsakSec = -1;
                if (tomorrowObj != null) {
                    tomImsakSec = parseHHMMToSec(tomorrowObj.optString("imsak", ""));
                }
                if (tomImsakSec < 0) tomImsakSec = (prayerSecs[0] >= 0) ? prayerSecs[0] : (5 * 3600);
                remainingSec = (86400 - nowSecOfDay) + tomImsakSec;
            }

            // 6 vakit kutusunun stillerini guncelle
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

            views.setTextViewText(R.id.widget_current_label, "\u015eu An: " + PRAYER_NAMES[currentIdx]);
            views.setTextViewText(R.id.widget_next_label, PRAYER_NAMES[nextIdx] + " vaktine kalan");

            long remainingMs = Math.max(1000L, remainingSec * 1000L);
            long base = SystemClock.elapsedRealtime() + remainingMs;
            views.setViewVisibility(R.id.widget_chronometer, View.VISIBLE);
            views.setViewVisibility(R.id.widget_fallback_text, View.GONE);
            views.setChronometer(R.id.widget_chronometer, base, null, true);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                views.setChronometerCountDown(R.id.widget_chronometer, true);
            }

            // Bir sonraki vakit girisinde veya gece yarisi tarih degisiminde otomatik yenile
            long msUntilMidnight = ((86400L - nowSecOfDay) + 5L) * 1000L;
            long nextRefreshDelay = remainingMs + 2500L;
            if (msUntilMidnight > 4000L && msUntilMidnight < nextRefreshDelay) {
                nextRefreshDelay = msUntilMidnight;
            }
            scheduleNextTick(context, nextRefreshDelay);

        } catch (Exception e) {
            showFallbackState(views, "\uD83D\uDD4C Namaz Vakitleri",
                    "Vakitleri yenilemek i\u00e7in dokunun",
                    "Uygulamay\u0131 A\u00e7");
        }

        manager.updateAppWidget(widgetId, views);
    }

    private static void showFallbackState(RemoteViews views, String header, String curTxt, String nextTxt) {
        views.setTextViewText(R.id.widget_city_cal, header);
        views.setTextViewText(R.id.widget_current_label, curTxt);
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
$providerCode = $providerTemplate.Replace('__APP_PACKAGE__', $appPackage)
$providerPath = Join-Path $pkgDir "NamazWidgetProvider.java"
[System.IO.File]::WriteAllText($providerPath, $providerCode, $utf8NoBom)
Write-Host "  -> Olusturuldu: PrayerWidgetPlugin.java ve NamazWidgetProvider.java" -ForegroundColor Green

# 5. MainActivity ve AndroidManifest.xml guncelle
Write-Host "[4/5] MainActivity ve AndroidManifest.xml guncelleniyor..." -ForegroundColor Yellow

if ($mainText -notmatch 'PrayerWidgetPlugin') {
    Copy-Item $mainAct.FullName "$($mainAct.FullName).widget.bak" -Force
    if ($mainAct.Extension -eq ".java") {
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\)\s*;)', "registerPlugin(PrayerWidgetPlugin.class);`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(PrayerWidgetPlugin.class);
        super.onCreate(savedInstanceState);
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    } else {
        if ($mainText -match 'super\.onCreate\s*\(\s*savedInstanceState\s*\)') {
            $newMain = [regex]::Replace($mainText, '(super\.onCreate\s*\(\s*savedInstanceState\s*\))', "registerPlugin(PrayerWidgetPlugin::class.java)`r`n        `$1", 1)
        } else {
            $newMain = @"
package $appPackage

import android.os.Bundle
import com.getcapacitor.BridgeActivity

class MainActivity : BridgeActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        registerPlugin(PrayerWidgetPlugin::class.java)
        super.onCreate(savedInstanceState)
    }
}
"@
        }
        [System.IO.File]::WriteAllText($mainAct.FullName, $newMain, $utf8NoBom)
    }
    Write-Host "  -> MainActivity guncellendi (yedek: $($mainAct.Name).widget.bak)" -ForegroundColor Green
} else {
    Write-Host "  -> MainActivity zaten PrayerWidgetPlugin iceriyor." -ForegroundColor DarkGreen
}

$manifestPath = "android\app\src\main\AndroidManifest.xml"
if (-not (Test-Path $manifestPath)) {
    Write-Host "HATA: AndroidManifest.xml bulunamadi!" -ForegroundColor Red
    exit 1
}

$mText = [System.IO.File]::ReadAllText($manifestPath)
if ($mText -notmatch 'NamazWidgetProvider') {
    Copy-Item $manifestPath "$manifestPath.widget.bak" -Force
    $receiverBlock = @'
        <receiver
            android:name=".NamazWidgetProvider"
            android:exported="true"
            android:label="Namaz Vakitleri">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.TIME_SET" />
                <action android:name="android.intent.action.TIMEZONE_CHANGED" />
                <action android:name="android.intent.action.DATE_CHANGED" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/namaz_widget_info" />
        </receiver>
    </application>
'@
    if ($mText.Contains('</application>')) {
        $mText = $mText.Replace('</application>', $receiverBlock)
        [System.IO.File]::WriteAllText($manifestPath, $mText, $utf8NoBom)
        Write-Host "  -> AndroidManifest.xml icine NamazWidgetProvider eklendi." -ForegroundColor Green
    } else {
        Write-Host "HATA: AndroidManifest.xml icinde </application> etiketi bulunamadi!" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "  -> AndroidManifest.xml zaten NamazWidgetProvider iceriyor." -ForegroundColor DarkGreen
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
