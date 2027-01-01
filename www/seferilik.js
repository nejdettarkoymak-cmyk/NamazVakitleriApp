(function () {
    'use strict';

    /**
     * =========================================================================
     * TAM İLMİHÂL (SE'ÂDET-İ EBEDİYYE, 65. MADDE, s. 221–226)
     * SEFERÎLİK DURUM MAKİNESİ, HESAPLAYICI & YOLCULUKTA NAMAZ AHKÂMI MODÜLÜ
     * =========================================================================
     */

    const MEZHEP_CONFIG = {
        hanefi: {
            key: 'hanefi',
            label: 'Hanefî',
            minKm: 104,
            exactKm: '103,68 km (3 merhale / 18 fersah / 54 mil)',
            minDays: 15,
            kasrLabel: 'Vâcib (4 rekâtlı farzlar 2 kılınır)',
            kasrDetail: '4 rekâtlı farzları 2 rekât kılmak vâcibdir. Bilerek 4 kılmak günahtır; sehven 4 kılarsa 2. rekâtta oturduğu takdirde sehiv secdesi gerekir, oturmadıysa farz bozulur.',
            imamRule: 'Vaktinde (edâ) mukîm imama uyarsa imamla birlikte 4 rekât kılar (câizdir). Kazâda mukîm imama uymaz.',
            cemRule: 'Normalde cem yapılmaz. Ancak yolculukta vasıta durmaması gibi zaruret/haraç hâlinde Şâfiî veya Mâlikî mezhebi taklid edilerek öğle-ikindi veya akşam-yatsı birleştirilebilir (mezhebden çıkılmış olmaz).',
            sinTripSeferi: true
        },
        safii: {
            key: 'safii',
            label: 'Şâfiî',
            minKm: 80,
            exactKm: '80,64 km (2 merhale / 4 berîd / 16 fersah / 48 mil)',
            minDays: 4,
            kasrLabel: 'Efdal (2 kılmak daha faziletli)',
            kasrDetail: '4 rekâtlı farzları 2 rekât kılmak efdaldir; 4 rekât kılmak da câizdir.',
            imamRule: 'Mukîm imama hem edâ hem kazâda uymak câizdir (imamla birlikte 4 rekât kılar).',
            cemRule: 'Günah olmayan ≥80 km seferde yolculuk sırasında (yola çıkmadan ve bittikten sonra değil; 4 günden az kalınacak yerde haraç olunca) öğle-ikindi ve akşam-yatsı cem-i takdîm veya cem-i te’hîr yapılabilir.',
            sinTripSeferi: false
        },
        maliki: {
            key: 'maliki',
            label: 'Mâlikî',
            minKm: 80,
            exactKm: '80,64 km (2 merhale / 4 berîd / 16 fersah / 48 mil)',
            minDays: 4,
            kasrLabel: 'Sünnet-i Müekkede',
            kasrDetail: '4 rekâtlı farzları 2 rekât kılmak sünnet-i müekkededir.',
            imamRule: 'Mukîm imama hem edâ hem kazâda uymak mekrûhtur.',
            cemRule: 'Günah olmayan ≥80 km seferde yolculuk sırasında öğle-ikindi ve akşam-yatsı cem edilebilir.',
            sinTripSeferi: false
        },
        hanbeli: {
            key: 'hanbeli',
            label: 'Hanbelî',
            minKm: 80,
            exactKm: '80,64 km (2 merhale / 4 berîd / 16 fersah / 48 mil)',
            minDays: 4,
            kasrLabel: 'Efdal / Sünnet',
            kasrDetail: '4 rekâtlı farzları 2 rekât kılmak efdaldir.',
            imamRule: 'Mukîm imama uyarsa imamla birlikte 4 rekât kılar.',
            cemRule: 'Günah olmayan ≥80 km seferde yolculuk sırasında öğle-ikindi ve akşam-yatsı cem edilebilir.',
            sinTripSeferi: false
        }
    };

    function getMezhepConfig(key) {
        return MEZHEP_CONFIG[key] || MEZHEP_CONFIG.hanefi;
    }

    function estimateRoadKm(airKm) {
        if (!isFinite(airKm) || airKm <= 0) return 0;
        return Math.round(airKm * 1.22);
    }

    function isSamePlace(a, b, helpers) {
        if (!a || !b) return false;
        const norm = helpers && helpers.normalizeTr ? helpers.normalizeTr : (s) => String(s || '').toLowerCase();
        if (norm(a.name || '') === norm(b.name || '')) return true;
        if (helpers && typeof helpers.haversineKm === 'function' && typeof a.lat === 'number' && typeof b.lat === 'number') {
            return helpers.haversineKm(a.lat, a.lon, b.lat, b.lon) <= 15;
        }
        return false;
    }

    /**
     * Ana ekrandaki Seferîlik kutucuğu için hızlı durum değerlendirmesi
     */
    function evaluateQuickHomeStatus(city, profile, helpers) {
        const mezhep = getMezhepConfig(profile && profile.mezhep);
        if (!profile || (!profile.vatanAsli && !profile.vatanIkame)) {
            return {
                configured: false,
                status: 'unset',
                tone: 'slate',
                title: '⚙️ Vatan Ayarla',
                sub: `${mezhep.label} (${mezhep.minKm} km) • Profili aç`
            };
        }
        if (profile.vatanAsli && isSamePlace(city, profile.vatanAsli, helpers)) {
            return {
                configured: true,
                status: 'asli',
                tone: 'emerald',
                title: '🏡 Vatan-ı Aslî',
                sub: `Mukîm • ${mezhep.label} (4 Rekât)`
            };
        }
        if (profile.vatanIkame && isSamePlace(city, profile.vatanIkame, helpers)) {
            return {
                configured: true,
                status: 'ikame',
                tone: 'cyan',
                title: '🏠 Vatan-ı İkâmet',
                sub: `Mukîm (${mezhep.minDays}+ gün) • Hesapla →`
            };
        }

        let minAir = Infinity;
        let nearestRefName = '';
        if (helpers && typeof helpers.haversineKm === 'function' && city && typeof city.lat === 'number') {
            if (profile.vatanAsli && typeof profile.vatanAsli.lat === 'number') {
                const d = helpers.haversineKm(city.lat, city.lon, profile.vatanAsli.lat, profile.vatanAsli.lon);
                if (d < minAir) { minAir = d; nearestRefName = profile.vatanAsli.name; }
            }
            if (profile.vatanIkame && typeof profile.vatanIkame.lat === 'number') {
                const d = helpers.haversineKm(city.lat, city.lon, profile.vatanIkame.lat, profile.vatanIkame.lon);
                if (d < minAir) { minAir = d; nearestRefName = profile.vatanIkame.name; }
            }
        }

        if (!isFinite(minAir)) {
            return {
                configured: true,
                status: 'unset',
                tone: 'slate',
                title: '🧳 Seferîlik Hesapla',
                sub: `${mezhep.label} (${mezhep.minKm} km) • Aç →`
            };
        }

        const estRoad = estimateRoadKm(minAir);
        if (estRoad >= mezhep.minKm) {
            return {
                configured: true,
                status: 'seferi',
                tone: 'amber',
                title: `🧳 Seferî (~${estRoad} km yol)`,
                sub: `${mezhep.label} ≥${mezhep.minKm} km • ${nearestRefName || 'Vatan'} → Kontrol et`
            };
        }
        if (estRoad >= Math.round(mezhep.minKm * 0.82)) {
            return {
                configured: true,
                status: 'borderline',
                tone: 'amber',
                title: `⚠️ Sınırda (~${estRoad} km yol)`,
                sub: `Gerçek yol ≥${mezhep.minKm} km ise seferî • Kontrol et`
            };
        }
        return {
            configured: true,
            status: 'mukim',
            tone: 'indigo',
            title: `📍 Mukîm (~${estRoad} km yol)`,
            sub: `${mezhep.label} (<${mezhep.minKm} km) • Hesaplayıcı →`
        };
    }

    /**
     * Tam İlmihâl (s. 221–226) Üç Vatan Durum Makinesi + Seferîlik Hesap Motoru
     */
    function evaluateWizard(inp) {
        const mz = getMezhepConfig(inp.mezhep);
        const roadKm = Math.max(0, Number(inp.roadKm) || 0);
        const stayDays = Math.max(0, parseInt(inp.stayDays, 10) || 0);
        const reasons = [];
        let ikameNote = '';

        // 1) Gidilen yer Vatan-ı Aslî ise
        if (inp.destType === 'asli') {
            if (inp.originType === 'ikame') {
                ikameNote = 'Vatan-ı Aslî’ye girildiğinde önceki Vatan-ı İkâmet (geçici vatan) hükmü bozulur.';
            }
            if (inp.stayMode === 'transit') {
                // Henüz yolda, Vatan-ı Aslî'ye varmamış
                if (!inp.leftCityBoundary) {
                    reasons.push('Bulunulan şehrin gidilen yol üzerindeki son evleri ve şehre bitişik Finâ sınırı henüz aşılmadığı için seferîlik başlamamıştır.');
                    return buildResult(false, 'Şehir İçinde (Henüz Çıkılmadı)', reasons, ikameNote, mz);
                }
                if (inp.turnedBackEarly) {
                    reasons.push('Sefer mesafesi tamamlanmadan geri dönmeye niyet edildiği anda seferîlik sona erer ve mukîm olunur.');
                    return buildResult(false, 'Vazgeçme — Mukîm', reasons, ikameNote, mz);
                }
                if (inp.sinTrip && !mz.sinTripSeferi) {
                    reasons.push(`${mz.label} mezhebinde günah amaçlı yolculukta seferî olunmaz (yalnız Hanefî mezhebinde seferî olunur).`);
                    return buildResult(false, 'Mukîm (Günah Seferi)', reasons, ikameNote, mz);
                }
                if (roadKm >= mz.minKm && inp.singleIntent) {
                    reasons.push(`Fiilen gidilen yol (${roadKm} km) ${mz.label} sınırı olan ${mz.minKm} km’ye ulaştığı ve tek seferde niyet edildiği için Vatan-ı Aslî sınırına girene kadar yolda seferîsiniz.`);
                    reasons.push('Vatan-ı Aslî sınırlarına (son evler/finâ) girildiği anda, kalış süresi ne olursa olsun anında mukîm olunur.');
                    if (inp.originType === 'ikame') {
                        ikameNote = 'Vatan-ı İkâmet’ten sefer mesafesine (≥' + mz.minKm + ' km) niyetle çıkıldığı için önceki Vatan-ı İkâmet bozulmuştur.';
                    }
                    return buildResult(true, 'Yolculuk Hâli (Vatan-ı Aslî’ye Dönüş)', reasons, ikameNote, mz);
                }
                reasons.push(roadKm < mz.minKm
                    ? `Fiilen gidilen yol (${roadKm} km), ${mz.label} mezhebindeki ${mz.minKm} km sınırından az olduğu için yolda da mukîmsiniz.`
                    : 'Tek seferde sefer mesafesine niyet edilmediği için (parçalı niyetle) seferî olunmaz.');
                return buildResult(false, 'Mukîm (Kısa Mesafe / Niyetsiz)', reasons, ikameNote, mz);
            }

            reasons.push('Vatan-ı Aslî’ye (doğulan, evlenilen veya temelli yerleşilen yere) girildiği anda, 15 gün kalma niyeti olmasa bile anında mukîm olunur.');
            reasons.push('Sefere çıkmak veya geçici vatan edinmek Vatan-ı Aslî’yi bozmaz.');
            return buildResult(false, 'Vatan-ı Aslî (Asıl Vatan)', reasons, ikameNote, mz);
        }

        // 2) Gidilen yer mevcut Vatan-ı İkâmet ise
        if (inp.destType === 'ikame') {
            if (inp.stayMode === 'transit') {
                if (inp.originType === 'asli' && roadKm >= mz.minKm && inp.singleIntent && inp.leftCityBoundary && !inp.turnedBackEarly) {
                    if (inp.sinTrip && !mz.sinTripSeferi) {
                        reasons.push(`${mz.label} mezhebinde günah için çıkılan seferde seferî olunmaz.`);
                        return buildResult(false, 'Mukîm', reasons, ikameNote, mz);
                    }
                    reasons.push(`Vatan-ı Aslî’den ${roadKm} km (≥${mz.minKm} km) uzaklıktaki yere tek seferde niyetle çıkılıp şehir/finâ aşıldığı için yolda seferîsiniz.`);
                    reasons.push(`Not: Vatan-ı Aslî’ye gidildiğinde önceki Vatan-ı İkâmet bozulduğu için, varacağınız yerde tekrar mukîm olabilmek adına giriş-çıkış hariç en az ${mz.minDays} gün kalmaya yeniden niyet etmeniz gerekir.`);
                    return buildResult(true, 'Yolculuk Hâli (İkâmet Yerine Gidiş)', reasons, 'Vatan-ı Aslî’ye dönüşle önceki Vatan-ı İkâmet bozulmuştur; varışta yeniden ikâmet niyeti gerekir.', mz);
                }
                reasons.push(`Mesafe (${roadKm} km < ${mz.minKm} km), şehir sınırının aşılmamış olması veya geri dönüş niyeti sebebiyle mukîm durumdasınız.`);
                return buildResult(false, 'Mukîm', reasons, ikameNote, mz);
            }

            if (inp.originType === 'asli') {
                reasons.push(`Vatan-ı Aslî’ye döndüğünüzde eski Vatan-ı İkâmet bozulur. Bu yüzden geri geldiğinizde giriş-çıkış günleri hariç en az ${mz.minDays} gün devamlı kalmaya yeniden niyet ederseniz mukîm, daha az kalacaksanız seferî olursunuz.`);
                if (roadKm < mz.minKm) {
                    reasons.push(`Ancak aradaki fiilen gidilen yol (${roadKm} km) ${mz.minKm} km’den az olduğu için zaten seferîlik oluşmamıştır.`);
                    return buildResult(false, 'Mukîm (Mesafe < ' + mz.minKm + ' km)', reasons, '', mz);
                }
                if (stayDays >= mz.minDays && !inp.overnightElsewhere && !inp.nonSettlement) {
                    reasons.push(`Yeni kalış niyetiniz (${stayDays} gün ≥ ${mz.minDays} gün) ve tek yerleşim yerinde geceleme şartı sağlandığı için burası yeniden Vatan-ı İkâmet oldu.`);
                    return buildResult(false, 'Vatan-ı İkâmet (Yenilendi)', reasons, '', mz);
                }
                reasons.push(`Yeni kalış niyeti ${mz.minDays} günden az olduğu (veya geceleme/yerleşim şartı oluşmadığı) için burada seferî hükmündesiniz.`);
                return buildResult(true, 'Vatan-ı Süknâ (Seferî)', reasons, 'Önceki Vatan-ı İkâmet bozulmuştu; yeni süreniz ikâmet sınırına ulaşmadığı için seferîsiniz.', mz);
            }

            reasons.push('Mevcut Vatan-ı İkâmet’te bulunuyorsunuz (başka Vatan-ı İkâmet’e, Vatan-ı Aslî’ye veya sefer mesafesine çıkılmadığı sürece bozulmaz).');
            return buildResult(false, 'Vatan-ı İkâmet (Geçici Vatan)', reasons, '', mz);
        }

        // 3) Yeni bir yere gidiliyor (destType === 'new_place')
        // Temelli yerleşme / evlenme durumu
        if (inp.stayMode === 'permanent') {
            reasons.push('Başka yere yerleşmemek (hep kalmak) niyetiyle yerleşilen veya evlenilen yer Vatan-ı Aslî olur.');
            reasons.push('Bâliğ kimse yeni Vatan-ı Aslî edindiğinde, araları sefer mesafesinden az olsa bile önceki Vatan-ı Aslî ve Vatan-ı İkâmetleri bozulur.');
            return buildResult(false, 'Yeni Vatan-ı Aslî', reasons, 'Yeni Vatan-ı Aslî edinildiğinde eski vatanlar bozulur; girildiği anda mukîm olunur.', mz);
        }

        // Önce seferîlik oluşup oluşmadığını kontrol et (eğer zaten seferî yerden çıkmıyorsa)
        const alreadySeferi = inp.originType === 'seferi_yer';
        if (!alreadySeferi) {
            if (inp.sinTrip && !mz.sinTripSeferi) {
                reasons.push(`${mz.label} mezhebinde günah için çıkılan seferde seferî olunmaz (yalnız Hanefî’de seferî sayılır).`);
                return buildResult(false, 'Mukîm (Günah Seferi)', reasons, '', mz);
            }
            if (roadKm < mz.minKm) {
                reasons.push(`Fiilen gidilen karayolu mesafesi (${roadKm} km), ${mz.label} mezhebi sınırı olan ${mz.minKm} km’den (${mz.exactKm}) az olduğu için seferî olunmaz.`);
                reasons.push('Tam İlmihâl kuralı: Bir yere iki yoldan gidiliyorsa (biri kısa, biri uzun), kısa yoldan giden seferî olmaz; uzun yoldan giden her vasıta ile seferî olur.');
                if (inp.originType === 'ikame') {
                    if (inp.stayMode === 'fixed_days' && stayDays >= mz.minDays && !inp.overnightElsewhere && !inp.nonSettlement) {
                        ikameNote = `Mesafe ${mz.minKm} km’den az olsa bile yeni yerde ≥${mz.minDays} gün kalmaya niyetle yeni Vatan-ı İkâmet edinildiği için önceki Vatan-ı İkâmet bozulur.`;
                    } else {
                        ikameNote = `Sefer mesafesinden az (<${mz.minKm} km) uzaklığa gidilip dönüldüğü için önceki Vatan-ı İkâmet bozulmaz.`;
                    }
                }
                return buildResult(false, 'Vatan-ı Süknâ (Mukîm)', reasons, ikameNote, mz);
            }
            if (!inp.singleIntent) {
                reasons.push(`Tek seferde ≥${mz.minKm} km uzağa gitmeye niyet edilmediği için seferî olunmaz. Parçalı niyet (ör. önce 70 km, varınca/yolda +70 km daha) kişiyi seferî yapmaz.`);
                reasons.push('Ancak geri dönüşte tek seferde ≥' + mz.minKm + ' km’ye niyet ederek çıkarsanız dönüş yolculuğunda seferî olursunuz.');
                return buildResult(false, 'Mukîm (Parçalı / Niyetsiz)', reasons, '', mz);
            }
            if (!inp.leftCityBoundary) {
                reasons.push('Sefer niyeti olsa dahi, bulunulan şehrin gidilen yol üzerindeki son evleri ve şehre bitişik Finâ (mezarlık, fabrika, okul, kışla vb.) aşılmadan seferîlik başlamaz.');
                reasons.push('Tarla, bostan ve boş arazileri aşmak şart değildir; son evler ve finâ hizasını geçince başlar.');
                return buildResult(false, 'Şehir Sınırı İçinde (Henüz Başlamadı)', reasons, '', mz);
            }
            if (inp.turnedBackEarly) {
                reasons.push('Sefer mesafesini tamamlamadan geri dönmeye niyet ettiğiniz anda seferîlikten çıkıp mukîm olursunuz.');
                return buildResult(false, 'Geri Dönüş Niyeti — Mukîm', reasons, '', mz);
            }
            if (inp.originType === 'ikame') {
                ikameNote = `Vatan-ı İkâmet’ten ≥${mz.minKm} km sefer niyetiyle çıkıldığı için önceki Vatan-ı İkâmet bozulmuştur.`;
            }
        } else {
            reasons.push('Seferî olduğunuz bir yerden hareket ettiğiniz için, yeni bir vatan edinmedikçe seferîlik hâliniz devam eder.');
        }

        // Artık kişi seferî şartlarını taşıyor → Kalış niyetine göre Vatan-ı İkâmet mi, Vatan-ı Süknâ mı?
        if (inp.stayMode === 'transit') {
            reasons.push(`Fiilen gidilen yol (${roadKm} km ≥ ${mz.minKm} km), tek seferde niyet ve şehir/finâ çıkış şartları sağlandığı için yolculuk boyunca seferîsiniz.`);
            if (inp.sinTrip && mz.sinTripSeferi) {
                reasons.push('Hanefî mezhebinde günah için sefere çıkan da namazda seferî (misafir) hükmündedir.');
            }
            return buildResult(true, 'Yolculuk Hâli (Seferî)', reasons, ikameNote, mz);
        }

        // Tâbi olma durumu (eş, asker, işçi, talebe)
        if (inp.isDependent) {
            reasons.push('Eş, talebe, asker, memur ve işçi gibi başkasının kararına tâbi olanlar kendi niyetleriyle değil, amirin/eşin ikâmet kararını duyduklarında mukîm olurlar; karar bildirilene kadar seferî kalırlar.');
            return buildResult(true, 'Tâbi Olma Hâli (Seferî)', reasons, ikameNote, mz);
        }

        // Kalınan yerin yerleşim yeri olmaması (gemi, çöl, evsiz ada, birden fazla yerleşim toplamı)
        if (inp.nonSettlement) {
            reasons.push('Gemi, çöl, ev bulunmayan ada veya birden fazla yerleşim yerinin toplamı (ör. Mekke + Minâ + Arafât toplam 15 gün) ikâmet yeri sayılmaz; yıllarca kalınsa da mukîm olunmaz.');
            return buildResult(true, 'Yerleşim Dışı / Çoklu Yer (Seferî)', reasons, ikameNote, mz);
        }

        // Belirsiz kalış ("yarın çıkarım", "işim ne zaman biterse")
        if (inp.stayMode === 'uncertain') {
            if (mz.key === 'safii') {
                if (inp.safiiKnowsOver4) {
                    reasons.push('Şâfiî mezhebinde bir yerdeki işinin 4 günden önce bitmeyeceğini bilen kimse, niyet etmese de o yere girince mukîm olur.');
                    return buildResult(false, 'Mukîm (Şâfiî — >4 Gün İş)', reasons, ikameNote, mz);
                }
                const elapsed = Math.max(0, parseInt(inp.safiiUncertainDaysElapsed, 10) || 0);
                if (elapsed >= 18) {
                    reasons.push('Şâfiî mezhebinde kalış süresini bilmeyen kimse 18 gün dolduktan sonra mukîm olur.');
                    return buildResult(false, 'Mukîm (Şâfiî — 18 Gün Doldu)', reasons, ikameNote, mz);
                }
                reasons.push(`Şâfiî mezhebinde kalış süresi belirsizken 18 gün dolana kadar (şu an: ${elapsed}. gün) seferî kalınır.`);
                return buildResult(true, 'Vatan-ı Süknâ (Şâfiî Seferî)', reasons, ikameNote, mz);
            }
            reasons.push('“Yarın çıkarım” veya belirsiz süreyle kalınan yer Vatan-ı Süknâ’dır; burada yıllarca kalınsa bile tek seferde ≥' + mz.minDays + ' gün kalmaya niyet edilmedikçe seferîlik devam eder.');
            return buildResult(true, 'Vatan-ı Süknâ (Belirsiz Süre — Seferî)', reasons, ikameNote, mz);
        }

        // Belirli gün niyeti (stayMode === 'fixed_days')
        if (stayDays < mz.minDays) {
            reasons.push(`Giriş ve çıkış günleri hariç kalış niyetiniz (${stayDays} gün), ${mz.label} mezhebi sınırı olan ${mz.minDays} günden az olduğu için burası Vatan-ı Süknâ sayılır ve seferî kalırsınız.`);
            reasons.push(`Dikkat: Örneğin 10 gün niyet edip sonra 7 gün daha eklemek (parçalı uzatma) mukîm yapmaz; mukîm olmak için o andan itibaren tek seferde ≥${mz.minDays} gün kalmaya niyet gerekir.`);
            return buildResult(true, 'Vatan-ı Süknâ (<' + mz.minDays + ' Gün — Seferî)', reasons, ikameNote, mz);
        }

        // stayDays >= mz.minDays → Geceleme kuralı kontrolü
        if (inp.overnightElsewhere) {
            reasons.push(`Bu ${mz.minDays}+ günlük süre içinde başka bir yerleşim yerinde geceleyip dönmeye niyetiniz olduğu için burası Vatan-ı İkâmet olmaz; seferî kalırsınız.`);
            reasons.push('(Not: Gündüz başka yere gidip gece burada kalmaya niyet ederseniz Vatan-ı İkâmet oluşur.)');
            return buildResult(true, 'Vatan-ı Süknâ (Başka Yerde Geceleme — Seferî)', reasons, ikameNote, mz);
        }

        // Tüm Vatan-ı İkâmet şartları sağlandı!
        reasons.push(`Giriş-çıkış günleri hariç tek yerleşim yerinde devamlı ${stayDays} gün (≥${mz.minDays} gün) geceleyerek kalmaya niyet ettiğiniz için burası Vatan-ı İkâmet (geçici vatan) oldu ve mukîm oldunuz.`);
        if (inp.originType === 'ikame') {
            ikameNote = 'Yeni bir Vatan-ı İkâmet edinildiği için önceki Vatan-ı İkâmet bozulmuştur (araları kısa olsa bile).';
        }
        return buildResult(false, 'Yeni Vatan-ı İkâmet (Mukîm)', reasons, ikameNote, mz);
    }

    function buildResult(isSeferi, vatanLabel, reasons, ikameNote, mz) {
        return {
            isSeferi,
            verdictTitle: isSeferi ? 'SEFERÎSİNİZ — 4 Rekâtlı Farzlar 2 Rekât' : 'MUKÎMSİNİZ — Namazlar Tam (4 Rekât)',
            shortBadge: isSeferi ? '🧳 SEFERÎ (2 REKÂT)' : '🕌 MUKÎM (4 REKÂT)',
            vatanLabel,
            reasons,
            ikameNote,
            mz
        };
    }

    /**
     * =========================================================================
     * ARAYÜZ OLUŞTURMA (Namaz → Yolculukta Namaz Sekmesi)
     * =========================================================================
     */
    const uiState = {
        subView: 'calc', // 'calc' | 'ahkam'
        mezhep: 'hanefi',
        originType: 'asli',
        destType: 'new_place',
        roadKm: 130,
        singleIntent: true,
        leftCityBoundary: true,
        turnedBackEarly: false,
        stayMode: 'fixed_days',
        stayDays: 5,
        overnightElsewhere: false,
        nonSettlement: false,
        isDependent: false,
        safiiKnowsOver4: false,
        safiiUncertainDaysElapsed: 5,
        sinTrip: false,
        helperFromSlug: '',
        helperToSlug: ''
    };

    let bridgeRef = null;
    let mounted = false;

    function syncMezhepFromProfile() {
        if (!bridgeRef) return;
        const p = bridgeRef.getProfile();
        if (p && p.mezhep && MEZHEP_CONFIG[p.mezhep]) {
            uiState.mezhep = p.mezhep;
        }
    }

    function prefillFromCurrentLocation() {
        if (!bridgeRef) return;
        syncMezhepFromProfile();
        const prof = bridgeRef.getProfile();
        const curCity = bridgeRef.getActiveCity();
        if (!prof || !curCity) return;

        const helpers = { haversineKm: bridgeRef.haversineKm, normalizeTr: bridgeRef.normalizeTr };
        if (prof.vatanAsli && isSamePlace(curCity, prof.vatanAsli, helpers)) {
            uiState.originType = 'asli';
            uiState.destType = 'new_place';
        } else if (prof.vatanIkame && isSamePlace(curCity, prof.vatanIkame, helpers)) {
            uiState.originType = 'ikame';
            uiState.destType = 'new_place';
        } else if (prof.vatanAsli || prof.vatanIkame) {
            const ref = prof.vatanIkame || prof.vatanAsli;
            uiState.originType = prof.vatanIkame ? 'ikame' : 'asli';
            uiState.destType = 'new_place';
            if (typeof bridgeRef.haversineKm === 'function' && typeof ref.lat === 'number' && typeof curCity.lat === 'number') {
                const air = bridgeRef.haversineKm(ref.lat, ref.lon, curCity.lat, curCity.lon);
                uiState.roadKm = Math.max(1, estimateRoadKm(air));
            }
        }
    }

    function renderAhkamCards() {
        return `
            <div class="space-y-4">
                <!-- Kaynak Başlık -->
                <div class="rounded-2xl p-4 bg-slate-900/85 border border-amber-500/30 space-y-1.5">
                    <div class="text-[11px] font-extrabold uppercase tracking-wider text-amber-300">📚 Kaynak: Tam İlmihâl Se’âdet-i Ebediyye — 65. Madde (s. 221–226)</div>
                    <h4 class="text-sm sm:text-base font-extrabold text-white">Yolculukta Namaz (Seferîlik) Ahkâmı</h4>
                    <p class="text-xs text-slate-300 leading-relaxed">Aşağıdaki tüm hükümler, mesafe ölçüleri ve üç vatan kuralları doğrudan Tam İlmihâl’in “Yolculukda Nemâz” bahsinden özetlenmiştir.</p>
                </div>

                <!-- 1. Mezhep Parametreleri Tablosu -->
                <div class="glass-panel rounded-2xl p-4 space-y-3 border border-cyan-500/25">
                    <h5 class="text-sm font-extrabold text-cyan-300">1. Mezheplere Göre Mesafe, Gün ve Kasr Hükümleri</h5>
                    <div class="overflow-x-auto rounded-xl border border-slate-800">
                        <table class="w-full text-left text-xs">
                            <thead class="bg-slate-900/95 text-slate-300 text-[11px] uppercase">
                                <tr>
                                    <th class="py-2 px-3">Mezhep</th>
                                    <th class="py-2 px-3">Sefer Mesafesi</th>
                                    <th class="py-2 px-3">Mukîm Olma</th>
                                    <th class="py-2 px-3">Kasr Hükmü</th>
                                    <th class="py-2 px-3">Mukîm İmama Uyma</th>
                                </tr>
                            </thead>
                            <tbody class="divide-y divide-slate-800 text-slate-200">
                                <tr class="bg-emerald-950/15">
                                    <td class="py-2.5 px-3 font-extrabold text-emerald-300">Hanefî</td>
                                    <td class="py-2.5 px-3 font-mono"><strong>104 km</strong><br><span class="text-[10px] text-slate-400">103,68 km • 18 fersah / 54 mil</span></td>
                                    <td class="py-2.5 px-3"><strong>≥15 gün</strong><br><span class="text-[10px] text-slate-400">Giriş-çıkış hariç</span></td>
                                    <td class="py-2.5 px-3"><strong class="text-amber-300">Vâcib</strong><br><span class="text-[10px] text-slate-400">Bilerek 4 kılmak günah</span></td>
                                    <td class="py-2.5 px-3">Edâda câiz (imamla 4 kılar)</td>
                                </tr>
                                <tr>
                                    <td class="py-2.5 px-3 font-extrabold text-sky-300">Şâfiî</td>
                                    <td class="py-2.5 px-3 font-mono"><strong>80 km</strong><br><span class="text-[10px] text-slate-400">80,64 km • 16 fersah / 48 mil</span></td>
                                    <td class="py-2.5 px-3"><strong>≥4 gün</strong><br><span class="text-[10px] text-slate-400">Belirsizde 18 gün</span></td>
                                    <td class="py-2.5 px-3">Efdal</td>
                                    <td class="py-2.5 px-3">Edâ ve kazâda câiz</td>
                                </tr>
                                <tr>
                                    <td class="py-2.5 px-3 font-extrabold text-amber-300">Mâlikî</td>
                                    <td class="py-2.5 px-3 font-mono"><strong>80 km</strong><br><span class="text-[10px] text-slate-400">80,64 km • 4 berîd</span></td>
                                    <td class="py-2.5 px-3"><strong>≥4 gün</strong><br><span class="text-[10px] text-slate-400">Giriş-çıkış hariç</span></td>
                                    <td class="py-2.5 px-3">Sünnet-i Müekkede</td>
                                    <td class="py-2.5 px-3 text-rose-300">Edâ ve kazâda mekrûh</td>
                                </tr>
                                <tr>
                                    <td class="py-2.5 px-3 font-extrabold text-indigo-300">Hanbelî</td>
                                    <td class="py-2.5 px-3 font-mono"><strong>80 km</strong><br><span class="text-[10px] text-slate-400">80,64 km • 2 merhale</span></td>
                                    <td class="py-2.5 px-3"><strong>≥4 gün</strong><br><span class="text-[10px] text-slate-400">20 vakit</span></td>
                                    <td class="py-2.5 px-3">Efdal / Sünnet</td>
                                    <td class="py-2.5 px-3">İmamla 4 kılar</td>
                                </tr>
                            </tbody>
                        </table>
                    </div>
                    <p class="text-[11px] text-slate-400">Not: Sefer mesafesinin tam kilometre olarak ölçülmesi şart değildir; meşhur olan veya zann-ı gâlib ile bilinen mesafe kâfidir. Günah için sefere çıkan yalnız Hanefî mezhebinde seferî sayılır.</p>
                </div>

                <!-- 2. Mesafe, Finâ ve Niyet Kuralları -->
                <div class="grid grid-cols-1 md:grid-cols-2 gap-3.5 text-xs">
                    <div class="glass-panel rounded-2xl p-4 space-y-2 border border-sky-500/25">
                        <h5 class="text-sm font-extrabold text-sky-300">2. Şehir Çıkışı (Finâ), Güzergâh &amp; Niyet</h5>
                        <ul class="space-y-1.5 text-slate-200 leading-relaxed">
                            <li>• <strong>Başlangıç Noktası (Finâ):</strong> Gidilen yol üzerindeki son evlerin hizası ve şehre bitişik <em>Finâ</em> (mezarlık, fabrika, okul, kışla vb.; küçük yerde ≤200 m, büyük şehirde &gt;200 m olabilir) aşıldığında seferîlik başlar. Tarla ve bostanları aşmak gerekmez. (İstanbul’dan Anadolu’ya giderken karşı sahile geçince başlar.)</li>
                            <li>• <strong>Fiilen Gidilen Yol:</strong> Kuş uçuşu değil, fiilen gidilen yol esastır. Bir yere iki yol varsa (biri kısa &lt;104 km, diğeri uzun ≥104 km), kısa yoldan giden seferî <em>olmaz</em>, uzun yoldan giden her vasıtayla seferî <em>olur</em>. Uçakta alttaki kara/deniz yolu esas alınır.</li>
                            <li>• <strong>Tek Seferde Niyet:</strong> Niyetsiz dünyayı dolaşsa seferî olmaz. Parçalı niyet (önce 70 km, varınca/yolda +70 km) seferî yapmaz; tek seferde ≥104 km niyet gerekir.</li>
                            <li>• <strong>Vazgeçme:</strong> Sefer mesafesini tamamlamadan geri dönmeye niyet eden <strong>anında mukîm</strong> olur.</li>
                        </ul>
                    </div>

                    <div class="glass-panel rounded-2xl p-4 space-y-2 border border-emerald-500/25">
                        <h5 class="text-sm font-extrabold text-emerald-300">3. Üç Vatan Sistemi (Hanefî)</h5>
                        <ul class="space-y-1.5 text-slate-200 leading-relaxed">
                            <li>• <strong class="text-emerald-300">Vatan-ı Aslî:</strong> Doğulan, evlenilen veya başka yere yerleşmemek (hep kalmak) niyetiyle yerleşilen yerdir. Okumak/görev için senelerce kalınan yer vatan-ı aslî <em>değildir</em>. Girildiği anda 15 gün niyeti olmadan mukîm olunur. Sefere çıkmak veya geçici vatan edinmek burayı bozmaz; yalnızca başka yere temelli yerleşmek/evlenmek bozar.</li>
                            <li>• <strong class="text-cyan-300">Vatan-ı İkâmet:</strong> Giriş-çıkış hariç ≥15 gün (Şâfiî/Mâlikî ≥4 gün) devamlı geceleyerek kalıp sonra çıkma niyetiyle kalınan yerdir (yurt, görev yeri). Bu sürede başka yerde geceleyip dönmeye niyet varsa oluşmaz. <strong>3 şeyle bozulur:</strong> (1) Başka vatan-ı ikâmete gitmek, (2) Vatan-ı aslîye dönmek, (3) Buradan sefer niyetiyle (≥104 km) çıkmak.</li>
                            <li>• <strong class="text-amber-300">Vatan-ı Süknâ:</strong> &lt;15 gün niyetiyle veya “yarın çıkarım” diye belirsiz kalınan yerdir. Seferî olan burada hep seferî kalır (10+7 gün parçalı uzatma mukîm yapmaz; tek seferde ≥15 gün niyet gerekir).</li>
                        </ul>
                    </div>
                </div>

                <!-- 3. Özel Durumlar, Vasıta & Ruhsatlar -->
                <div class="grid grid-cols-1 md:grid-cols-2 gap-3.5 text-xs">
                    <div class="glass-panel rounded-2xl p-4 space-y-2 border border-amber-500/25">
                        <h5 class="text-sm font-extrabold text-amber-300">4. Vakit Sonu, Vasıtada Namaz &amp; Cem</h5>
                        <ul class="space-y-1.5 text-slate-200 leading-relaxed">
                            <li>• <strong>Vakit Sonu Kuralı:</strong> Bir vaktin namazı henüz kılınmadıysa, vaktin sonundaki hâl geçerlidir. Vaktin sonunda sefere çıkan 2, vatanına giren 4 kılar.</li>
                            <li>• <strong>Vasıtada / Gemide Namaz:</strong> Otobüs, tren veya araba giderken özürsüz oturarak farz kılınmaz; durdurup inerek kıbleye karşı ayakta kılınır. İmkân yoksa zarurette diğer 3 mezhebi taklid ederek mola yerinde <strong>öğle-ikindi</strong> veya <strong>akşam-yatsı</strong> cem (birleştirme) edilebilir. (Yola çıkmadan ve yolculuk bittikten sonra cem edilmez.)</li>
                            <li>• <strong>Sehven 4 Kılma:</strong> Seferî, 4 rekâtlı farzı unutarak 4 kılarsa (2. rekâtta oturduysa) sehiv secdesi yapar; son 2 rekât nafile olur. 2. rekâtta oturmadıysa farzı bâtıl olur.</li>
                        </ul>
                    </div>

                    <div class="glass-panel rounded-2xl p-4 space-y-2 border border-indigo-500/25">
                        <h5 class="text-sm font-extrabold text-indigo-300">5. Özel Hâller &amp; Yolcu Ruhsatları</h5>
                        <ul class="space-y-1.5 text-slate-200 leading-relaxed">
                            <li>• <strong>Tek Yerleşim Yeri Şartı:</strong> Gemi, çöl, evsiz ada veya birden fazla yerleşim yerinin toplamı (ör. Mekke + Minâ + Arafât toplam 15 gün) mukîm yapmaz.</li>
                            <li>• <strong>Tâbi Olanlar:</strong> Eş, talebe, asker, memur ve işçi gibi başkasının emrinde olanlar, amirin/eşin ikâmet niyetini işitinceye kadar seferî kalır.</li>
                            <li>• <strong>Sünnetler:</strong> Yolda veya sıkıntılı zamanda sabah namazının sünneti hariç diğer sünnetler terk edilebilir; rahat iken kılınması iyidir.</li>
                            <li>• <strong>Mest, Oruç &amp; Kurban:</strong> Mest üzerine <strong>3 gün 3 gece (72 saat)</strong> mesh edilebilir. Oruç erteleme ruhsatı vardır (rahat ise tutması daha iyidir). Seferîye kurban kesmek vâcib olmaz.</li>
                        </ul>
                    </div>
                </div>
            </div>
        `;
    }

    function renderCalculatorUI() {
        const prof = bridgeRef ? bridgeRef.getProfile() : {};
        const mz = getMezhepConfig(uiState.mezhep);
        const res = evaluateWizard(uiState);
        const cities = bridgeRef && bridgeRef.getSelectableCities ? bridgeRef.getSelectableCities() : [];

        const asliName = prof && prof.vatanAsli ? prof.vatanAsli.name : 'Ayarlanmadı';
        const ikameName = prof && prof.vatanIkame ? prof.vatanIkame.name : 'Yok';

        const cityOptions = ['<option value="">— Şehir seç (opsiyonel) —</option>']
            .concat(cities.map(c => `<option value="${c.name}">${c.name}</option>`)).join('');

        const verdictBg = res.isSeferi
            ? 'background: linear-gradient(135deg, rgba(245, 158, 11, 0.20) 0%, rgba(15, 23, 42, 0.92) 70%); border-color: rgba(251, 191, 36, 0.65);'
            : 'background: linear-gradient(135deg, rgba(16, 185, 129, 0.20) 0%, rgba(15, 23, 42, 0.92) 70%); border-color: rgba(52, 211, 153, 0.65);';
        const verdictTextColor = res.isSeferi ? 'text-amber-200' : 'text-emerald-200';
        const badgeStyle = res.isSeferi
            ? 'background: rgba(245, 158, 11, 0.25); color: #fde68a; border: 1px solid rgba(251, 191, 36, 0.55);'
            : 'background: rgba(16, 185, 129, 0.25); color: #a7f3d0; border: 1px solid rgba(52, 211, 153, 0.55);';

        const showRoadControls = !(uiState.destType === 'new_place' && uiState.stayMode === 'permanent') && uiState.originType !== 'seferi_yer';
        const showStayControls = uiState.destType === 'new_place' || (uiState.destType === 'ikame' && uiState.originType === 'asli');
        const showFixedDays = showStayControls && uiState.stayMode === 'fixed_days';
        const showSafiiUncertain = showStayControls && uiState.stayMode === 'uncertain' && uiState.mezhep === 'safii';

        return `
            <div class="space-y-4">
                <!-- Profil Özeti & Mezhep Seçici -->
                <div class="glass-panel rounded-2xl p-4 space-y-3 border border-cyan-500/25">
                    <div class="flex flex-wrap items-center justify-between gap-2">
                        <div>
                            <div class="text-[11px] font-extrabold uppercase tracking-wider text-cyan-300">🧳 Seferîlik Durum Hesaplayıcı (Tam İlmihâl)</div>
                            <div class="text-xs text-slate-300 mt-0.5">
                                Vatan-ı Aslî: <strong class="text-emerald-300">${asliName}</strong> •
                                Vatan-ı İkâmet: <strong class="text-cyan-300">${ikameName}</strong>
                            </div>
                        </div>
                        <button type="button" id="sefOpenProfBtn" class="px-3 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-600 text-xs font-bold text-slate-100 transition">
                            ⚙️ Vatan &amp; Profili Düzenle
                        </button>
                    </div>

                    <!-- Mezhep Barı -->
                    <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
                        ${Object.values(MEZHEP_CONFIG).map(m => {
                            const act = uiState.mezhep === m.key;
                            return `
                                <button type="button" data-sef-mezhep="${m.key}" class="px-3 py-2 rounded-xl border text-left transition ${
                                    act
                                        ? 'bg-cyan-500/20 border-cyan-400 text-cyan-100'
                                        : 'bg-slate-950/80 border-slate-800 text-slate-300 hover:border-slate-600'
                                }">
                                    <div class="text-xs font-extrabold">${m.label}</div>
                                    <div class="text-[10px] opacity-80">${m.minKm} km • ${m.minDays} gün</div>
                                </button>
                            `;
                        }).join('')}
                    </div>
                </div>

                <!-- CANLI KARAR KARTI -->
                <div class="rounded-2xl p-4 sm:p-5 border-2 shadow-xl space-y-3" style="${verdictBg}">
                    <div class="flex flex-wrap items-center justify-between gap-2">
                        <span class="px-3 py-1 rounded-full text-xs font-extrabold tracking-wide" style="${badgeStyle}">${res.shortBadge}</span>
                        <span class="text-xs font-bold text-slate-300 bg-slate-950/70 px-2.5 py-1 rounded-lg border border-slate-700">${res.vatanLabel}</span>
                    </div>
                    <h4 class="text-lg sm:text-xl font-extrabold ${verdictTextColor}">${res.verdictTitle}</h4>
                    <ul class="space-y-1.5 text-xs sm:text-sm text-slate-100 leading-relaxed">
                        ${res.reasons.map(r => `<li class="flex items-start gap-2"><span class="text-cyan-300 mt-0.5 shrink-0">•</span><span>${r}</span></li>`).join('')}
                    </ul>
                    ${res.ikameNote ? `
                        <div class="rounded-xl px-3 py-2 bg-amber-950/45 border border-amber-400/40 text-xs text-amber-100">
                            <strong>⚠️ Vatan-ı İkâmet Notu:</strong> ${res.ikameNote}
                        </div>
                    ` : ''}
                    <div class="grid grid-cols-1 sm:grid-cols-2 gap-2 pt-2 border-t border-slate-700/70 text-[11.5px]">
                        <div class="rounded-xl p-2.5 bg-slate-950/65 border border-slate-800 text-slate-200">
                            <strong class="text-amber-300">Kasr (${mz.label}):</strong> ${mz.kasrDetail}
                        </div>
                        <div class="rounded-xl p-2.5 bg-slate-950/65 border border-slate-800 text-slate-200">
                            <strong class="text-cyan-300">Cemaat &amp; Cem:</strong> ${mz.imamRule} ${res.isSeferi ? '<br><span class="text-slate-300 mt-1 block">' + mz.cemRule + '</span>' : ''}
                        </div>
                    </div>
                </div>

                <!-- SİHİRBAZ ADIMLARI -->
                <div class="glass-panel rounded-2xl p-4 sm:p-5 space-y-4 border border-slate-800">
                    <div class="text-sm font-extrabold text-white">Yolculuk Bilgilerini Girin</div>

                    <!-- Adım 1 & 2: Çıkış ve Varış Vatan Türü -->
                    <div class="grid grid-cols-1 md:grid-cols-2 gap-3">
                        <div class="space-y-1.5">
                            <div class="text-xs font-bold text-slate-300">1. Nereden yola çıkıyorsunuz?</div>
                            <div class="grid grid-cols-3 gap-1.5">
                                ${[
                                    ['asli', '🏡 Vatan-ı Aslî'],
                                    ['ikame', '🏠 Vatan-ı İkâmet'],
                                    ['seferi_yer', '🧳 Seferî Yer']
                                ].map(([k, lbl]) => `
                                    <button type="button" data-sef-origin="${k}" class="px-2 py-2 rounded-xl border text-[11px] font-bold transition ${
                                        uiState.originType === k
                                            ? 'bg-emerald-500/20 border-emerald-400 text-emerald-100'
                                            : 'bg-slate-950 border-slate-800 text-slate-400 hover:text-white'
                                    }">${lbl}</button>
                                `).join('')}
                            </div>
                        </div>

                        <div class="space-y-1.5">
                            <div class="text-xs font-bold text-slate-300">2. Gidilen / Bulunulan yer neresi?</div>
                            <div class="grid grid-cols-3 gap-1.5">
                                ${[
                                    ['new_place', '🗺️ Yeni Yer'],
                                    ['asli', '🏡 Vatan-ı Aslî'],
                                    ['ikame', '🏠 Vatan-ı İkâmet']
                                ].map(([k, lbl]) => `
                                    <button type="button" data-sef-dest="${k}" class="px-2 py-2 rounded-xl border text-[11px] font-bold transition ${
                                        uiState.destType === k
                                            ? 'bg-cyan-500/20 border-cyan-400 text-cyan-100'
                                            : 'bg-slate-950 border-slate-800 text-slate-400 hover:text-white'
                                    }">${lbl}</button>
                                `).join('')}
                            </div>
                        </div>
                    </div>

                    <!-- Adım 3: Fiilen Gidilen Yol Mesafesi + Şehir Mesafe Yardımcısı -->
                    ${showRoadControls ? `
                        <div class="rounded-xl p-3.5 bg-slate-950/75 border border-slate-800 space-y-3">
                            <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                                <label for="sefRoadKmInput" class="text-xs font-bold text-amber-300">3. Fiilen Gidilen Yol Mesafesi (km) — Eşik: ${mz.minKm} km</label>
                                <span class="text-[10.5px] text-slate-400">Kuş uçuşu değil, fiilen gidilen güzergâh esastır</span>
                            </div>
                            <div class="flex flex-wrap items-center gap-2">
                                <input type="number" id="sefRoadKmInput" min="0" max="20000" step="1" value="${uiState.roadKm}"
                                    class="w-32 px-3 py-2 rounded-xl bg-slate-900 border border-slate-700 font-mono text-sm font-extrabold text-white focus:outline-none focus:border-cyan-400">
                                <span class="text-xs font-bold text-slate-400">km</span>
                                <div class="flex flex-wrap gap-1.5 ml-auto">
                                    ${[60, 85, 104, 150, 300].map(km => `
                                        <button type="button" data-sef-quickkm="${km}" class="px-2.5 py-1 rounded-lg text-[11px] font-mono font-bold border ${
                                            Number(uiState.roadKm) === km
                                                ? 'bg-amber-500/20 border-amber-400 text-amber-200'
                                                : 'bg-slate-900 border-slate-700 text-slate-300 hover:border-slate-500'
                                        }">${km} km</button>
                                    `).join('')}
                                </div>
                            </div>

                            <!-- İki Şehir Arası Tahmini Karayolu Hesaplayıcı -->
                            <div class="pt-2 border-t border-slate-800/80 grid grid-cols-1 sm:grid-cols-3 gap-2 items-center">
                                <select id="sefHelperFrom" class="px-2.5 py-2 rounded-xl bg-slate-900 border border-slate-700 text-xs text-slate-200">${cityOptions}</select>
                                <select id="sefHelperTo" class="px-2.5 py-2 rounded-xl bg-slate-900 border border-slate-700 text-xs text-slate-200">${cityOptions}</select>
                                <button type="button" id="sefHelperCalcBtn" class="px-3 py-2 rounded-xl bg-cyan-500/15 hover:bg-cyan-500/25 border border-cyan-400/40 text-xs font-bold text-cyan-200 transition">
                                    📏 Tahmini Yol Mesafesini Doldur
                                </button>
                            </div>
                        </div>
                    ` : ''}

                    <!-- Adım 4: Durum / Kalış Şekli -->
                    <div class="space-y-2">
                        <div class="text-xs font-bold text-slate-300">4. Bulunduğunuz / Gidilen yerdeki kalış niyetiniz:</div>
                        <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
                            ${[
                                ['transit', '🚗 Yoldayım (Seyahat)'],
                                ['fixed_days', '📅 Belirli Gün Kalacağım'],
                                ['uncertain', '❓ Süre Belirsiz (“Yarın Çıkarım”)'],
                                ...(uiState.destType === 'new_place' ? [['permanent', '🏡 Temelli Yerleşme / Evlenme']] : [])
                            ].map(([k, lbl]) => `
                                <button type="button" data-sef-staymode="${k}" class="px-2.5 py-2 rounded-xl border text-[11.5px] font-bold transition text-left ${
                                    uiState.stayMode === k
                                        ? 'bg-indigo-500/25 border-indigo-400 text-indigo-100'
                                        : 'bg-slate-950 border-slate-800 text-slate-400 hover:text-white'
                                }">${lbl}</button>
                            `).join('')}
                        </div>

                        ${showFixedDays ? `
                            <div class="rounded-xl p-3 bg-slate-950/75 border border-slate-800 flex flex-wrap items-center gap-3 mt-2">
                                <label for="sefStayDaysInput" class="text-xs font-bold text-slate-200">Giriş ve çıkış günleri <u>hariç</u> kalınacak gün:</label>
                                <input type="number" id="sefStayDaysInput" min="0" max="3650" value="${uiState.stayDays}"
                                    class="w-24 px-3 py-1.5 rounded-xl bg-slate-900 border border-slate-700 font-mono text-sm font-extrabold text-white focus:outline-none focus:border-cyan-400">
                                <span class="text-[11px] text-slate-400">(${mz.label} sınırı: ≥${mz.minDays} gün)</span>
                            </div>
                        ` : ''}

                        ${showSafiiUncertain ? `
                            <div class="rounded-xl p-3 bg-slate-950/75 border border-sky-500/30 space-y-2 mt-2 text-xs text-slate-200">
                                <label class="flex items-center gap-2 cursor-pointer">
                                    <input type="checkbox" id="sefSafiiKnowsOver4" ${uiState.safiiKnowsOver4 ? 'checked' : ''} class="w-4 h-4 accent-cyan-400">
                                    <span>İşimin 4 günden önce bitmeyeceğini kesin biliyorum (Şâfiî’de niyetsiz de mukîm olunur)</span>
                                </label>
                                <div class="flex items-center gap-2">
                                    <label for="sefSafiiDays">Şu ana kadar geçen gün:</label>
                                    <input type="number" id="sefSafiiDays" min="0" max="365" value="${uiState.safiiUncertainDaysElapsed}"
                                        class="w-20 px-2.5 py-1 rounded-lg bg-slate-900 border border-slate-700 font-mono font-bold text-white">
                                    <span class="text-[11px] text-slate-400">(18 gün dolunca mukîm olunur)</span>
                                </div>
                            </div>
                        ` : ''}
                    </div>

                    <!-- Adım 5: Fıkhî Şart Kontrolleri -->
                    <div class="rounded-xl p-3.5 bg-slate-950/75 border border-slate-800 space-y-2.5">
                        <div class="text-xs font-bold text-slate-300">5. Fıkhî Şart ve Özel Durum Kontrolleri:</div>
                        <div class="grid grid-cols-1 sm:grid-cols-2 gap-2 text-xs text-slate-200">
                            ${showRoadControls ? `
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefSingleIntent" ${uiState.singleIntent ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Tek seferde ≥${mz.minKm} km’ye niyet ettim</strong> <span class="block text-[10.5px] text-slate-400">Parçalı niyet (70+70 km) seferî yapmaz</span></span>
                                </label>
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefLeftBoundary" ${uiState.leftCityBoundary ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Şehir son evleri &amp; Finâ sınırı aşıldı</strong> <span class="block text-[10.5px] text-slate-400">Mezarlık, fabrika, okul vb. bitişik sınır</span></span>
                                </label>
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefTurnedBack" ${uiState.turnedBackEarly ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Mesafe dolmadan geri dönmeye niyet ettim</strong> <span class="block text-[10.5px] text-slate-400">Anında mukîm olunur</span></span>
                                </label>
                            ` : ''}
                            ${showFixedDays ? `
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefOvernightElsewhere" ${uiState.overnightElsewhere ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Bu süre içinde başka yerde geceleyip döneceğim</strong> <span class="block text-[10.5px] text-slate-400">Varsa Vatan-ı İkâmet oluşmaz</span></span>
                                </label>
                            ` : ''}
                            ${showStayControls && uiState.stayMode !== 'transit' && uiState.stayMode !== 'permanent' ? `
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefNonSettlement" ${uiState.nonSettlement ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Gemi, çöl, evsiz ada veya birden fazla yerleşim toplamı</strong> <span class="block text-[10.5px] text-slate-400">Tek yerleşim yeri değilse mukîm olunmaz</span></span>
                                </label>
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefIsDependent" ${uiState.isDependent ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Başkasının kararına tâbiyim (eş/asker/işçi/talebe)</strong> <span class="block text-[10.5px] text-slate-400">İkâmet kararı duyulana kadar seferî kalınır</span></span>
                                </label>
                            ` : ''}
                            ${showRoadControls && uiState.mezhep !== 'hanefi' ? `
                                <label class="flex items-start gap-2 cursor-pointer p-2 rounded-lg bg-slate-900/70 border border-slate-800">
                                    <input type="checkbox" id="sefSinTrip" ${uiState.sinTrip ? 'checked' : ''} class="mt-0.5 w-4 h-4 accent-cyan-400">
                                    <span><strong>Günah amaçlı yolculuk</strong> <span class="block text-[10.5px] text-slate-400">${mz.label} mezhebinde seferî olunmaz</span></span>
                                </label>
                            ` : ''}
                        </div>
                    </div>
                </div>
            </div>
        `;
    }

    function renderPanel() {
        const container = document.getElementById('namaz-panel-seferilik');
        if (!container) return;

        const isCalc = uiState.subView === 'calc';
        container.innerHTML = `
            <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="inline-flex items-center bg-slate-950/90 p-1 rounded-xl border border-slate-700">
                    <button type="button" id="sefSubCalcBtn" class="px-3.5 py-1.5 rounded-lg text-xs transition ${
                        isCalc ? 'font-extrabold bg-cyan-500/25 text-cyan-200' : 'font-semibold text-slate-400 hover:text-white'
                    }">🧮 Seferîlik Hesaplayıcı</button>
                    <button type="button" id="sefSubAhkamBtn" class="px-3.5 py-1.5 rounded-lg text-xs transition ${
                        !isCalc ? 'font-extrabold bg-amber-500/25 text-amber-200' : 'font-semibold text-slate-400 hover:text-white'
                    }">📚 Tam İlmihâl Ahkâmı (s. 221–226)</button>
                </div>
                <span class="text-[11px] text-slate-400">65. Madde • Yolculukda Nemâz</span>
            </div>
            ${isCalc ? renderCalculatorUI() : renderAhkamCards()}
        `;

        // Dinleyiciler
        const calcBtn = document.getElementById('sefSubCalcBtn');
        const ahkamBtn = document.getElementById('sefSubAhkamBtn');
        if (calcBtn) calcBtn.addEventListener('click', () => { uiState.subView = 'calc'; renderPanel(); });
        if (ahkamBtn) ahkamBtn.addEventListener('click', () => { uiState.subView = 'ahkam'; renderPanel(); });

        if (!isCalc) return;

        const profBtn = document.getElementById('sefOpenProfBtn');
        if (profBtn && bridgeRef && bridgeRef.openProfileModal) {
            profBtn.addEventListener('click', () => bridgeRef.openProfileModal());
        }

        container.querySelectorAll('[data-sef-mezhep]').forEach(btn => {
            btn.addEventListener('click', () => {
                uiState.mezhep = btn.getAttribute('data-sef-mezhep');
                renderPanel();
            });
        });
        container.querySelectorAll('[data-sef-origin]').forEach(btn => {
            btn.addEventListener('click', () => {
                uiState.originType = btn.getAttribute('data-sef-origin');
                renderPanel();
            });
        });
        container.querySelectorAll('[data-sef-dest]').forEach(btn => {
            btn.addEventListener('click', () => {
                uiState.destType = btn.getAttribute('data-sef-dest');
                if (uiState.destType !== 'new_place' && uiState.stayMode === 'permanent') {
                    uiState.stayMode = 'fixed_days';
                }
                renderPanel();
            });
        });
        container.querySelectorAll('[data-sef-staymode]').forEach(btn => {
            btn.addEventListener('click', () => {
                uiState.stayMode = btn.getAttribute('data-sef-staymode');
                renderPanel();
            });
        });
        container.querySelectorAll('[data-sef-quickkm]').forEach(btn => {
            btn.addEventListener('click', () => {
                uiState.roadKm = Number(btn.getAttribute('data-sef-quickkm')) || 0;
                renderPanel();
            });
        });

        const kmInput = document.getElementById('sefRoadKmInput');
        if (kmInput) {
            kmInput.addEventListener('change', () => {
                uiState.roadKm = Math.max(0, Number(kmInput.value) || 0);
                renderPanel();
            });
        }
        const daysInput = document.getElementById('sefStayDaysInput');
        if (daysInput) {
            daysInput.addEventListener('change', () => {
                uiState.stayDays = Math.max(0, parseInt(daysInput.value, 10) || 0);
                renderPanel();
            });
        }

        // Şehir mesafe yardımcısı
        const fromSel = document.getElementById('sefHelperFrom');
        const toSel = document.getElementById('sefHelperTo');
        const calcDistBtn = document.getElementById('sefHelperCalcBtn');
        if (fromSel && uiState.helperFromSlug) fromSel.value = uiState.helperFromSlug;
        if (toSel && uiState.helperToSlug) toSel.value = uiState.helperToSlug;
        if (calcDistBtn && fromSel && toSel && bridgeRef) {
            calcDistBtn.addEventListener('click', () => {
                const cities = bridgeRef.getSelectableCities ? bridgeRef.getSelectableCities() : [];
                const c1 = cities.find(c => c.name === fromSel.value);
                const c2 = cities.find(c => c.name === toSel.value);
                uiState.helperFromSlug = fromSel.value;
                uiState.helperToSlug = toSel.value;
                if (!c1 || !c2) {
                    if (bridgeRef.showToast) bridgeRef.showToast('Lütfen başlangıç ve varış şehri seçin.');
                    return;
                }
                const air = bridgeRef.haversineKm(c1.lat, c1.lon, c2.lat, c2.lon);
                const road = estimateRoadKm(air);
                uiState.roadKm = road;
                renderPanel();
                if (bridgeRef.showToast) {
                    bridgeRef.showToast(`📏 ${c1.name} → ${c2.name}: Kuş uçuşu ${Math.round(air)} km, tahmini karayolu ~${road} km`);
                }
            });
        }

        // Checkbox dinleyicileri
        const bindChk = (id, key) => {
            const el = document.getElementById(id);
            if (el) el.addEventListener('change', () => { uiState[key] = !!el.checked; renderPanel(); });
        };
        bindChk('sefSingleIntent', 'singleIntent');
        bindChk('sefLeftBoundary', 'leftCityBoundary');
        bindChk('sefTurnedBack', 'turnedBackEarly');
        bindChk('sefOvernightElsewhere', 'overnightElsewhere');
        bindChk('sefNonSettlement', 'nonSettlement');
        bindChk('sefIsDependent', 'isDependent');
        bindChk('sefSafiiKnowsOver4', 'safiiKnowsOver4');
        bindChk('sefSinTrip', 'sinTrip');

        const safDays = document.getElementById('sefSafiiDays');
        if (safDays) {
            safDays.addEventListener('change', () => {
                uiState.safiiUncertainDaysElapsed = Math.max(0, parseInt(safDays.value, 10) || 0);
                renderPanel();
            });
        }
    }

    function init(bridge) {
        bridgeRef = bridge;
        mounted = true;
        prefillFromCurrentLocation();
        renderPanel();
    }

    function refresh() {
        if (!mounted) return;
        syncMezhepFromProfile();
        renderPanel();
    }

    window.SeferilikModule = {
        MEZHEP_CONFIG,
        getMezhepConfig,
        estimateRoadKm,
        evaluateQuickHomeStatus,
        evaluateWizard,
        init,
        refresh,
        prefillAndRender: function () {
            prefillFromCurrentLocation();
            renderPanel();
        }
    };
})();
