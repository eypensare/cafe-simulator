import { useState } from 'react';
import {
  ArrowUpRight,
  ChevronDown,
  ChevronRight,
  ChevronUp,
  Coffee,
  CupSoda,
  Droplets,
  Maximize2,
  Package,
  PackageCheck,
  RefreshCw,
  Sparkles,
  Users,
  UtensilsCrossed,
  Wrench,
  X,
} from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import {
  MENU_CATALOG,
  STAFF_CATALOG,
  TRADE_COMMISSION_RATE,
  UPGRADE_CATALOG,
} from '../../constants/economy';
import {
  formatInt,
  formatMoney,
  formatRate,
  formatSignedMoney,
} from '../../lib/format';
import { useLiveGameClock } from '../../lib/gameClock';
import { CafeFacadeArt } from './CafeFacadeArt';
import type {
  CommodityCode,
  MenuItemCode,
  StaffRole,
  UpgradeCode,
} from '../../types/game';

const MENU_CODES: MenuItemCode[] = ['espresso', 'latte', 'syrup_latte'];
const COMMODITY_ORDER: CommodityCode[] = ['coffee', 'milk', 'sugar', 'cups'];
const STAFF_ROLES: StaffRole[] = ['barista', 'waiter', 'manager'];
const UPGRADE_CODES: UpgradeCode[] = [
  'espresso_machine',
  'seating_decor',
  'smart_grinder',
  'pos_kiosk',
];

const COMMODITY_ICONS: Record<
  CommodityCode,
  { Icon: typeof Coffee; badgeClass: string }
> = {
  coffee: { Icon: Coffee, badgeClass: 'bg-accent/15 text-accent border-accent/30' },
  milk: { Icon: Droplets, badgeClass: 'bg-info/15 text-info border-info/30' },
  sugar: { Icon: Sparkles, badgeClass: 'bg-social/15 text-social border-social/30' },
  cups: { Icon: CupSoda, badgeClass: 'bg-warm/15 text-warm border-warm/30' },
};

type ActiveDrawer = null | 'menu' | 'staff' | 'upgrades' | 'stock';

const AVATAR_STYLES = [
  'bg-accent/20 text-accent border-accent/30',
  'bg-profit/20 text-profit border-profit/30',
  'bg-info/20 text-info border-info/30',
  'bg-social/20 text-social border-social/30',
  'bg-warm/20 text-warm border-warm/30',
];

function getAvatarStyle(name: string): string {
  let hash = 0;
  for (let i = 0; i < name.length; i += 1) {
    hash = (hash * 31 + name.charCodeAt(i)) % AVATAR_STYLES.length;
  }
  return AVATAR_STYLES[Math.abs(hash) % AVATAR_STYLES.length];
}

export function CafePanel() {
  const [pnlExpanded, setPnlExpanded] = useState(false);
  const [activeDrawer, setActiveDrawer] = useState<ActiveDrawer>(null);

  const playerState = useAppStore((s) => s.playerState);
  const clockConfig = useAppStore((s) => s.clockConfig);
  const districts = useAppStore((s) => s.districts);
  const commodities = useAppStore((s) => s.commodities);
  const marketNews = useAppStore((s) => s.marketNews);
  const chatMessages = useAppStore((s) => s.chatMessages);
  const lastCafeTick = useAppStore((s) => s.lastCafeTick);
  const menuPriceDrafts = useAppStore((s) => s.menuPriceDrafts);
  const setMenuPriceDraft = useAppStore((s) => s.setMenuPriceDraft);
  const saveMenuPrices = useAppStore((s) => s.saveMenuPrices);
  const collectRevenue = useAppStore((s) => s.collectRevenue);
  const hireStaff = useAppStore((s) => s.hireStaff);
  const fireStaff = useAppStore((s) => s.fireStaff);
  const upgradeEquipment = useAppStore((s) => s.upgradeEquipment);
  const quickBuyCommodity = useAppStore((s) => s.quickBuyCommodity);
  const updateTradeDraft = useAppStore((s) => s.updateTradeDraft);
  const setActiveTab = useAppStore((s) => s.setActiveTab);
  const busyAction = useAppStore((s) => s.busyAction);

  const clock = useLiveGameClock(clockConfig);

  const branch = playerState?.branches[0] ?? null;
  const district =
    districts.find((d) => d.code === (branch?.district_code ?? 'uskudar')) ?? districts[0];

  const branchId = branch?.id ?? 'preview-branch';
  const currentDraft = menuPriceDrafts[branchId] ?? {
    espresso: String(branch?.menu_prices.espresso ?? MENU_CATALOG.espresso.ref_price),
    latte: String(branch?.menu_prices.latte ?? MENU_CATALOG.latte.ref_price),
    syrup_latte: String(
      branch?.menu_prices.syrup_latte ?? MENU_CATALOG.syrup_latte.ref_price,
    ),
  };

  const staffCounts = playerState?.staff ?? { barista: 1, waiter: 0, manager: 0 };
  const totalStaffCount =
    (staffCounts.barista ?? 0) + (staffCounts.waiter ?? 0) + (staffCounts.manager ?? 0);

  const upgradeLevels = playerState?.upgrades ?? {
    espresso_machine: 0,
    seating_decor: 0,
    smart_grinder: 0,
    pos_kiosk: 0,
  };
  const totalUpgradeLevels =
    upgradeLevels.espresso_machine +
    upgradeLevels.seating_decor +
    upgradeLevels.smart_grinder +
    upgradeLevels.pos_kiosk;

  const dailyPayrollEstimate =
    staffCounts.barista * STAFF_CATALOG.barista.daily_salary_try +
    staffCounts.waiter * STAFF_CATALOG.waiter.daily_salary_try +
    staffCounts.manager * STAFF_CATALOG.manager.daily_salary_try;

  const pnl = playerState?.pnl_today ?? playerState?.pnl_24h ?? {
    gross_revenue_try: 0,
    cogs_try: 0,
    cups_sold: 0,
    rent_cost_try: 0,
    staff_cost_try: 0,
    loan_interest_try: 0,
    commission_try: 0,
  };
  const netDailyTry =
    pnl.gross_revenue_try -
    pnl.cogs_try -
    pnl.rent_cost_try -
    pnl.staff_cost_try -
    pnl.loan_interest_try;

  const spendableTry = playerState?.wallets.TRY ?? 0;

  const lowestStockItem = COMMODITY_ORDER.reduce<{
    code: CommodityCode;
    qty: number;
  }>(
    (min, code) => {
      const qty = playerState?.inventories[code]?.quantity ?? 0;
      return qty < min.qty ? { code, qty } : min;
    },
    { code: 'coffee', qty: playerState?.inventories.coffee?.quantity ?? 0 },
  );

  const generalPreview = chatMessages
    .filter((m) => m.channel === 'general')
    .slice(-3);
  const previewMsgs =
    generalPreview.length > 0 ? generalPreview : chatMessages.slice(-3);

  const activeHeadline = marketNews[0]?.headline_tr;
  const tickKey = lastCafeTick
    ? `${lastCafeTick.game_day}-${lastCafeTick.gross_revenue_try}-${lastCafeTick.cups_sold}`
    : '';

  return (
    <div className="grid grid-cols-1 gap-3.5 tablet:grid-cols-12">
      {/* SOL SÜTUN: Kafe Hero Kartı + Kompakt Genel Sohbet Önizlemesi */}
      <div className="space-y-3.5 tablet:col-span-7">
        {/* Kafe Hero Kartı */}
        <section className="rounded-2xl border border-white/10 bg-surface p-4">
          <div className="mb-3 flex flex-wrap items-start justify-between gap-2.5">
            <div className="min-w-0">
              <div className="flex flex-wrap items-center gap-1.5">
                <span className="rounded-full border border-accent/30 bg-accent/15 px-2.5 py-0.5 text-[11px] font-semibold whitespace-nowrap text-accent">
                  İstanbul · {district?.name_tr}
                </span>
                <span className="rounded-full border border-white/10 bg-surface-2 px-2.5 py-0.5 text-[11px] font-medium tabular-nums whitespace-nowrap text-text-muted">
                  {clock.rushLabel} (×{clock.rushMultiplier.toFixed(2).replace('.', ',')})
                </span>
              </div>
              <h1 className="mt-1.5 truncate text-[19px] font-bold tracking-tight text-text">
                {playerState?.cafe?.name ?? 'Kurulum Bekleyen Şube'}
              </h1>
            </div>

            <button
              type="button"
              disabled={!branch || busyAction === 'collect'}
              onClick={() => branch && collectRevenue(branch.id)}
              className="inline-flex min-h-[42px] shrink-0 items-center gap-1.5 rounded-xl bg-accent px-4 py-2 text-[13px] font-bold whitespace-nowrap text-bg transition-opacity hover:opacity-90 active:scale-[0.98] disabled:opacity-40"
            >
              <RefreshCw
                className={`h-4 w-4 ${busyAction === 'collect' ? 'animate-spin' : ''}`}
                strokeWidth={2}
              />
              <span>{busyAction === 'collect' ? 'Tahsil Ediliyor' : 'Tahsil Et'}</span>
            </button>
          </div>

          {/* 2D Stilize Gündüz/Gece Kafe Cephesi İllüstrasyonu */}
          <CafeFacadeArt
            hour={clock.hour}
            cafeName={playerState?.cafe?.name ?? 'Cafe Simulator'}
            lastRevenue={lastCafeTick?.gross_revenue_try ?? 0}
            lastCups={lastCafeTick?.cups_sold ?? 0}
            tickKey={tickKey}
            upgradeLevelTotal={totalUpgradeLevels}
          />

          {/* Alt KPI Satırı + Aktif Piyasa/Kafe Olay Rozeti */}
          <div className="mt-3 grid grid-cols-2 gap-2.5">
            <div className="min-w-0 rounded-xl border border-white/10 bg-surface-2 px-3 py-2.5">
              <span className="block truncate text-[11px] font-medium text-text-muted">
                Bugünkü Ciro ({formatInt(pnl.cups_sold ?? 0)} fincan)
              </span>
              <span className="mt-0.5 block text-[15px] font-bold tabular-nums whitespace-nowrap text-text tablet:text-[16px]">
                {formatMoney(pnl.gross_revenue_try, 'TRY')}
              </span>
            </div>
            <div className="min-w-0 rounded-xl border border-white/10 bg-surface-2 px-3 py-2.5">
              <span className="block truncate text-[11px] font-medium text-text-muted">
                Bugünkü Net Kâr
              </span>
              <span
                className={`mt-0.5 block text-[15px] font-bold tabular-nums whitespace-nowrap tablet:text-[16px] ${
                  netDailyTry > 0
                    ? 'text-profit'
                    : netDailyTry < 0
                      ? 'text-loss'
                      : 'text-text'
                }`}
              >
                {formatSignedMoney(netDailyTry, 'TRY')}
              </span>
            </div>
          </div>

          {activeHeadline && (
            <div className="mt-2.5 flex items-center gap-2 rounded-xl border border-accent/25 bg-accent/10 px-3 py-2 text-[12px]">
              <Sparkles className="h-3.5 w-3.5 shrink-0 text-accent" strokeWidth={2} />
              <span className="truncate font-medium text-text">{activeHeadline}</span>
            </div>
          )}
        </section>

        {/* Kompakt Genel Sohbet Kartı (Son 3 Mesaj + Genişletme İkonu) */}
        <section className="rounded-2xl border border-white/10 bg-surface p-4">
          <div className="flex items-center justify-between border-b border-white/10 pb-2.5">
            <div className="flex items-center gap-2">
              <span className="h-2 w-2 rounded-full bg-social" />
              <h2 className="text-[14px] font-semibold text-text">Genel Sohbet</h2>
            </div>
            <button
              type="button"
              aria-label="Tam sohbet ekranını aç"
              onClick={() => setActiveTab('chat')}
              className="inline-flex h-8 w-8 items-center justify-center rounded-lg border border-white/10 bg-surface-2 text-text-muted transition-colors hover:border-social/50 hover:text-social"
            >
              <Maximize2 className="h-3.5 w-3.5" strokeWidth={2} />
            </button>
          </div>

          {previewMsgs.length === 0 ? (
            <p className="py-3.5 text-[13px] text-text-muted">
              Henüz mesaj yok. Sohbete katılmak için sağ üstteki genişlet ikonuna dokun.
            </p>
          ) : (
            <div className="mt-2.5 space-y-2.5">
              {previewMsgs.map((msg) => {
                const initial = (msg.username || 'O').charAt(0).toUpperCase();
                return (
                  <div key={msg.id} className="flex items-start gap-2.5">
                    <div
                      className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-full border text-[12px] font-bold ${getAvatarStyle(
                        msg.username,
                      )}`}
                    >
                      {initial}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-baseline gap-2">
                        <span className="truncate text-[13px] font-semibold text-text">
                          {msg.username}
                        </span>
                        <span className="text-[11px] tabular-nums text-text-faint">
                          {new Date(msg.created_at).toLocaleTimeString('tr-TR', {
                            hour: '2-digit',
                            minute: '2-digit',
                          })}
                        </span>
                      </div>
                      <p className="truncate text-[13px] text-text-muted">{msg.body}</p>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </section>
      </div>

      {/* SAĞ SÜTUN: "Bugün" Paneli (Açılır P&L Hapı + 4 Yönetim Satır Kartı) */}
      <div className="space-y-3 tablet:col-span-5">
        <div className="flex items-center justify-between px-1">
          <h2 className="text-[15px] font-bold text-text">Bugün</h2>
          <span className="text-[12px] tabular-nums text-text-muted">
            Gün #{formatInt(clock.gameDay)} Yönetimi
          </span>
        </div>

        {/* Tek Satırlık Günlük Net Kâr/Zarar (P&L) Özet Hapı */}
        <section className="overflow-hidden rounded-2xl border border-white/10 bg-surface">
          <button
            type="button"
            onClick={() => setPnlExpanded((v) => !v)}
            className="flex min-h-[58px] w-full items-center justify-between gap-2 px-4 py-3 text-left transition-colors hover:bg-surface-2"
          >
            <div>
              <span className="block text-[12px] font-medium text-text-muted">
                Günlük Net Kâr / Zarar
              </span>
              <span
                className={`text-[17px] font-bold tabular-nums whitespace-nowrap ${
                  netDailyTry > 0
                    ? 'text-profit'
                    : netDailyTry < 0
                      ? 'text-loss'
                      : 'text-text'
                }`}
              >
                {formatSignedMoney(netDailyTry, 'TRY')}
              </span>
            </div>

            <div className="flex items-center gap-1.5 rounded-lg border border-white/10 bg-surface-2 px-2.5 py-1 text-[12px] font-medium text-text-muted">
              <span>{pnlExpanded ? 'Gizle' : 'Döküm'}</span>
              {pnlExpanded ? (
                <ChevronUp className="h-3.5 w-3.5" strokeWidth={2} />
              ) : (
                <ChevronDown className="h-3.5 w-3.5" strokeWidth={2} />
              )}
            </div>
          </button>

          {pnlExpanded && (
            <div className="space-y-2 border-t border-white/10 bg-surface-2/60 px-4 py-3 text-[13px]">
              <div className="flex items-center justify-between gap-2">
                <span className="text-text-muted">Brüt Satış</span>
                <span className="font-semibold tabular-nums whitespace-nowrap text-profit">
                  +{formatMoney(pnl.gross_revenue_try, 'TRY')}
                </span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-text-muted">Hammadde (COGS)</span>
                <span className="tabular-nums whitespace-nowrap text-loss">
                  {formatMoney(-pnl.cogs_try, 'TRY')}
                </span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-text-muted">Günlük Kira</span>
                <span className="tabular-nums whitespace-nowrap text-loss">
                  {formatMoney(-pnl.rent_cost_try, 'TRY')}
                </span>
              </div>
              <div className="flex items-center justify-between gap-2">
                <span className="text-text-muted">Eleman Maaşları</span>
                <span className="tabular-nums whitespace-nowrap text-loss">
                  {formatMoney(-pnl.staff_cost_try, 'TRY')}
                </span>
              </div>
              {pnl.loan_interest_try > 0 && (
                <div className="flex items-center justify-between gap-2">
                  <span className="text-text-muted">Kredi Faizi</span>
                  <span className="tabular-nums whitespace-nowrap text-loss">
                    {formatMoney(-pnl.loan_interest_try, 'TRY')}
                  </span>
                </div>
              )}
            </div>
          )}
        </section>

        {/* 4 Temiz Yönetim Satır Kartı */}
        <div className="space-y-2.5">
          {/* 1. Menü ve Fiyat */}
          <button
            type="button"
            onClick={() => setActiveDrawer('menu')}
            className="flex min-h-[68px] w-full items-center justify-between gap-3 rounded-2xl border border-white/10 bg-surface p-3.5 text-left transition-colors hover:border-accent/40 hover:bg-surface-2 active:scale-[0.99]"
          >
            <div className="flex min-w-0 items-center gap-3">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-accent/25 bg-accent/15 text-accent">
                <UtensilsCrossed className="h-5 w-5" strokeWidth={2} />
              </div>
              <div className="min-w-0">
                <span className="block text-[14px] font-semibold text-text">
                  Menü ve Fiyat
                </span>
                <span className="block truncate text-[12px] tabular-nums text-text-muted">
                  Latte {formatMoney(Number(currentDraft.latte) || 135, 'TRY')} · Espresso{' '}
                  {formatMoney(Number(currentDraft.espresso) || 95, 'TRY')}
                </span>
              </div>
            </div>
            <ChevronRight className="h-5 w-5 shrink-0 text-text-muted" strokeWidth={2} />
          </button>

          {/* 2. Personel */}
          <button
            type="button"
            onClick={() => setActiveDrawer('staff')}
            className="flex min-h-[68px] w-full items-center justify-between gap-3 rounded-2xl border border-white/10 bg-surface p-3.5 text-left transition-colors hover:border-info/40 hover:bg-surface-2 active:scale-[0.99]"
          >
            <div className="flex min-w-0 items-center gap-3">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-info/25 bg-info/15 text-info">
                <Users className="h-5 w-5" strokeWidth={2} />
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-2">
                  <span className="text-[14px] font-semibold text-text">Personel</span>
                  <span className="rounded-full bg-info/15 px-2 py-0.5 text-[11px] font-semibold tabular-nums whitespace-nowrap text-info">
                    {totalStaffCount} kişi
                  </span>
                </div>
                <span className="block truncate text-[12px] tabular-nums text-text-muted">
                  Maaş: {formatMoney(dailyPayrollEstimate, 'TRY')} / gün
                </span>
              </div>
            </div>
            <ChevronRight className="h-5 w-5 shrink-0 text-text-muted" strokeWidth={2} />
          </button>

          {/* 3. Ekipman & Yükseltmeler */}
          <button
            type="button"
            onClick={() => setActiveDrawer('upgrades')}
            className="flex min-h-[68px] w-full items-center justify-between gap-3 rounded-2xl border border-white/10 bg-surface p-3.5 text-left transition-colors hover:border-profit/40 hover:bg-surface-2 active:scale-[0.99]"
          >
            <div className="flex min-w-0 items-center gap-3">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-profit/25 bg-profit/15 text-profit">
                <Wrench className="h-5 w-5" strokeWidth={2} />
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-2">
                  <span className="truncate text-[14px] font-semibold text-text">
                    Ekipman &amp; Yükseltmeler
                  </span>
                  <span className="shrink-0 rounded-full bg-profit/15 px-2 py-0.5 text-[11px] font-semibold tabular-nums whitespace-nowrap text-profit">
                    {totalUpgradeLevels} / 12
                  </span>
                </div>
                <span className="block truncate text-[12px] text-text-muted">
                  Makine, dekorasyon, öğütücü ve hızlı tezgâh
                </span>
              </div>
            </div>
            <ChevronRight className="h-5 w-5 shrink-0 text-text-muted" strokeWidth={2} />
          </button>

          {/* 4. Stok & Tedarik (7/24 Açık) */}
          <button
            type="button"
            onClick={() => setActiveDrawer('stock')}
            className="flex min-h-[68px] w-full items-center justify-between gap-3 rounded-2xl border border-white/10 bg-surface p-3.5 text-left transition-colors hover:border-warm/40 hover:bg-surface-2 active:scale-[0.99]"
          >
            <div className="flex min-w-0 items-center gap-3">
              <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-warm/25 bg-warm/15 text-warm">
                <Package className="h-5 w-5" strokeWidth={2} />
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-2">
                  <span className="text-[14px] font-semibold text-text">
                    Stok &amp; Tedarik
                  </span>
                  {lowestStockItem.qty < 150 ? (
                    <span className="rounded-full bg-loss/15 px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap text-loss">
                      Azalıyor
                    </span>
                  ) : (
                    <span className="rounded-full bg-profit/15 px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap text-profit">
                      7/24
                    </span>
                  )}
                </div>
                <span className="block truncate text-[12px] tabular-nums text-text-muted">
                  Kahve {formatInt(playerState?.inventories.coffee?.quantity ?? 0)} · Süt{' '}
                  {formatInt(playerState?.inventories.milk?.quantity ?? 0)} · Bardak{' '}
                  {formatInt(playerState?.inventories.cups?.quantity ?? 0)}
                </span>
              </div>
            </div>
            <ChevronRight className="h-5 w-5 shrink-0 text-text-muted" strokeWidth={2} />
          </button>
        </div>
      </div>

      {/* YÖNETİM MODALI / ÇEKMECE (Sıfır backdrop-blur, mat #191C24 kart) */}
      {activeDrawer && (
        <div
          role="dialog"
          aria-modal="true"
          onClick={() => setActiveDrawer(null)}
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/75 p-0 tablet:items-center tablet:p-4"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="max-h-[88dvh] w-full max-w-2xl overflow-y-auto rounded-t-2xl border border-white/10 bg-surface p-4 tablet:rounded-2xl tablet:p-5"
          >
            <div className="flex items-center justify-between border-b border-white/10 pb-3">
              <div>
                <h3 className="text-[17px] font-bold text-text">
                  {activeDrawer === 'menu' && 'Menü ve Fiyat Yönetimi'}
                  {activeDrawer === 'staff' && 'Personel Yönetimi'}
                  {activeDrawer === 'upgrades' && 'Ekipman & Mekan Yükseltmeleri'}
                  {activeDrawer === 'stock' && 'Stok & 7/24 Hammadde Tedariki'}
                </h3>
                {activeDrawer === 'stock' && (
                  <span className="mt-0.5 flex items-center gap-1.5 text-[12px] text-profit">
                    <PackageCheck className="h-3.5 w-3.5" strokeWidth={2} />
                    Borsa seansı kapalıyken de tüm hammaddeler anında tedarik edilebilir.
                  </span>
                )}
              </div>
              <button
                type="button"
                aria-label="Kapat"
                onClick={() => setActiveDrawer(null)}
                className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border border-white/10 bg-surface-2 text-text-muted hover:text-text"
              >
                <X className="h-4 w-4" strokeWidth={2} />
              </button>
            </div>

            {/* MODAL 1: Menü ve Fiyat */}
            {activeDrawer === 'menu' && (
              <div className="mt-4 space-y-3">
                {MENU_CODES.map((code) => {
                  const item = MENU_CATALOG[code];
                  return (
                    <div
                      key={code}
                      className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-white/10 bg-surface-2 p-3.5"
                    >
                      <div>
                        <span className="block text-[14px] font-semibold text-text">
                          {item.name_tr}
                        </span>
                        <span className="text-[12px] tabular-nums text-text-muted">
                          Referans: {formatMoney(item.ref_price, 'TRY')} (Aralık:{' '}
                          {formatMoney(item.min_price)} – {formatMoney(item.max_price)})
                        </span>
                      </div>
                      <div className="flex items-center gap-2">
                        <input
                          type="number"
                          step="1"
                          min={item.min_price}
                          max={item.max_price}
                          aria-label={`${item.name_tr} menü fiyatı`}
                          value={currentDraft[code]}
                          onChange={(e) => setMenuPriceDraft(branchId, code, e.target.value)}
                          className="min-h-[44px] w-28 rounded-xl border border-white/10 bg-bg px-3 text-right text-[15px] font-semibold tabular-nums text-text"
                        />
                        <span className="text-[15px] font-semibold text-accent">₺</span>
                      </div>
                    </div>
                  );
                })}

                <div className="flex justify-end pt-2">
                  <button
                    type="button"
                    disabled={!branch || busyAction === 'menu'}
                    onClick={() => branch && void saveMenuPrices(branch.id)}
                    className="min-h-[44px] rounded-xl bg-accent px-5 py-2.5 text-[14px] font-bold text-bg active:scale-[0.98] disabled:opacity-40"
                  >
                    {busyAction === 'menu' ? 'Kaydediliyor...' : 'Menü Fiyatlarını Kaydet'}
                  </button>
                </div>
              </div>
            )}

            {/* MODAL 2: Personel (Ferah hizalanmış Maaş ve Alım Bedeli) */}
            {activeDrawer === 'staff' && (
              <div className="mt-4 space-y-3">
                <div className="flex items-center justify-between rounded-xl border border-white/10 bg-surface-2 px-3.5 py-2.5 text-[13px]">
                  <span className="text-text-muted">Toplam Günlük Maaş Yükü</span>
                  <span className="font-bold tabular-nums whitespace-nowrap text-accent">
                    {formatMoney(dailyPayrollEstimate, 'TRY')} / gün
                  </span>
                </div>

                {STAFF_ROLES.map((role) => {
                  const cfg = STAFF_CATALOG[role];
                  const count = staffCounts[role] ?? 0;
                  const canHire = Boolean(branch) && count < cfg.max_count;
                  const canFire = Boolean(branch) && count > 0;

                  return (
                    <div
                      key={role}
                      className="rounded-xl border border-white/10 bg-surface-2 p-4"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-[15px] font-bold text-text">
                          {cfg.name_tr}
                        </span>
                        <span className="rounded-full border border-info/30 bg-info/15 px-2.5 py-0.5 text-[12px] font-semibold tabular-nums whitespace-nowrap text-info">
                          {count} / {cfg.max_count} Aktif
                        </span>
                      </div>
                      <p className="mt-1 text-[13px] text-text-muted">
                        {cfg.contribution_tr}
                      </p>

                      <div className="mt-3 grid grid-cols-2 gap-3">
                        <div className="rounded-lg border border-white/10 bg-bg px-3 py-2">
                          <span className="block text-[11px] text-text-muted">
                            Günlük Maaş
                          </span>
                          <span className="mt-0.5 block text-[13px] font-semibold tabular-nums whitespace-nowrap text-text">
                            {formatMoney(cfg.daily_salary_try, 'TRY')} / gün
                          </span>
                        </div>
                        <div className="rounded-lg border border-white/10 bg-bg px-3 py-2">
                          <span className="block text-[11px] text-text-muted">
                            İşe Alım Bedeli
                          </span>
                          <span className="mt-0.5 block text-[13px] font-semibold tabular-nums whitespace-nowrap text-accent">
                            {formatMoney(cfg.hire_fee_try, 'TRY')}
                          </span>
                        </div>
                      </div>

                      <div className="mt-3 grid grid-cols-2 gap-2.5">
                        <button
                          type="button"
                          disabled={!canFire || busyAction === `fire-${role}`}
                          onClick={() => branch && void fireStaff(branch.id, role)}
                          className="min-h-[42px] rounded-xl border border-white/10 bg-bg px-3 text-[13px] font-semibold text-text-muted transition-colors hover:border-loss/50 hover:text-loss active:scale-[0.98] disabled:opacity-40"
                        >
                          İşten Çıkar
                        </button>
                        <button
                          type="button"
                          disabled={!canHire || busyAction === `hire-${role}`}
                          onClick={() => branch && void hireStaff(branch.id, role)}
                          className="min-h-[42px] rounded-xl bg-profit px-3 text-[13px] font-bold text-bg transition-opacity hover:opacity-90 active:scale-[0.98] disabled:opacity-40"
                        >
                          {count >= cfg.max_count ? 'Kadro Dolu' : 'İşe Al'}
                        </button>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}

            {/* MODAL 3: Ekipman & Yükseltmeler */}
            {activeDrawer === 'upgrades' && (
              <div className="mt-4 space-y-3">
                {UPGRADE_CODES.map((code) => {
                  const cfg = UPGRADE_CATALOG[code];
                  const level = upgradeLevels[code] ?? 0;
                  const isMax = level >= cfg.max_level;
                  const nextCost = isMax ? 0 : cfg.costs_try[level];

                  return (
                    <div
                      key={code}
                      className="rounded-xl border border-white/10 bg-surface-2 p-4"
                    >
                      <div className="flex items-start justify-between gap-2">
                        <div>
                          <span className="block text-[15px] font-bold text-text">
                            {cfg.name_tr}
                          </span>
                          <p className="mt-0.5 text-[13px] text-text-muted">
                            {cfg.effect_tr}
                          </p>
                        </div>
                        <span className="shrink-0 rounded-full border border-profit/30 bg-profit/15 px-2.5 py-0.5 text-[12px] font-semibold tabular-nums whitespace-nowrap text-profit">
                          Seviye {level} / {cfg.max_level}
                        </span>
                      </div>

                      <div className="mt-3 flex flex-wrap items-center justify-between gap-3 border-t border-white/10 pt-3">
                        <span className="text-[13px] font-semibold tabular-nums whitespace-nowrap text-accent">
                          {isMax
                            ? 'Maksimum Seviye'
                            : `Yükseltme Bedeli: ${formatMoney(nextCost, 'TRY')}`}
                        </span>
                        <button
                          type="button"
                          disabled={!branch || isMax || busyAction === `upg-${code}`}
                          onClick={() => branch && void upgradeEquipment(branch.id, code)}
                          className="min-h-[42px] rounded-xl bg-accent px-4 py-2 text-[13px] font-bold text-bg active:scale-[0.98] disabled:opacity-40"
                        >
                          {isMax
                            ? 'Tamamlandı'
                            : busyAction === `upg-${code}`
                              ? 'Yükseltiliyor...'
                              : `Seviye ${level + 1} Yap`}
                        </button>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}

            {/* MODAL 4: Stok & 7/24 Tedarik (Tek Tıkla Hızlı Tedarik + Borsada Aç) */}
            {activeDrawer === 'stock' && (
              <div className="mt-4 space-y-3">
                <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-bg px-3.5 py-2.5 text-[12px]">
                  <span className="text-text-muted">Harcanabilir Nakit</span>
                  <span className="font-bold tabular-nums whitespace-nowrap text-accent">
                    {formatMoney(spendableTry, 'TRY')}
                  </span>
                </div>

                {COMMODITY_ORDER.map((code) => {
                  const meta = commodities.find((c) => c.code === code);
                  const inv = playerState?.inventories[code];
                  const qty = inv?.quantity ?? 0;
                  const room = Math.max(0, 10_000 - qty);
                  const unitMid = meta?.mid_price ?? 10;
                  const pct = Math.min(100, Math.round((qty / 10_000) * 100));
                  const iconEntry = COMMODITY_ICONS[code];
                  const ItemIcon = iconEntry.Icon;

                  const est250 = Math.round(250 * unitMid * (1 + TRADE_COMMISSION_RATE));
                  const est1000 = Math.round(1000 * unitMid * (1 + TRADE_COMMISSION_RATE));

                  return (
                    <div
                      key={code}
                      className="rounded-xl border border-white/10 bg-surface-2 p-3.5"
                    >
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <div className="flex items-center gap-2.5">
                          <div
                            className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border ${iconEntry.badgeClass}`}
                          >
                            <ItemIcon className="h-4 w-4" strokeWidth={2} />
                          </div>
                          <div>
                            <span className="block text-[14px] font-semibold text-text">
                              {meta?.name_tr ?? code}
                            </span>
                            <span className="text-[11px] tabular-nums text-text-muted">
                              Anlık Fiyat: {formatRate(unitMid)} ₺ · Ort. Maliyet:{' '}
                              {formatMoney(inv?.avg_unit_cost ?? 0, 'TRY')}
                            </span>
                          </div>
                        </div>

                        <div className="text-right">
                          <span className="block text-[14px] font-bold tabular-nums whitespace-nowrap text-text">
                            {formatInt(qty)} / 10.000 {meta?.unit_label}
                          </span>
                          {qty < 150 && (
                            <span className="text-[11px] font-semibold text-loss">
                              Kritik Stok
                            </span>
                          )}
                        </div>
                      </div>

                      <div className="mt-2.5 h-2 w-full overflow-hidden rounded-full bg-bg">
                        <div
                          className={`h-full rounded-full ${
                            qty < 150 ? 'bg-loss' : 'bg-accent'
                          }`}
                          style={{ width: `${Math.max(2, pct)}%` }}
                        />
                      </div>

                      {/* 7/24 Tek Tıkla Hızlı Tedarik Butonları */}
                      <div className="mt-3 flex flex-wrap items-center justify-between gap-2">
                        <div className="flex flex-wrap items-center gap-2">
                          <button
                            type="button"
                            disabled={
                              room < 250 ||
                              spendableTry < est250 ||
                              busyAction === `supply-${code}-250`
                            }
                            onClick={() => void quickBuyCommodity(code, 250)}
                            className="min-h-[36px] rounded-lg border border-profit/35 bg-profit/15 px-3 text-[12px] font-bold tabular-nums whitespace-nowrap text-profit transition-colors hover:bg-profit hover:text-bg active:scale-[0.98] disabled:opacity-40"
                          >
                            {busyAction === `supply-${code}-250`
                              ? 'Alınıyor...'
                              : `+250 Al (~${formatMoney(est250, 'TRY')})`}
                          </button>
                          <button
                            type="button"
                            disabled={
                              room < 1000 ||
                              spendableTry < est1000 ||
                              busyAction === `supply-${code}-1000`
                            }
                            onClick={() => void quickBuyCommodity(code, 1000)}
                            className="min-h-[36px] rounded-lg border border-accent/35 bg-accent/15 px-3 text-[12px] font-bold tabular-nums whitespace-nowrap text-accent transition-colors hover:bg-accent hover:text-bg active:scale-[0.98] disabled:opacity-40"
                          >
                            {busyAction === `supply-${code}-1000`
                              ? 'Alınıyor...'
                              : `+1.000 Al (~${formatMoney(est1000, 'TRY')})`}
                          </button>
                        </div>

                        <button
                          type="button"
                          onClick={() => {
                            updateTradeDraft({
                              assetType: 'commodity',
                              symbol: code,
                              side: 'buy',
                            });
                            setActiveDrawer(null);
                            setActiveTab('market');
                          }}
                          className="inline-flex min-h-[36px] items-center gap-1 rounded-lg border border-white/10 bg-bg px-2.5 text-[12px] font-semibold whitespace-nowrap text-text-muted hover:text-text"
                        >
                          <span>Grafikte Aç</span>
                          <ArrowUpRight className="h-3.5 w-3.5" strokeWidth={2} />
                        </button>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
