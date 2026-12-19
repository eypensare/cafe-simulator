import { AlertTriangle, Coffee, LogOut, Moon, Sun } from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import { formatInt, formatMoney } from '../../lib/format';
import { useLiveGameClock } from '../../lib/gameClock';
import { isSupabaseConfigured } from '../../lib/supabase';

export function TopTickerBar() {
  const playerState = useAppStore((s) => s.playerState);
  const hasSession = useAppStore((s) => s.hasSession);
  const signOut = useAppStore((s) => s.signOut);
  const clockConfig = useAppStore((s) => s.clockConfig);
  const districts = useAppStore((s) => s.districts);
  const previewOnboarding = useAppStore((s) => s.previewOnboarding);
  const setPreviewOnboarding = useAppStore((s) => s.setPreviewOnboarding);

  const clock = useLiveGameClock(clockConfig);
  const isDaytime = clock.isDayPhase;

  const branch = playerState?.branches[0];
  const district = districts.find((d) => d.code === branch?.district_code);
  const cafeTitle = playerState?.cafe?.name ?? 'Cafe Simulator';
  const spendableTry = playerState?.wallets.TRY ?? 0;
  const netStatusTry = playerState?.net_status_try ?? 0;
  const isBankrupt = netStatusTry < 0;
  const hasEnforcement =
    playerState?.loans.some((l) => l.status === 'in_enforcement') ?? false;

  return (
    <header className="pt-safe pl-safe pr-safe sticky top-0 z-30 border-b border-white/10 bg-surface">
      <div className="mx-auto flex max-w-[1440px] flex-wrap items-center justify-between gap-2 px-3 py-2 lg:px-4">
        {/* Sol: Şube Rozeti + Şube Adı (Gün #X) */}
        <div className="flex min-w-0 items-center gap-2.5">
          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border border-accent/30 bg-accent/15 text-accent">
            <Coffee className="h-4.5 w-4.5" strokeWidth={2} />
          </div>
          <div className="min-w-0 leading-tight">
            <div className="flex items-center gap-1.5">
              <span className="truncate text-[14px] font-semibold text-text">
                {cafeTitle}
              </span>
              <span className="shrink-0 rounded-full border border-white/10 bg-surface-2 px-2 py-0.5 text-[11px] font-semibold tabular-nums whitespace-nowrap text-accent">
                Gün #{formatInt(clock.gameDay)}
              </span>
            </div>
            <span className="block truncate text-[11px] text-text-muted">
              {district ? `İstanbul · ${district.name_tr}` : 'by nyxlabs'}
            </span>
          </div>
        </div>

        {/* Orta & Sağ: Saat Hapı + Borsa Rozeti + Altın Nakit Hapı */}
        <div className="flex flex-wrap items-center gap-2">
          {/* Canlı Saat Hapı (Gündüz 08:00-22:00 6sn/sa Güneş / Gece 22:00-08:00 3sn/sa Ay) */}
          <div
            title={
              isDaytime
                ? 'Gündüz akışı (08:00–22:00 · 1 saat = 6 sn)'
                : 'Hızlı gece akışı (22:00–08:00 · 1 saat = 3 sn)'
            }
            className="inline-flex items-center gap-1.5 rounded-full border border-white/10 bg-bg px-3 py-1.5"
          >
            {isDaytime ? (
              <Sun className="h-3.5 w-3.5 shrink-0 text-accent" strokeWidth={2} />
            ) : (
              <Moon className="h-3.5 w-3.5 shrink-0 text-info" strokeWidth={2} />
            )}
            <span className="text-[13px] font-semibold tabular-nums whitespace-nowrap text-text">
              {clock.clockOnlyLabel}
            </span>
          </div>

          {/* Borsa Seansı Rozeti (09:30–18:00 ~51 sn döviz seansı; hammadde 7/24 açık) */}
          <div
            title="Döviz seansı 09:30–18:00 (~51 sn) açıktır; kafe hammaddeleri 7/24 tedarik edilebilir."
            className={`inline-flex items-center gap-1.5 rounded-full border px-3 py-1.5 text-[12px] font-semibold tabular-nums whitespace-nowrap ${
              clock.isMarketOpen
                ? 'border-profit/30 bg-profit/15 text-profit'
                : 'border-white/10 bg-surface-2 text-text-muted'
            }`}
          >
            <span
              className={`h-2 w-2 rounded-full ${
                clock.isMarketOpen ? 'bg-profit' : 'bg-text-faint'
              }`}
            />
            {clock.isMarketOpen
              ? `Borsa Açık · ${Math.ceil(clock.secondsToClose)}sn`
              : `Borsa Kapalı · ${Math.ceil(clock.secondsToOpen)}sn`}
          </div>

          {/* Altın ₺ İkonlu Nakit Bakiye Hapı */}
          <div className="inline-flex items-center gap-2 rounded-full border border-accent/35 bg-bg px-3 py-1.5">
            <span className="flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-accent text-[12px] font-bold text-bg">
              ₺
            </span>
            <span className="text-[13px] font-semibold tabular-nums whitespace-nowrap text-text">
              {formatMoney(spendableTry, 'TRY')}
            </span>
            {(isBankrupt || hasEnforcement) && (
              <span className="inline-flex items-center gap-1 rounded-full bg-loss/15 px-1.5 py-0.5 text-[11px] font-semibold whitespace-nowrap text-loss">
                <AlertTriangle className="h-3 w-3" strokeWidth={2} />
                {isBankrupt ? 'Battınız!' : 'İcra %50'}
              </span>
            )}
          </div>

          {!isSupabaseConfigured && (
            <button
              type="button"
              onClick={() => setPreviewOnboarding(!previewOnboarding)}
              className="min-h-[34px] rounded-full border border-white/10 bg-surface-2 px-3 text-[12px] font-medium text-text-muted hover:text-text"
            >
              {previewOnboarding ? 'Oyuna Geç' : 'Kurulum'}
            </button>
          )}

          {hasSession && (
            <button
              type="button"
              aria-label="Oturumu kapat"
              onClick={() => void signOut()}
              className="flex h-9 w-9 items-center justify-center rounded-full border border-white/10 bg-surface-2 text-text-muted transition-colors hover:border-loss/50 hover:text-loss"
            >
              <LogOut className="h-4 w-4" strokeWidth={1.75} />
            </button>
          )}
        </div>
      </div>
    </header>
  );
}
