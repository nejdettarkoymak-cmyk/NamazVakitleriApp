(function () {
    'use strict';

    /**
     * =========================================================================
     * NAMAZ VAKİTLERİ — GITHUB ÜZERİNDEN UYGULAMA İÇİ GÜNCELLEME (OTA) MODÜLÜ
     * Profil ekranındaki "Güncellemeleri Kontrol Et" butonuna basıldığında
     * GitHub'daki ota/version.json dosyasını okur, yeni sürüm varsa
     * ota/www-bundle.zip paketini indirip uygulamayı 1-2 saniyede yeniler.
     * =========================================================================
     */

    const REMOTE_OTA_BASE = 'https://raw.githubusercontent.com/nejdettarkoymak-cmyk/NamazVakitleriApp/main/ota/';
    let bridge = null;
    let isChecking = false;

    function getOtaPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.OtaUpdater) || null;
    }

    function isNativeApp() {
        return !!(window.Capacitor && typeof window.Capacitor.isNativePlatform === 'function'
            ? window.Capacitor.isNativePlatform()
            : getOtaPlugin());
    }

    function toast(msg) {
        if (bridge && typeof bridge.showToast === 'function') {
            bridge.showToast(msg);
        }
    }

    function setSummary(text) {
        const el = document.getElementById('profOtaSummaryText');
        if (el) el.textContent = text;
    }

    function setBtnState(label, disabled) {
        const badge = document.getElementById('profOtaBtnLabel');
        const btn = document.getElementById('profCheckOtaBtn');
        if (badge) badge.textContent = label;
        if (btn) btn.disabled = !!disabled;
    }

    async function fetchVersionJson() {
        const ctrl = new AbortController();
        const timer = setTimeout(() => ctrl.abort(), 8000);
        try {
            const url = `${REMOTE_OTA_BASE}version.json?t=${Date.now()}`;
            const res = await fetch(url, { cache: 'no-store', signal: ctrl.signal });
            if (!res.ok) throw new Error('HTTP ' + res.status);
            return await res.json();
        } finally {
            clearTimeout(timer);
        }
    }

    async function refreshVersionLabel() {
        const OP = getOtaPlugin();
        if (!OP || typeof OP.getCurrentVersion !== 'function') {
            setSummary('Kurulu sürüm: APK (Dahili) • Kontrol için dokun');
            return 'bundled';
        }
        try {
            const info = await OP.getCurrentVersion();
            const ver = (info && info.version) ? info.version : 'bundled';
            setSummary(ver === 'bundled'
                ? 'Kurulu sürüm: APK (Dahili) • Kontrol için dokun'
                : `Kurulu sürüm: v${ver} • Kontrol için dokun`);
            return ver;
        } catch (e) {
            return 'bundled';
        }
    }

    async function checkForUpdates() {
        if (isChecking) return;
        isChecking = true;
        setBtnState('Kontrol...', true);
        setSummary('GitHub güncellemeleri kontrol ediliyor...');

        try {
            const localVer = await refreshVersionLabel();
            const remote = await fetchVersionJson();
            if (!remote || !remote.version || !remote.url) {
                throw new Error('Geçersiz version.json içeriği');
            }

            if (remote.version === localVer) {
                setSummary(`Güncel (v${localVer}) • Değişiklik yok`);
                toast(`✓ Uygulamanız zaten en güncel sürümde (v${localVer}).`);
                return;
            }

            const OP = getOtaPlugin();
            if (!isNativeApp() || !OP || typeof OP.downloadAndApply !== 'function') {
                setSummary(`Yeni sürüm hazır: v${remote.version} (Telefonda tek tıkla iner)`);
                toast(`📦 Yeni sürüm bulundu (v${remote.version}). Android uygulamada otomatik indirilir.`);
                return;
            }

            setBtnState('İndiriliyor...', true);
            setSummary(`v${remote.version} indiriliyor ve uygulanıyor...`);
            toast(`⬇️ Yeni güncelleme bulundu (v${remote.version}), indiriliyor...`);

            const bundleUrl = remote.url.startsWith('http')
                ? `${remote.url}?t=${Date.now()}`
                : `${REMOTE_OTA_BASE}${remote.url}?t=${Date.now()}`;

            await OP.downloadAndApply({
                url: bundleUrl,
                version: String(remote.version)
            });

            // Başarılı olursa Android WebView yeni klasörden kendiliğinden yeniden yüklenir
            setSummary(`✓ v${remote.version} yüklendi, yenileniyor...`);
            toast(`✓ Güncelleme tamamlandı (v${remote.version})!`);
        } catch (err) {
            const msg = (err && err.name === 'AbortError')
                ? 'Bağlantı zaman aşımına uğradı.'
                : (err && err.message ? err.message : 'Güncelleme kontrol edilemedi.');
            setSummary('Hata: ' + msg);
            toast('⚠️ Güncelleme kontrolü başarısız: ' + msg);
        } finally {
            isChecking = false;
            setBtnState('Kontrol Et ↻', false);
        }
    }

    function init(bridgeObj) {
        bridge = bridgeObj;
        refreshVersionLabel();

        const btn = document.getElementById('profCheckOtaBtn');
        if (btn) {
            btn.addEventListener('click', checkForUpdates);
        }
    }

    window.OtaUpdaterModule = {
        init,
        checkForUpdates,
        refreshVersionLabel
    };
})();
