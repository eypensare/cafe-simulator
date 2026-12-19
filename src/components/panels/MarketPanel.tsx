import { useEffect, useRef } from 'react';
import { CandlestickSeries, ColorType, createChart } from 'lightweight-charts';
import {
  Clock,
  Coffee,
  CupSoda,
  DollarSign,
  Droplets,
  Euro,
  Lock,
  Newspaper,
  PackageCheck,
  Sparkles,
} from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import { TRADE_COMMISSION_RATE } from '../../constants/economy';
import {
  formatInt,
  formatMoney,
  formatPctChange,
  formatRate,
} from '../../lib/format';
import { useLiveGameClock } from '../../lib/gameClock';
import type { CommodityCode, MarketAssetType } from '../../types/game';

function MiniSparkline({
  open,
  current,
  seed,
}: {
  open: number;
  current: number;
  seed: number;
}) {
  const isUp = current >= open;
  const stroke = isUp ? '#34D399' : '#F87171';
  const diff = current - open;
  const amp = Math.max(Math.abs(diff) * 0.45, open * 0.004);
  const pts = [
    open,
    open + diff * 0.2 + Math.sin(seed * 1.7) * amp,
    open + diff * 0.45 - Math.cos(seed * 2.3) * amp * 0.8,
    open + diff * 0.65 + Math.sin(seed * 3.1) * amp * 0.6,
    open + diff * 0.85 - Math.cos(seed * 1.9) * amp * 0.4,
    current,
  ];
  const min = Math.min(...pts);
  const max = Math.max(...pts);
  const span = Math.max(max - min, 0.0001);
  const coords = pts
    .map((v, idx) => {
      const x = (idx / (pts.length - 1)) * 44 + 2;
      const y = 18 - ((v - min) / span) * 14;
      return `${x.toFixed(1)},${y.toFixed(1)}`;
    })
    .join(' ');

  return (
    <svg
      viewBox="0 0 48 22"
      className="h-5 w-11 shrink-0"
      aria-hidden="true"
    >
      <polyline
        fill="none"
        stroke={stroke}
        strokeWidth="1.8"
        strokeLinecap="round"
        strokeLinejoin="round"
        points={coords}
      />
    </svg>
  );
}

const ASSET_BADGE_MAP: Record<
  string,
  { Icon: typeof Coffee; badgeClass: string }
> = {
  USD: { Icon: DollarSign, badgeClass: 'bg-profit/15 text-profit border-profit/30' },
  EUR: { Icon: Euro, badgeClass: 'bg-info/15 text-info border-info/30' },
  coffee: { Icon: Coffee, badgeClass: 'bg-accent/15 text-accent border-accent/30' },
  milk: { Icon: Droplets, badgeClass: 'bg-info/15 text-info border-info/30' },
  sugar: { Icon: Sparkles, badgeClass: 'bg-social/15 text-social border-social/30' },
  cups: { Icon: CupSoda, badgeClass: 'bg-warm/15 text-warm border-warm/30' },
};

export function MarketPanel() {
  const clockConfig = useAppStore((s) => s.clockConfig);
  const playerState = useAppStore((s) => s.playerState);
  const fxRates = useAppStore((s) => s.fxRates);
  const commodities = useAppStore((s) => s.commodities);
  const marketNews = useAppStore((s) => s.marketNews);
  const candles = useAppStore((s) => s.candles);
  const tradeDraft = useAppStore((s) => s.tradeDraft);
  const updateTradeDraft = useAppStore((s) => s.updateTradeDraft);
  const loadCandles = useAppStore((s) => s.loadCandles);
  const executeTrade = useAppStore((s) => s.executeTrade);
  const busyAction = useAppStore((s) => s.busyAction);
  const chartContainerRef = useRef<HTMLDivElement | null>(null);

  const clock = useLiveGameClock(clockConfig);

  const isCommoditySelected = tradeDraft.assetType === 'commodity';
  // Kafe hammaddeleri 7/24 açık; yalnızca döviz (USD/EUR) 09:30–18:00 seansına tabi
  const isAssetTradable = isCommoditySelected || clock.isMarketOpen;

  const activeFx =
    tradeDraft.assetType === 'fx'
      ? fxRates.find((f) => f.currency === tradeDraft.symbol) ?? fxRates[0]
      : null;
  const activeComm =
    tradeDraft.assetType === 'commodity'
      ? commodities.find((c) => c.code === tradeDraft.symbol) ?? commodities[0]
      : null;

  const midPrice = activeFx ? activeFx.mid_rate : (activeComm?.mid_price ?? 18);
  const dayOpen = activeFx ? activeFx.day_open_rate : (activeComm?.day_open_price ?? 18);
  const titleLabel = activeFx ? activeFx.name_tr : (activeComm?.name_tr ?? '');
  const unitLabel = activeFx ? activeFx.currency : (activeComm?.unit_label ?? 'birim');
  const maxOrder = activeFx
    ? activeFx.max_order_amount
    : (activeComm?.max_order_qty ?? 5000);

  const spendableTry = playerState?.wallets.TRY ?? 0;
  const ownedQty = activeFx
    ? (playerState?.wallets[activeFx.currency] ?? 0)
    : activeComm
      ? (playerState?.inventories[activeComm.code]?.quantity ?? 0)
      : 0;

  const computeMaxQtyForSide = (): number => {
    if (tradeDraft.side === 'buy') {
      const effectiveUnitCost = midPrice * (1 + TRADE_COMMISSION_RATE * 1.05);
      const affordable = effectiveUnitCost > 0 ? spendableTry / effectiveUnitCost : 0;
      const roomInWarehouse = activeComm ? Math.max(0, 10_000 - ownedQty) : maxOrder;
      const capped = Math.min(affordable, maxOrder, roomInWarehouse);
      return activeFx
        ? Math.max(0, Math.floor(capped * 100) / 100)
        : Math.max(0, Math.floor(capped));
    }
    const capped = Math.min(ownedQty, maxOrder);
    return activeFx
      ? Math.max(0, Math.floor(capped * 100) / 100)
      : Math.max(0, Math.floor(capped));
  };

  const applyQuickPct = (pct: number) => {
    const maxQ = computeMaxQtyForSide();
    const raw = maxQ * pct;
    const finalQty = activeFx
      ? Math.floor(raw * 100) / 100
      : Math.floor(raw);
    updateTradeDraft({ quantity: String(Math.max(0, finalQty)) });
  };

  const qtyNum = Math.max(0, Number(tradeDraft.quantity) || 0);
  const grossEstimateTry = qtyNum * midPrice;
  const commissionTry = grossEstimateTry * TRADE_COMMISSION_RATE;
  const totalEstimateTry =
    tradeDraft.side === 'buy'
      ? grossEstimateTry + commissionTry
      : Math.max(0, grossEstimateTry - commissionTry);

  const delta = formatPctChange(midPrice, dayOpen);

  useEffect(() => {
    void loadCandles(tradeDraft.assetType, tradeDraft.symbol);
  }, [loadCandles, tradeDraft.assetType, tradeDraft.symbol]);

  useEffect(() => {
    const el = chartContainerRef.current;
    if (!el) return;

    const chart = createChart(el, {
      width: el.clientWidth,
      height: el.clientHeight || 184,
      layout: {
        background: { type: ColorType.Solid, color: '#191C24' },
        textColor: '#9CA3AF',
        fontFamily: 'Inter, system-ui, sans-serif',
        fontSize: 11,
      },
      grid: {
        vertLines: { color: 'rgba(255,255,255,0.05)' },
        horzLines: { color: 'rgba(255,255,255,0.05)' },
      },
      rightPriceScale: {
        borderColor: 'rgba(255,255,255,0.1)',
      },
      timeScale: {
        borderColor: 'rgba(255,255,255,0.1)',
        timeVisible: true,
        secondsVisible: true,
      },
    });

    const series = chart.addSeries(CandlestickSeries, {
      upColor: '#34D399',
      downColor: '#F87171',
      borderUpColor: '#34D399',
      borderDownColor: '#F87171',
      wickUpColor: '#34D399',
      wickDownColor: '#F87171',
    });

    if (candles.length > 0) {
      series.setData(
        candles.map((c) => ({
          time: c.time as never,
          open: c.open,
          high: c.high,
          low: c.low,
          close: c.close,
        })),
      );
    } else {
      const nowSec = Math.floor(Date.now() / 6_000) * 6;
      series.setData([
        {
          time: (nowSec - 12) as never,
          open: dayOpen,
          high: Math.max(dayOpen, midPrice),
          low: Math.min(dayOpen, midPrice),
          close: midPrice,
        },
        {
          time: (nowSec - 6) as never,
          open: midPrice,
          high: midPrice * 1.004,
          low: midPrice * 0.996,
          close: midPrice,
        },
      ]);
    }

    chart.timeScale().fitContent();

    const resizeObserver = new ResizeObserver((entries) => {
      const entry = entries[0];
      if (!entry) return;
      const { width, height } = entry.contentRect;
      if (width > 0 && height > 0) {
        chart.applyOptions({ width, height });
      }
    });
    resizeObserver.observe(el);

    return () => {
      resizeObserver.disconnect();
      chart.remove();
    };
  }, [candles, dayOpen, midPrice, tradeDraft.assetType, tradeDraft.symbol]);

  const assetRows: Array<{
    assetType: MarketAssetType;
    symbol: string;
    name: string;
    sublabel: string;
    is247: boolean;
    price: number;
    open: number;
    seed: number;
  }> = [
    ...fxRates.map((fx, idx) => ({
      assetType: 'fx' as const,
      symbol: fx.currency,
      name: `${fx.currency} / TRY`,
      sublabel: formatMoney(playerState?.wallets[fx.currency] ?? 0, fx.currency),
      is247: false,
      price: fx.mid_rate,
      open: fx.day_open_rate,
      seed: idx + 1,
    })),
    ...commodities.map((c, idx) => ({
      assetType: 'commodity' as const,
      symbol: c.code,
      name: c.name_tr,
      sublabel: `${formatInt(playerState?.inventories[c.code as CommodityCode]?.quantity ?? 0)} ${c.unit_label}`,
      is247: true,
      price: c.mid_price,
      open: c.day_open_price,
      seed: idx + 4,
    })),
  ];

  const latestNews = marketNews[0];

  return (
    <div className="space-y-2.5">
      {/* Üst İnce Kayan Fiyat & Haber Şeridi */}
      <div className="grid grid-cols-1 gap-2 lg:grid-cols-12">
        <div
          aria-live="off"
          className={`overflow-hidden rounded-xl border border-white/10 bg-surface py-1.5 ${
            latestNews ? 'lg:col-span-7' : 'lg:col-span-12'
          }`}
        >
          <div className="flex whitespace-nowrap">
            <div className="animate-ticker flex items-center gap-5 px-3 text-[12px] font-medium tabular-nums">
              {[0, 1].map((loopIdx) => (
                <span key={loopIdx} className="inline-flex items-center gap-5">
                  {assetRows.map((row) => {
                    const chg = formatPctChange(row.price, row.open);
                    return (
                      <span
                        key={`${row.symbol}-${loopIdx}`}
                        className="inline-flex items-center gap-1.5"
                      >
                        <span className="text-text-muted">{row.name}</span>
                        <span className="font-semibold text-text">
                          {formatRate(row.price)}
                        </span>
                        <span
                          className={
                            chg.direction === 'up'
                              ? 'text-profit'
                              : chg.direction === 'down'
                                ? 'text-loss'
                                : 'text-text-faint'
                          }
                        >
                          {chg.label}
                        </span>
                      </span>
                    );
                  })}
                </span>
              ))}
            </div>
          </div>
        </div>

        {latestNews && (
          <div className="flex items-center justify-between gap-2 rounded-xl border border-accent/30 bg-accent/10 px-3 py-1.5 text-[12px] lg:col-span-5">
            <div className="flex min-w-0 items-center gap-1.5">
              <Newspaper className="h-3.5 w-3.5 shrink-0 text-accent" strokeWidth={2} />
              <span className="truncate font-medium text-text">
                {latestNews.headline_tr}
              </span>
            </div>
            <span
              className={`shrink-0 rounded-full px-2 py-0.5 text-[11px] font-bold tabular-nums whitespace-nowrap ${
                latestNews.impact_pct > 0
                  ? 'bg-profit/20 text-profit'
                  : 'bg-loss/20 text-loss'
              }`}
            >
              {latestNews.impact_pct > 0 ? '+' : '−'}
              {Math.abs(latestNews.impact_pct).toFixed(2).replace('.', ',')}%
            </span>
          </div>
        )}
      </div>

      {/* ANA TİCARET MASASI:
          - Tablet/Laptop (lg): Sol Varlık Listesi (4) + Sağ Kompakt Grafik & Yatay Emir Kutusu (8)
          - Geniş Ekran (xl):   Sol Varlık Listesi (4) + Orta Grafik (5) + Sağ Emir Kutusu (3) -> Tek bakış, sıfır kaydırma */}
      <div className="grid grid-cols-1 gap-3 tablet:grid-cols-12 xl:items-start">
        {/* SOL LİSTE: Döviz + Emtia Varlık Kartları */}
        <section className="space-y-1.5 tablet:col-span-5 lg:col-span-4">
          <div className="flex items-center justify-between px-1">
            <h2 className="text-[13px] font-bold text-text">Piyasalar</h2>
            <span className="text-[11px] text-text-muted">
              Hammadde 7/24 · Döviz 09:30–18:00
            </span>
          </div>

          <div className="space-y-1.5">
            {assetRows.map((row) => {
              const active =
                tradeDraft.assetType === row.assetType &&
                tradeDraft.symbol === row.symbol;
              const chg = formatPctChange(row.price, row.open);
              const badge = ASSET_BADGE_MAP[row.symbol] ?? ASSET_BADGE_MAP.coffee;
              const BadgeIcon = badge.Icon;

              return (
                <button
                  key={`${row.assetType}-${row.symbol}`}
                  type="button"
                  onClick={() =>
                    updateTradeDraft({
                      assetType: row.assetType,
                      symbol: row.symbol,
                    })
                  }
                  className={`flex min-h-[56px] w-full items-center justify-between gap-2 rounded-xl border px-2.5 py-2 text-left transition-colors active:scale-[0.99] ${
                    active
                      ? 'border-accent bg-surface-2'
                      : 'border-white/10 bg-surface hover:bg-surface-2'
                  }`}
                >
                  <div className="flex min-w-0 items-center gap-2.5">
                    <div
                      className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-full border ${badge.badgeClass}`}
                    >
                      <BadgeIcon className="h-4 w-4" strokeWidth={2} />
                    </div>
                    <div className="min-w-0">
                      <div className="flex items-center gap-1.5">
                        <span className="truncate text-[13px] font-semibold text-text">
                          {row.name}
                        </span>
                        {row.is247 ? (
                          <span className="shrink-0 rounded bg-profit/15 px-1.5 py-0.5 text-[10px] font-semibold text-profit">
                            7/24
                          </span>
                        ) : (
                          <span
                            className={`shrink-0 rounded px-1.5 py-0.5 text-[10px] font-semibold ${
                              clock.isMarketOpen
                                ? 'bg-info/15 text-info'
                                : 'bg-surface-2 text-text-faint'
                            }`}
                          >
                            Seans
                          </span>
                        )}
                      </div>
                      <span className="block truncate text-[11px] tabular-nums text-text-muted">
                        {row.is247 ? `Depo: ${row.sublabel}` : `Cüzdan: ${row.sublabel}`}
                      </span>
                    </div>
                  </div>

                  <div className="flex shrink-0 items-center gap-2">
                    <MiniSparkline open={row.open} current={row.price} seed={row.seed} />
                    <div className="text-right">
                      <span className="block text-[13px] font-bold tabular-nums whitespace-nowrap text-text">
                        {formatRate(row.price)}
                      </span>
                      <span
                        className={`inline-block rounded-full px-1.5 py-0.5 text-[10px] font-semibold tabular-nums whitespace-nowrap ${
                          chg.direction === 'up'
                            ? 'bg-profit/15 text-profit'
                            : chg.direction === 'down'
                              ? 'bg-loss/15 text-loss'
                              : 'bg-surface-2 text-text-muted'
                        }`}
                      >
                        {chg.label}
                      </span>
                    </div>
                  </div>
                </button>
              );
            })}
          </div>
        </section>

        {/* ORTA + SAĞ ALAN: lg'de 8 sütun içinde üst-alt kompakt, xl'de 5 + 3 yan yana */}
        <div className="grid grid-cols-1 gap-3 tablet:col-span-7 lg:col-span-8 xl:grid-cols-8">
          {/* GRAFİK KARTI */}
          <section className="rounded-2xl border border-white/10 bg-surface p-3 xl:col-span-5">
            <div className="flex flex-wrap items-center justify-between gap-2 pb-2.5">
              <div className="min-w-0">
                <div className="flex flex-wrap items-center gap-2">
                  <h2 className="truncate text-[16px] font-bold text-text">
                    {titleLabel}
                  </h2>
                  {isCommoditySelected ? (
                    <span className="inline-flex items-center gap-1 rounded-full border border-profit/30 bg-profit/15 px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap text-profit">
                      <PackageCheck className="h-3 w-3" strokeWidth={2} />
                      7/24 Tedarik Açık
                    </span>
                  ) : (
                    <span
                      className={`inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap ${
                        clock.isMarketOpen
                          ? 'border-info/30 bg-info/15 text-info'
                          : 'border-white/10 bg-surface-2 text-text-muted'
                      }`}
                    >
                      <Clock className="h-3 w-3" strokeWidth={2} />
                      {clock.isMarketOpen
                        ? `Seans Açık · ${Math.ceil(clock.secondsToClose)}sn`
                        : `09:30'a ${Math.ceil(clock.secondsToOpen)}sn`}
                    </span>
                  )}
                </div>
                <span className="block text-[11px] tabular-nums text-text-muted">
                  Taban {formatRate(dayOpen * 0.7)} · Açılış {formatRate(dayOpen)} · Tavan{' '}
                  {formatRate(dayOpen * 1.3)}
                </span>
              </div>

              <div className="text-right">
                <span className="block text-[18px] font-bold tabular-nums whitespace-nowrap text-text">
                  {formatRate(midPrice)}
                </span>
                <span
                  className={`text-[11px] font-semibold tabular-nums whitespace-nowrap ${
                    delta.direction === 'up'
                      ? 'text-profit'
                      : delta.direction === 'down'
                        ? 'text-loss'
                        : 'text-text-muted'
                  }`}
                >
                  {delta.label}
                </span>
              </div>
            </div>

            <div
              ref={chartContainerRef}
              className="h-[176px] w-full overflow-hidden rounded-xl border border-white/10 xl:h-[268px]"
            />
          </section>

          {/* AL / SAT EMİR KUTUSU (Kompakt & Kaydırmasız) */}
          <section className="rounded-2xl border border-white/10 bg-surface p-3 xl:col-span-3">
            {/* Al / Sat Sekmesi */}
            <div className="grid grid-cols-2 gap-1 rounded-xl border border-white/10 bg-bg p-1">
              <button
                type="button"
                onClick={() => updateTradeDraft({ side: 'buy' })}
                className={`min-h-[36px] rounded-lg text-[13px] font-bold transition-colors ${
                  tradeDraft.side === 'buy'
                    ? 'bg-profit text-bg'
                    : 'text-text-muted hover:text-text'
                }`}
              >
                Al
              </button>
              <button
                type="button"
                onClick={() => updateTradeDraft({ side: 'sell' })}
                className={`min-h-[36px] rounded-lg text-[13px] font-bold transition-colors ${
                  tradeDraft.side === 'sell'
                    ? 'bg-loss text-bg'
                    : 'text-text-muted hover:text-text'
                }`}
              >
                Sat
              </button>
            </div>

            {/* lg ekranda (1024-1279px) 2 sütunlu sıkı düzen, xl'de dikey sütun */}
            <div className="mt-2.5 grid grid-cols-1 gap-2.5 lg:grid-cols-2 xl:grid-cols-1">
              {/* Miktar & Hızlı Yüzdeler */}
              <div className="space-y-2">
                <div>
                  <div className="mb-1 flex items-center justify-between gap-2 text-[11px] text-text-muted">
                    <span>Miktar ({unitLabel})</span>
                    <span className="truncate tabular-nums whitespace-nowrap">
                      {tradeDraft.side === 'buy'
                        ? `Nakit: ${formatMoney(spendableTry, 'TRY')}`
                        : `Eldeki: ${
                            activeFx
                              ? formatMoney(ownedQty, activeFx.currency)
                              : `${formatInt(ownedQty)} ${unitLabel}`
                          }`}
                    </span>
                  </div>
                  <input
                    type="number"
                    min="1"
                    value={tradeDraft.quantity}
                    onChange={(e) => updateTradeDraft({ quantity: e.target.value })}
                    className="min-h-[40px] w-full rounded-xl border border-white/10 bg-bg px-3 text-right text-[15px] font-bold tabular-nums text-text"
                  />
                </div>

                {/* Hızlı Miktar Butonları: %25, %50, %75, Tümü */}
                <div className="grid grid-cols-4 gap-1.5">
                  {[
                    { label: '%25', pct: 0.25 },
                    { label: '%50', pct: 0.5 },
                    { label: '%75', pct: 0.75 },
                    { label: 'Tümü', pct: 1 },
                  ].map((btn) => (
                    <button
                      key={btn.label}
                      type="button"
                      onClick={() => applyQuickPct(btn.pct)}
                      className="min-h-[34px] rounded-lg border border-white/10 bg-surface-2 text-[11px] font-semibold tabular-nums text-text-muted transition-colors hover:border-accent/50 hover:text-text active:scale-[0.98]"
                    >
                      {btn.label}
                    </button>
                  ))}
                </div>
              </div>

              {/* Tutar Özeti & Ana Al/Sat Butonu */}
              <div className="flex flex-col justify-between gap-2.5">
                <div className="space-y-1 rounded-xl border border-white/10 bg-surface-2 px-3 py-2 text-[12px]">
                  <div className="flex justify-between gap-2">
                    <span className="text-text-muted">Tutar</span>
                    <span className="tabular-nums whitespace-nowrap text-text">
                      {formatMoney(grossEstimateTry, 'TRY')}
                    </span>
                  </div>
                  <div className="flex justify-between gap-2">
                    <span className="text-text-muted">Komisyon (%1)</span>
                    <span className="tabular-nums whitespace-nowrap text-text-muted">
                      {formatMoney(commissionTry, 'TRY')}
                    </span>
                  </div>
                  <div className="flex justify-between gap-2 border-t border-white/10 pt-1 text-[13px] font-bold">
                    <span className="text-text">Toplam</span>
                    <span className="tabular-nums whitespace-nowrap text-text">
                      {formatMoney(totalEstimateTry, 'TRY')}
                    </span>
                  </div>
                </div>

                <button
                  type="button"
                  disabled={!isAssetTradable || qtyNum <= 0 || busyAction === 'trade'}
                  onClick={executeTrade}
                  className={`flex min-h-[44px] w-full items-center justify-center gap-1.5 rounded-xl px-3 text-[14px] font-bold tabular-nums whitespace-nowrap transition-opacity active:scale-[0.99] disabled:opacity-45 ${
                    !isAssetTradable
                      ? 'border border-white/10 bg-surface-2 text-text-muted'
                      : tradeDraft.side === 'buy'
                        ? 'bg-profit text-bg hover:opacity-90'
                        : 'bg-loss text-bg hover:opacity-90'
                  }`}
                >
                  {!isAssetTradable ? (
                    <>
                      <Lock className="h-3.5 w-3.5 shrink-0" strokeWidth={2} />
                      <span>Döviz Kapalı · {Math.ceil(clock.secondsToOpen)} sn</span>
                    </>
                  ) : busyAction === 'trade' ? (
                    <span>İşleniyor...</span>
                  ) : (
                    <span>
                      {tradeDraft.side === 'buy' ? 'Al' : 'Sat'} ·{' '}
                      {formatMoney(totalEstimateTry, 'TRY')}
                    </span>
                  )}
                </button>
              </div>
            </div>
          </section>
        </div>
      </div>
    </div>
  );
}
