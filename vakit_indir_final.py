#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Namaz Vakitleri Tek Betik Veri İndirici (81 İl + Tüm İlçeler)
-------------------------------------------------------------
Diyanet (ezanvakti.emushaf.net) + Türkiye Takvimi (turktakvim.com)
- Harici kütüphane (pip install) gerektirmez.
- Çıktıyı bu dosyanın yanındaki `data/` klasörüne yazar:
    data/index.json
    data/sehirler/<slug>.json
- Akıllı güncellik kontrolü:
    * Güncel inmiş şehirleri atlar; yarım kalırsa kaldığı yerden devam eder.
    * Yıl dönümünde (2027) TT'nin yeni yıl verisinin eksikliğini otomatik algılar.
    * Diyanet'in 32 günlük penceresi daraldığında yalnız Diyanet'i yeniler.
- Gelişmiş ve Güvenli TT Eşleştirme:
    * Sayı-yazı dönüşümü (19 Mayıs <-> Ondokuz Mayıs), noktalı kısaltmalar
      (M.ereğlisi <-> Marmaraereğlisi) ve parantez/taksim biçimlerini
      ("Avcılar / İstanbul", "Yenice (Karabük)", "İstanbul (Asya)" vb.) çözer.
    * Aynı adlı çok sayıda köy/belde olan ilçelerde (Yenice, Yeşilyurt,
      Köprübaşı, İhsaniye, Han, İncesu, Ahmetli, Fındıklı, Çandır vb.)
      başka il kayıtlarını eleyerek doğru il kaydına kadar tarar.
    * Her TT kaydını sunucunun `cityStateTR` (il) bilgisiyle doğrular.
- GitHub Actions otomasyonu için komut satırı desteği:
    python vakit_indir_final.py --otomatik
"""

import datetime
import glob
import json
import os
import re
import ssl
import sys
import time
import traceback
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

# Windows konsolunda Türkçe karakter hatalarını önle
try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

# ==================== AYARLAR ====================
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
CIKTI_KLASORU = os.path.join(BASE_DIR, "www", "data")
SEHIR_KLASORU = os.path.join(CIKTI_KLASORU, "sehirler")
ILCE_CACHE_PATH = os.path.join(BASE_DIR, "_diyanet_ilce_cache.json")

ISTEK_ARASI_BEKLEME = 0.45
ILCE_LISTE_BEKLEME = 0.65
ZAMAN_ASIMI = 25
TEKRAR_DENEME = 5
ILCE_CACHE_GUN = 30
DIYANET_TAZELIK_ESIK_GUN = 15  # Bugünden en az 15 gün ileriye veri varsa Diyanet güncel sayılır
MAX_TT_DOGRULAMA_ADAY = 40     # Aynı adlı çok kayıtlı ilçeler (Yenice, Yeşilyurt vb.) için geniş havuz

# Yalnızca 81 il modu (Seçenek 3) kullanılırsa ek olarak indirilecek ilçeler:
EKSTRA_ILCELER = [
    ("BURSA", "KARACABEY"),
    ("MANISA", "SALIHLI"),
    ("ESKISEHIR", "BEYLIKOVA"),
    ("ESKISEHIR", "ALPU"),
]

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    ),
    "Accept": "application/json, text/xml, application/xml, text/html;q=0.9, */*;q=0.8",
    "Accept-Language": "tr-TR,tr;q=0.9",
}

SSL_CTX = ssl.create_default_context()

# ==================== DOĞRULANMIŞ EŞLEŞTİRME TABLOLARI ====================
# Daha önce cityinfo ile birebir doğrulanmış il merkezi TT ID'leri
VERIFIED_PROVINCE_TT_IDS = {
    "hatay": "16710",    # Antakya (Hatay)
    "kocaeli": "62353",  # İzmit (Kocaeli)
}

# İl ve ilçe yazım farklılıkları / kısaltmalar / eski adlar (öncelik sırasıyla!)
SPELLING_ALIASES = {
    # İl merkezleri
    "afyonkarahisar": ["afyon"],
    "mersin": ["icel"],
    "kahramanmaras": ["maras"],
    "sanliurfa": ["urfa"],
    "kocaeli": ["izmit"],
    "sakarya": ["adapazari"],
    "hatay": ["antakya"],
    "gaziantep": ["antep"],
    # Sayı / kısaltma / eski ad kullanan ilçeler
    "19mayis": ["ondokuzmayis", "ballica"],
    "ondokuzmayis": ["19mayis", "ballica"],
    "mereglisi": ["marmaraereglisi", "marmaraeregli", "eregli"],
    "marmaraereglisi": ["mereglisi", "marmaraeregli", "eregli"],
    "egirdir": ["egridir"],
    "egridir": ["egirdir"],
    "dogubayazit": ["dogubeyazit"],
    "dogubeyazit": ["dogubayazit"],
    "kahramankazan": ["kazan"],
    "kazan": ["kahramankazan"],
    "sarkikaraagac": ["karaagac"],
    "mustafakemalpasa": ["mkemalpasa", "kirmasti"],
    "mkemalpasa": ["mustafakemalpasa"],
    "kucukcekmece": ["kcekmece"],
    "kcekmece": ["kucukcekmece"],
    "buyukcekmece": ["bcekmece"],
    "bcekmece": ["buyukcekmece"],
    "kiziloren": ["kizilviran"],
    "sultanhani": ["sultanhan"],
    "aydin": ["efeler"],
    "mugla": ["mentese"],
    "tekirdag": ["suleymanpasa"],
    "trabzon": ["ortahisar"],
    "ordu": ["altinordu"],
    "mardin": ["artuklu"],
    "yenice": ["yenice"],
    "koprubasi": ["koprubasi"],
}

# Eski il bağlılıkları (1989-1999 arasında il olan yerler TT'de eski il altında olabilir)
PROVINCE_COMPAT_MAP = {
    "afyonkarahisar": {"afyonkarahisar", "afyon"},
    "mersin": {"mersin", "icel"},
    "kahramanmaras": {"kahramanmaras", "maras"},
    "sanliurfa": {"sanliurfa", "urfa"},
    "hatay": {"hatay", "antakya"},
    "kocaeli": {"kocaeli", "izmit"},
    "sakarya": {"sakarya", "adapazari"},
    "gaziantep": {"gaziantep", "antep"},
    "duzce": {"duzce", "bolu"},
    "osmaniye": {"osmaniye", "adana"},
    "karabuk": {"karabuk", "zonguldak", "cankiri"},
    "kilis": {"kilis", "gaziantep"},
    "yalova": {"yalova", "istanbul", "bursa", "kocaeli"},
    "bartin": {"bartin", "zonguldak"},
    "ardahan": {"ardahan", "kars"},
    "igdir": {"igdir", "kars"},
    "bayburt": {"bayburt", "gumushane"},
    "karaman": {"karaman", "konya"},
    "aksaray": {"aksaray", "nigde"},
    "kirikkale": {"kirikkale", "ankara"},
    "batman": {"batman", "siirt", "mardin"},
    "sirnak": {"sirnak", "siirt", "mardin", "hakkari"},
}

# 81 ilin temiz anahtar kümesi (inline il etiketi tespiti için)
KNOWN_PROVINCE_KEYS = {
    "adana", "adiyaman", "afyonkarahisar", "afyon", "agri", "aksaray", "amasya",
    "ankara", "antalya", "ardahan", "artvin", "aydin", "balikesir", "bartin",
    "batman", "bayburt", "bilecik", "bingol", "bitlis", "bolu", "burdur", "bursa",
    "canakkale", "cankiri", "corum", "denizli", "diyarbakir", "duzce", "edirne",
    "elazig", "erzincan", "erzurum", "eskisehir", "gaziantep", "antep", "giresun",
    "gumushane", "hakkari", "hatay", "antakya", "igdir", "isparta", "istanbul",
    "izmir", "kahramanmaras", "maras", "karabuk", "karaman", "kars", "kastamonu",
    "kayseri", "kirikkale", "kirklareli", "kirsehir", "kilis", "kocaeli", "izmit",
    "konya", "kutahya", "malatya", "manisa", "mardin", "mersin", "icel", "mugla",
    "mus", "nevsehir", "nigde", "ordu", "osmaniye", "rize", "sakarya", "adapazari",
    "samsun", "siirt", "sinop", "sivas", "sanliurfa", "urfa", "sirnak", "tekirdag",
    "tokat", "trabzon", "tunceli", "usak", "van", "yalova", "yozgat", "zonguldak",
}

# Köy, havaalanı, baraj gibi merkez olmayan kayıtları ayırt etmek için anahtar kelimeler
NON_CENTER_KEYWORDS = (
    "koyu", "koy", "havaalani", "havalimani", "airport", "baraji",
    "istasyonu", "istasyon", "osb", "organize", "universite",
    "kampus", "limani", "iskelesi", "korfezi", "yaylasi", "mevkii",
    "termik", "santrali", "kalesi", "kaplicasi", "ciftligi",
)

# ==================== NORMALİZASYON & YARDIMCILAR ====================
TR_MAP = str.maketrans({
    "İ": "i", "I": "i", "ı": "i",
    "Ş": "s", "ş": "s",
    "Ğ": "g", "ğ": "g",
    "Ü": "u", "ü": "u",
    "Ö": "o", "ö": "o",
    "Ç": "c", "ç": "c",
    "Â": "a", "â": "a",
    "Î": "i", "î": "i",
    "Û": "u", "û": "u",
})

TR_ONES = ["", "bir", "iki", "uc", "dort", "bes", "alti", "yedi", "sekiz", "dokuz"]
TR_TENS = ["", "on", "yirmi", "otuz", "kirk", "elli", "altmis", "yetmis", "seksen", "doksan"]


def int_to_tr_word(n: int) -> str:
    if n <= 0 or n >= 100:
        return str(n)
    return TR_TENS[n // 10] + TR_ONES[n % 10]


def numbers_to_tr_words(text: str) -> str:
    """Metindeki 1-99 arası sayıları Türkçe yazıya çevirir (ör. '19 Mayıs' -> 'ondokuz Mayıs')."""
    def repl(m):
        val = int(m.group(0))
        return int_to_tr_word(val) if 1 <= val <= 99 else m.group(0)
    return re.sub(r"\b\d{1,2}\b", repl, str(text or ""))


def norm_tr(text: str) -> str:
    if not text:
        return ""
    s = str(text).strip().translate(TR_MAP).lower()
    s = re.sub(r"[^a-z0-9]+", " ", s).strip()
    return s


def norm_tr_clean(text: str) -> str:
    """Parantez içlerini — ör. '(a)', '(b)', '(Hatay)' — temizleyip normalize eder."""
    if not text:
        return ""
    s = re.sub(r"\([^)]*\)", " ", str(text))
    return norm_tr(s)


def norm_key(text: str) -> str:
    return re.sub(r"[^a-z0-9]", "", norm_tr(text))


def norm_key_clean(text: str) -> str:
    return re.sub(r"[^a-z0-9]", "", norm_tr_clean(text))


def extract_paren_keys(text: str) -> list:
    if not text:
        return []
    return [norm_key(m) for m in re.findall(r"\(([^)]+)\)", str(text)) if norm_key(m)]


def slugify(text: str) -> str:
    return norm_tr(text).replace(" ", "-")


def title_tr(text: str) -> str:
    if not text:
        return ""
    low_map = {"İ": "i", "I": "ı", "Ş": "ş", "Ğ": "ğ", "Ü": "ü", "Ö": "ö", "Ç": "ç"}
    up_map = {"i": "İ", "ı": "I", "ş": "Ş", "ğ": "Ğ", "ü": "Ü", "ö": "Ö", "ç": "Ç"}
    words = str(text).strip().split()
    out = []
    for w in words:
        chars = [low_map.get(c, c.lower()) for c in w]
        if chars:
            chars[0] = up_map.get(chars[0], chars[0].upper())
        out.append("".join(chars))
    return " ".join(out)


def get_ci(d: dict, *keys, default=""):
    if not isinstance(d, dict):
        return default
    low_map = {str(k).lower(): v for k, v in d.items()}
    for k in keys:
        val = low_map.get(k.lower())
        if val is not None and str(val).strip() != "":
            return val
    return default


def http_get(url: str) -> str:
    """HTTP 429 hız sınırı ve geçici bağlantı hatalarına karşı kademeli beklemeli GET."""
    last_err = None
    for attempt in range(1, TEKRAR_DENEME + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=ZAMAN_ASIMI, context=SSL_CTX) as resp:
                raw = resp.read()
                encoding = resp.headers.get_content_charset() or "utf-8"
                try:
                    return raw.decode(encoding, errors="replace")
                except LookupError:
                    return raw.decode("utf-8", errors="replace")
        except urllib.error.HTTPError as err:
            last_err = err
            if attempt < TEKRAR_DENEME:
                if err.code == 429:
                    wait_s = 4.0 * attempt
                    print(f"    [Bekleme] Hız sınırı (429), {wait_s:.0f} sn bekleniyor...")
                    time.sleep(wait_s)
                else:
                    time.sleep(1.8 * attempt)
        except Exception as err:
            last_err = err
            if attempt < TEKRAR_DENEME:
                time.sleep(1.8 * attempt)
    raise RuntimeError(f"İstek başarısız ({url}): {last_err}")


def dd_mm_yyyy_to_iso(date_str: str) -> str:
    s = str(date_str or "").strip()
    m = re.match(r"^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$", s)
    if m:
        d, mo, y = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if 1 <= mo <= 12 and 1 <= d <= 31:
            return f"{y:04d}-{mo:02d}-{d:02d}"
    m2 = re.match(r"^(\d{4})[./-](\d{1,2})[./-](\d{1,2})$", s)
    if m2:
        y, mo, d = int(m2.group(1)), int(m2.group(2)), int(m2.group(3))
        if 1 <= mo <= 12 and 1 <= d <= 31:
            return f"{y:04d}-{mo:02d}-{d:02d}"
    return ""


def clean_hhmm(val) -> str:
    if val is None or isinstance(val, (dict, list)):
        return ""
    m = re.search(r"(\d{1,2}:\d{2})", str(val))
    if not m:
        return ""
    h, mi = m.group(1).split(":")
    if 0 <= int(h) <= 23 and 0 <= int(mi) <= 59:
        return f"{int(h):02d}:{int(mi):02d}"
    return ""


def flatten_attrs(obj: dict) -> dict:
    flat = {}
    if not isinstance(obj, dict):
        return flat
    attrs = obj.get("@attributes")
    if isinstance(attrs, dict):
        for k, v in attrs.items():
            flat[norm_key(k)] = v
    for k, v in obj.items():
        if k == "@attributes":
            continue
        nk = norm_key(k)
        if isinstance(v, dict) and "#text" in v:
            flat[nk] = v["#text"]
        elif not isinstance(v, (dict, list)):
            flat[nk] = v
    return flat


def is_province_compatible(target_il: str, candidate_il: str) -> bool:
    """
    TT'den dönen il bilgisinin hedef il ile uyumlu olup olmadığını denetler.
    'İstanbul (Asya)', 'İstanbul Anadolu', 'Afyon Karahisar', eski il bağlılıkları
    gibi biçimleri de doğru şekilde eşleştirir.
    """
    t_key = norm_key_clean(target_il)
    c_key = norm_key_clean(candidate_il)
    if not t_key or not c_key:
        return True
    if t_key == c_key:
        return True

    compat = PROVINCE_COMPAT_MAP.get(t_key, {t_key})
    if c_key in compat:
        return True

    c_compat = PROVINCE_COMPAT_MAP.get(c_key, {c_key})
    if compat & c_compat:
        return True

    # "İstanbul Asya", "İstanbul Avrupa", "İstanbul Anadolu", "Konya Merkez" gibi ekli il adları
    c_tokens = norm_tr_clean(candidate_il).split()
    for tok in c_tokens:
        if tok in compat:
            return True
    for ck in compat:
        if len(ck) >= 4 and c_key.startswith(ck):
            suffix = c_key[len(ck):]
            if suffix in ("asya", "avrupa", "anadolu", "merkez", "ili", "il", "sehir", "dogu", "bati"):
                return True

    return False


def has_non_center_keyword(raw_name: str) -> bool:
    """Köy, havaalanı, baraj, istasyon gibi merkez dışı anahtar kelimeleri tespit eder."""
    if not raw_name:
        return False
    tokens = norm_tr(raw_name).split()
    return any(tok in NON_CENTER_KEYWORDS for tok in tokens)


def parse_tt_entry_name(raw_name: str) -> dict:
    """
    TT şehir/ilçe adını ayrıştırır:
      - 'Avcılar / İstanbul'  -> left='avcilar', right='istanbul', sep=True
      - 'Yenice (Karabük)'    -> left='yenice', parens=['karabuk'], sep=False
      - 'Antakya (Hatay)'     -> left='antakya', parens=['hatay'], sep=False
      - 'Saçaklı / Antakya'   -> left='sacakli', right='antakya', sep=True
    """
    s = str(raw_name or "").strip()
    paren_keys = extract_paren_keys(s)
    no_paren = re.sub(r"\([^)]*\)", " ", s).strip()

    left_raw = no_paren
    right_raw = ""
    has_sep = False
    if "/" in no_paren:
        parts = [p.strip() for p in no_paren.split("/", 1)]
        left_raw, right_raw = parts[0], parts[1]
        has_sep = True
    elif " - " in no_paren:
        parts = [p.strip() for p in no_paren.split(" - ", 1)]
        left_raw, right_raw = parts[0], parts[1]
        has_sep = True
    elif "," in no_paren:
        parts = [p.strip() for p in no_paren.split(",", 1)]
        left_raw, right_raw = parts[0], parts[1]
        has_sep = True

    left_key = norm_key(left_raw)
    right_key = norm_key(right_raw)
    full_key = norm_key(no_paren)

    inline_hints = list(paren_keys)
    if right_key:
        inline_hints.append(right_key)
    if has_sep and left_key in KNOWN_PROVINCE_KEYS and right_key:
        inline_hints.append(left_key)

    return {
        "left_raw": left_raw,
        "right_raw": right_raw,
        "left_key": left_key,
        "right_key": right_key,
        "full_key": full_key,
        "paren_keys": paren_keys,
        "inline_hints": inline_hints,
        "has_sep": has_sep,
    }


def inline_province_status(c: dict, parsed: dict, target_il: str) -> int:
    """
    Adayın liste/ad üzerindeki il ipucunu hedef il ile kıyaslar:
      +1 : Hedef il ile kesin uyumlu ipucu var (öncelikli!)
       0 : İl ipucu yok veya bilinmiyor (sunucudan doğrulanacak)
      -1 : Başka bir il açıkça yazılı (elenebilir, boşuna istek atma!)
    """
    c_il = c.get("il") or ""
    if c_il:
        return 1 if is_province_compatible(target_il, c_il) else -1

    hints = parsed["inline_hints"]
    if not hints:
        return 0

    for h in hints:
        if h in KNOWN_PROVINCE_KEYS and is_province_compatible(target_il, h):
            return 1

    # Eğer parantez/taksim içindeki ipucu bilinen başka bir il adıysa ve hedef ile uymuyorsa ele
    known_other = [h for h in hints if h in KNOWN_PROVINCE_KEYS]
    if known_other:
        if any(is_province_compatible(target_il, h) for h in known_other):
            return 1
        return -1

    return 0


# ==================== DOSYA & ÖNBELLEK İŞLEMLERİ ====================
def load_json_if_exists(path: str, default):
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            return default
    return default


def save_json(path: str, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))


def check_existing_freshness(slug: str, today: datetime.date):
    """
    Mevcut şehir dosyasının tazeliğini kontrol eder.
    Dönüş: (diyanet_taze, tt_taze, diyanet_gun, tt_gun, mevcut_tt_id, tt_kaynak)
    """
    path = os.path.join(SEHIR_KLASORU, f"{slug}.json")
    data = load_json_if_exists(path, None)
    if not isinstance(data, dict):
        return False, False, 0, 0, "", ""

    diy = data.get("diyanet") or {}
    tt = data.get("turkiyeTakvimi") or {}
    today_iso = today.isoformat()
    future_iso = (today + datetime.timedelta(days=DIYANET_TAZELIK_ESIK_GUN)).isoformat()
    cur_year_prefix = f"{today.year:04d}-"

    diy_has_today = today_iso in diy
    diy_has_future = any(k >= future_iso for k in diy.keys())
    diy_taze = diy_has_today and diy_has_future

    tt_year_days = sum(1 for k in tt.keys() if k.startswith(cur_year_prefix))
    tt_kaynak = str(data.get("ttKaynak") or "")
    # İl merkezinden geçici kopyalanmışsa (il_merkezi:...) yeni betikte gerçek TT eşleşmesi tekrar denenebilir
    tt_taze = (today_iso in tt) and (tt_year_days >= 300) and (not tt_kaynak.startswith("il_merkezi:"))

    return diy_taze, tt_taze, len(diy), len(tt), str(data.get("ttId") or ""), tt_kaynak


def save_city_data(meta: dict, diyanet_map: dict, tt_map: dict, tt_kaynak: str = ""):
    path = os.path.join(SEHIR_KLASORU, f"{meta['slug']}.json")
    existing = load_json_if_exists(path, {})

    merged_diyanet = dict(existing.get("diyanet") or {})
    merged_diyanet.update(diyanet_map or {})

    merged_tt = dict(existing.get("turkiyeTakvimi") or {})
    merged_tt.update(tt_map or {})

    payload = {
        "slug": meta["slug"],
        "ad": meta["ad"],
        "il": meta["il"],
        "diyanetId": meta.get("diyanetId") or existing.get("diyanetId") or "",
        "ttId": meta.get("ttId") or existing.get("ttId") or "",
        "guncelleme": datetime.date.today().isoformat(),
        "diyanet": dict(sorted(merged_diyanet.items())),
        "turkiyeTakvimi": dict(sorted(merged_tt.items())),
    }
    if tt_kaynak:
        payload["ttKaynak"] = tt_kaynak
    elif not tt_map and existing.get("ttKaynak"):
        payload["ttKaynak"] = existing["ttKaynak"]

    save_json(path, payload)
    return len(payload["diyanet"]), len(payload["turkiyeTakvimi"])


def rebuild_index_json():
    """data/sehirler/ içindeki tüm geçerli JSON dosyalarından data/index.json oluşturur."""
    katalog = []
    max_year = datetime.date.today().year
    for path in sorted(glob.glob(os.path.join(SEHIR_KLASORU, "*.json"))):
        data = load_json_if_exists(path, None)
        if not isinstance(data, dict) or not data.get("slug"):
            continue
        diy = data.get("diyanet") or {}
        tt = data.get("turkiyeTakvimi") or {}
        d_cnt = len(diy)
        t_cnt = len(tt)
        if d_cnt == 0 and t_cnt == 0:
            continue
        for k in list(tt.keys())[-1:] + list(diy.keys())[-1:]:
            if len(k) >= 4 and k[:4].isdigit():
                max_year = max(max_year, int(k[:4]))
        katalog.append({
            "slug": data["slug"],
            "ad": data.get("ad") or data["slug"],
            "il": data.get("il") or "",
            "diyanetId": data.get("diyanetId") or "",
            "ttId": data.get("ttId") or "",
            "dosya": f"data/sehirler/{data['slug']}.json",
            "diyanetGun": d_cnt,
            "ttGun": t_cnt,
        })

    katalog_path = os.path.join(CIKTI_KLASORU, "index.json")
    save_json(katalog_path, {
        "guncelleme": datetime.date.today().isoformat(),
        "yil": max_year,
        "toplamKonum": len(katalog),
        "konumlar": sorted(katalog, key=lambda x: x["slug"]),
    })
    return katalog_path, len(katalog)


# ==================== DİYANET SERVİSİ ====================
def diyanet_illeri_al():
    raw = http_get("https://ezanvakti.emushaf.net/sehirler/2")
    data = json.loads(raw)
    if not isinstance(data, list):
        raise RuntimeError(f"Diyanet il listesi beklenen formatta değil: {str(raw)[:200]}")
    return data


def diyanet_ilceleri_al(sehir_id: str):
    raw = http_get(f"https://ezanvakti.emushaf.net/ilceler/{urllib.parse.quote(str(sehir_id))}")
    data = json.loads(raw)
    if not isinstance(data, list):
        raise RuntimeError(f"Diyanet ilçe listesi beklenen formatta değil: {str(raw)[:200]}")
    return data


def diyanet_tum_il_ilceleri_al(zorla_yenile: bool = False):
    """
    81 ilin tamamının ilçe listesini çeker.
    - Son 30 gün içinde eksiksiz (81 il) önbellek varsa onu kullanarak 1 dk kazandırır.
    - Eksik kalan illeri 3 tura kadar otomatik tekrar dener.
    """
    cache = load_json_if_exists(ILCE_CACHE_PATH, None)
    if not zorla_yenile and isinstance(cache, dict):
        try:
            saved_dt = datetime.date.fromisoformat(cache.get("tarih", "2000-01-01"))
            iller_cached = cache.get("iller") or []
            ilceler_map = cache.get("ilceler") or {}
            if (datetime.date.today() - saved_dt).days <= ILCE_CACHE_GUN and len(iller_cached) >= 81 and len(ilceler_map) >= 81:
                print(f"  -> Diyanet 81 il ve ilçe listesi yerel önbellekten yüklendi ({len(ilceler_map)} il).")
                return iller_cached, ilceler_map
        except Exception:
            pass

    iller = diyanet_illeri_al()
    print(f"  -> Diyanet: {len(iller)} il bulundu. İlçe listeleri taranıyor...")
    ilceler_map = {}
    if isinstance(cache, dict) and isinstance(cache.get("ilceler"), dict) and not zorla_yenile:
        ilceler_map.update(cache["ilceler"])

    bekleyenler = []
    for il in iller:
        il_id = str(get_ci(il, "SehirID", "id"))
        if il_id and il_id not in ilceler_map:
            bekleyenler.append(il)

    for tur in range(1, 4):
        if not bekleyenler:
            break
        if tur > 1:
            print(f"  -> Eksik kalan {len(bekleyenler)} il için {tur}. tekrar turu (6 sn bekleniyor)...")
            time.sleep(6.0)

        sonraki_tur = []
        for idx, il in enumerate(bekleyenler, 1):
            il_id = str(get_ci(il, "SehirID", "id"))
            il_adi = title_tr(str(get_ci(il, "SehirAdi", "ad")))
            try:
                ilceler = diyanet_ilceleri_al(il_id)
                if ilceler:
                    ilceler_map[il_id] = ilceler
                else:
                    sonraki_tur.append(il)
            except Exception as e:
                print(f"  [UYARI] {il_adi} ilçeleri alınamadı ({tur}. tur): {e}")
                sonraki_tur.append(il)

            if idx % 20 == 0 or idx == len(bekleyenler):
                print(f"  -> {len(ilceler_map)}/{len(iller)} ilin ilçe listesi hazır.")
            time.sleep(ILCE_LISTE_BEKLEME)

        bekleyenler = sonraki_tur

    if len(ilceler_map) > 0:
        save_json(ILCE_CACHE_PATH, {
            "tarih": datetime.date.today().isoformat(),
            "iller": iller,
            "ilceler": ilceler_map,
        })

    if bekleyenler:
        eksik_adlar = [title_tr(str(get_ci(x, "SehirAdi", "ad"))) for x in bekleyenler]
        print(f"  [UYARI] 3 tur sonunda alınamayan iller: {', '.join(eksik_adlar)}")

    return iller, ilceler_map


def diyanet_vakitleri_al(ilce_id: str) -> dict:
    raw = http_get(f"https://ezanvakti.emushaf.net/vakitler/{urllib.parse.quote(str(ilce_id))}")
    rows = json.loads(raw)
    out = {}
    for d in rows:
        iso = dd_mm_yyyy_to_iso(get_ci(d, "MiladiTarihKisa"))
        if not iso:
            continue
        out[iso] = {
            "hicri": str(get_ci(d, "HicriTarihUzun")).strip(),
            "imsak": clean_hhmm(get_ci(d, "Imsak")),
            "gunes": clean_hhmm(get_ci(d, "Gunes")),
            "ogle": clean_hhmm(get_ci(d, "Ogle")),
            "ikindi": clean_hhmm(get_ci(d, "Ikindi")),
            "aksam": clean_hhmm(get_ci(d, "Aksam")),
            "yatsi": clean_hhmm(get_ci(d, "Yatsi")),
        }
    return out


# ==================== TÜRKİYE TAKVİMİ SERVİSİ ====================
_TT_DETAIL_CACHE = {}


def _extract_tt_cities_from_json(node, found: list):
    if isinstance(node, list):
        for item in node:
            _extract_tt_cities_from_json(item, found)
        return
    if not isinstance(node, dict):
        return
    flat = flatten_attrs(node)
    cid = str(flat.get("id") or flat.get("cityid") or flat.get("sehirid") or "").strip()
    country_id = str(flat.get("countryid") or flat.get("ulkeid") or "").strip()
    name_tr = str(
        flat.get("citynametr")
        or flat.get("sehiradi")
        or flat.get("cityname")
        or flat.get("citynameen")
        or flat.get("ad")
        or flat.get("name")
        or ""
    ).strip()
    state_tr = str(
        flat.get("citystatetr")
        or flat.get("statenametr")
        or flat.get("citystateen")
        or flat.get("citystate")
        or flat.get("il")
        or flat.get("state")
        or ""
    ).strip()
    if cid.isdigit() and name_tr:
        found.append({
            "id": cid,
            "countryId": country_id,
            "ad": name_tr,
            "il": state_tr,
        })
    for k, v in node.items():
        if k != "@attributes" and isinstance(v, (dict, list)):
            _extract_tt_cities_from_json(v, found)


def _extract_tt_cities_from_xml(raw: str) -> list:
    found = []
    try:
        root = ET.fromstring(raw)
        for elem in root.iter():
            flat = {norm_key(k): v for k, v in elem.attrib.items()}
            for ch in elem:
                if ch.text and ch.text.strip():
                    flat.setdefault(norm_key(ch.tag), ch.text.strip())
            cid = str(flat.get("id") or flat.get("cityid") or flat.get("sehirid") or "").strip()
            country_id = str(flat.get("countryid") or flat.get("ulkeid") or "").strip()
            name_tr = str(
                flat.get("citynametr")
                or flat.get("sehiradi")
                or flat.get("cityname")
                or flat.get("citynameen")
                or flat.get("ad")
                or flat.get("name")
                or (elem.text.strip() if elem.text else "")
            ).strip()
            state_tr = str(
                flat.get("citystatetr")
                or flat.get("statenametr")
                or flat.get("citystateen")
                or flat.get("il")
                or ""
            ).strip()
            if cid.isdigit() and name_tr and len(name_tr) < 60:
                found.append({
                    "id": cid,
                    "countryId": country_id,
                    "ad": name_tr,
                    "il": state_tr,
                })
    except Exception:
        pass
    return found


def tt_sehir_listesi_al() -> list:
    urls = [
        "https://www.turktakvim.com/XMLservis.php?tip=sehir&countryID=200&format=json",
        "https://www.turktakvim.com/XMLservis.php?tip=sehir&countryID=200",
    ]
    for url in urls:
        try:
            raw = http_get(url).strip()
        except Exception:
            continue
        if not raw:
            continue
        found = []
        if raw.startswith("{") or raw.startswith("["):
            try:
                _extract_tt_cities_from_json(json.loads(raw), found)
            except Exception:
                pass
        if not found and raw.startswith("<"):
            found = _extract_tt_cities_from_xml(raw)
        if len(found) >= 50:
            tr_only = [c for c in found if c.get("countryId") == "200"]
            chosen = tr_only if len(tr_only) >= 50 else found
            uniq = {c["id"]: c for c in chosen}
            return sorted(uniq.values(), key=lambda x: int(x["id"]))
    return []


def _extract_tt_record(flat: dict) -> dict:
    rec = {
        "imsak": clean_hhmm(flat.get("imsak") or flat.get("fajr")),
        "sabah": clean_hhmm(flat.get("sabah")),
        "gunes": clean_hhmm(flat.get("gunes") or flat.get("sunrise")),
        "israk": clean_hhmm(flat.get("israk")),
        "kerahet": clean_hhmm(flat.get("kerahet")),
        "ogle": clean_hhmm(flat.get("ogle") or flat.get("dhuhr") or flat.get("zuhr")),
        "ikindi": clean_hhmm(flat.get("ikindi") or flat.get("asr")),
        "asrisani": clean_hhmm(flat.get("asrisani") or flat.get("ikindi2")),
        "isfirar": clean_hhmm(flat.get("isfirar")),
        "aksam": clean_hhmm(flat.get("aksam") or flat.get("maghrib")),
        "istibak": clean_hhmm(flat.get("istibak")),
        "yatsi": clean_hhmm(flat.get("yatsi") or flat.get("isha")),
        "isaisani": clean_hhmm(flat.get("isaisani") or flat.get("yatsi2")),
        "kible": clean_hhmm(flat.get("kible")),
    }
    return {k: v for k, v in rec.items() if v}


def _extract_date_from_flat(flat: dict, fallback_year: int, fallback_iso: str = "") -> str:
    for k in ("tarih", "miladi", "miladitarih", "mtarih", "date"):
        if k in flat:
            iso = dd_mm_yyyy_to_iso(flat[k])
            if iso:
                return iso
    gun = flat.get("gun") or flat.get("day") or flat.get("mgun")
    ay = flat.get("ay") or flat.get("month") or flat.get("may")
    yil = flat.get("yil") or flat.get("year") or flat.get("myil") or fallback_year
    if gun is not None and ay is not None:
        try:
            g_i, a_i, y_i = int(str(gun).strip()), int(str(ay).strip()), int(str(yil).strip())
            if 1 <= a_i <= 12 and 1 <= g_i <= 31 and 2000 <= y_i <= 2100:
                return f"{y_i:04d}-{a_i:02d}-{g_i:02d}"
        except ValueError:
            pass
    gunno = flat.get("gunno") or flat.get("dayofyear") or flat.get("yilingunu")
    if gunno is not None:
        try:
            doy = int(str(gunno).strip())
            if 1 <= doy <= 366:
                return (datetime.date(fallback_year, 1, 1) + datetime.timedelta(days=doy - 1)).isoformat()
        except ValueError:
            pass
    return fallback_iso


def _collect_vakit_records(node, fallback_year: int, out: dict, parent_key: str = ""):
    if isinstance(node, list):
        for idx, item in enumerate(node):
            _collect_vakit_records(item, fallback_year, out, parent_key=f"{parent_key}[{idx}]")
        return
    if not isinstance(node, dict):
        return
    flat = flatten_attrs(node)
    rec = _extract_tt_record(flat)
    if rec.get("imsak") and rec.get("ogle") and rec.get("aksam"):
        key_iso = dd_mm_yyyy_to_iso(parent_key)
        iso = _extract_date_from_flat(flat, fallback_year, fallback_iso=key_iso)
        if iso:
            out[iso] = rec
        return
    for k, v in node.items():
        if k != "@attributes" and isinstance(v, (dict, list)):
            _collect_vakit_records(v, fallback_year, out, parent_key=str(k))


def fetch_tt_detail(tt_id: str):
    """
    Verilen cityID için cityinfo ve yıllık vakitleri çeker (bellekte önbellekler).
    Dönüş: (cityinfo_dict, vakitler_dict)
    """
    cid = str(tt_id).strip()
    if not cid:
        return {}, {}
    if cid in _TT_DETAIL_CACHE:
        return _TT_DETAIL_CACHE[cid]

    today_year = datetime.date.today().year
    url_json = f"https://www.turktakvim.com/XMLservis.php?tip=vakit&cityID={urllib.parse.quote(cid)}&format=json"
    raw = http_get(url_json).strip()
    cityinfo = {}
    vakitler = {}

    if raw.startswith("{") or raw.startswith("["):
        data = json.loads(raw)
        if isinstance(data, dict) and isinstance(data.get("cityinfo"), dict):
            cityinfo = flatten_attrs(data["cityinfo"])
        _collect_vakit_records(data, today_year, vakitler)

    if not vakitler:
        url_xml = f"https://www.turktakvim.com/XMLservis.php?tip=vakit&cityID={urllib.parse.quote(cid)}"
        raw_xml = http_get(url_xml).strip()
        if raw_xml.startswith("<"):
            try:
                root = ET.fromstring(raw_xml)
                for elem in root.iter():
                    tag_k = norm_key(elem.tag)
                    if tag_k == "cityinfo":
                        cityinfo.update({norm_key(k): v for k, v in elem.attrib.items()})
                    flat = {norm_key(k): v for k, v in elem.attrib.items()}
                    for ch in elem:
                        if ch.text and ch.text.strip():
                            flat.setdefault(norm_key(ch.tag), ch.text.strip())
                    rec = _extract_tt_record(flat)
                    if rec.get("imsak") and rec.get("ogle") and rec.get("aksam"):
                        iso = _extract_date_from_flat(flat, today_year)
                        if iso:
                            vakitler[iso] = rec
            except Exception:
                pass

    _TT_DETAIL_CACHE[cid] = (cityinfo, vakitler)
    return cityinfo, vakitler


# ==================== AKILLI & GÜVENLİ TT EŞLEŞTİRME MOTORU ====================
def build_tt_lookup_index(tt_cities: list) -> dict:
    """
    43.000+ TT kaydını parantez, taksim ('/'), tire ('-') ve virgül parçalarıyla
    O(1) hızlı arama sözlüğüne indeksler.
    Her kayıt için (city_dict, parsed_info, is_primary) tutulur.
    """
    by_key = {}
    for c in tt_cities:
        parsed = parse_tt_entry_name(c["ad"])
        c["_parsed"] = parsed

        # 1) Birincil anahtar (sol kısım: 'Avcılar / İstanbul' -> 'avcilar', 'Yenice (Karabük)' -> 'yenice')
        lk = parsed["left_key"]
        if lk:
            by_key.setdefault(lk, []).append((c, True))

        # 2) Tam anahtar farklıysa (ör. 'avcilaristanbul')
        fk = parsed["full_key"]
        if fk and fk != lk:
            by_key.setdefault(fk, []).append((c, True))

        # 3) 'İstanbul / Avcılar' gibi ilin başta yazıldığı kayıtlar için sağ kısım da birincil olur
        rk = parsed["right_key"]
        if parsed["has_sep"] and rk and lk in KNOWN_PROVINCE_KEYS and rk != lk:
            by_key.setdefault(rk, []).append((c, True))

        # 4) Parantez içindeki alternatif adlar (ör. 'Antakya (Hatay)' -> 'hatay' ikincil olarak)
        for pk in parsed["paren_keys"]:
            if pk and pk != lk and pk != fk:
                by_key.setdefault(pk, []).append((c, False))

    return by_key


def get_search_keys(ad: str, il: str, is_merkez: bool) -> list:
    """
    Bir il veya ilçe için denenmesi gereken temiz anahtarları öncelik sırasıyla üretir.
    - Sayıları otomatik Türkçe yazıya da çevirir ('19 Mayıs' -> '19mayis', 'ondokuzmayis').
    - Bilinen kısaltma ve yazım farklarını sırayla ekler.
    """
    keys = []

    def add_k(val: str):
        k = norm_key_clean(val)
        if k and k not in keys:
            keys.append(k)

    base = norm_key_clean(ad)
    add_k(ad)

    # Sayı -> Türkçe yazı dönüşümü (ör. 19 Mayıs -> ondokuzmayis)
    word_form = numbers_to_tr_words(re.sub(r"\([^)]*\)", " ", str(ad or "")))
    add_k(word_form)

    # Bilinen yazım / kısaltma eşanlamları
    for src in list(keys):
        for alt in SPELLING_ALIASES.get(src, []):
            add_k(alt)

    if is_merkez:
        il_k = norm_key_clean(il)
        add_k(il)
        for alt in SPELLING_ALIASES.get(il_k, []):
            add_k(alt)

    return keys


def build_abbrev_regex(raw_ad: str):
    """'M.ereğlisi' veya 'K.çekmece' gibi noktalı kısaltmalar için regex üretir (ör. ^m.*ereglisi$)."""
    clean = re.sub(r"\([^)]*\)", " ", str(raw_ad or "")).strip().translate(TR_MAP).lower()
    m = re.match(r"^([a-z]{1,2})\.\s*([a-z0-9]+)$", clean)
    if m:
        return re.compile(rf"^{re.escape(m.group(1))}[a-z]*{re.escape(m.group(2))}$")
    return None


def score_tt_candidate(
    c: dict,
    is_primary: bool,
    key_rank: int,
    il_status: int,
    target_il: str,
) -> tuple:
    """
    Adayları doğruluk ve merkeze yakınlık sırasına göre puanlar (küçük skor = önce denenir):
      1) Köy / havaalanı / baraj anahtar kelimesi yoksa (0) > varsa (1)
      2) İl ipucu hedef il ile uyumluysa (0) > belirsizse (1)
      3) Arama anahtarı önceliği (0 = asıl ad / sayı-yazı, 1+ = eski/alternatif ad)
      4) Birincil ad eşleşmesi (0) > parantez içi eşleşme (1)
      5) Yalın ad veya il etiketli ad (0) > başka yerleşimle '/' içeren alt köy (1)
      6) Düşük TT ID (ilçe merkezleri genelde köylerden daha küçük ID'lidir)
    """
    raw_ad = c["ad"]
    parsed = c.get("_parsed") or parse_tt_entry_name(raw_ad)
    non_center = 1 if has_non_center_keyword(raw_ad) else 0
    il_prio = 0 if il_status == 1 else 1
    prim_prio = 0 if is_primary else 1

    # 'Avcılar / İstanbul' (sağı il) iyidir (0); 'Saçaklı / Antakya' (başka alt yer) daha düşüktür (1)
    sep_penalty = 0
    if parsed["has_sep"]:
        if il_status == 1:
            sep_penalty = 0
        else:
            sep_penalty = 1

    try:
        cid_num = int(c["id"])
    except ValueError:
        cid_num = 9999999

    return (non_center, il_prio, key_rank, prim_prio, sep_penalty, cid_num)


def tt_id_ve_vakit_bul(
    tt_index: dict,
    tt_cities: list,
    ad: str,
    il: str,
    is_merkez: bool,
    mevcut_tt_id: str = "",
):
    """
    Kesin ve il-doğrulamalı TT eşleştirmesi yapar.
    Dönüş: (tt_id, vakitler_dict, bilgi_notu)
    Asla başka bir ilin aynı adlı ilçesini yanlışlıkla döndürmez!
    """
    il_key = norm_key_clean(il)

    # 1) Doğrulanmış il merkezi ID'si (Hatay=16710, Kocaeli=62353)
    if is_merkez and il_key in VERIFIED_PROVINCE_TT_IDS:
        vid = VERIFIED_PROVINCE_TT_IDS[il_key]
        info, vks = fetch_tt_detail(vid)
        if vks:
            return vid, vks, ""

    # 2) Dosyada önceden doğrulanmış ttId varsa ve ili uyuyorsa doğrudan onu yenile
    if mevcut_tt_id and mevcut_tt_id.isdigit():
        try:
            info, vks = fetch_tt_detail(mevcut_tt_id)
            country = str(info.get("countryid") or "")
            state_tr = str(info.get("citystatetr") or "")
            if vks and (not country or country == "200") and is_province_compatible(il, state_tr):
                return mevcut_tt_id, vks, ""
        except Exception:
            pass

    # 3) Aşama A: Hızlı indeksten temiz anahtarlarla adayları topla (öncelik sırasını koruyarak!)
    search_keys = get_search_keys(ad, il, is_merkez)
    candidates_map = {}  # id -> (score_tuple, c)

    for key_rank, sk in enumerate(search_keys):
        for c, is_primary in tt_index.get(sk, []):
            parsed = c.get("_parsed") or parse_tt_entry_name(c["ad"])
            il_st = inline_province_status(c, parsed, il)
            if il_st == -1:
                continue  # Başka il açıkça yazılı -> ele
            score = score_tt_candidate(c, is_primary, key_rank, il_st, il)
            prev = candidates_map.get(c["id"])
            if prev is None or score < prev[0]:
                candidates_map[c["id"]] = (score, c)

    # 4) Aşama B: Noktalı kısaltma (ör. M.ereğlisi -> ^m.*ereglisi$) veya başlangıç/içerik taraması
    abbrev_re = build_abbrev_regex(ad)
    if abbrev_re or not candidates_map:
        primary_keys = [k for k in search_keys[:2] if len(k) >= 4]
        for c in tt_cities:
            if c["id"] in candidates_map:
                continue
            parsed = c.get("_parsed") or parse_tt_entry_name(c["ad"])
            il_st = inline_province_status(c, parsed, il)
            if il_st == -1:
                continue
            lk = parsed["left_key"]
            matched = False
            if abbrev_re and abbrev_re.match(lk):
                matched = True
            elif not candidates_map and primary_keys:
                if any(lk.startswith(pk) and len(lk) <= len(pk) + 8 for pk in primary_keys):
                    matched = True
            if matched:
                score = score_tt_candidate(c, True, len(search_keys) + 1, il_st, il)
                candidates_map[c["id"]] = (score, c)

    if not candidates_map:
        return "", {}, "TT listesinde eşleşen ad yok"

    ranked = [c for _, c in sorted(candidates_map.values(), key=lambda x: x[0])]

    # Önce merkez dışı anahtar kelime içermeyen adayları, yetmezse kalanları dene
    center_pool = [c for c in ranked if not has_non_center_keyword(c["ad"])]
    check_pool = (center_pool[:MAX_TT_DOGRULAMA_ADAY] if center_pool else ranked[:15])

    for c in check_pool:
        try:
            info, vks = fetch_tt_detail(c["id"])
            country = str(info.get("countryid") or c.get("countryId") or "")
            if country and country != "200":
                continue
            if not vks:
                continue
            state_tr = str(info.get("citystatetr") or c.get("il") or "")
            if state_tr and not is_province_compatible(il, state_tr):
                continue
            return c["id"], vks, ""
        except Exception:
            continue
        time.sleep(0.12)

    return "", {}, f"{len(check_pool)} aday tarandı, il doğrulaması uymadı"


# ==================== HEDEF LİSTE HAZIRLAMA ====================
def merkez_ilceyi_bul(il_adi: str, ilceler: list):
    il_norm = norm_tr_clean(il_adi)
    for ilce in ilceler:
        if norm_tr_clean(get_ci(ilce, "IlceAdi")) == il_norm:
            return ilce
    for ilce in ilceler:
        if norm_tr_clean(get_ci(ilce, "IlceAdi")) == "merkez":
            return ilce
    return ilceler[0] if ilceler else None


def hedefleri_hazirla(iller: list, ilceler_map: dict, tum_ilceler: bool) -> list:
    ekstra_set = {(norm_tr_clean(il), norm_tr_clean(ilce)) for il, ilce in EKSTRA_ILCELER}
    hedefler = []
    seen_slugs = set()

    for il in iller:
        il_id = str(get_ci(il, "SehirID", "id"))
        il_adi_raw = str(get_ci(il, "SehirAdi", "ad"))
        if not il_id or not il_adi_raw:
            continue
        il_adi = title_tr(il_adi_raw)
        il_norm = norm_tr_clean(il_adi_raw)
        ilceler = ilceler_map.get(il_id) or []
        if not ilceler:
            continue

        if tum_ilceler:
            secilenler = ilceler
        else:
            merkez = merkez_ilceyi_bul(il_adi_raw, ilceler)
            secilenler = [merkez] if merkez else []
            for ilce in ilceler:
                ilce_ad_raw = str(get_ci(ilce, "IlceAdi", "ad"))
                if (il_norm, norm_tr_clean(ilce_ad_raw)) in ekstra_set:
                    if not merkez or get_ci(ilce, "IlceID", "id") != get_ci(merkez, "IlceID", "id"):
                        secilenler.append(ilce)

        for ilce in secilenler:
            ilce_ad_raw = str(get_ci(ilce, "IlceAdi", "ad"))
            ilce_id_val = str(get_ci(ilce, "IlceID", "id"))
            ilce_adi = title_tr(ilce_ad_raw)
            is_merkez = norm_tr_clean(ilce_ad_raw) in (il_norm, "merkez")
            gosterim_adi = il_adi if is_merkez else f"{il_adi} - {ilce_adi}"
            slug = slugify(il_adi if is_merkez else f"{il_adi} {ilce_adi}")
            if slug in seen_slugs:
                continue
            seen_slugs.add(slug)

            hedefler.append({
                "slug": slug,
                "ad": gosterim_adi,
                "il": il_adi,
                "ilce": ilce_adi,
                "is_merkez": is_merkez,
                "diyanetId": ilce_id_val,
                "ttId": "",
                "dosya": f"data/sehirler/{slug}.json",
            })

    return hedefler


# ==================== EKSİK TT TAMAMLAMA (GÜVENLİ ONAY / İL MERKEZİ) ====================
def il_merkezi_tt_ata(eksikler: list) -> int:
    atanan = 0
    for item in eksikler:
        slug = item["slug"]
        il_adi = item.get("il") or ""
        il_slug = slugify(il_adi)
        merkez_path = os.path.join(SEHIR_KLASORU, f"{il_slug}.json")
        hedef_path = os.path.join(SEHIR_KLASORU, f"{slug}.json")
        if not os.path.exists(merkez_path) or not os.path.exists(hedef_path):
            continue
        merkez_data = load_json_if_exists(merkez_path, {})
        merkez_tt = merkez_data.get("turkiyeTakvimi") or {}
        merkez_tt_id = str(merkez_data.get("ttId") or "")
        if not merkez_tt:
            continue
        meta = {
            "slug": slug,
            "ad": item.get("ad") or slug,
            "il": il_adi,
            "diyanetId": item.get("diyanetId") or "",
            "ttId": merkez_tt_id,
        }
        _, t_c = save_city_data(meta, {}, merkez_tt, tt_kaynak=f"il_merkezi:{il_slug}")
        atanan += 1
        print(f"  [OK] {meta['ad']:<30} <- {il_adi} il merkezi TT (ID={merkez_tt_id}, {t_c} gün)")
    return atanan


def eksik_tt_tamamla(tt_cities: list = None, otomatik_merkez: bool = False):
    index_path = os.path.join(CIKTI_KLASORU, "index.json")
    if not os.path.exists(index_path):
        print("[HATA] data/index.json bulunamadı.")
        return

    index_data = load_json_if_exists(index_path, {})
    konumlar = index_data.get("konumlar") or []
    eksikler = [k for k in konumlar if (k.get("ttGun") or 0) == 0]

    if not eksikler:
        print("\nHarika! TT verisi eksik (0 gün) olan hiçbir konum yok.")
        return

    if otomatik_merkez:
        print(f"\n[Otomatik Mod] TT'de özel kaydı olmayan {len(eksikler)} ilçeye il merkezi TT verisi atanıyor...")
        atanan = il_merkezi_tt_ata(eksikler)
        katalog_path, toplam = rebuild_index_json()
        print(f"Tamamlandı! {atanan}/{len(eksikler)} ilçe güncellendi. ({toplam} konum)")
        return

    print("\n" + "-" * 68)
    print(f"TT verisi 0 gün kalan konum sayısı: {len(eksikler)}")
    print("Liste:", ", ".join(k.get("ad", k["slug"]) for k in eksikler[:15]))
    if len(eksikler) > 15:
        print(f"  ... ve {len(eksikler) - 15} konum daha.")
    print("-" * 68)
    print("Bu konumlar için ne yapmak istersiniz?")
    print("  [1] Tek tek adayları görerek / özel kelime arayarak onayla (Güvenli Onay)")
    print("  [2] TT'de özel kaydı olmayan bu ilçelere kendi il merkezinin TT verisini ata")
    print("  [0] Şimdilik atla (Diyanet verisi kalsın)")
    secim = input("\nSeçiminiz (1/2/0, varsayılan 0): ").strip() or "0"
    if secim == "0":
        return

    if secim == "2":
        atanan = il_merkezi_tt_ata(eksikler)
        katalog_path, toplam = rebuild_index_json()
        print(f"\nTamamlandı! {atanan}/{len(eksikler)} ilçeye il merkezi TT verisi atandı. ({toplam} konum)")
        return

    # Seçenek 1: Güvenli Onay Modu (interaktif arama destekli)
    if tt_cities is None:
        print("\nTürkiye Takvimi şehir listesi indiriliyor...")
        tt_cities = tt_sehir_listesi_al()

    atanan = 0
    for idx, item in enumerate(eksikler, 1):
        slug = item["slug"]
        ad = item.get("ad") or slug
        il = item.get("il") or ""
        hedef_path = os.path.join(SEHIR_KLASORU, f"{slug}.json")
        if not os.path.exists(hedef_path):
            continue

        ilce_adi = ad.split(" - ", 1)[1].strip() if " - " in ad else ad
        sorgu = ilce_adi

        while True:
            s_keys = get_search_keys(sorgu, il, False)
            adaylar = []
            seen = set()
            for c in tt_cities:
                if c["id"] in seen:
                    continue
                if c.get("countryId") and c["countryId"] != "200":
                    continue
                c_key = norm_key_clean(c["ad"])
                if any(sk and sk in c_key for sk in s_keys):
                    parsed = c.get("_parsed") or parse_tt_entry_name(c["ad"])
                    if inline_province_status(c, parsed, il) != -1:
                        seen.add(c["id"])
                        adaylar.append(c)

            adaylar.sort(key=lambda c: (1 if has_non_center_keyword(c["ad"]) else 0, int(c["id"])))
            print("\n" + "-" * 68)
            print(f"[{idx}/{len(eksikler)}] {ad}  (il: {il} | aranan: '{sorgu}')")

            verified = []
            for c in adaylar[:12]:
                try:
                    info, vks = fetch_tt_detail(c["id"])
                    country = str(info.get("countryid") or c.get("countryId") or "")
                    if country and country != "200":
                        continue
                    state_tr = str(info.get("citystatetr") or c.get("il") or "")
                    if state_tr and not is_province_compatible(il, state_tr):
                        continue
                    if vks:
                        verified.append((c["id"], str(info.get("citynametr") or c["ad"]), state_tr, vks))
                    time.sleep(0.12)
                except Exception:
                    continue

            if verified:
                for cid, ntr, st, vks in verified:
                    print(f"   ID={cid:<7} | Ad={ntr:<28} | İl={st:<14} | {len(vks)} gün")
            else:
                print("   (Bu ilde eşleşen özel TT kaydı bulunamadı.)")

            ans = input("   ID yaz | 'ara <kelime>' | 'm'=il merkezi TT | Enter=atla | 'q'=çık: ").strip()
            low = ans.lower()
            if low == "q":
                katalog_path, toplam = rebuild_index_json()
                print(f"\nDurduruldu. {atanan} konum eklendi. Katalog: {katalog_path} ({toplam} konum)")
                return
            if low.startswith("ara "):
                sorgu = ans[4:].strip()
                continue
            if low == "":
                break
            if low == "m":
                il_slug = slugify(il)
                merkez_data = load_json_if_exists(os.path.join(SEHIR_KLASORU, f"{il_slug}.json"), {})
                if merkez_data.get("turkiyeTakvimi"):
                    meta = {"slug": slug, "ad": ad, "il": il, "diyanetId": item.get("diyanetId") or "", "ttId": str(merkez_data.get("ttId") or "")}
                    _, t_c = save_city_data(meta, {}, merkez_data["turkiyeTakvimi"], tt_kaynak=f"il_merkezi:{il_slug}")
                    atanan += 1
                    print(f"   [OK] {ad} <- {il} il merkezi TT atandı ({t_c} gün)")
                else:
                    print(f"   [UYARI] {il} il merkezi TT verisi bulunamadı.")
                break
            if ans.isdigit():
                try:
                    info, vks = fetch_tt_detail(ans)
                    if vks:
                        meta = {"slug": slug, "ad": ad, "il": il, "diyanetId": item.get("diyanetId") or "", "ttId": ans}
                        d_c, t_c = save_city_data(meta, {}, vks)
                        atanan += 1
                        print(f"   [OK] {ad} kaydedildi (ID={ans}) -> Diyanet: {d_c} gün | TT: {t_c} gün")
                        break
                    print(f"   [UYARI] ID={ans} için vakit verisi boş döndü.")
                except Exception as e:
                    print(f"   [HATA] ID={ans} çekilemedi: {e}")

    katalog_path, toplam = rebuild_index_json()
    print(f"\nGüncellendi! {atanan} konum eklendi. Katalog: {katalog_path} ({toplam} konum)")


# ==================== HIZLI TEST ====================
def tek_sehir_testi():
    print("\n=== HIZLI BAĞLANTI VE ZORLU İLÇE EŞLEŞTİRME TESTİ ===")
    print("1) Diyanet (Bilecik - ID 9297) kontrol ediliyor...")
    try:
        diy = diyanet_vakitleri_al("9297")
        gunler = sorted(diy.keys())
        print(f"   [OK] Diyanet: {len(diy)} gün ({gunler[0]} .. {gunler[-1]})")
    except Exception as e:
        print(f"   [HATA] Diyanet çekilemedi: {e}")

    print("\n2) Türkiye Takvimi zorlu il/ilçe eşleştirme testi...")
    tt_sehirler = tt_sehir_listesi_al()
    print(f"   [OK] Türkiye Takvimi kayıt sayısı: {len(tt_sehirler)}")
    tt_index = build_tt_lookup_index(tt_sehirler)

    test_cases = [
        ("Bilecik", "Bilecik", True),
        ("Hatay", "Hatay", True),
        ("Kocaeli", "Kocaeli", True),
        ("19 Mayıs", "Samsun", False),
        ("M.ereğlisi", "Tekirdağ", False),
        ("Yenice (k)", "Karabük", False),
        ("Köprübaşı (t)", "Trabzon", False),
        ("İhsaniye", "Afyonkarahisar", False),
        ("Yeşilyurt", "Tokat", False),
        ("Kartal", "İstanbul", False),
        ("Pendik", "İstanbul", False),
    ]
    for ad, il, is_m in test_cases:
        cid, vks, not_txt = tt_id_ve_vakit_bul(tt_index, tt_sehirler, ad, il, is_m)
        if cid and vks:
            g = sorted(vks.keys())
            info = _TT_DETAIL_CACHE.get(cid, ({}, {}))[0]
            st = info.get("citystatetr", "")
            nm = info.get("citynametr", "")
            print(f"   [OK] {il:<15} - {ad:<15} -> ID={cid:<6} ({nm} / {st}, {len(vks)} gün)")
        else:
            print(f"   [UYARI] {il:<15} - {ad:<15} -> {not_txt}")
        time.sleep(0.15)

    print("\nTest tamamlandı.\n")


# ==================== ANA TOPLU İNDİRME MOTORU ====================
def toplu_indir(tum_ilceler: bool = True, akilli_atla: bool = True, otomatik: bool = False):
    today = datetime.date.today()
    print(f"\nTarih: {today.isoformat()} | Kayıt klasörü: {CIKTI_KLASORU}")
    os.makedirs(SEHIR_KLASORU, exist_ok=True)

    print("\n[1/4] İl, ilçe ve Türkiye Takvimi listeleri hazırlanıyor...")
    iller, ilceler_map = diyanet_tum_il_ilceleri_al(zorla_yenile=not akilli_atla)
    tt_sehirler = tt_sehir_listesi_al()
    print(f"  -> Türkiye Takvimi: {len(tt_sehirler)} kayıt yüklendi.")
    if not tt_sehirler:
        print("  [HATA] Türkiye Takvimi şehir listesi alınamadı.")
        return

    tt_index = build_tt_lookup_index(tt_sehirler)

    print("\n[2/4] İndirilecek konum listesi ve güncellik durumu hesaplanıyor...")
    tum_hedefler = hedefleri_hazirla(iller, ilceler_map, tum_ilceler=tum_ilceler)

    is_listesi = []
    atlanan = 0
    for meta in tum_hedefler:
        diy_taze, tt_taze, d_cnt, t_cnt, mevcut_tt_id, tt_kaynak = check_existing_freshness(meta["slug"], today)
        meta["mevcutTtId"] = "" if tt_kaynak.startswith("il_merkezi:") else mevcut_tt_id
        if akilli_atla and diy_taze and tt_taze:
            atlanan += 1
            continue
        meta["need_diy"] = (not akilli_atla) or (not diy_taze)
        meta["need_tt"] = (not akilli_atla) or (not tt_taze)
        is_listesi.append(meta)

    print(f"  -> Toplam hedef: {len(tum_hedefler)} konum")
    if atlanan > 0:
        print(f"  -> Güncel olduğu için atlanan: {atlanan} konum")
    print(f"  -> İndirilecek / güncellenecek: {len(is_listesi)} konum")

    if not is_listesi:
        katalog_path, toplam = rebuild_index_json()
        print(f"\nHarika! Tüm konumlar ({toplam}) {today.year} için güncel. Katalog: {katalog_path}")
        eksik_tt_tamamla(tt_cities=tt_sehirler, otomatik_merkez=otomatik)
        return

    print(f"\n[3/4] {len(is_listesi)} konum indiriliyor... (Ctrl+C ile güvenle duraklatılabilir)\n")
    tekrar_listesi = []
    tt_bulunamayanlar = []

    try:
        for tur_no, liste in ((1, is_listesi), (2, tekrar_listesi)):
            if tur_no == 2:
                if not liste:
                    break
                print(f"\n--- Hata veren {len(liste)} konum için otomatik kurtarma turu (8 sn bekleniyor)... ---\n")
                time.sleep(8.0)

            for i, meta in enumerate(liste, 1):
                prefix = f"[{i:03d}/{len(liste):03d}] {meta['ad']:<28}"
                diy_data = {}
                tt_data = {}
                notlar = []
                ag_hatasi = False

                if meta.get("need_diy", True):
                    try:
                        diy_data = diyanet_vakitleri_al(meta["diyanetId"])
                        if diy_data:
                            meta["need_diy"] = False
                    except Exception as e:
                        ag_hatasi = True
                        notlar.append(f"Diyanet HATA: {e}")
                    time.sleep(ISTEK_ARASI_BEKLEME)

                if meta.get("need_tt", True):
                    try:
                        tt_id, tt_data, tt_not = tt_id_ve_vakit_bul(
                            tt_index=tt_index,
                            tt_cities=tt_sehirler,
                            ad=meta["il"] if meta["is_merkez"] else meta["ilce"],
                            il=meta["il"],
                            is_merkez=meta["is_merkez"],
                            mevcut_tt_id=meta.get("mevcutTtId", ""),
                        )
                        if tt_id and tt_data:
                            meta["ttId"] = tt_id
                            meta["need_tt"] = False
                        else:
                            if tur_no == 1 and "İstek başarısız" in tt_not:
                                ag_hatasi = True
                            else:
                                tt_bulunamayanlar.append(meta["ad"])
                            notlar.append(f"TT: {tt_not or 'bulunamadı'}")
                    except Exception as e:
                        ag_hatasi = True
                        notlar.append(f"TT HATA: {e}")
                    time.sleep(ISTEK_ARASI_BEKLEME)

                d_cnt, t_cnt = save_city_data(meta, diy_data, tt_data)

                if tur_no == 1 and ag_hatasi and (meta.get("need_diy") or meta.get("need_tt")):
                    tekrar_listesi.append(meta)

                durum = f"Diyanet: {d_cnt:3d} gün | TT: {t_cnt:3d} gün"
                if notlar:
                    durum += "  (" + "; ".join(notlar) + ")"
                print(f"{prefix} -> {durum}")

    except KeyboardInterrupt:
        print("\n[Bilgi] İndirme kullanıcı tarafından duraklatıldı; şimdiye kadar inenler korunuyor...")
    finally:
        print("\n[4/4] data/index.json kataloğu oluşturuluyor...")
        katalog_path, toplam = rebuild_index_json()

    print("\n" + "=" * 68)
    print(f"TAMAMLANDI! Toplam {toplam} konum `{CIKTI_KLASORU}` klasöründe hazır.")
    print(f"Katalog dosyası: {katalog_path}")
    if tt_bulunamayanlar:
        uniq_eksik = sorted(set(tt_bulunamayanlar))
        print(f"TT'de özel kaydı bulunmayan ({len(uniq_eksik)}): {', '.join(uniq_eksik[:15])}")
    print("=" * 68)

    eksik_tt_tamamla(tt_cities=tt_sehirler, otomatik_merkez=otomatik)


def main():
    if "--otomatik" in sys.argv:
        toplu_indir(tum_ilceler=True, akilli_atla=True, otomatik=True)
        return

    print("=" * 68)
    print("  NAMAZ VAKİTLERİ TEK BETİK VERİ İNDİRİCİ (81 İL + TÜM İLÇELER)")
    print("=" * 68)
    print(f"Çalışma klasörü : {BASE_DIR}")
    print(f"Veri klasörü    : {CIKTI_KLASORU}\n")
    print("1) Tüm Türkiye (81 İl + Tüm İlçeler) — Akıllı Tamamlama (ÖNERİLEN)")
    print("   * Güncel olanları atlar; eksik, yeni yıl veya süresi dolanları indirir.")
    print("2) Tüm Türkiye (81 İl + Tüm İlçeler) — Hepsini Sıfırdan Yenile")
    print("3) Sadece 81 İl Merkezi + Ekstra İlçeler — Akıllı Tamamlama")
    print("4) TT Verisi Eksik Kalanları İncele / Tamamla (Güvenli Onay Modu)")
    print("5) Hızlı Bağlantı ve Zorlu İlçe Eşleştirme Testi")
    print("0) Çıkış")

    try:
        secim = input("\nSeçiminiz (1/2/3/4/5/0): ").strip()
        if secim == "1":
            toplu_indir(tum_ilceler=True, akilli_atla=True, otomatik=False)
        elif secim == "2":
            toplu_indir(tum_ilceler=True, akilli_atla=False, otomatik=False)
        elif secim == "3":
            toplu_indir(tum_ilceler=False, akilli_atla=True, otomatik=False)
        elif secim == "4":
            eksik_tt_tamamla()
        elif secim == "5":
            tek_sehir_testi()
        else:
            print("Çıkış yapıldı.")
    except Exception:
        print("\n" + "!" * 64)
        print("BEKLENMEYEN HATA OLUŞTU (detay aşağıda):")
        print("!" * 64)
        traceback.print_exc()
        print()

    try:
        input("\nKapatmak için Enter'a basın...")
    except EOFError:
        pass


if __name__ == "__main__":
    main()
