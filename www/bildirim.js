(function () {
    'use strict';

    /**
     * =========================================================================
     * NAMAZ VAKİTLERİ — İKİ KANALLI STANDART BİLDİRİM, SES KISAYOLU
     * VE KALICI BİLDİRİM ÇUBUĞU MODÜLÜ
     * Kanallar:
     *   1) vakit_giris         -> Tam vakit girdiğinde
     *   2) vakit_hatirlatma    -> Vakitten kullanıcının seçtiği dakika önce
     *   3) kalici_vakit_cubugu -> Kilit ekranında / üst panelde sessiz canlı sayaç
     * =========================================================================
     */

    const STORAGE_KEY = 'nv_notif_settings_v1';
    const CHANNEL_ON_TIME = 'vakit_giris';
    const CHANNEL_PRE_ALERT = 'vakit_hatirlatma';
    const SCHEDULE_DAYS = 7;

    const PRAYERS_DEF = [
        { key: 'imsak',  name: 'İmsak / Sabah', icon: '🌙', enterMsg: 'İmsak vakti girdi. Hayırlı sabahlar.',      preMsg: 'İmsak vaktine' },
        { key: 'gunes',  name: 'Güneş (Tulû’)', icon: '🌅', enterMsg: 'Güneş doğdu (Sabah vakti çıktı).',          preMsg: 'Güneş doğuşuna' },
        { key: 'ogle',   name: 'Öğle',          icon: '☀️', enterMsg: 'Öğle namazı vakti girdi.',                  preMsg: 'Öğle vaktine' },
        { key: 'ikindi', name: 'İkindi',        icon: '🌤️', enterMsg: 'İkindi namazı vakti girdi.',                preMsg: 'İkindi vaktine' },
        { key: 'aksam',  name: 'Akşam',         icon: '🌇', enterMsg: 'Akşam namazı vakti girdi.',                 preMsg: 'Akşam vaktine' },
        { key: 'yatsi',  name: 'Yatsı',         icon: '🌌', enterMsg: 'Yatsı namazı vakti girdi.',                 preMsg: 'Yatsı vaktine' }
    ];

    function defaultSettings() {
        return {
            enabled: false,
            persistentBarEnabled: false,
            onTimeEnabled: true,
            preAlertEnabled: true,
            defaultPreMin: 15,
            prayers: {
                imsak:  { enabled: true, preMin: 15 },
                gunes:  { enabled: true, preMin: 15 },
                ogle:   { enabled: true, preMin: 15 },
                ikindi: { enabled: true, preMin: 15 },
                aksam:  { enabled: true, preMin: 15 },
                yatsi:  { enabled: true, preMin: 15 }
            }
        };
    }

    function loadSettings() {
        const def = defaultSettings();
        try {
            const raw = localStorage.getItem(STORAGE_KEY);
            if (!raw) return def;
            const parsed = JSON.parse(raw);
            if (!parsed || typeof parsed !== 'object') return def;
            const out = {
                enabled: !!parsed.enabled,
                persistentBarEnabled: !!parsed.persistentBarEnabled,
                onTimeEnabled: parsed.onTimeEnabled !== false,
                preAlertEnabled: parsed.preAlertEnabled !== false,
                defaultPreMin: clampMin(parsed.defaultPreMin, 15),
                prayers: {}
            };
            PRAYERS_DEF.forEach(p => {
                const src = parsed.prayers && parsed.prayers[p.key];
                out.prayers[p.key] = {
                    enabled: src ? src.enabled !== false : true,
                    preMin: src ? clampMin(src.preMin, out.defaultPreMin) : out.defaultPreMin
                };
            });
            return out;
        } catch (e) {
            return def;
        }
    }

    function saveSettings(cfg) {
        try { localStorage.setItem(STORAGE_KEY, JSON.stringify(cfg)); } catch (e) {}
    }

    function clampMin(val, fallback) {
        const n = parseInt(val, 10);
        if (Number.isNaN(n)) return fallback;
        return Math.max(0, Math.min(180, n));
    }

    let settings = loadSettings();
    let draft = null;
    let bridge = null;
    let channelsReady = false;
    let lastScheduleSummary = '';
    let rescheduleTimer = null;

    function getLocalNotificationsPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.LocalNotifications) || null;
    }

    function getNativeNotifSettingsPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.NotificationSettings) || null;
    }

    function getWidgetPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.PrayerWidget) || null;
    }

    function isNativeApp() {
        return !!(window.Capacitor && typeof window.Capacitor.isNativePlatform === 'function'
            ? window.Capacitor.isNativePlatform()
            : getLocalNotificationsPlugin());
    }

    function toast(msg) {
        if (bridge && typeof bridge.showToast === 'function') {
            bridge.showToast(msg);
        }
    }

    function updateHeaderIndicators() {
        const anyActive = !!(settings.enabled || settings.persistentBarEnabled);
        const dot = document.getElementById('headerNotifDot');
        if (dot) dot.classList.toggle('hidden', !anyActive);
        const profSub = document.getElementById('profNotifSummaryText');
        if (profSub) {
            if (!settings.enabled && !settings.persistentBarEnabled) {
                profSub.textContent = 'Kapalı • Açmak ve ses seçmek için dokun';
            } else if (!settings.enabled && settings.persistentBarEnabled) {
                profSub.textContent = 'Kalıcı çubuk açık • Vakit uyarıları kapalı';
            } else {
                const activeCount = PRAYERS_DEF.filter(p => settings.prayers[p.key] && settings.prayers[p.key].enabled).length;
                const modes = [];
                if (settings.onTimeEnabled) modes.push('Vakit girişi');
                if (settings.preAlertEnabled) modes.push(`${settings.defaultPreMin} dk önce`);
                if (settings.persistentBarEnabled) modes.push('Kalıcı çubuk');
                profSub.textContent = `Açık (${activeCount} vakit • ${modes.join(' + ') || 'Kanal seçilmedi'})`;
            }
        }
    }

    async function ensureChannels() {
        const LN = getLocalNotificationsPlugin();
        if (!LN || typeof LN.createChannel !== 'function') return false;
        try {
            await LN.createChannel({
                id: CHANNEL_ON_TIME,
                name: 'Namaz Vakti Girişi',
                description: 'Namaz vakti tam girdiğinde gelen bildirimler',
                importance: 4,
                visibility: 1,
                vibration: true,
                lights: true
            });
            await LN.createChannel({
                id: CHANNEL_PRE_ALERT,
                name: 'Vakit Öncesi Hatırlatma',
                description: 'Namaz vaktinden belirlediğiniz dakika önce gelen uyarılar',
                importance: 4,
                visibility: 1,
                vibration: true,
                lights: true
            });
            channelsReady = true;
            return true;
        } catch (e) {
            return false;
        }
    }

    async function ensurePermission() {
        const LN = getLocalNotificationsPlugin();
        if (!LN) return { granted: false, native: false };
        try {
            let status = await LN.checkPermissions();
            if (status && status.display === 'granted') {
                return { granted: true, native: true };
            }
            status = await LN.requestPermissions();
            return { granted: !!(status && status.display === 'granted'), native: true };
        } catch (e) {
            return { granted: false, native: true };
        }
    }

    async function checkExactAlarmIfSupported() {
        const LN = getLocalNotificationsPlugin();
        if (!LN || typeof LN.checkExactNotificationSetting !== 'function') return true;
        try {
            const res = await LN.checkExactNotificationSetting();
            if (res && res.exact_alarm && res.exact_alarm !== 'granted') {
                return false;
            }
        } catch (e) {}
        return true;
    }

    async function openExactAlarmSetting() {
        const LN = getLocalNotificationsPlugin();
        if (LN && typeof LN.changeExactNotificationSetting === 'function') {
            try {
                await LN.changeExactNotificationSetting();
                return;
            } catch (e) {}
        }
        await openSoundSettings('');
    }

    /**
     * Kalıcı bildirim çubuğunu Android yerel tarafında açar veya kapatır
     */
    async function syncPersistentBar(enabled, silent) {
        const WP = getWidgetPlugin();
        if (!isNativeApp()) {
            return { ok: true, preview: true, enabled: !!enabled };
        }

        if (enabled) {
            const perm = await ensurePermission();
            if (!perm.granted) {
                return { ok: false, permDenied: true, enabled: false };
            }
            if (window.WidgetBridge && typeof window.WidgetBridge.syncWidget === 'function') {
                window.WidgetBridge.syncWidget(true);
            }
        }

        if (!WP || typeof WP.setPersistentNotification !== 'function') {
            if (!silent && enabled) {
                toast('⚙️ Kalıcı çubuk için PowerShell kurulum betiğini (mini_widget_ve_kalici_kur.ps1) çalıştırın.');
            }
            return { ok: false, missingPlugin: true, enabled: false };
        }

        try {
            await WP.setPersistentNotification({ enabled: !!enabled });
            return { ok: true, enabled: !!enabled };
        } catch (e) {
            return { ok: false, error: e && e.message ? e.message : 'Bilinmeyen hata', enabled: false };
        }
    }

    /**
     * Kısayol butonu: Android'de ilgili kanalın ses ayarını veya tüm bildirim ayarlarını açar
     */
    async function openSoundSettings(channelId) {
        if (!isNativeApp()) {
            toast('📱 Bu kısayol telefonunuzda (Android) ilgili bildirim kanalının ses seçim ekranını doğrudan açar.');
            return;
        }
        await ensureChannels();
        const NS = getNativeNotifSettingsPlugin();
        if (NS && typeof NS.openNotificationSettings === 'function') {
            try {
                await NS.openNotificationSettings({ channelId: channelId || '' });
                return;
            } catch (e) {
                toast('Bildirim ayarları açılamadı. Telefon Ayarları → Uygulamalar → Namaz Vakitleri → Bildirimler yolunu kullanabilirsiniz.');
                return;
            }
        }
        toast('⚙️ Ses kısayolu için PowerShell kurulum betiğini (bildirim_android_kur.ps1) çalıştırıp Android Studio’dan uygulamayı güncelleyin.');
    }

    function trDateTimeToDate(dateStr, secOfDay) {
        const parts = String(dateStr).split('-').map(Number);
        const y = parts[0] || 2027;
        const m = parts[1] || 1;
        const d = parts[2] || 1;
        // Türkiye saati sabit UTC+3
        const utcMidnightMs = Date.UTC(y, m - 1, d, 0, 0, 0);
        return new Date(utcMidnightMs + (secOfDay - 3 * 3600) * 1000);
    }

    function buildNotificationPlan(cfg) {
        if (!bridge || !cfg.enabled) return [];
        const city = bridge.getActiveCity();
        const calKey = bridge.getActiveCal();
        const calLabel = calKey === 'turkiye' ? 'Türkiye T.' : 'Diyanet';
        const clock = bridge.getCityLocalClock(city);
        const baseDate = clock.localDateObj;
        const nowMs = Date.now();
        const list = [];

        for (let dayOffset = 0; dayOffset < SCHEDULE_DAYS; dayOffset++) {
            const dObj = new Date(baseDate.getFullYear(), baseDate.getMonth(), baseDate.getDate() + dayOffset);
            const dStr = bridge.formatLocalDateStr(dObj);
            const calc = bridge.calculateAllTimesSec(city, dStr);
            const dayTimes = calKey === 'turkiye' ? calc.turkiye : calc.diyanet;
            if (!dayTimes) continue;

            PRAYERS_DEF.forEach((p, pIdx) => {
                const pCfg = cfg.prayers && cfg.prayers[p.key];
                if (!pCfg || !pCfg.enabled) return;
                const vSec = dayTimes[p.key];
                if (vSec === null || vSec === undefined || Number.isNaN(vSec)) return;

                const exactDate = trDateTimeToDate(dStr, vSec);
                const timeText = bridge.formatSec(vSec, false);

                // 1) Vakit girişi bildirimi
                if (cfg.onTimeEnabled && exactDate.getTime() > nowMs + 10000) {
                    list.push({
                        id: 10000 + dayOffset * 100 + pIdx * 10 + 1,
                        title: `${p.icon} ${p.name} Vakti (${timeText})`,
                        body: `${city.name} (${calLabel}) — ${p.enterMsg}`,
                        channelId: CHANNEL_ON_TIME,
                        schedule: { at: exactDate, allowWhileIdle: true },
                        autoCancel: true
                    });
                }

                // 2) Vakit öncesi hatırlatma bildirimi
                const preMin = clampMin(pCfg.preMin, 0);
                if (cfg.preAlertEnabled && preMin > 0) {
                    const preDate = new Date(exactDate.getTime() - preMin * 60000);
                    if (preDate.getTime() > nowMs + 10000) {
                        list.push({
                            id: 10000 + dayOffset * 100 + pIdx * 10 + 2,
                            title: `⏰ ${p.preMsg} ${preMin} dk kaldı`,
                            body: `${city.name} (${calLabel}) • ${p.name}: ${timeText}`,
                            channelId: CHANNEL_PRE_ALERT,
                            schedule: { at: preDate, allowWhileIdle: true },
                            autoCancel: true
                        });
                    }
                }
            });
        }
        return list;
    }

    async function clearAllScheduled() {
        const LN = getLocalNotificationsPlugin();
        if (!LN) return;
        try {
            const pending = await LN.getPending();
            if (pending && Array.isArray(pending.notifications) && pending.notifications.length > 0) {
                await LN.cancel({ notifications: pending.notifications.map(n => ({ id: n.id })) });
            }
        } catch (e) {}
    }

    async function applyAndSchedule(cfg, opts) {
        const options = opts || {};
        settings = cfg;
        saveSettings(settings);
        updateHeaderIndicators();

        const city = bridge ? bridge.getActiveCity() : { name: 'Şehir' };
        const calLabel = bridge && bridge.getActiveCal() === 'turkiye' ? 'Türkiye Takvimi' : 'Diyanet';
        const LN = getLocalNotificationsPlugin();

        if (!cfg.enabled) {
            await clearAllScheduled();
            const pRes = await syncPersistentBar(!!cfg.persistentBarEnabled, options.silent);
            if (cfg.persistentBarEnabled && pRes.permDenied) {
                lastScheduleSummary = '⚠️ Bildirim izni verilmedi. İzin vermek için aşağıdaki "Tüm Bildirim Ayarları" kısayolunu kullanın.';
                if (!options.silent) toast('⚠️ Bildirim izni reddedildi. Uygulama ayarlarından bildirim iznini açın.');
                return { ok: false, count: 0 };
            }
            if (cfg.persistentBarEnabled) {
                lastScheduleSummary = `📌 Kalıcı bildirim çubuğu açık (${city.name} • ${calLabel}). Vakit uyarıları kapalı.`;
                if (!options.silent) toast(`📌 Kalıcı bildirim çubuğu aktif (${city.name}).`);
            } else {
                lastScheduleSummary = 'Bildirimler ve kalıcı çubuk kapalı.';
                if (!options.silent) toast('🔕 Namaz vakti bildirimleri kapatıldı.');
            }
            return { ok: true, count: 0 };
        }

        const plan = buildNotificationPlan(cfg);

        if (!LN) {
            lastScheduleSummary = `Tarayıcı önizlemesi: ${city.name} (${calLabel}) için ${SCHEDULE_DAYS} günlük ${plan.length} bildirim hazır${cfg.persistentBarEnabled ? ' + Kalıcı çubuk açık' : ''}.`;
            if (!options.silent) toast(`✓ Ayarlar kaydedildi (${plan.length} bildirim telefonda aktif olacak).`);
            return { ok: true, count: plan.length, preview: true };
        }

        const perm = await ensurePermission();
        if (!perm.granted) {
            lastScheduleSummary = '⚠️ Bildirim izni verilmedi. İzin vermek için aşağıdaki "Tüm Bildirim Ayarları" kısayolunu kullanın.';
            if (!options.silent) toast('⚠️ Bildirim izni reddedildi. Uygulama ayarlarından bildirim iznini açın.');
            return { ok: false, count: 0 };
        }

        await ensureChannels();
        await clearAllScheduled();
        await syncPersistentBar(!!cfg.persistentBarEnabled, true);

        if (plan.length === 0) {
            lastScheduleSummary = 'Seçili ayarlara göre planlanacak vakit bulunamadı (en az bir vakit ve uyarı türü açın).';
            if (!options.silent) toast('En az bir vakit ve bildirim türü seçmelisiniz.');
            return { ok: true, count: 0 };
        }

        try {
            // Android'de toplu kurulumu güvenli parçalar halinde yap
            const chunkSize = 40;
            for (let i = 0; i < plan.length; i += chunkSize) {
                await LN.schedule({ notifications: plan.slice(i, i + chunkSize) });
            }
            const exactOk = await checkExactAlarmIfSupported();
            const barNote = cfg.persistentBarEnabled ? ' • Kalıcı çubuk açık' : '';
            lastScheduleSummary = exactOk
                ? `✓ ${city.name} (${calLabel}) için önümüzdeki ${SCHEDULE_DAYS} gün (${plan.length} bildirim) kuruldu${barNote}.`
                : `✓ ${plan.length} bildirim kuruldu${barNote}. (Dakik zamanlama için "Tam Zamanlı Alarm" iznini açmanız önerilir.)`;
            if (!options.silent) toast(`🔔 ${city.name} için ${plan.length} vakit bildirimi planlandı${barNote}.`);
            return { ok: true, count: plan.length, exactOk };
        } catch (err) {
            lastScheduleSummary = '⚠️ Bildirimler planlanırken hata oluştu: ' + (err && err.message ? err.message : 'Bilinmeyen hata');
            if (!options.silent) toast('Bildirim planlanırken bir hata oluştu.');
            return { ok: false, count: 0 };
        }
    }

    async function sendTestNotification(channelId) {
        const LN = getLocalNotificationsPlugin();
        if (!LN) {
            toast('🧪 Test bildirimi yalnızca Android telefon uygulamasında gönderilir.');
            return;
        }
        const perm = await ensurePermission();
        if (!perm.granted) {
            toast('⚠️ Önce bildirim izni vermelisiniz.');
            return;
        }
        await ensureChannels();
        const isPre = channelId === CHANNEL_PRE_ALERT;
        const fireAt = new Date(Date.now() + 5000);
        try {
            await LN.schedule({
                notifications: [{
                    id: isPre ? 99002 : 99001,
                    title: isPre ? '⏰ Test: Vakit Öncesi Hatırlatma' : '🕌 Test: Namaz Vakti Girişi',
                    body: isPre
                        ? 'Hatırlatma kanalınız ve seçtiğiniz ses sorunsuz çalışıyor.'
                        : 'Vakit giriş kanalınız ve seçtiğiniz ses sorunsuz çalışıyor.',
                    channelId: isPre ? CHANNEL_PRE_ALERT : CHANNEL_ON_TIME,
                    schedule: { at: fireAt, allowWhileIdle: true },
                    autoCancel: true
                }]
            });
            toast('🧪 Test bildirimi kuruldu — 5 saniye içinde düşecek!');
        } catch (e) {
            toast('Test bildirimi gönderilemedi: ' + (e && e.message ? e.message : ''));
        }
    }

    function rescheduleIfEnabled() {
        if ((!settings.enabled && !settings.persistentBarEnabled) || !bridge) return;
        clearTimeout(rescheduleTimer);
        rescheduleTimer = setTimeout(() => {
            applyAndSchedule(settings, { silent: true });
        }, 650);
    }

    /**
     * =========================================================================
     * BİLDİRİM & SES AYARLARI MODAL ARAYÜZÜ
     * =========================================================================
     */
    function cloneSettings(s) {
        return JSON.parse(JSON.stringify(s));
    }

    function renderModal() {
        const modal = document.getElementById('notifSettingsModal');
        if (!modal || !draft) return;

        const city = bridge ? bridge.getActiveCity() : { name: '—' };
        const calName = bridge && bridge.getActiveCal() === 'turkiye' ? 'Türkiye Takvimi' : 'Diyanet İşleri';
        const quickMins = [5, 10, 15, 20, 30, 45];

        modal.innerHTML = `
            <div class="relative w-full max-w-lg my-auto rounded-3xl border border-cyan-400/40 bg-slate-900 shadow-2xl overflow-y-auto" style="max-height: calc(100vh - 2rem);">
                <!-- Üst Başlık -->
                <div class="flex items-center justify-between gap-2 px-5 py-4 border-b border-slate-800 bg-slate-950/75 rounded-t-3xl">
                    <div>
                        <div class="text-[10.5px] font-bold uppercase tracking-widest text-cyan-300">Vakit Uyarıları, Kalıcı Çubuk &amp; Ses</div>
                        <h2 class="text-base sm:text-lg font-extrabold text-white">🔔 Bildirim ve Ses Ayarları</h2>
                    </div>
                    <button type="button" id="notifCloseBtn" class="px-2.5 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-300 hover:text-white text-xs font-bold transition">✕</button>
                </div>

                <div class="p-4 sm:p-5 space-y-4">
                    <!-- Aktif Şehir & Takvim Bilgisi -->
                    <div class="rounded-xl px-3.5 py-2.5 bg-slate-950/80 border border-slate-800 flex flex-wrap items-center justify-between gap-2 text-xs">
                        <span class="text-slate-300">Aktif Plan: <strong class="text-white">${city.name}</strong> • <strong class="${calName.includes('Türkiye') ? 'text-amber-300' : 'text-cyan-300'}">${calName}</strong></span>
                        <span class="text-[10.5px] text-slate-400">Çevrimdışı aktif</span>
                    </div>

                    <!-- Kalıcı Bildirim Çubuğu (Bağımsız Anahtar) -->
                    <label class="flex items-center justify-between gap-3 p-3.5 rounded-2xl border cursor-pointer transition ${
                        draft.persistentBarEnabled
                            ? 'bg-indigo-500/15 border-indigo-400/50'
                            : 'bg-slate-950/80 border-slate-800'
                    }">
                        <div class="min-w-0">
                            <div class="text-sm font-extrabold text-white">📌 Kalıcı Bildirim Çubuğu</div>
                            <div class="text-[11px] text-slate-300 mt-0.5">${draft.persistentBarEnabled
                                ? 'Açık — Kilit ekranında ve üst panelde sessiz canlı sayaç gösterir'
                                : 'Kapalı — Üst bildirim paneli ve kilit ekranında canlı sayaç için açın'}</div>
                        </div>
                        <input type="checkbox" id="notifPersistentChk" ${draft.persistentBarEnabled ? 'checked' : ''} class="nv-toggle-switch">
                    </label>

                    <!-- Ana Aç/Kapa Anahtarı (Zamanlı Vakit Bildirimleri) -->
                    <label class="flex items-center justify-between gap-3 p-3.5 rounded-2xl border cursor-pointer transition ${
                        draft.enabled
                            ? 'bg-emerald-500/15 border-emerald-400/50'
                            : 'bg-slate-950/80 border-slate-800'
                    }">
                        <div class="min-w-0">
                            <div class="text-sm font-extrabold text-white">Namaz Vakti Bildirimleri</div>
                            <div class="text-[11px] text-slate-300 mt-0.5">${draft.enabled ? 'Açık — Uygulama kapalıyken bile vakti gelince uyarır' : 'Kapalı — Açmak için dokunun'}</div>
                        </div>
                        <input type="checkbox" id="notifMasterChk" ${draft.enabled ? 'checked' : ''} class="nv-toggle-switch">
                    </label>

                    <!-- Kanal 1 & Kanal 2 + Doğrudan Ses Kısayolu Butonları -->
                    <div class="space-y-2.5 ${draft.enabled ? '' : 'opacity-60'}">
                        <div class="text-xs font-extrabold text-cyan-300">🔊 Bildirim Türleri &amp; Telefon Ses Kısayolları</div>

                        <!-- Kanal 1: Tam Vakit Girişi -->
                        <div class="rounded-xl p-3 bg-slate-950/75 border border-slate-800 flex items-center justify-between gap-2">
                            <label class="flex items-center gap-2.5 cursor-pointer min-w-0 flex-1">
                                <input type="checkbox" id="notifOnTimeChk" ${draft.onTimeEnabled ? 'checked' : ''} class="w-4 h-4 accent-cyan-400 shrink-0">
                                <div class="min-w-0">
                                    <div class="text-xs font-extrabold text-white">🕌 Vakit Girdiğinde Bildir</div>
                                    <div class="text-[10.5px] text-slate-400">Kanal: Namaz Vakti Girişi</div>
                                </div>
                            </label>
                            <button type="button" id="notifSoundOnTimeBtn" class="px-2.5 py-1.5 rounded-xl bg-cyan-500/15 hover:bg-cyan-500/25 border border-cyan-400/45 text-[11px] font-bold text-cyan-200 transition shrink-0">
                                🔊 Sesi Seç
                            </button>
                        </div>

                        <!-- Kanal 2: Vakit Öncesi Hatırlatma -->
                        <div class="rounded-xl p-3 bg-slate-950/75 border border-slate-800 space-y-2.5">
                            <div class="flex items-center justify-between gap-2">
                                <label class="flex items-center gap-2.5 cursor-pointer min-w-0 flex-1">
                                    <input type="checkbox" id="notifPreAlertChk" ${draft.preAlertEnabled ? 'checked' : ''} class="w-4 h-4 accent-cyan-400 shrink-0">
                                    <div class="min-w-0">
                                        <div class="text-xs font-extrabold text-white">⏰ Vakit Öncesi Hatırlat</div>
                                        <div class="text-[10.5px] text-slate-400">Kanal: Vakit Öncesi Hatırlatma</div>
                                    </div>
                                </label>
                                <button type="button" id="notifSoundPreBtn" class="px-2.5 py-1.5 rounded-xl bg-amber-500/15 hover:bg-amber-500/25 border border-amber-400/45 text-[11px] font-bold text-amber-200 transition shrink-0">
                                    🔔 Sesi Seç
                                </button>
                            </div>

                            ${draft.preAlertEnabled ? `
                                <div class="pt-2 border-t border-slate-800/90 space-y-1.5">
                                    <div class="text-[11px] text-slate-400">Tüm vakitlere tek tıkla süre uygula:</div>
                                    <div class="flex flex-wrap gap-1.5">
                                        ${quickMins.map(m => `
                                            <button type="button" data-notif-quickmin="${m}" class="px-2.5 py-1 rounded-lg text-[11px] font-mono font-bold border transition ${
                                                draft.defaultPreMin === m
                                                    ? 'bg-amber-500/25 border-amber-400 text-amber-200'
                                                    : 'bg-slate-900 border-slate-700 text-slate-300 hover:border-slate-500'
                                            }">${m} dk</button>
                                        `).join('')}
                                    </div>
                                </div>
                            ` : ''}
                        </div>
                    </div>

                    <!-- Vakit Bazlı Aç/Kapa & Ayrı Dakika Ayarı -->
                    <div class="space-y-2 ${draft.enabled ? '' : 'opacity-60'}">
                        <div class="flex items-center justify-between gap-2">
                            <span class="text-xs font-extrabold text-emerald-300">🕌 Vakit Bazlı Seçim &amp; Dakika Ayarı</span>
                            ${draft.preAlertEnabled ? '<span class="text-[10px] text-slate-400">Kaç dk önce (0 = kapalı)</span>' : ''}
                        </div>
                        <div class="rounded-2xl border border-slate-800 bg-slate-950/75 divide-y divide-slate-800">
                            ${PRAYERS_DEF.map(p => {
                                const pc = draft.prayers[p.key] || { enabled: true, preMin: draft.defaultPreMin };
                                return `
                                    <div class="px-3 py-2.5 flex items-center justify-between gap-2">
                                        <label class="flex items-center gap-2.5 cursor-pointer min-w-0 flex-1">
                                            <input type="checkbox" data-notif-penable="${p.key}" ${pc.enabled ? 'checked' : ''} class="w-4 h-4 accent-cyan-400 shrink-0">
                                            <span class="text-sm">${p.icon}</span>
                                            <span class="text-xs font-bold ${pc.enabled ? 'text-white' : 'text-slate-500'} truncate">${p.name}</span>
                                        </label>
                                        ${draft.preAlertEnabled ? `
                                            <div class="flex items-center gap-1.5 shrink-0">
                                                <input type="number" min="0" max="180" step="1" data-notif-pmin="${p.key}" value="${pc.preMin}" ${pc.enabled ? '' : 'disabled'}
                                                    class="w-16 px-2 py-1 rounded-lg bg-slate-900 border border-slate-700 font-mono text-xs font-bold text-center text-white focus:outline-none focus:border-cyan-400">
                                                <span class="text-[10.5px] text-slate-400">dk</span>
                                            </div>
                                        ` : ''}
                                    </div>
                                `;
                            }).join('')}
                        </div>
                    </div>

                    <!-- Sistem Kısayolu ve Test Butonları -->
                    <div class="rounded-2xl p-3 bg-slate-950/75 border border-slate-800 space-y-2">
                        <div class="text-[11px] font-bold text-slate-300">📱 Sistem Kısayolları &amp; Hızlı Test</div>
                        <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
                            <button type="button" id="notifOpenSystemBtn" class="px-3 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-bold text-slate-100 transition text-center">
                                ⚙️ Tüm Bildirim Ayarları
                            </button>
                            <button type="button" id="notifTestBtn" class="px-3 py-2 rounded-xl bg-indigo-500/20 hover:bg-indigo-500/30 border border-indigo-400/50 text-xs font-bold text-indigo-200 transition text-center">
                                🧪 Test Bildirimi (5 sn)
                            </button>
                        </div>
                        <p class="text-[10.5px] text-slate-400 leading-snug">
                            Yukarıdaki <strong>Sesi Seç</strong> butonlarına dokunarak telefonunuzun kendi bildirim/zil seslerinden veya indirdiğiniz ses dosyalarından bu uygulamaya özel ses atayabilirsiniz.
                        </p>
                    </div>

                    ${lastScheduleSummary ? `
                        <div class="rounded-xl px-3 py-2 bg-cyan-950/35 border border-cyan-500/30 text-[11px] text-cyan-100">
                            ${lastScheduleSummary}
                        </div>
                    ` : ''}

                    <!-- Alt Kaydet Çubuğu -->
                    <div class="flex items-center justify-end gap-2 pt-2 border-t border-slate-800">
                        <button type="button" id="notifCancelBtn" class="px-3.5 py-2.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-bold text-slate-200 transition">Vazgeç</button>
                        <button type="button" id="notifSaveBtn" class="btn-save-primary px-5 py-2.5 rounded-xl text-xs sm:text-sm transition">
                            ✓ Kaydet ve Planla
                        </button>
                    </div>
                </div>
            </div>
        `;

        // Dinleyiciler
        const closeBtn = document.getElementById('notifCloseBtn');
        const cancelBtn = document.getElementById('notifCancelBtn');
        if (closeBtn) closeBtn.addEventListener('click', closeModal);
        if (cancelBtn) cancelBtn.addEventListener('click', closeModal);

        const persistentChk = document.getElementById('notifPersistentChk');
        if (persistentChk) persistentChk.addEventListener('change', () => { draft.persistentBarEnabled = !!persistentChk.checked; renderModal(); });

        const masterChk = document.getElementById('notifMasterChk');
        if (masterChk) masterChk.addEventListener('change', () => { draft.enabled = !!masterChk.checked; renderModal(); });

        const onTimeChk = document.getElementById('notifOnTimeChk');
        if (onTimeChk) onTimeChk.addEventListener('change', () => { draft.onTimeEnabled = !!onTimeChk.checked; renderModal(); });

        const preChk = document.getElementById('notifPreAlertChk');
        if (preChk) preChk.addEventListener('change', () => { draft.preAlertEnabled = !!preChk.checked; renderModal(); });

        modal.querySelectorAll('[data-notif-quickmin]').forEach(btn => {
            btn.addEventListener('click', () => {
                const m = clampMin(btn.getAttribute('data-notif-quickmin'), 15);
                draft.defaultPreMin = m;
                PRAYERS_DEF.forEach(p => {
                    if (!draft.prayers[p.key]) draft.prayers[p.key] = { enabled: true, preMin: m };
                    else draft.prayers[p.key].preMin = m;
                });
                renderModal();
            });
        });

        modal.querySelectorAll('[data-notif-penable]').forEach(chk => {
            chk.addEventListener('change', () => {
                const k = chk.getAttribute('data-notif-penable');
                if (!draft.prayers[k]) draft.prayers[k] = { enabled: true, preMin: draft.defaultPreMin };
                draft.prayers[k].enabled = !!chk.checked;
                renderModal();
            });
        });

        modal.querySelectorAll('[data-notif-pmin]').forEach(inp => {
            inp.addEventListener('change', () => {
                const k = inp.getAttribute('data-notif-pmin');
                if (!draft.prayers[k]) draft.prayers[k] = { enabled: true, preMin: draft.defaultPreMin };
                draft.prayers[k].preMin = clampMin(inp.value, 0);
                inp.value = draft.prayers[k].preMin;
            });
        });

        const soundOnBtn = document.getElementById('notifSoundOnTimeBtn');
        const soundPreBtn = document.getElementById('notifSoundPreBtn');
        const sysBtn = document.getElementById('notifOpenSystemBtn');
        const testBtn = document.getElementById('notifTestBtn');
        if (soundOnBtn) soundOnBtn.addEventListener('click', () => openSoundSettings(CHANNEL_ON_TIME));
        if (soundPreBtn) soundPreBtn.addEventListener('click', () => openSoundSettings(CHANNEL_PRE_ALERT));
        if (sysBtn) sysBtn.addEventListener('click', () => openSoundSettings(''));
        if (testBtn) testBtn.addEventListener('click', () => sendTestNotification(CHANNEL_ON_TIME));

        const saveBtn = document.getElementById('notifSaveBtn');
        if (saveBtn) {
            saveBtn.addEventListener('click', async () => {
                modal.querySelectorAll('[data-notif-pmin]').forEach(inp => {
                    const k = inp.getAttribute('data-notif-pmin');
                    if (draft.prayers[k]) draft.prayers[k].preMin = clampMin(inp.value, 0);
                });
                const res = await applyAndSchedule(cloneSettings(draft), { silent: false });
                if (res && res.ok) {
                    closeModal();
                } else {
                    renderModal();
                }
            });
        }
    }

    function openModal() {
        const modal = document.getElementById('notifSettingsModal');
        if (!modal) return;
        draft = cloneSettings(settings);
        renderModal();
        modal.classList.remove('hidden');
    }

    function closeModal() {
        const modal = document.getElementById('notifSettingsModal');
        if (modal) modal.classList.add('hidden');
    }

    function init(bridgeObj) {
        bridge = bridgeObj;
        updateHeaderIndicators();

        const headerBtn = document.getElementById('headerNotifBtn');
        if (headerBtn) headerBtn.addEventListener('click', openModal);

        const profOpenBtn = document.getElementById('profOpenNotifBtn');
        if (profOpenBtn) {
            profOpenBtn.addEventListener('click', () => {
                if (bridge && typeof bridge.closeProfileModal === 'function') bridge.closeProfileModal();
                openModal();
            });
        }

        const modal = document.getElementById('notifSettingsModal');
        if (modal) {
            modal.addEventListener('click', (e) => {
                if (e.target === e.currentTarget) closeModal();
            });
        }

        // Uygulama açıldığında kanalları oluştur, vakit bildirimlerini ve kalıcı çubuğu tazele
        if (isNativeApp()) {
            ensureChannels().then(() => {
                if (settings.enabled) {
                    rescheduleIfEnabled();
                } else if (settings.persistentBarEnabled) {
                    syncPersistentBar(true, true);
                }
            });
        }
    }

    window.BildirimModule = {
        CHANNEL_ON_TIME,
        CHANNEL_PRE_ALERT,
        init,
        openModal,
        closeModal,
        openSoundSettings,
        openExactAlarmSetting,
        rescheduleIfEnabled,
        syncPersistentBar,
        getSettings: () => cloneSettings(settings)
    };
})();
