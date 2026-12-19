# GDD — Cafe Simulator (by nyxlabs)
### "Online Kafe, Borsa & Mahkeme Ekosistemi"

| Alan | Değer |
|---|---|
| Doküman sürümü | v0.4 (Parçalı Gündüz/Gece Saati, 7/24 Hammadde Tedariki, Adaptif Sidebar) |
| Tarih | 2026-12-19 |
| Odak | Faz 1 Çekirdek MVP + `001_init.sql` (Faz 2–4 yol haritası olarak park edilmiştir.) |
| Tasarım dili | `.agents/skills/nyxlabs-cafe-ui/SKILL.md` (`@nyxlabs-cafe-ui`) |
| Supabase projesi | `Cafe Simulator` (`nyxlabs` organizasyonu altında) |

> **Bağlayıcılık & Simülasyon Notu:** Bu doküman projenin tek gerçek kaynağıdır. Oyundaki tüm para birimleri (`TRY ₺`, `USD $`, `EUR €`), kurlar, krediler ve borsa fiyatları **tamamen oyun içi kurgusal simülasyondur**; gerçek para, ödeme hizmeti veya yatırım tavsiyesi içermez.

---

## 0. Kutsal Kurallar

1. **`biders` (ref `ffeohtcvowhbqmewdbes`) projesine ASLA dokunulmaz.** Uygulama yalnızca `nyxlabs` organizasyonu altındaki ayrı `Cafe Simulator` Supabase projesinde çalışır.
2. Uzak Supabase üzerinde yeni proje açma veya SQL migration çalıştırma öncesinde kullanıcıdan açık onay alınır.
3. Bakiye (`wallets`), stok (`inventories`), kredi puanı (`credit_score`), kredi/haciz (`bank_loans`) ve fiyatlar **yalnızca sunucuda** (`SECURITY DEFINER` RPC / `pg_cron`) değişir. Client hiçbir ekonomik değeri doğrudan yazamaz.
4. **Hızlı Ortak Sunucu Zamanı:** Tek oyunculu durdur/oynat veya kişisel hızlandırma YOKTUR. Tüm oyuncular UTC epoch'a senkronize ortak oyun saatini görür: **Gündüz (08:00–22:00) 1 oyun saati = 6 gerçek sn (84 sn), gece (22:00–08:00) 1 oyun saati = 3 gerçek sn (30 sn); 1 oyun günü = 114 gerçek saniye**. Döviz (USD/EUR) seansı yalnızca oyun saatiyle **09:30 – 18:00** arasında (~51 gerçek sn) açıktır; **kafe hammaddeleri (kahve, süt, şeker, bardak) 7/24 alınıp satılabilir ve günlük işlem hacmi sınırı yoktur.** Çevrimdışı tahsilat/gider birikimi en fazla **10 oyun günü (240 oyun saati = 12 gerçek dakika)** ile sınırlıdır.
5. **Soft-lock'suz haciz:** Borçlunun harcanabilir cüzdan bakiyesi eksiye düşürülüp dükkan kilitlenmez (`wallets.balance >= 0`); vadesi geçen borç ayrı takip edilir ve yeni kafe brüt gelirinin **%50'si** otomatik borca aktarılırken kalan **%50** harcanabilir nakitte kalır.
6. Bu dokümanda tanımsız hiçbir tablo, kolon, RPC, formül veya UI kuralı uydurulmaz (§10).

---

## 1. Proje Vizyonu & Teknoloji Yığını

- **Marka / Proje:** **Cafe Simulator** (by nyxlabs) — *Online Kafe, Borsa & Mahkeme Ekosistemi*.
- **Tür:** Çok oyunculu, gerçek zamanlı kafe işletme + döviz/emtia borsası + kredi/haciz ve sosyal ticaret simülasyonu.
- **Yayın stratejisi:** İlk hafta Web/PWA ile kapalı topluluk testi ("saracak mı?"), haftada 2–3 kısa devlog (TikTok/Reels/Shorts), Faz 3'te Capacitor Android (`.aab`).
- **Onaylı Teknoloji Yığını:**
  - **Frontend:** React + Vite + TypeScript (`strict`) + Tailwind CSS + Zustand + `react-router` + `lightweight-charts` + `lucide-react` + `vite-plugin-pwa` + `Inter` & `JetBrains Mono` fontları.
  - **Backend:** Supabase (PostgreSQL, Auth, RLS, Realtime, Edge Functions, `pg_cron`).
  - **Durum & Cihazlar Arası Mimari:** Zustand store'ları bileşen ağacı dışında yaşar; ekran döndürme veya kırılım değişiminde aktif sekme, onboarding adımı, emir/fiyat/sohbet taslakları sıfırlanmaz. `localStorage` yalnızca UI tercihleri içindir; tüm oyun verisi Supabase'den gelir.
  - **Auth:** Email + Google OAuth + opsiyonel Misafir (`Anonymous Sign-In` → `linkIdentity` ile Google/Email bağlama) + `nyxcafe://auth-callback` deep link hazırlığı. Misafir hesaplar kafe işletebilir ve borsada işlem yapabilir; **banka kredisi çekemez, sohbete yazamaz ve rapor gönderemez.**
  - **Mobil / PWA:** `viewport-fit=cover` (`user-scalable=no` YASAK), `env(safe-area-inset-*)` zorunlu.

---

## 2. Adaptif App Shell (Tek Kod Tabanı, 3 Kırılım)

Tailwind kırılımları: `tablet: 768px`, `desktop: 1280px`. Ayrı sayfa kopyası yazılmaz; aynı bileşenler kırılıma göre yerleşir. Üst barda her zaman canlı **Oyun Günü & Saati (`Gün #X · SS:DD`)**, **Borsa Seans Durumu (`Borsa Açık` / `Borsa Kapalı`)**, **Harcanabilir Nakit (`₺`)**, **Net Durum (`₺`)**, **Kredi Puanı** ve canlı **Döviz/Emtia + Piyasa Haberleri Ticker'ı** yer alır. Her oyun günü tamamlandığında oyuncuyu kilitlemeyen, 6 saniyede otomatik kapanan veya tıklayıp sabitlenebilen **Gün Sonu Özeti** kartı gösterilir.

1. **Dikey — Telefon (`< 768px`):** Üst durum/ticker barı + ortada aktif ekran + altta 5 sabit sekme (`Kafe` · `Borsa` · `Mahkeme` · `Sohbet` · `Şirket`). Dokunma hedefi ≥ 44×44 px.
2. **Yatay — Tablet / Yatay Telefon (`768px – 1279px`):** Solda dikey ikon rayı + çift panel (sol: şube/cüzdan özeti + mini sohbet; sağ: aktif bölüm).
3. **PC Terminal (`≥ 1280px`):** 3 sütunlu terminal (sol: şube, çoklu cüzdan & P&L özeti · orta: canlı döviz/emtia grafiği ve emir/işletme paneli · sağ: canlı sohbet + piyasa akışı).

> **Faz 1 Sekme Kapsamı:** `Kafe` (en üstte Günlük Finans Özeti P&L kartı, canlı müşteri akışı/tahsilat, menü & stok, Eleman Yönetimi, Ekipman Yükseltme), `Borsa` (09:30–18:00 seans kontrolü, canlı piyasa haberleri, USD/EUR + 4 emtia grafik & al-sat), `Mahkeme` (Faz 2 kilitli önizleme kartı), `Sohbet` (Genel & Piyasa kanalları + raporla/engelle), `Şirket` (`Finans & Kredi` alt sekmesinde TRY/USD/EUR cüzdanlar ve TL Banka Kredisi; `Hareket Geçmişi` alt sekmesinde ham muhasebe defteri).

---

## 3. Açılış Hikâyesi (3 Adımlı Onboarding) & İstanbul Semtleri

Yeni oyuncu ilk girişte (`profiles.onboarding_completed_at IS NULL`) 3 adımlı kurulum akışından geçer; tüm seçim `complete_onboarding` RPC'si ile tek atomik transaction'da işlenir:

1. **Adım 1 — İstifa & Kafe Kuruluşu:** Kurumsal işten istifa metni, Kafe adı (3–32 karakter), kullanıcı adı kontrolü ve kullanım şartları onayı.
2. **Adım 2 — Sermaye & Cüzdan Açılışı (`TRY` / `USD` / `EUR`):** Eşit başlangıç özsermayesi (**1.250.000,00 ₺** net servet) ile iki seçenek:
   - **(A) Kendi Yağında Kavrul (`bootstrapped`):** `1.250.000,00 ₺` borçsuz birikim (`0 ₺` borç).
   - **(B) Akrabadan Destek Al (`family_backed`):** `1.750.000,00 ₺` nakit (`1.250.000,00 ₺` birikim + `500.000,00 ₺` 7 gün vadeli, toplam %4 düşük faizli = `520.000,00 ₺` geri ödemeli akraba borcu; vadesinde ödenmezse `credit_score` **−120** düşer ve %50 gelir haczi başlar).
3. **Adım 3 — Şehir & İlk Şube Seçimi (İstanbul — 5 Başlangıç Semti):**
   Şema `cities` ve `districts` tablolarıyla Türkiye'nin diğer illerine genişlemeye hazırdır; Faz 1'de `istanbul` aktiftir. Seçilen semtin gerçekçi açılış giderleri nakitten düşülür ve başlangıç stoğu `inventories` tablosuna yüklenir:

| Semt Kodu | Semt Adı | Toplam Açılış | Gider Dökümü (Depozito+İlk Kira / Tadilat / Ekipman / İlk Stok) | Aylık Kira / Personel | Saatlik Baz Müşteri (`D`) | Fiyat Hassasiyeti (`S`) | Hafta İçi / Sonu Çarpanı | Bilgi Etiketi |
|---|---|---|---|---|---|---|---|---|
| `uskudar` | Üsküdar | **750.000 ₺** | 180k / 260k / 250k / 60k ₺ | 60k / 90k ₺ | 18 | 1,05 | 1,00 / 1,05 | Kira makul, vapur ve mahalle akışı sabit, güvenli başlangıç. |
| `besiktas` | Beşiktaş | **950.000 ₺** | 255k / 335k / 290k / 70k ₺ | 85k / 115k ₺ | 26 | 1,40 | 1,05 / 1,10 | Öğrenci yoğun, sürümden kazandırır, yüksek fiyat sevmez. |
| `kadikoy_moda` | Kadıköy / Moda | **1.150.000 ₺** | 330k / 400k / 340k / 80k ₺ | 110k / 135k ₺ | 22 | 0,75 | 0,95 / 1,25 | 3. nesil kahve kitlesi, kâr marjı yüksek, rekabet sert. |
| `beyoglu_karakoy` | Beyoğlu / Karaköy | **1.350.000 ₺** | 435k / 465k / 360k / 90k ₺ | 145k / 155k ₺ | 30 | 0,85 | 1,05 / 1,20 | Kiralar pahalı ama turist ve ayak trafiği durmaz. |
| `maslak` | Maslak | **1.500.000 ₺** | 495k / 515k / 390k / 100k ₺ | 165k / 170k ₺ | 34 | 0,65 | 1,30 / 0,45 | Hafta içi plaza yoğunluğu ve sepet tutarı yüksek, hafta sonu sakin. |

> *Not:* Seçenek A (`1.250.000 ₺`) ile Üsküdar, Beşiktaş ve Kadıköy/Moda borçsuz açılabilir; Beyoğlu/Karaköy ve Maslak için Seçenek B (`1.750.000 ₺`) gerekir.

---

## 4. Ekonomi, Döviz/Emtia Borsası, Kredi & Haciz Kuralları

### 4.1 Para Birimleri & Göstergeler
- Para birimleri (`currency_code`): `TRY` (`₺`), `USD` (`$`), `EUR` (`€`). Tutarlar `numeric(16,2)`, birim fiyat/kurlar `numeric(12,4)`.
- **Harcanabilir Nakit:** `wallets` tablosundaki `TRY` (ve döviz) bakiyeleridir; **her zaman `≥ 0`**.
- **Net Durum (`₺`):** `TRY_bakiye + (USD_bakiye × USD_mid_rate) + (EUR_bakiye × EUR_mid_rate) − Toplam_Borç`.
  - `Toplam_Borç = aktif/icradaki bank_loans.remaining_total toplamı + cafe_branches.unpaid_opex_try toplamı`.
  - `Net Durum < 0` olduğunda (borç tüm nakit ve döviz varlığını aştığında) UI'da kırmızı (`#f87171`) eksi değer ve **"BATTINIZ / İCRA"** uyarısı gösterilir; ancak dükkan çalışmaya devam eder.

### 4.2 Hızlı Oyun Saati, Kafe İşletimi, Eleman, Ekipman & Günlük P&L
- **Zaman Eşlemesi (`game_clock_config`, parçalı):** gündüz `08:00–22:00` = 6 sn/saat, gece `22:00–08:00` = 3 sn/saat, `1 oyun günü = 114 gerçek saniye` (`private.compute_game_clock`, `cumulative_game_hours`). Gün numarası ve `SS:DD` tüm oyuncularda `epoch_utc` üzerinden aynıdır. `(game_day - 1) % 7 < 5` hafta içi, son 2 gün hafta sonudur.
- **Saatlik Yoğunluk Eğrisi (24 saat ortalaması = 1,00):** Gece (`00–07`): `0,25×` · Sabah Kahve Akını (`07–11`): `1,65×` · Öğle Yoğunluğu (`11–15`): `1,45×` · Öğleden Sonra (`15–18`): `1,25×` · Akşam (`18–22`): `1,30×` · Kapanış (`22–24`): `0,45×`.
- **Tahsilat (`collect_cafe_revenue`):** Aktif oturumda her ~6 gerçek saniyede (2 oyun saati) ve gün değişiminde otomatik/manuel çalışır; iki çağrı arası min. **3 gerçek saniye** (`RATE_LIMITED`), çevrimdışı birikim tavanı **240 oyun saati (10 oyun günü = 12 gerçek dakika)**.
- **Menü Kataloğu:** `espresso` (`p_ref = 95 ₺`, pay `0,30`), `latte` (`p_ref = 135 ₺`, pay `0,50`), `syrup_latte` (`p_ref = 160 ₺`, pay `0,20`).
- **Eleman Yönetimi (`branch_staff` — `hire_staff` / `fire_staff`):**
  - `barista` (Barista, maks. 4, şube açılışında 1 adet hazır): İşe alım `15.000 ₺`, maaş `1.200 ₺/oyun günü`; 0 baristada hız `0,75×`, 1 baristada `1,00×`, ek her barista `+%18` satış hızı ve servis kapasitesi sağlar.
  - `waiter` (Garson, maks. 4): İşe alım `12.000 ₺`, maaş `950 ₺/oyun günü`; her garson `+%12` müşteri akışı ve `+%4` ciro/sepet katkısı sağlar.
  - `manager` (Şube Müdürü, maks. 1): İşe alım `35.000 ₺`, maaş `2.400 ₺/oyun günü`; `+%20` ekip verimi ve `−%10` hammadde fire/maliyet avantajı sağlar.
- **Ekipman Yükseltmeleri (`branch_upgrades` — `upgrade_branch_equipment`, her biri Seviye 0..3):**
  - `espresso_machine` (Çift Kazanlı Espresso Makinesi — `85k / 190k / 360k ₺`): seviye başına `+%15` çekim hızı & kapasite.
  - `seating_decor` (Dekorasyon & Oturma Kapasitesi — `95k / 210k / 400k ₺`): seviye başına `+%14` müşteri çekimi & fiyat hassasiyetinde yumuşama.
  - `smart_grinder` (Hassas Öğütücü & Süt Sistemi — `65k / 145k / 280k ₺`): seviye başına `+%5` talep & `−%6` hammadde fire/maliyet tasarrufu.
  - `pos_kiosk` (Hızlı Sipariş & Gel-Al Tezgâhı — `75k / 165k / 310k ₺`): zirve saatlerde (`07–15` ve `18–22`) seviye başına `+%16` ek müşteri dönüşümü.
- **Günlük P&L Kalemleri:** Günlük Brüt Satış (`cafe_revenue`), Hammadde Maliyeti (`COGS`), Günlük Kira (`districts.monthly_rent / 30`, oyun saatine oransal), Eleman Maaşları (`aktif kadro günlük maaş toplamı`, oyun saatine oransal) ve Net Kâr/Zarar.

### 4.3 Canlı Döviz & Emtia Borsası (09:30–18:00 Seansı, Oynak NPC & Piyasa Haberleri)
- **Seans Kuralı:** Yalnızca `buy_fx` / `sell_fx` (USD/EUR) oyun saatiyle **09:30 – 18:00** dışında `MARKET_CLOSED` döner. `buy_commodity` / `sell_commodity` 7/24 açıktır; emtia fiyatı seans dışında daha sakin hareket eder.
- **Canlı Fiyat & Haber Motoru (`private.market_tick` + `public.pulse_market`):**
  - `pg_cron` her 1 dakikada (`* * * * *`) yedek tick çalıştırır; ayrıca seans açıkken istemciler `pulse_market()` RPC'sini çağırır (sunucu tarafı `3,5 sn` kilitli throttle sayesinde çok oyunculuda çift tick oluşmaz).
  - Tek oyuncu varken bile sentetik NPC alım/satım hacmi, trend/momentum + mean-reversion ile hissedilir (`%0,8 – %4,5`) fiyat hareketleri üretilir; yeni oyun gününe geçildiğinde `day_open` değerleri o gün için sıfırlanır (±%30 günlük devre kesici).
  - Rastgele piyasa haberleri (`market_news`, ör. *"Brezilya'da don: İthal çekirdek +%9"*, *"Çiğ süt referans fiyatına zam"*) fiyatı gerçek zamanlı etkiler; üst ticker'da, Borsa ekranında ve Gün Sonu Özeti kartında (*Günün Olayı*) gösterilir.

### 4.4 TL Banka Kredisi, Kredi Puanı & Soft-Lock'suz Haciz
- **`credit_score` (`0 – 1000`, başlangıç `500`):**
  - Zamanında/erken kapatılan kredi (`principal ≥ 50.000 ₺` ve en az 24 saat açık kalmışsa, haftada maks. `+30`): **+15**.
  - Vadesi geçen kredi (banka veya akraba borcu temerrüdü): **−120**.
  - Moderatör onaylı haklı içerik raporu: **−25**.
- **Banka Kredisi Şartları (`take_bank_loan`):**
  - Yalnızca kayıtlı (misafir olmayan), **hesap yaşı ≥ 24 saat** ve **`lifetime_revenue ≥ 50.000 ₺`** olan oyuncular (`ACCOUNT_TOO_NEW`).
  - İcrada (`in_enforcement`) borcu olan veya 2 aktif banka kredisi bulunan yeni kredi çekemez (`LOAN_LIMIT_EXCEEDED`).
  - Vade seçenekleri: `3`, `7` veya `14` gün. Minimum anapara: `25.000 ₺`.
  - Üst limit: `min(kademe_tavanı, max(150.000 ₺, lifetime_revenue × 1,50))`.

| `credit_score` | Aktif Banka Anapara Tavanı | Günlük Faiz (`bps`/gün) |
|---|---|---|
| `0 – 299` | Kredi çekemez (`0 ₺`) | — |
| `300 – 499` | `250.000 ₺` | `120` (%1,20/gün) |
| `500 – 699` | `600.000 ₺` | `90` (%0,90/gün) |
| `700 – 849` | `1.250.000 ₺` | `65` (%0,65/gün) |
| `850 – 1000` | `2.500.000 ₺` | `45` (%0,45/gün) |

- **Erken Ödeme (`repay_bank_loan`):** Kısmi veya tam ödeme desteklenir. Vadesi geçmemiş (`active`) bir banka/akraba kredisi vadesinden önce **tamamen** kapatılırsa yalnızca geçen tam gün (`en az 1 gün`) üzerinden faiz alınır; kalan günlerin faizi silinir. Ödeme tutarı defterde önce `loan_interest`, sonra `loan_principal_repayment` olarak ayrıştırılır.
- **Soft-Lock'suz Haciz Akışı:**
  1. Vadesi dolan kredi `private.process_due_bank_loans()` ile `in_enforcement` durumuna alınır ve `credit_score` −120 düşer.
  2. Sonraki her `collect_cafe_revenue` çağrısında brüt gelirin (`G`) **%50'si** (`min(round(G × 0,50, 2), toplam_icra_borcu)`) otomatik olarak en eski icradaki borca aktarılır (`loan_interest` → `loan_principal_repayment` → varsa `unpaid_opex_try`); kalan **%50** oyuncunun harcanabilir `TRY` cüzdanına girer.
  3. Dönemin kira ve personel gideri harcanabilir nakitten tahsil edilir; ancak icra aktifken tahsilattan oyuncuya kalan harcanabilir payın sıfırlanıp dükkanı kilitlememesi için cüzdanın karşılayamadığı kısım `cafe_branches.unpaid_opex_try` borcuna eklenir (yoktan para üretilmez; Net Durum birebir düşer ve sonraki gelirlerden tahsil edilir).
- **Yan Hesap Koruması:** Oyuncular arası doğrudan para veya stok transferi **YOKTUR**. (v0.4: günlük borsa hacmi sınırı kaldırılmıştır; oyuncular arası transfer yasağı geçerlidir.)

---

## 5. Faz 1 Veri Modeli (`001_init.sql`)

### 5.1 Enum Tipleri
- `app_role`: `'player'`, `'admin'`
- `currency_code`: `'TRY'`, `'USD'`, `'EUR'`
- `onboarding_choice`: `'bootstrapped'`, `'family_backed'`
- `commodity_code`: `'coffee'`, `'milk'`, `'sugar'`, `'cups'`
- `market_asset_type`: `'commodity'`, `'fx'`
- `loan_kind`: `'bank'`, `'family'`
- `loan_status`: `'active'`, `'repaid'`, `'in_enforcement'`, `'settled'`
- `chat_channel`: `'general'`, `'market'`
- `report_reason`: `'spam'`, `'harassment'`, `'hate'`, `'sexual'`, `'scam'`, `'other'`
- `report_status`: `'pending'`, `'actioned'`, `'dismissed'`
- `ledger_account_kind`: `'user'`, `'system'`
- `system_account`: `'starting_grants'`, `'family_lender'`, `'bank_lending'`, `'branch_setup'`, `'npc_market'`, `'npc_fx'`, `'cafe_customers'`, `'operating_costs'`, `'fees_sink'`, `'admin'`
- `staff_role`: `'barista'`, `'waiter'`, `'manager'`
- `upgrade_code`: `'espresso_machine'`, `'seating_decor'`, `'smart_grinder'`, `'pos_kiosk'`
- `ledger_entry_type`: `'starting_grant'`, `'family_loan_disbursement'`, `'branch_setup_deposit_rent'`, `'branch_setup_renovation'`, `'branch_setup_equipment'`, `'branch_opening_stock'`, `'commodity_buy'`, `'commodity_sell'`, `'fx_buy'`, `'fx_sell'`, `'trade_commission'`, `'cafe_revenue'`, `'rent_cost'`, `'staff_cost'`, `'staff_hire_fee'`, `'equipment_upgrade'`, `'opex_arrears_settlement'`, `'loan_disbursement'`, `'loan_principal_repayment'`, `'loan_interest'`, `'admin_adjustment'`

### 5.2 Tablolar (Tümü RLS Aktif)
1. **`cities`**: `code` (PK, `'istanbul'`), `name_tr`, `country_code`, `is_active`, `sort_order`.
2. **`districts`**: `code` (PK), `city_code` (FK → `cities`), `name_tr`, `tagline_tr`, `setup_deposit_rent`, `setup_renovation`, `setup_equipment`, `setup_initial_stock`, `initial_stock` (`jsonb`), `monthly_rent`, `monthly_staff_cost`, `base_hourly_customers`, `price_sensitivity`, `weekday_multiplier`, `weekend_multiplier`, `is_active`, `sort_order`.
3. **`profiles`**: `id` (PK, FK → `auth.users` CASCADE), `username` (UNIQUE), `role` (`app_role`), `credit_score` (`0..1000`, default `500`), `lifetime_revenue` (`≥ 0`), `onboarding_choice`, `onboarding_completed_at`, `terms_accepted_at`, `muted_until`, `username_changed_at`, `created_at`, `updated_at`.
4. **`wallets`**: PK `(user_id, currency)`, `balance numeric(16,2) NOT NULL DEFAULT 0 CHECK (balance >= 0)`, `updated_at`.
5. **`cafes`**: `id` (PK), `owner_id` (UNIQUE FK → `profiles`), `name` (3–32 krk), `created_at`.
6. **`cafe_branches`**: `id` (PK), `cafe_id` (FK → `cafes`), `city_code` (FK → `cities`), `district_code` (FK → `districts`), UNIQUE `(cafe_id, district_code)`, `menu_prices` (`jsonb`), `demand_carry` (`jsonb`), `unpaid_opex_try` (`≥ 0`), `last_collected_at`, `created_at`.
7. **`fx_rates`**: `currency` (PK, `'USD'|'EUR'`), `name_tr`, `base_rate`, `mid_rate`, `day_open_rate`, `liquidity_depth`, `reversion_rate`, `max_order_amount`, `updated_at` (`mid_rate` günlük ±%30 bandında).
8. **`market_commodities`**: `code` (PK), `name_tr`, `unit_label`, `base_price`, `fx_reference_currency` (NULL veya `'USD'`), `fx_base_price`, `mid_price`, `day_open_price`, `liquidity_depth`, `reversion_rate`, `max_order_qty`, `updated_at` (`mid_price` günlük ±%30 bandında).
9. **`inventories`**: PK `(user_id, commodity)`, `quantity` (`0..10000`), `avg_unit_cost` (`≥ 0`), `updated_at`.
10. **`market_price_history`**: PK `(asset_type, symbol, bucket_start)`, `open`, `high`, `low`, `close`, `volume_buy`, `volume_sell`.
11. **`bank_loans`**: `id` (PK), `user_id` (FK → `profiles`), `loan_kind`, `principal`, `daily_rate_bps`, `term_days`, `scheduled_interest`, `total_due`, `principal_paid`, `interest_paid`, `remaining_total` (`≥ 0`), `status`, `due_at`, `repaid_at`, `enforcement_started_at`, `created_at`, `updated_at`.
12. **`ledger_entries`**: Değiştirilemez çift kayıtlı defter (`BEFORE UPDATE OR DELETE` trigger ile korumalı). Her `(tx_id, currency)` çifti için `SUM(amount) = 0`.
13. **`chat_messages`**: `id`, `channel`, `user_id`, `body`, `is_hidden`, `hidden_reason`, `created_at`.
14. **`message_reports`**: `id`, `reporter_id`, `target_message_id`, `reason`, `note`, `status`, `reviewed_by`, `reviewed_at`, `created_at`.
15. **`user_blocks`**: PK `(blocker_id, blocked_id)`, `created_at` (client yalnızca kendi engel kaydını INSERT/DELETE edebilir).
16. **`game_clock_config`**: Tek satır (`id=1`), `epoch_utc`, `real_seconds_per_game_hour` (`3.00`), `market_open_minute` (`570`), `market_close_minute` (`1080`), `last_reset_game_day`, `last_market_pulse_at`, `market_bias` (`jsonb`).
17. **`market_news`**: `id`, `game_day`, `game_time_label`, `asset_type`, `symbol`, `headline_tr`, `impact_pct`, `created_at`.
18. **`branch_staff`**: PK `(branch_id, role)`, `count`, `updated_at`.
19. **`branch_upgrades`**: PK `(branch_id, upgrade_code)`, `level` (`0..3`), `updated_at`.

---

## 6. Güvenlik, RPC Kataloğu & UGC Moderasyon

- **RLS & Yetki:** `user_blocks` dışındaki hiçbir tabloya client doğrudan INSERT/UPDATE/DELETE yapamaz. `profiles` tablosunda diğer oyuncular yalnızca genel alanları (`id, username, credit_score, created_at`) okuyabilir. Tüm RLS politikaları `(select auth.uid())` kalıbını kullanır ve tüm FK kolonları indekslidir.
- **Kilit Sırası (Deadlock Koruması):** `fx_rates` → `market_commodities` → `profiles` → `wallets` → `inventories` → `cafe_branches` → `bank_loans`. Tüm ekonomik RPC'ler `SECURITY DEFINER`, `SET search_path = ''` ve `SELECT ... FOR UPDATE` ile çalışır.
- **Faz 1 Oyuncu & Admin RPC'leri:**
  - `get_server_time()`, `get_game_clock()`, `pulse_market()`, `get_my_state()`
  - `complete_onboarding(p_cafe_name, p_choice, p_city_code, p_district_code, p_username)`
  - `set_username(p_username)`, `accept_terms()`
  - `buy_commodity(p_commodity, p_quantity, p_max_total)`, `sell_commodity(p_commodity, p_quantity, p_min_total)`
  - `buy_fx(p_currency, p_amount, p_max_try_total)`, `sell_fx(p_currency, p_amount, p_min_try_total)`
  - `set_menu_prices(p_branch_id, p_prices)`, `collect_cafe_revenue(p_branch_id)`
  - `hire_staff(p_branch_id, p_role)`, `fire_staff(p_branch_id, p_role)`, `upgrade_branch_equipment(p_branch_id, p_upgrade_code)`
  - `take_bank_loan(p_principal, p_term_days)`, `repay_bank_loan(p_loan_id, p_amount)`
  - `send_chat_message(p_channel, p_body)`, `report_content(p_message_id, p_reason, p_note)`, `admin_review_report(p_report_id, p_action, p_mute_hours)`
- **Sunucu İç / Cron Fonksiyonları (`private` şeması):** `handle_new_user()`, `process_due_bank_loans()`, `market_tick()`, `daily_reset()`, `prune_old_data()`, `contains_banned_terms(text)`.
- **UGC Moderasyon:** URL/link ve yasaklı kelime filtresi (`CONTENT_REJECTED`), kanal bazlı rate-limit (`general` 3 sn / dk'da 15; `market` 60 sn), 3 farklı raporda otomatik gizleme (`auto_reports`), kullanıcı engelleme ve admin mute.
- **Standart Hata Kodları:** `AUTH_REQUIRED`, `ANON_NOT_ALLOWED`, `ONBOARDING_REQUIRED`, `ALREADY_ONBOARDED`, `ACCOUNT_TOO_NEW`, `TERMS_REQUIRED`, `FORBIDDEN`, `NOT_FOUND`, `INVALID_STATE`, `INVALID_AMOUNT`, `INSUFFICIENT_FUNDS`, `INSUFFICIENT_STOCK`, `CAPACITY_EXCEEDED`, `ORDER_TOO_LARGE`, `SLIPPAGE_EXCEEDED`, `DAILY_LIMIT_EXCEEDED`, `INVALID_PRICE`, `RATE_LIMITED`, `CONTENT_REJECTED`, `MUTED`, `CREDIT_SCORE_TOO_LOW`, `LOAN_LIMIT_EXCEEDED`, `MARKET_CLOSED`, `STAFF_LIMIT_REACHED`, `MAX_LEVEL_REACHED`.

---

## 7. Tasarım Dili (Özet)

Bağlayıcı tüm kurallar `.agents/skills/nyxlabs-cafe-ui/SKILL.md` (`@nyxlabs-cafe-ui`) içindedir: arka plan `#0c0c0d`, yüzeyler `#141416` / `#1c1c1f`, border `#2a2a2e`, vurgu espresso/bakır `#d4a373`, kâr/zarar yalnızca `#4ade80` / `#f87171`, `Inter` + `JetBrains Mono` (`tabular-nums`), 4–8px keskin köşe; gradient, aşırı yuvarlak kart ve dekoratif gölge YASAK.

---

## 8. Gelecek Güncellemeler (Yol Haritası — Park Edilmiş Başlıklar)

- **Faz 2:** Vadeli mevduat (TRY/DTH), oyuncu borç sözleşmeleri & teminat, Konkordato, Canlı Mahkeme + Admin Hakim Paneli, Tekel/manipülasyon cezaları, cache'li LLM olay/dava anlatıları (mali hüküm tamamen deterministik RPC).
- **Faz 3:** Halka arz (IPO), temettü, %51 hisseyle devralma (M&A), Gram Altın, gayrimenkul/dükkan satın alma ve kiralama, vergi/enflasyon/kira artışı, online sipariş platformları & kurye filosu, Türkiye takvimi olayları, Push bildirimler (FCM+Web Push), AdMob SSV dengeli ödüllü reklam (`ad_reward_claims`, günde max 3), Capacitor Android (`.aab`).
- **Faz 4:** Merkez ofis, kahve kavurma atölyesi, merkez mutfak, lojistik depo, barista okulu, sahil & çok katlı konsept kafeler, C-level yöneticiler (CFO/COO), kişisel vs. şirket kasası, Franchise/Holding ve Jüri kurulu.

---

## 9. Kesin Non-Goals & Anti-Hallucination Kuralı

- **Kesin Non-Goals:** Tek oyunculu 2x hız / durdur-oynat, dükkanı kilitleyen eksi harcanabilir cüzdan (soft-lock), doğrudan oyuncudan oyuncuya para/stok hediyesi, sabit dev nakit reklam ödülü veya interstitial reklam, LLM'in doğrudan para/ceza belirlemesi.
- **Anti-Hallucination:** Bu dokümanda tanımsız hiçbir tablo, kolon, enum, RPC, ekonomi formülü veya UI kuralı uydurulmaz; değişiklik gerektiğinde önce kullanıcıya sorulur ve `GDD.md` güncellenir.
