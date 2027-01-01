$ErrorActionPreference = 'Stop'

Write-Host ""
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host " Namaz Vakitleri - 1x1 Mini Widget & Kalici Bildirim Kurulumu" -ForegroundColor Cyan
Write-Host "==============================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Klasor kontrolu
if (-not (Test-Path "package.json") -or -not (Test-Path "android\app\src\main")) {
    Write-Host "HATA: Bu betigi NamazVakitleriApp ana klasorunde calistirmalisiniz!" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path "www\bildirim.js")) {
    Write-Host "UYARI: www\bildirim.js bulunamadi! Lutfen guncel bildirim.js dosyasini www klasorune koyun." -ForegroundColor Yellow
}

# 2. MainActivity dosyasini ve paket adini bul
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

# 3. XML kaynak dosyalari (Durum cubugu ikonu + 1x1 Mini Widget tasarimi)
Write-Host "[2/5] 1x1 Mini Widget ve kalici bildirim XML dosyalari olusturuluyor..." -ForegroundColor Yellow
$resBase     = "android\app\src\main\res"
$drawableDir = Join-Path $resBase "drawable"
$layoutDir   = Join-Path $resBase "layout"
$xmlDir      = Join-Path $resBase "xml"

New-Item -ItemType Directory -Force -Path $drawableDir | Out-Null
New-Item -ItemType Directory -Force -Path $layoutDir   | Out-Null
New-Item -ItemType Directory -Force -Path $xmlDir      | Out-Null

# Kalici bildirim icin temiz beyaz hilal durum cubugu ikonu
$icStatNamazXml = @'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M12,3a9,9 0 1,0 9,9c0,-0.46 -0.04,-0.92 -0.1,-1.36a5.389,5.389 0 0,1 -4.4,2.26 5.403,5.403 0 0,1 -3.14,-9.8c-0.44,-0.06 -0.9,-0.1 -1.36,-0.1z" />
</vector>
'@
[System.IO.File]::WriteAllText((Join-Path $drawableDir "ic_stat_namaz.xml"), $icStatNamazXml, $utf8NoBom)

# widget_bg.xml mevcut degilse olustur
$widgetBgPath = Join-Path $drawableDir "widget_bg.xml"
if (-not (Test-Path $widgetBgPath)) {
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
    [System.IO.File]::WriteAllText($widgetBgPath, $widgetBgXml, $utf8NoBom)
}

# 1x1 Mini Widget yerlesimi
$miniLayoutXml = @'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/mini_widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center"
    android:orientation="vertical"
    android:paddingLeft="4dp"
    android:paddingTop="4dp"
    android:paddingRight="4dp"
    android:paddingBottom="4dp">

    <TextView
        android:id="@+id/mini_next_name"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:ellipsize="end"
        android:maxLines="1"
        android:singleLine="true"
        android:text="Vakit"
        android:textColor="#67E8F9"
        android:textSize="10sp"
        android:textStyle="bold" />

    <TextView
        android:id="@+id/mini_next_time"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="1dp"
        android:maxLines="1"
        android:singleLine="true"
        android:text="--:--"
        android:textColor="#FFFFFF"
        android:textSize="14sp"
        android:textStyle="bold"
        android:typeface="monospace" />

    <Chronometer
        android:id="@+id/mini_chronometer"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="1dp"
        android:maxLines="1"
        android:singleLine="true"
        android:textColor="#FCD34D"
        android:textSize="10sp"
        android:textStyle="bold"
        android:typeface="monospace"
        android:visibility="gone" />

    <TextView
        android:id="@+id/mini_fallback"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="1dp"
        android:maxLines="1"
        android:singleLine="true"
        android:text="Dokun"
        android:textColor="#94A3B8"
        android:textSize="9.5sp" />
</LinearLayout>
'@
[System.IO.File]::WriteAllText((Join-Path $layoutDir "widget_namaz_mini.xml"), $miniLayoutXml, $utf8NoBom)

# 1x1 Mini Widget metadata (2x1 olarak genisletilebilir)
$miniInfoXml = @'
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/widget_namaz_mini"
    android:minWidth="40dp"
    android:minHeight="40dp"
    android:minResizeWidth="40dp"
    android:minResizeHeight="40dp"
    android:targetCellWidth="1"
    android:targetCellHeight="1"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="1800000"
    android:widgetCategory="home_screen" />
'@
[System.IO.File]::WriteAllText((Join-Path $xmlDir "namaz_mini_widget_info.xml"), $miniInfoXml, $utf8NoBom)
Write-Host "  -> XML dosyalari olusturuldu (ic_stat_namaz, widget_namaz_mini, namaz_mini_widget_info)." -ForegroundColor Green

# 4. Java siniflarini olustur / guncelle
Write-Host "[3/5] Android Java siniflari olusturuluyor..." -ForegroundColor Yellow

$miniProviderTemplate = @'
package __APP_PACKAGE__;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.os.SystemClock;
import android.view.View;
import android.widget.RemoteViews;
import org.json.JSONObject;
import java.util.Calendar;
import java.util.Locale;
import java.util.TimeZone;

public class NamazMiniWidgetProvider extends AppWidgetProvider {

    public static final String ACTION_MINI_WIDGET_TICK = "__APP_PACKAGE__.ACTION_MINI_WIDGET_TICK";

    private static final String[] PRAYER_KEYS = {"imsak", "gunes", "ogle", "ikindi", "aksam", "yatsi"};
    private static final String[] PRAYER_NAMES = {
        "\u0130msak",
        "G\u00fcne\u015f",
        "\u00d6\u011fle",
        "\u0130kindi",
        "Ak\u015fam",
        "Yats\u0131"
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
        if (ACTION_MINI_WIDGET_TICK.equals(action)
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
        ComponentName cn = new ComponentName(context, NamazMiniWidgetProvider.class);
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
            Intent intent = new Intent(context, NamazMiniWidgetProvider.class);
            intent.setAction(ACTION_MINI_WIDGET_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7711, intent, getImmutablePendingFlags());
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
            Intent intent = new Intent(context, NamazMiniWidgetProvider.class);
            intent.setAction(ACTION_MINI_WIDGET_TICK);
            PendingIntent pi = PendingIntent.getBroadcast(context, 7711, intent, getImmutablePendingFlags());
            am.cancel(pi);
        } catch (Exception ignored) {
        }
    }

    private static void updateSingleWidget(Context context, AppWidgetManager manager, int widgetId) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.widget_namaz_mini);

        Intent launchIntent = new Intent(context, MainActivity.class);
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent launchPi = PendingIntent.getActivity(context, 7710, launchIntent, getImmutablePendingFlags());
        views.setOnClickPendingIntent(R.id.mini_widget_root, launchPi);

        SharedPreferences prefs = context.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(NamazWidgetProvider.KEY_PAYLOAD, null);
        if (raw == null || raw.isEmpty()) {
            showFallback(views);
            manager.updateAppWidget(widgetId, views);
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
            JSONObject daysObj = root.optJSONObject("days");
            JSONObject todayObj = (daysObj != null) ? daysObj.optJSONObject(todayKey) : null;
            JSONObject tomorrowObj = (daysObj != null) ? daysObj.optJSONObject(tomorrowKey) : null;

            if (todayObj == null) {
                showFallback(views);
                manager.updateAppWidget(widgetId, views);
                return;
            }

            int[] prayerSecs = new int[6];
            String[] prayerStrs = new String[6];
            for (int i = 0; i < 6; i++) {
                prayerStrs[i] = todayObj.optString(PRAYER_KEYS[i], "--:--");
                prayerSecs[i] = parseHHMMToSec(prayerStrs[i]);
            }

            int currentIdx = -1;
            for (int i = 0; i < 6; i++) {
                if (prayerSecs[i] >= 0 && nowSecOfDay >= prayerSecs[i]) {
                    currentIdx = i;
                }
            }

            int nextIdx;
            int remainingSec;
            String nextTimeStr;
            if (currentIdx == -1) {
                nextIdx = 0;
                nextTimeStr = prayerStrs[0];
                remainingSec = (prayerSecs[0] >= 0) ? Math.max(1, prayerSecs[0] - nowSecOfDay) : 3600;
            } else if (currentIdx < 5) {
                nextIdx = currentIdx + 1;
                nextTimeStr = prayerStrs[nextIdx];
                remainingSec = (prayerSecs[nextIdx] >= 0) ? Math.max(1, prayerSecs[nextIdx] - nowSecOfDay) : 3600;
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
                remainingSec = (86400 - nowSecOfDay) + tomImsakSec;
            }

            views.setTextViewText(R.id.mini_next_name, PRAYER_NAMES[nextIdx]);
            views.setTextViewText(R.id.mini_next_time, nextTimeStr);

            long remainingMs = Math.max(1000L, remainingSec * 1000L);
            long base = SystemClock.elapsedRealtime() + remainingMs;
            views.setViewVisibility(R.id.mini_chronometer, View.VISIBLE);
            views.setViewVisibility(R.id.mini_fallback, View.GONE);
            views.setChronometer(R.id.mini_chronometer, base, null, true);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                views.setChronometerCountDown(R.id.mini_chronometer, true);
            }

            long msUntilMidnight = ((86400L - nowSecOfDay) + 5L) * 1000L;
            long nextRefreshDelay = remainingMs + 2500L;
            if (msUntilMidnight > 4000L && msUntilMidnight < nextRefreshDelay) {
                nextRefreshDelay = msUntilMidnight;
            }
            scheduleNextTick(context, nextRefreshDelay);

        } catch (Exception e) {
            showFallback(views);
        }

        manager.updateAppWidget(widgetId, views);
    }

    private static void showFallback(RemoteViews views) {
        views.setTextViewText(R.id.mini_next_name, "Vakit");
        views.setTextViewText(R.id.mini_next_time, "--:--");
        views.setViewVisibility(R.id.mini_chronometer, View.GONE);
        views.setViewVisibility(R.id.mini_fallback, View.VISIBLE);
        views.setTextViewText(R.id.mini_fallback, "Dokun");
    }
}
'@
$miniProviderCode = $miniProviderTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "NamazMiniWidgetProvider.java"), $miniProviderCode, $utf8NoBom)

$persistentTemplate = @'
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
import android.os.Build;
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

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            builder.setVisibility(Notification.VISIBILITY_PUBLIC);
            builder.setCategory(Notification.CATEGORY_STATUS);
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            builder.setPriority(Notification.PRIORITY_LOW);
        }

        SharedPreferences prefs = context.getSharedPreferences(NamazWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE);
        String raw = prefs.getString(NamazWidgetProvider.KEY_PAYLOAD, null);

        if (raw == null || raw.isEmpty()) {
            builder.setContentTitle("Namaz Vakitleri")
                    .setContentText("Vakit verilerini y\u00fcklemek i\u00e7in dokunun")
                    .setShowWhen(false);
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
                builder.setContentTitle(city + " \u2022 " + calName)
                        .setContentText("Vakitleri tazelemek i\u00e7in uygulamay\u0131 a\u00e7\u0131n")
                        .setShowWhen(false);
                nm.notify(NOTIF_ID, builder.build());
                return;
            }

            int[] prayerSecs = new int[6];
            String[] prayerStrs = new String[6];
            for (int i = 0; i < 6; i++) {
                prayerStrs[i] = todayObj.optString(PRAYER_KEYS[i], "--:--");
                prayerSecs[i] = parseHHMMToSec(prayerStrs[i]);
            }

            int currentIdx = -1;
            for (int i = 0; i < 6; i++) {
                if (prayerSecs[i] >= 0 && nowSecOfDay >= prayerSecs[i]) {
                    currentIdx = i;
                }
            }

            int nextIdx;
            int remainingSec;
            String nextTimeStr;
            if (currentIdx == -1) {
                currentIdx = 5;
                nextIdx = 0;
                nextTimeStr = prayerStrs[0];
                remainingSec = (prayerSecs[0] >= 0) ? Math.max(1, prayerSecs[0] - nowSecOfDay) : 3600;
            } else if (currentIdx < 5) {
                nextIdx = currentIdx + 1;
                nextTimeStr = prayerStrs[nextIdx];
                remainingSec = (prayerSecs[nextIdx] >= 0) ? Math.max(1, prayerSecs[nextIdx] - nowSecOfDay) : 3600;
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
                remainingSec = (86400 - nowSecOfDay) + tomImsakSec;
            }

            long remainingMs = Math.max(1000L, remainingSec * 1000L);
            long targetEpochMs = System.currentTimeMillis() + remainingMs;

            String title = PRAYER_NAMES[nextIdx] + " (" + nextTimeStr + ") \u2022 " + city;
            String body = "\u015eu An: " + PRAYER_NAMES[currentIdx] + " \u2022 " + calName;

            builder.setContentTitle(title)
                    .setContentText(body)
                    .setShowWhen(true)
                    .setWhen(targetEpochMs)
                    .setUsesChronometer(true);

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                builder.setChronometerCountDown(true);
            }

            nm.notify(NOTIF_ID, builder.build());

            long msUntilMidnight = ((86400L - nowSecOfDay) + 5L) * 1000L;
            long nextRefreshDelay = remainingMs + 2500L;
            if (msUntilMidnight > 4000L && msUntilMidnight < nextRefreshDelay) {
                nextRefreshDelay = msUntilMidnight;
            }
            scheduleNextTick(context, nextRefreshDelay);

        } catch (Exception ignored) {
        }
    }
}
'@
$persistentCode = $persistentTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "PersistentPrayerNotification.java"), $persistentCode, $utf8NoBom)

# PrayerWidgetPlugin.java guncelle (4x2 + 1x1 + Kalici Bildirim tek noktadan)
$pluginTemplate = @'
package __APP_PACKAGE__;

import android.content.Context;
import android.content.SharedPreferences;
import com.getcapacitor.JSObject;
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
            NamazMiniWidgetProvider.updateAllWidgets(ctx);
            PersistentPrayerNotification.refreshIfEnabled(ctx);
            call.resolve();
        } catch (Exception e) {
            call.reject("Widget guncellenemedi: " + e.getMessage());
        }
    }

    @PluginMethod
    public void setPersistentNotification(PluginCall call) {
        boolean enabled = Boolean.TRUE.equals(call.getBoolean("enabled", false));
        try {
            Context ctx = getContext();
            PersistentPrayerNotification.setEnabled(ctx, enabled);
            JSObject ret = new JSObject();
            ret.put("enabled", enabled);
            call.resolve(ret);
        } catch (Exception e) {
            call.reject("Kalici bildirim ayarlanamadi: " + e.getMessage());
        }
    }

    @PluginMethod
    public void getPersistentNotificationState(PluginCall call) {
        JSObject ret = new JSObject();
        ret.put("enabled", PersistentPrayerNotification.isEnabled(getContext()));
        call.resolve(ret);
    }
}
'@
$pluginCode = $pluginTemplate.Replace('__APP_PACKAGE__', $appPackage)
[System.IO.File]::WriteAllText((Join-Path $pkgDir "PrayerWidgetPlugin.java"), $pluginCode, $utf8NoBom)
Write-Host "  -> Olusturuldu/Guncellendi: NamazMiniWidgetProvider, PersistentPrayerNotification, PrayerWidgetPlugin." -ForegroundColor Green

# 5. AndroidManifest.xml guncelle
Write-Host "[4/5] AndroidManifest.xml guncelleniyor..." -ForegroundColor Yellow
$manifestPath = "android\app\src\main\AndroidManifest.xml"
if (-not (Test-Path $manifestPath)) {
    Write-Host "HATA: AndroidManifest.xml bulunamadi!" -ForegroundColor Red
    exit 1
}

$mText = [System.IO.File]::ReadAllText($manifestPath)
$manifestChanged = $false

if ($mText -notmatch 'NamazMiniWidgetProvider') {
    $miniReceiverBlock = @'
        <receiver
            android:name=".NamazMiniWidgetProvider"
            android:exported="true"
            android:label="Namaz Vakitleri (Mini 1x1)">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.TIME_SET" />
                <action android:name="android.intent.action.TIMEZONE_CHANGED" />
                <action android:name="android.intent.action.DATE_CHANGED" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/namaz_mini_widget_info" />
        </receiver>
    </application>
'@
    if ($mText.Contains('</application>')) {
        $mText = $mText.Replace('</application>', $miniReceiverBlock)
        $manifestChanged = $true
        Write-Host "  -> NamazMiniWidgetProvider eklendi." -ForegroundColor Green
    } else {
        Write-Host "HATA: AndroidManifest.xml icinde </application> etiketi bulunamadi!" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "  -> NamazMiniWidgetProvider zaten kayitli." -ForegroundColor DarkGreen
}

if ($mText -notmatch 'PersistentPrayerNotification') {
    $persistentReceiverBlock = @'
        <receiver
            android:name=".PersistentPrayerNotification"
            android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.TIME_SET" />
                <action android:name="android.intent.action.TIMEZONE_CHANGED" />
                <action android:name="android.intent.action.DATE_CHANGED" />
            </intent-filter>
        </receiver>
    </application>
'@
    if ($mText.Contains('</application>')) {
        $mText = $mText.Replace('</application>', $persistentReceiverBlock)
        $manifestChanged = $true
        Write-Host "  -> PersistentPrayerNotification eklendi." -ForegroundColor Green
    } else {
        Write-Host "HATA: AndroidManifest.xml icinde </application> etiketi bulunamadi!" -ForegroundColor Red
        exit 1
    }
} else {
    Write-Host "  -> PersistentPrayerNotification zaten kayitli." -ForegroundColor DarkGreen
}

if ($manifestChanged) {
    Copy-Item $manifestPath "$manifestPath.mini.bak" -Force
    [System.IO.File]::WriteAllText($manifestPath, $mText, $utf8NoBom)
    Write-Host "  -> AndroidManifest.xml kaydedildi (yedek: AndroidManifest.xml.mini.bak)" -ForegroundColor Green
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
