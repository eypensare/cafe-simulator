---
name: nyxlabs-cafe-ui
description: Cafe Simulator (by nyxlabs) bağlayıcı "Mat Tycoon" tasarım dili ve UI kontrol listesi (mat koyu zemin, altın vurgu, sıfır AI-slop). CafeSimulator'da herhangi bir ekran, bileşen, layout, renk, tipografi, grafik, form veya Tailwind sınıfı yazarken/incelerken MUTLAKA kullan. "@nyxlabs-cafe-ui" ile çağrılır.
---

# nyxlabs-cafe-ui — Mat Tycoon Tasarım Dili (v0.4)

`GDD.md` ile çelişki olursa **GDD kazanır**; çelişkiyi kullanıcıya bildir, önce GDD'yi güncelle.

## Nasıl çağrılır
- `@nyxlabs-cafe-ui bu ekranı kontrol listesine göre incele` veya `@nyxlabs-cafe-ui Borsa panelini yaz`.
- UI kodu yazmadan önce bu dosya okunur; teslimden önce §6 kontrol listesi tek tek doğrulanır ve kısaca raporlanır.
- Tanımsız renk/radius/gölge/font gerekiyorsa uydurma, kullanıcıya sor.

## Karakter
Mobil tycoon oyunu hissi: **mat, sıcak, okunaklı, dokunmatik dostu.** Sayılar kahramandır. Ton: kısa Türkçe oyun/piyasa dili.

## 1. Renk Tokenları (`src/index.css` `@theme`)
| Token | Hex | Kullanım |
|---|---|---|
| `bg` | `#101218` | Uygulama zemini |
| `surface` | `#191C24` | Kart, HUD, dock, sidebar |
| `surface-2` | `#222632` | İç yüzey, input, hover |
| `border` | `border-white/10` | Tüm ince kenarlıklar |
| `accent` | `#F2C94C` | Altın: birincil buton, aktif Ana Ekran, nakit hapı |
| `profit` | `#34D399` | Alış, kâr, artış, Borsa sekmesi |
| `loss` | `#F87171` | Satış, zarar, eksi Net Durum |
| `info` | `#38BDF8` | Şirket sekmesi, personel |
| `social` | `#A78BFA` | Sohbet sekmesi |
| `warm` | `#FB923C` | Stok & Tedarik, akşam |
| `text` / `text-muted` / `text-faint` | `#F3F4F6` / `#9CA3AF` / `#6B7280` | Metin |

Tokenlar dışında hex/varsayılan Tailwind rengi yok (illüstrasyon SVG'si hariç).

## 2. Tipografi
`Inter` 400–700. Tüm para/borsa/stok sayılarında `tabular-nums whitespace-nowrap`. Para biçimi `tr-TR`: `1.250.000,00 ₺`, `−145.000,00 ₺`.

## 3. Şekil & Derinlik
Kart `rounded-2xl`, buton/input `rounded-xl`/`rounded-lg`, hap `rounded-full`. Derinlik yüzey tonu + `border-white/10`. **`shadow-*`, `backdrop-blur`, glassmorphism, neon glow, gradient YASAK.**

## 4. Adaptif Navigasyon
- **Mobil & tablet (`< lg`, 1024px):** alt sabit dock (4 sekme: Ana Ekran, Borsa, Şirket, Sohbet), `lg:hidden`, içerik `pb-24`, safe-area padding.
- **Laptop & masaüstü (`≥ lg`):** alt dock gizli; solda dar mat sidebar (`hidden lg:flex`, ikon + etiket, aktif sekme kendi renginde çerçeveli).
- Üst HUD tek satır: şube + `Gün #X`, canlı saat (gündüz güneş / gece ay), `Borsa Açık/Kapalı`, altın `₺` nakit hapı.
- Kayan ticker yalnızca Borsa ekranında.

## 5. Oyun Kuralları (UI'ya yansıyan)
- Saat: gündüz 08–22 = 6 sn/saat, gece 22–08 = 3 sn/saat, gün = 114 sn. Döviz seansı 09:30–18:00 (~51 sn).
- Kafe hammaddeleri **7/24** alınır (`7/24` rozeti); yalnızca USD/EUR seansa tabidir. Stok & Tedarik modalında `+250 / +1.000 Al` hızlı butonları bulunur.
- Borsa Al butonu `profit`, Sat butonu `loss` (mat tycoon dili).

## 6. Ekran Kontrol Listesi
1. [ ] Yalnızca §1 tokenları; blur/gölge/gradient/glow yok.
2. [ ] Para/borsa sayıları `tabular-nums whitespace-nowrap`, `₺ $ €` sembollü.
3. [ ] Harcanabilir Nakit ve Net Durum görünür; eksi Net Durum `loss` + `Battınız!`.
4. [ ] Mobilde yatay taşma yok (360px); laptopta (768–900px yükseklik) Borsa kaydırmasız.
5. [ ] Mobil/tablet alt dock, laptop/masaüstü sol sidebar; döndürmede sekme/taslak korunur (Zustand).
6. [ ] Dokunma hedefi mobilde ≥ 44px (laptopta kompakt ≥ 34px); hover/`active:scale` mikro-etkileşim var.
7. [ ] Safe-area padding'leri; ikon butonlarda Türkçe `aria-label`; focus görünür; `prefers-reduced-motion`.
8. [ ] Yükleniyor/boş/hata/kilitli durumları; RPC hataları Türkçe.
9. [ ] Bir görünümde en fazla 1 dolu altın birincil buton ağırlığı; metinler kısa, emoji'siz.
10. [ ] GDD'de tanımsız özellik/veri gösterilmiyor.
