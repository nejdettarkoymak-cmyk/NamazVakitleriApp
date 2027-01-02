package com.namazvakitleri.app;

import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.webkit.WebView;
import com.getcapacitor.Bridge;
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
    private static final String KEY_PATH = "ota_current_path";
    private static final String KEY_APK_TIME = "ota_apk_update_time";

    private static long getApkLastUpdateTime(Context ctx) {
        try {
            PackageInfo info = ctx.getPackageManager().getPackageInfo(ctx.getPackageName(), 0);
            return info.lastUpdateTime;
        } catch (Exception e) {
            return 0L;
        }
    }

    public static String getValidSavedBundlePath(Context ctx) {
        SharedPreferences prefs = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        long currentApkTime = getApkLastUpdateTime(ctx);
        long savedApkTime = prefs.getLong(KEY_APK_TIME, 0L);

        // Yeni APK kuruldugunda eski OTA paketini temizle
        if (currentApkTime > 0L && savedApkTime != currentApkTime) {
            File bundlesRoot = new File(ctx.getFilesDir(), "ota_bundles");
            deleteRecursive(bundlesRoot);
            prefs.edit()
                .putString(KEY_VERSION, "bundled")
                .remove(KEY_PATH)
                .putLong(KEY_APK_TIME, currentApkTime)
                .commit();
            return null;
        }

        String path = prefs.getString(KEY_PATH, "");
        if (path == null || path.isEmpty()) {
            return null;
        }

        File dir = new File(path);
        File idx = new File(dir, "index.html");
        if (!dir.isDirectory() || !idx.exists() || idx.length() < 100) {
            return null;
        }
        return dir.getAbsolutePath();
    }

    public static void restoreSavedBundle(Context ctx, Bridge bridge) {
        if (bridge == null) return;
        String savedPath = getValidSavedBundlePath(ctx);
        if (savedPath != null) {
            bridge.setServerBasePath(savedPath);
        }
    }

    @PluginMethod
    public void getCurrentVersion(PluginCall call) {
        Context ctx = getContext();
        SharedPreferences prefs = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
        String savedPath = getValidSavedBundlePath(ctx);
        String ver = (savedPath != null) ? prefs.getString(KEY_VERSION, "bundled") : "bundled";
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
            File targetDir = null;
            boolean committed = false;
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
                String dirName = safeVer + "_" + System.currentTimeMillis();
                File bundlesRoot = new File(getContext().getFilesDir(), "ota_bundles");
                targetDir = new File(bundlesRoot, dirName);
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
                            deleteRecursive(targetDir);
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

                final String finalPath = targetDir.getAbsolutePath();
                SharedPreferences prefs = getContext().getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE);
                prefs.edit()
                    .putString(KEY_VERSION, version)
                    .putString(KEY_PATH, finalPath)
                    .putLong(KEY_APK_TIME, getApkLastUpdateTime(getContext()))
                    .commit();
                committed = true;

                // Eski OTA klasorlerini temizle
                File[] oldDirs = bundlesRoot.listFiles();
                if (oldDirs != null) {
                    for (File d : oldDirs) {
                        if (!d.getName().equals(dirName)) {
                            deleteRecursive(d);
                        }
                    }
                }

                if (getActivity() == null || getBridge() == null) {
                    call.reject("Etkinlik bulunamadi.");
                    return;
                }

                getActivity().runOnUiThread(() -> {
                    WebView wv = getBridge().getWebView();
                    if (wv != null) {
                        wv.clearCache(true);
                    }
                    getBridge().setServerBasePath(finalPath);
                    JSObject ret = new JSObject();
                    ret.put("version", version);
                    ret.put("path", finalPath);
                    call.resolve(ret);
                });

            } catch (Exception e) {
                if (!committed && targetDir != null) {
                    deleteRecursive(targetDir);
                }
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