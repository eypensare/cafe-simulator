import { useEffect, useState } from 'react';
import { formatInt, formatMoney } from '../../lib/format';

interface FloatingSale {
  id: number;
  amount: number;
  cups: number;
  offsetX: number;
}

interface CafeFacadeArtProps {
  hour: number;
  cafeName: string;
  lastRevenue: number;
  lastCups: number;
  tickKey: string;
  upgradeLevelTotal: number;
}

export function CafeFacadeArt({
  hour,
  cafeName,
  lastRevenue,
  lastCups,
  tickKey,
  upgradeLevelTotal,
}: CafeFacadeArtProps) {
  const [popups, setPopups] = useState<FloatingSale[]>([]);

  const isNight = hour >= 22 || hour < 7;
  const isDusk = hour >= 18 && hour < 22;
  const isMorning = hour >= 7 && hour < 11;
  const isLit = isNight || isDusk;

  useEffect(() => {
    if (!tickKey || lastRevenue <= 0) return;
    const id = Date.now();
    const offsetX = 28 + Math.round(Math.random() * 44);
    setPopups((prev) => [
      ...prev.slice(-3),
      { id, amount: lastRevenue, cups: lastCups, offsetX },
    ]);
    const timer = window.setTimeout(() => {
      setPopups((prev) => prev.filter((p) => p.id !== id));
    }, 2400);
    return () => window.clearTimeout(timer);
  }, [tickKey, lastRevenue, lastCups]);

  const skyFill = isNight
    ? '#0D1220'
    : isDusk
      ? '#232036'
      : isMorning
        ? '#284569'
        : '#233C5E';
  const skylineFill = isNight ? '#151B2E' : isDusk ? '#1C1B2D' : '#1B2D47';
  const windowFill = isLit ? '#F2C94C' : '#354B68';
  const windowHighlight = isLit ? '#FDE68A' : '#516E92';
  const wallFill = '#222736';
  const wallTrim = '#2F364A';

  return (
    <div className="relative overflow-hidden rounded-xl border border-white/10 bg-bg">
      <svg
        viewBox="0 0 360 176"
        className="block h-[164px] w-full tablet:h-[180px]"
        role="img"
        aria-label={`${cafeName} 2D kafe cephesi`}
      >
        {/* Mat Gökyüzü */}
        <rect width="360" height="176" fill={skyFill} />

        {/* Gündüz Güneş & Bulut / Gece Ay & Yıldızlar */}
        {isNight ? (
          <g>
            <circle cx="46" cy="28" r="11" fill="#F2C94C" />
            <circle cx="51" cy="25" r="9.5" fill={skyFill} />
            <circle cx="94" cy="20" r="1.5" fill="#F3F4F6" opacity="0.85" />
            <circle cx="136" cy="30" r="1.2" fill="#F3F4F6" opacity="0.7" />
            <circle cx="210" cy="18" r="1.6" fill="#F2C94C" opacity="0.9" />
            <circle cx="268" cy="28" r="1.3" fill="#F3F4F6" opacity="0.8" />
            <circle cx="314" cy="20" r="1.5" fill="#F3F4F6" opacity="0.75" />
            <circle cx="336" cy="42" r="1.1" fill="#F3F4F6" opacity="0.6" />
          </g>
        ) : (
          <g>
            <circle
              cx={isDusk ? '302' : isMorning ? '56' : '180'}
              cy={isDusk ? '42' : isMorning ? '32' : '22'}
              r="13"
              fill={isDusk ? '#FB923C' : '#F2C94C'}
            />
            <rect x="88" y="22" width="44" height="10" rx="5" fill="#FFFFFF" opacity="0.15" />
            <rect x="236" y="18" width="52" height="11" rx="5.5" fill="#FFFFFF" opacity="0.13" />
          </g>
        )}

        {/* Arka Plan İstanbul Silüeti */}
        <path
          d="M0 138 L0 102 L24 102 L24 88 L54 88 L54 108 L76 108 L76 138 Z"
          fill={skylineFill}
        />
        <path
          d="M284 138 L284 94 L310 94 L310 82 L338 82 L338 100 L360 100 L360 138 Z"
          fill={skylineFill}
        />

        {/* Sokak Lambası (Sol Kaldırım) */}
        <rect x="38" y="76" width="3" height="62" fill="#394156" />
        <path d="M39 76 L50 76 L52 81 L37 81 Z" fill="#4A546E" />
        <circle
          cx="45"
          cy="83"
          r="3.2"
          fill={isLit ? '#F2C94C' : '#9CA3AF'}
        />
        {isLit && (
          <polygon
            points="39,84 51,84 60,138 30,138"
            fill="#F2C94C"
            opacity="0.08"
          />
        )}

        {/* Kaldırım & Bordür Taşı */}
        <rect x="0" y="138" width="360" height="38" fill="#161922" />
        <rect x="0" y="138" width="360" height="2.5" fill="#2B3142" />
        <rect x="0" y="166" width="360" height="10" fill="#12141C" />

        {/* Kafe Ana Binası & Çatı Kornişi */}
        <rect
          x="76"
          y="46"
          width="208"
          height="92"
          rx="5"
          fill={wallFill}
          stroke="#384056"
          strokeWidth="1.5"
        />
        <rect x="71" y="40" width="218" height="9" rx="3" fill={wallTrim} />
        <rect x="76" y="49" width="208" height="2" fill="#181C26" />

        {/* Yan Sütun Detayları */}
        <rect x="78" y="51" width="6" height="86" fill="#282E40" />
        <rect x="276" y="51" width="6" height="86" fill="#282E40" />

        {/* Ana Tabela */}
        <rect
          x="110"
          y="53"
          width="140"
          height="18"
          rx="4"
          fill="#141720"
          stroke="#F2C94C"
          strokeWidth="1.3"
        />
        <circle cx="117" cy="62" r="1.5" fill="#F2C94C" />
        <circle cx="243" cy="62" r="1.5" fill="#F2C94C" />
        <text
          x="180"
          y="65.5"
          textAnchor="middle"
          fill="#F2C94C"
          fontSize="9.2"
          fontWeight="700"
          letterSpacing="0.4"
          fontFamily="Inter, sans-serif"
        >
          {(cafeName || 'CAFE SIMULATOR').slice(0, 18).toUpperCase()}
        </text>

        {/* Çizgili Kafe Tentesi & Saçak */}
        <g>
          <rect x="82" y="75" width="196" height="13" rx="2.5" fill="#F2C94C" />
          {[96, 124, 152, 180, 208, 236, 264].map((x) => (
            <rect key={x} x={x} y="75" width="14" height="13" fill="#191C24" />
          ))}
          <rect x="82" y="87" width="196" height="2.5" fill="#B7891F" />
        </g>

        {/* Gece & Akşam Sıcak Dize Işıkları */}
        {isLit && (
          <g>
            {[90, 112, 134, 156, 178, 200, 222, 244, 266].map((cx) => (
              <circle key={cx} cx={cx} cy="92.5" r="2" fill="#FDE68A" />
            ))}
          </g>
        )}

        {/* Sol Büyük Vitrin Penceresi (Espresso Bar & Barista) */}
        <rect
          x="90"
          y="97"
          width="66"
          height="33"
          rx="3.5"
          fill={windowFill}
          stroke="#3B435B"
          strokeWidth="1.5"
        />
        <rect
          x="95"
          y="101"
          width="56"
          height="10"
          rx="1.5"
          fill={windowHighlight}
          opacity="0.55"
        />
        {/* Espresso Makinesi + Barista Silüeti */}
        <rect x="98" y="117" width="22" height="11" rx="1.5" fill="#191C24" opacity="0.82" />
        <rect x="102" y="113" width="14" height="4" rx="1" fill="#34D399" opacity="0.8" />
        <circle cx="136" cy="115" r="4" fill="#191C24" opacity="0.78" />
        <rect x="130" y="120" width="12" height="9" rx="2" fill="#191C24" opacity="0.78" />

        {/* Orta Giriş Kapısı + OPEN Tabelası */}
        <rect
          x="164"
          y="97"
          width="32"
          height="41"
          rx="3"
          fill="#141720"
          stroke="#3B435B"
          strokeWidth="1.5"
        />
        <rect
          x="169"
          y="102"
          width="22"
          height="19"
          rx="2"
          fill={windowFill}
          opacity="0.88"
        />
        <rect
          x="173"
          y="110"
          width="14"
          height="5"
          rx="1.5"
          fill="#191C24"
        />
        <circle cx="176" cy="112.5" r="1.2" fill="#34D399" />
        <rect x="179" y="111.7" width="6" height="1.6" rx="0.8" fill="#F3F4F6" />
        <circle cx="191" cy="125" r="1.7" fill="#F2C94C" />

        {/* Sağ Vitrin Penceresi (Sarkıt Lambalar & İç Mekan Oturma) */}
        <rect
          x="204"
          y="97"
          width="66"
          height="33"
          rx="3.5"
          fill={windowFill}
          stroke="#3B435B"
          strokeWidth="1.5"
        />
        <rect
          x="209"
          y="101"
          width="56"
          height="10"
          rx="1.5"
          fill={windowHighlight}
          opacity="0.55"
        />
        <line x1="224" y1="98" x2="224" y2="107" stroke="#191C24" strokeWidth="1.2" />
        <circle cx="224" cy="108" r="2.5" fill="#191C24" />
        <line x1="250" y1="98" x2="250" y2="107" stroke="#191C24" strokeWidth="1.2" />
        <circle cx="250" cy="108" r="2.5" fill="#191C24" />
        <rect x="220" y="121" width="34" height="7" rx="1.5" fill="#191C24" opacity="0.72" />

        {/* Kaldırım Ayaklı Kara Tahta Menü Panosu */}
        <g>
          <path d="M198 142 L202 128 L212 128 L214 142" stroke="#F2C94C" strokeWidth="1.4" fill="#191C24" />
          <rect x="203.5" y="131" width="7" height="1.5" fill="#F2C94C" />
          <rect x="203.5" y="134.5" width="5" height="1.5" fill="#34D399" />
        </g>

        {/* Dış Mekan Saksılar */}
        <rect x="60" y="128" width="12" height="10" rx="2" fill="#B45309" />
        <circle cx="66" cy="123" r="6.8" fill="#34D399" />
        <rect x="288" y="128" width="12" height="10" rx="2" fill="#B45309" />
        <circle cx="294" cy="123" r="6.8" fill="#34D399" />

        {/* Yükseltme Seviyesine Göre Kaldırım Bistro Masaları & Şemsiye */}
        {upgradeLevelTotal >= 1 && (
          <g>
            <rect x="16" y="131" width="20" height="3.5" rx="1.7" fill="#F2C94C" />
            <rect x="24.5" y="134.5" width="3" height="8" fill="#4B5563" />
            <rect x="312" y="131" width="20" height="3.5" rx="1.7" fill="#F2C94C" />
            <rect x="320.5" y="134.5" width="3" height="8" fill="#4B5563" />
          </g>
        )}
        {upgradeLevelTotal >= 4 && (
          <g>
            <path d="M306 118 Q322 106 338 118 Z" fill="#F2C94C" />
            <rect x="321.2" y="118" width="1.8" height="13" fill="#9CA3AF" />
          </g>
        )}
      </svg>

      {/* Sağ Üst Durum Etiketi (Mat, Sıfır Blur) */}
      <div className="pointer-events-none absolute top-2.5 right-2.5 flex items-center gap-1.5 rounded-full border border-white/10 bg-surface px-2.5 py-1 text-[11px] font-semibold text-text-muted">
        <span className="h-1.5 w-1.5 rounded-full bg-profit" />
        <span>{isNight ? 'Gece Vardiyası · 3sn/sa' : 'Açık · 6sn/sa'}</span>
      </div>

      {/* Satış Oldukça Yukarı Süzülen +₺ Pop-up'ları */}
      <div className="pointer-events-none absolute inset-0 overflow-hidden">
        {popups.map((p) => (
          <div
            key={p.id}
            style={{ left: `${p.offsetX}%` }}
            className="animate-float-money absolute bottom-9 -translate-x-1/2 rounded-full border border-profit/45 bg-surface px-2.5 py-1 text-[12px] font-bold tabular-nums whitespace-nowrap text-profit"
          >
            +{formatMoney(p.amount, 'TRY')}
            {p.cups > 0 ? ` · ${formatInt(p.cups)} fincan` : ''}
          </div>
        ))}
      </div>
    </div>
  );
}
