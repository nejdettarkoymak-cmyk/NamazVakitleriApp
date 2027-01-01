(function () {
    'use strict';

    /**
     * =========================================================================
     * NAMAZ VAKİTLERİ — ANDROID ANA EKRAN WİDGET VERİ KÖPRÜSÜ
     * Önümüzdeki 14 günün vakitlerini Android widget deposuna (SharedPreferences)
     * aktarır; uygulama kapalıyken ve internetsizken widget canlı çalışır.
     * =========================================================================
     */

    const SYNC_DAYS = 14;
    let bridge = null;
    let syncTimer = null;

    function getWidgetPlugin() {
        return (window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.PrayerWidget) || null;
    }

    function isNativeApp() {
        return !!(window.Capacitor && typeof window.Capacitor.isNativePlatform === 'function'
            ? window.Capacitor.isNativePlatform()
            : getWidgetPlugin());
    }

    function buildWidgetPayload() {
        if (!bridge) return null;
        const city = bridge.getActiveCity();
        const calKey = bridge.getActiveCal();
        const calLabel = calKey === 'turkiye' ? 'Türkiye T.' : 'Diyanet';
        const clock = bridge.getCityLocalClock(city);
        const baseDate = clock.localDateObj;

        const days = {};
        let officialCount = 0;

        for (let offset = 0; offset < SYNC_DAYS; offset++) {
            const dObj = new Date(baseDate.getFullYear(), baseDate.getMonth(), baseDate.getDate() + offset);
            const dStr = bridge.formatLocalDateStr(dObj);
            const calc = bridge.calculateAllTimesSec(city, dStr);
            const calTimes = calKey === 'turkiye' ? calc.turkiye : calc.diyanet;
            const src = calKey === 'turkiye' ? calc.ttSource : calc.diyanetSource;
            if (!calTimes || calTimes.imsak === null || calTimes.ogle === null) continue;
            if (src === 'static' || src === 'official') officialCount++;

            days[dStr] = {
                imsak:  bridge.formatSec(calTimes.imsak, false),
                gunes:  bridge.formatSec(calTimes.gunes, false),
                ogle:   bridge.formatSec(calTimes.ogle, false),
                ikindi: bridge.formatSec(calTimes.ikindi, false),
                aksam:  bridge.formatSec(calTimes.aksam, false),
                yatsi:  bridge.formatSec(calTimes.yatsi, false)
            };
        }

        if (Object.keys(days).length === 0) return null;

        return {
            city: city.name || 'Konum',
            calendar: calLabel,
            calKey: calKey,
            officialCount: officialCount,
            updatedAt: Date.now(),
            days: days
        };
    }

    async function pushToNativeWidget(showFeedback) {
        const payload = buildWidgetPayload();
        if (!payload) {
            if (showFeedback && bridge && bridge.showToast) {
                bridge.showToast('⚠️ Widget için vakit verisi henüz hazır değil.');
            }
            return false;
        }

        const WP = getWidgetPlugin();
        if (!WP || typeof WP.updateWidgetData !== 'function') {
            if (showFeedback && bridge && bridge.showToast) {
                bridge.showToast(isNativeApp()
                    ? '⚙️ Widget eklentisi henüz kurulmamış (widget_android_kur.ps1 çalıştırın).'
                    : `📱 Widget verisi hazır (${payload.city} • ${payload.calendar} • 14 gün).`);
            }
            return false;
        }

        try {
            await WP.updateWidgetData({ payload: JSON.stringify(payload) });
            const sub = document.getElementById('profWidgetSummaryText');
            if (sub) {
                sub.textContent = `Güncel • ${payload.city} (${payload.calendar}) • 14 gün aktarıldı`;
            }
            if (showFeedback && bridge && bridge.showToast) {
                bridge.showToast(`📱 Ana ekran widget’ı güncellendi (${payload.city} • ${payload.calendar}).`);
            }
            return true;
        } catch (err) {
            if (showFeedback && bridge && bridge.showToast) {
                bridge.showToast('Widget güncellenemedi: ' + (err && err.message ? err.message : ''));
            }
            return false;
        }
    }

    function syncWidget(immediate) {
        if (!bridge) return;
        clearTimeout(syncTimer);
        if (immediate) {
            pushToNativeWidget(false);
            return;
        }
        syncTimer = setTimeout(() => {
            pushToNativeWidget(false);
        }, 450);
    }

    function init(bridgeObj) {
        bridge = bridgeObj;
        const btn = document.getElementById('profRefreshWidgetBtn');
        if (btn) {
            btn.addEventListener('click', () => pushToNativeWidget(true));
        }
        syncWidget(false);
    }

    window.WidgetBridge = {
        init,
        syncWidget,
        pushNow: () => pushToNativeWidget(true)
    };
})();
