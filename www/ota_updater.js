(function () {
    'use strict';

    /**
     * =========================================================================
     * NAMAZ VAKİTLERİ — GITHUB ÜZERİNDEN UYGULAMA İÇİ GÜNCELLEME (OTA) MODÜLÜ
     * 1) Uygulama açıldığında (ve arka plandan uzun süre sonra dönüldüğünde)
     *    arka planda sessizce GitHub'daki ota/version.json dosyasını kontrol eder;
     *    yeni sürüm varsa kullanıcıya uyarı penceresi gösterir.
     * 2) Profil ekranındaki "Güncellemeleri Kontrol Et" butonuna basıldığında
     *    manuel kontrol yapar ve yeni sürümü 1-2 saniyede indirip uygular.
     * =========================================================================
     */

    const REMOTE_OTA_BASE = 'https://raw.githubusercontent.com/nejdettarkoymak-cmyk/NamazVakitleriApp/main/ota/';
    const STARTUP_CHECK_DELAY_MS = 3000;
    const STARTUP_RETRY_DELAY_MS = 4000;
    const STARTUP_TIMEOUT_MS = 12000;
    const MANUAL_TIMEOUT_MS = 12000;
    const RESUME_CHECK_COOLDOWN_MS = 5 * 60 * 1000;
    const MODAL_ID = 'otaAutoUpdateModal';

    let bridge = null;
    let isChecking = false;
    let isApplying = false;
    let startupScheduled = false;
    let lastAutoCheckAt = 0;

    function getOtaPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.OtaUpdater) || null;
    }

    function isNativeApp() {
        return !!(window.Capacitor && typeof window.Capacitor.isNativePlatform === 'function'
            ? window.Capacitor.isNativePlatform()
            : getOtaPlugin());
    }

    function canApplyNativeOta() {
        const OP = getOtaPlugin();
        return !!(isNativeApp() && OP && typeof OP.downloadAndApply === 'function');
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

    function formatLocalLabel(localVer) {
        return localVer === 'bundled' ? 'APK (Dahili)' : `v${localVer}`;
    }

    function isDarkThemeActive() {
        const html = document.documentElement;
        const body = document.body;
        if (html && (html.classList.contains('dark') || html.getAttribute('data-theme') === 'dark')) return true;
        if (body && (body.classList.contains('dark') || body.getAttribute('data-theme') === 'dark')) return true;
        if (html && (html.classList.contains('light') || html.getAttribute('data-theme') === 'light')) return false;
        if (body && (body.classList.contains('light') || body.getAttribute('data-theme') === 'light')) return false;
        try {
            const saved = localStorage.getItem('theme') || localStorage.getItem('appTheme');
            if (saved === 'dark') return true;
            if (saved === 'light') return false;
        } catch (e) { /* ignore */ }
        return !!(window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    }

    async function fetchVersionJson(timeoutMs) {
        const ctrl = new AbortController();
        const timer = setTimeout(() => ctrl.abort(), timeoutMs || MANUAL_TIMEOUT_MS);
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
            const ver = (info && info.version) ? String(info.version).trim() : 'bundled';
            setSummary(ver === 'bundled'
                ? 'Kurulu sürüm: APK (Dahili) • Kontrol için dokun'
                : `Kurulu sürüm: v${ver} • Kontrol için dokun`);
            return ver;
        } catch (e) {
            return 'bundled';
        }
    }

    async function applyRemoteUpdate(remote, onStatus) {
        if (isApplying) return;
        const OP = getOtaPlugin();
        if (!canApplyNativeOta()) {
            throw new Error('Bu cihazda uygulama içi güncelleme desteklenmiyor.');
        }

        isApplying = true;
        setBtnState('İndiriliyor...', true);
        const targetVer = String(remote.version).trim();
        setSummary(`v${targetVer} indiriliyor ve uygulanıyor...`);
        if (typeof onStatus === 'function') {
            onStatus(`v${targetVer} indiriliyor, lütfen bekleyin...`);
        }
        toast(`⬇️ Yeni güncelleme bulundu (v${targetVer}), indiriliyor...`);

        try {
            const bundleUrl = remote.url.startsWith('http')
                ? `${remote.url}?t=${Date.now()}`
                : `${REMOTE_OTA_BASE}${remote.url}?t=${Date.now()}`;

            await OP.downloadAndApply({
                url: bundleUrl,
                version: targetVer
            });

            // Başarılı olursa Android WebView yeni klasörden kendiliğinden yeniden yüklenir
            setSummary(`✓ v${targetVer} yüklendi, yenileniyor...`);
            if (typeof onStatus === 'function') {
                onStatus(`✓ v${targetVer} yüklendi, uygulama yenileniyor...`);
            }
            toast(`✓ Güncelleme tamamlandı (v${targetVer})!`);
        } finally {
            isApplying = false;
            setBtnState('Kontrol Et ↻', false);
        }
    }

    function closeUpdateModal() {
        const existing = document.getElementById(MODAL_ID);
        if (existing) existing.remove();
    }

    function showUpdatePromptModal(remote, localVer) {
        closeUpdateModal();

        const targetVer = String(remote.version).trim();
        const dark = isDarkThemeActive();

        const cardBg = dark ? '#0f172a' : '#ffffff';
        const cardBorder = dark ? 'rgba(56, 189, 248, 0.35)' : 'rgba(14, 116, 144, 0.25)';
        const titleColor = dark ? '#f8fafc' : '#0f172a';
        const textColor = dark ? '#cbd5e1' : '#334155';
        const badgeBg = dark ? 'rgba(14, 165, 233, 0.16)' : 'rgba(14, 116, 144, 0.10)';
        const badgeColor = dark ? '#7dd3fc' : '#0e7490';
        const secBg = dark ? '#1e293b' : '#f1f5f9';
        const secColor = dark ? '#e2e8f0' : '#334155';

        const overlay = document.createElement('div');
        overlay.id = MODAL_ID;
        overlay.setAttribute('role', 'dialog');
        overlay.setAttribute('aria-modal', 'true');
        overlay.style.cssText = [
            'position:fixed',
            'inset:0',
            'z-index:99999',
            'display:flex',
            'align-items:center',
            'justify-content:center',
            'padding:20px',
            'background:rgba(2, 6, 23, 0.68)',
            'backdrop-filter:blur(4px)',
            '-webkit-backdrop-filter:blur(4px)'
        ].join(';');

        const card = document.createElement('div');
        card.style.cssText = [
            'width:100%',
            'max-width:340px',
            `background:${cardBg}`,
            `border:1px solid ${cardBorder}`,
            'border-radius:18px',
            'padding:20px',
            'box-shadow:0 20px 45px rgba(0,0,0,0.35)',
            'font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif',
            'text-align:center'
        ].join(';');

        const badge = document.createElement('div');
        badge.textContent = `Yeni Sürüm: v${targetVer}`;
        badge.style.cssText = [
            'display:inline-block',
            `background:${badgeBg}`,
            `color:${badgeColor}`,
            'font-size:12px',
            'font-weight:700',
            'padding:4px 12px',
            'border-radius:999px',
            'margin-bottom:12px'
        ].join(';');

        const title = document.createElement('div');
        title.textContent = 'Yeni Versiyon Bulundu';
        title.style.cssText = [
            `color:${titleColor}`,
            'font-size:18px',
            'font-weight:800',
            'margin-bottom:8px'
        ].join(';');

        const desc = document.createElement('div');
        const currentTxt = formatLocalLabel(localVer);
        desc.textContent = `Uygulamanın yeni bir sürümü hazır (${currentTxt} → v${targetVer}). En güncel özellikler için lütfen uygulamayı güncelleyin.`;
        desc.style.cssText = [
            `color:${textColor}`,
            'font-size:13.5px',
            'line-height:1.5',
            'margin-bottom:14px'
        ].join(';');

        const statusLine = document.createElement('div');
        statusLine.style.cssText = [
            'display:none',
            `color:${badgeColor}`,
            'font-size:12.5px',
            'font-weight:600',
            'margin-bottom:14px'
        ].join(';');

        const btnRow = document.createElement('div');
        btnRow.style.cssText = 'display:flex;gap:10px;margin-top:4px;';

        const laterBtn = document.createElement('button');
        laterBtn.type = 'button';
        laterBtn.textContent = 'Daha Sonra';
        laterBtn.style.cssText = [
            'flex:1',
            'padding:11px 12px',
            'border:none',
            'border-radius:12px',
            `background:${secBg}`,
            `color:${secColor}`,
            'font-size:13.5px',
            'font-weight:700',
            'cursor:pointer'
        ].join(';');

        const updateBtn = document.createElement('button');
        updateBtn.type = 'button';
        updateBtn.textContent = 'Şimdi Güncelle';
        updateBtn.style.cssText = [
            'flex:1.25',
            'padding:11px 12px',
            'border:none',
            'border-radius:12px',
            'background:linear-gradient(135deg,#0891b2,#059669)',
            'color:#ffffff',
            'font-size:13.5px',
            'font-weight:700',
            'cursor:pointer'
        ].join(';');

        laterBtn.addEventListener('click', () => {
            if (isApplying) return;
            try {
                sessionStorage.setItem('ota_dismissed_ver', targetVer);
            } catch (e) { /* ignore */ }
            closeUpdateModal();
        });

        updateBtn.addEventListener('click', async () => {
            if (isApplying) return;
            laterBtn.disabled = true;
            laterBtn.style.opacity = '0.5';
            updateBtn.disabled = true;
            updateBtn.textContent = 'Güncelleniyor...';
            statusLine.style.display = 'block';
            statusLine.style.color = badgeColor;

            try {
                await applyRemoteUpdate(remote, (msg) => {
                    statusLine.textContent = msg;
                });
            } catch (err) {
                const msg = (err && err.name === 'AbortError')
                    ? 'Bağlantı zaman aşımına uğradı.'
                    : (err && err.message ? err.message : 'Güncelleme uygulanamadı.');
                statusLine.style.color = '#ef4444';
                statusLine.textContent = 'Hata: ' + msg;
                laterBtn.disabled = false;
                laterBtn.style.opacity = '1';
                updateBtn.disabled = false;
                updateBtn.textContent = 'Tekrar Dene';
            }
        });

        btnRow.appendChild(laterBtn);
        btnRow.appendChild(updateBtn);

        card.appendChild(badge);
        card.appendChild(title);
        card.appendChild(desc);
        card.appendChild(statusLine);
        card.appendChild(btnRow);
        overlay.appendChild(card);

        if (document.body) {
            document.body.appendChild(overlay);
        }
    }

    async function checkForUpdatesSilentlyOnStartup(attempt) {
        const tryNo = attempt || 1;
        if (isChecking || isApplying) return;
        if (!canApplyNativeOta()) return;

        isChecking = true;
        lastAutoCheckAt = Date.now();
        let localVer = 'bundled';
        let shouldRetry = false;

        try {
            localVer = await refreshVersionLabel();
            const remote = await fetchVersionJson(STARTUP_TIMEOUT_MS);
            if (!remote || !remote.version || !remote.url) return;

            const remoteVer = String(remote.version).trim();
            if (remoteVer === localVer) {
                setSummary(`Kurulu sürüm: ${formatLocalLabel(localVer)} • Güncel`);
                return;
            }

            setSummary(`Yeni sürüm hazır: v${remoteVer} • Güncellemek için dokun`);

            try {
                if (sessionStorage.getItem('ota_dismissed_ver') === remoteVer) {
                    return;
                }
            } catch (e) { /* ignore */ }

            showUpdatePromptModal(remote, localVer);
        } catch (err) {
            if (tryNo < 2) {
                shouldRetry = true;
            } else {
                const msg = (err && err.name === 'AbortError')
                    ? 'zaman aşımı'
                    : (err && err.message ? err.message : 'bağlantı hatası');
                // Toast/popup çıkarmaz; sadece Profil ekranındaki özet satırında sebebini gösterir.
                setSummary(`Kurulu sürüm: ${formatLocalLabel(localVer)} • Oto kontrol: ${msg}`);
            }
        } finally {
            isChecking = false;
        }

        if (shouldRetry) {
            setTimeout(() => checkForUpdatesSilentlyOnStartup(tryNo + 1), STARTUP_RETRY_DELAY_MS);
        }
    }

    async function checkForUpdates() {
        if (isChecking || isApplying) return;
        isChecking = true;
        setBtnState('Kontrol...', true);
        setSummary('GitHub güncellemeleri kontrol ediliyor...');

        try {
            const localVer = await refreshVersionLabel();
            const remote = await fetchVersionJson(MANUAL_TIMEOUT_MS);
            if (!remote || !remote.version || !remote.url) {
                throw new Error('Geçersiz version.json içeriği');
            }

            const remoteVer = String(remote.version).trim();
            if (remoteVer === localVer) {
                setSummary(`Güncel (v${localVer}) • Değişiklik yok`);
                toast(`✓ Uygulamanız zaten en güncel sürümde (v${localVer}).`);
                return;
            }

            if (!canApplyNativeOta()) {
                setSummary(`Yeni sürüm hazır: v${remoteVer} (Telefonda tek tıkla iner)`);
                toast(`📦 Yeni sürüm bulundu (v${remoteVer}). Android uygulamada otomatik indirilir.`);
                return;
            }

            closeUpdateModal();
            await applyRemoteUpdate(remote);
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

        if (!startupScheduled) {
            startupScheduled = true;
            setTimeout(() => checkForUpdatesSilentlyOnStartup(1), STARTUP_CHECK_DELAY_MS);

            if (typeof document !== 'undefined' && typeof document.addEventListener === 'function') {
                document.addEventListener('visibilitychange', () => {
                    if (document.visibilityState === 'visible' && !isChecking && !isApplying) {
                        if (Date.now() - lastAutoCheckAt >= RESUME_CHECK_COOLDOWN_MS) {
                            setTimeout(() => checkForUpdatesSilentlyOnStartup(1), 1500);
                        }
                    }
                });
            }
        }
    }

    window.OtaUpdaterModule = {
        init,
        checkForUpdates,
        checkForUpdatesSilentlyOnStartup,
        refreshVersionLabel
    };
})();
