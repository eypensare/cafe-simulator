import {
  Building2,
  Home,
  LineChart,
  MessageCircle,
  PackageCheck,
  X,
} from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import type { AppTab } from '../../types/game';
import { TopTickerBar } from './TopTickerBar';
import { EndOfDayToast } from './EndOfDayToast';
import { OnboardingFlow } from '../onboarding/OnboardingFlow';
import { AuthPanel } from '../auth/AuthPanel';
import { CafePanel } from '../panels/CafePanel';
import { MarketPanel } from '../panels/MarketPanel';
import { ChatPanel } from '../panels/ChatPanel';
import { CompanyPanel } from '../panels/CompanyPanel';
import { isSupabaseConfigured } from '../../lib/supabase';
import { useLiveGameClock } from '../../lib/gameClock';
import { formatMoney } from '../../lib/format';

const NAV_TABS: {
  id: Exclude<AppTab, 'court'>;
  label: string;
  shortHint: string;
  Icon: typeof Home;
  activeBorder: string;
  activeBg: string;
  activeText: string;
  iconBg: string;
  dotBg: string;
}[] = [
  {
    id: 'cafe',
    label: 'Ana Ekran',
    shortHint: 'Şube & Yönetim',
    Icon: Home,
    activeBorder: 'border-accent/60',
    activeBg: 'bg-accent/12',
    activeText: 'text-accent',
    iconBg: 'bg-accent/20 text-accent',
    dotBg: 'bg-accent',
  },
  {
    id: 'market',
    label: 'Borsa',
    shortHint: '7/24 Emtia & Döviz',
    Icon: LineChart,
    activeBorder: 'border-profit/60',
    activeBg: 'bg-profit/12',
    activeText: 'text-profit',
    iconBg: 'bg-profit/20 text-profit',
    dotBg: 'bg-profit',
  },
  {
    id: 'company',
    label: 'Şirket',
    shortHint: 'Cüzdan & Kredi',
    Icon: Building2,
    activeBorder: 'border-info/60',
    activeBg: 'bg-info/12',
    activeText: 'text-info',
    iconBg: 'bg-info/20 text-info',
    dotBg: 'bg-info',
  },
  {
    id: 'chat',
    label: 'Sohbet',
    shortHint: 'Genel & İlanlar',
    Icon: MessageCircle,
    activeBorder: 'border-social/60',
    activeBg: 'bg-social/12',
    activeText: 'text-social',
    iconBg: 'bg-social/20 text-social',
    dotBg: 'bg-social',
  },
];

function ActiveSectionContent({ tab }: { tab: AppTab }) {
  switch (tab) {
    case 'market':
      return <MarketPanel />;
    case 'chat':
      return <ChatPanel />;
    case 'company':
      return <CompanyPanel />;
    case 'cafe':
    case 'court':
    default:
      return <CafePanel />;
  }
}

export function AdaptiveShell() {
  const activeTab = useAppStore((s) => s.activeTab);
  const setActiveTab = useAppStore((s) => s.setActiveTab);
  const playerState = useAppStore((s) => s.playerState);
  const clockConfig = useAppStore((s) => s.clockConfig);
  const hasSession = useAppStore((s) => s.hasSession);
  const previewOnboarding = useAppStore((s) => s.previewOnboarding);
  const lastError = useAppStore((s) => s.lastError);
  const lastToast = useAppStore((s) => s.lastToast);
  const clearFeedback = useAppStore((s) => s.clearFeedback);

  const clock = useLiveGameClock(clockConfig);

  const normalizedTab: Exclude<AppTab, 'court'> =
    activeTab === 'court' ? 'cafe' : activeTab;

  const showAuthGate = isSupabaseConfigured && !hasSession && !previewOnboarding;
  const mustOnboard =
    previewOnboarding ||
    Boolean(playerState && !playerState.profile.onboarding_completed_at);

  const netStatusTry = playerState?.net_status_try ?? 0;

  return (
    <div className="flex min-h-dvh flex-col bg-bg text-text">
      <TopTickerBar />
      <EndOfDayToast />

      {showAuthGate ? (
        <main className="flex-1">
          <AuthPanel />
        </main>
      ) : mustOnboard ? (
        <main className="flex-1">
          {lastError && (
            <div aria-live="polite" className="mx-auto mt-2.5 w-full max-w-4xl px-3">
              <div className="flex items-center justify-between gap-2 rounded-xl border border-loss/40 bg-loss/10 px-3.5 py-2 text-[13px] font-medium text-loss">
                <span>{lastError}</span>
                <button
                  type="button"
                  aria-label="Bildirimi kapat"
                  onClick={clearFeedback}
                  className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg text-text-muted hover:text-text"
                >
                  <X className="h-4 w-4" strokeWidth={1.75} />
                </button>
              </div>
            </div>
          )}
          <OnboardingFlow />
        </main>
      ) : (
        <div className="mx-auto flex w-full max-w-[1440px] flex-1">
          {/* LAPTOP & MASAÜSTÜ SOL YAN MENÜ (hidden lg:flex) */}
          <aside
            aria-label="Masaüstü ana menü"
            className="hidden lg:sticky lg:top-[57px] lg:flex lg:h-[calc(100dvh-57px)] lg:w-52 lg:shrink-0 lg:flex-col lg:justify-between lg:border-r lg:border-white/10 lg:bg-surface lg:p-3 xl:w-56"
          >
            <nav className="space-y-1.5">
              <div className="px-2 pb-1 text-[11px] font-semibold tracking-wider text-text-faint uppercase">
                Operasyon
              </div>
              {NAV_TABS.map(
                ({
                  id,
                  label,
                  shortHint,
                  Icon,
                  activeBorder,
                  activeBg,
                  activeText,
                  iconBg,
                  dotBg,
                }) => {
                  const active = normalizedTab === id;
                  return (
                    <button
                      key={id}
                      type="button"
                      onClick={() => setActiveTab(id)}
                      className={`group flex min-h-[46px] w-full items-center justify-between gap-2.5 rounded-xl border px-2.5 py-2 text-left transition-colors duration-150 active:scale-[0.99] ${
                        active
                          ? `${activeBorder} ${activeBg} ${activeText}`
                          : 'border-transparent bg-transparent text-text-muted hover:border-white/10 hover:bg-surface-2 hover:text-text'
                      }`}
                    >
                      <span className="flex min-w-0 items-center gap-2.5">
                        <span
                          className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-lg transition-colors ${
                            active
                              ? iconBg
                              : 'bg-surface-2 text-text-muted group-hover:text-text'
                          }`}
                        >
                          <Icon className="h-4 w-4" strokeWidth={2} />
                        </span>
                        <span className="min-w-0">
                          <span className="block truncate text-[13px] font-semibold leading-tight">
                            {label}
                          </span>
                          <span className="block truncate text-[11px] leading-tight text-text-faint">
                            {shortHint}
                          </span>
                        </span>
                      </span>
                      {active && (
                        <span className={`h-2 w-2 shrink-0 rounded-full ${dotBg}`} />
                      )}
                    </button>
                  );
                },
              )}
            </nav>

            {/* Sol Alt Durum Özeti (7/24 Tedarik + Tempo + Net Durum) */}
            <div className="space-y-2 rounded-xl border border-white/10 bg-bg p-2.5 text-[11px]">
              <div className="flex items-center gap-1.5 font-semibold text-profit">
                <PackageCheck className="h-3.5 w-3.5 shrink-0" strokeWidth={2} />
                <span>7/24 Emtia Tedarik Açık</span>
              </div>
              <div className="flex items-center justify-between border-t border-white/10 pt-1.5 text-text-muted">
                <span>Tempo</span>
                <span className="font-semibold tabular-nums whitespace-nowrap text-text">
                  {clock.isDayPhase ? 'Gündüz · 6sn/sa' : 'Gece · 3sn/sa'}
                </span>
              </div>
              <div className="flex items-center justify-between text-text-muted">
                <span>Net Varlık</span>
                <span
                  className={`font-bold tabular-nums whitespace-nowrap ${
                    netStatusTry < 0 ? 'text-loss' : 'text-profit'
                  }`}
                >
                  {formatMoney(netStatusTry, 'TRY')}
                </span>
              </div>
            </div>
          </aside>

          {/* ANA İÇERİK ALANI (Mobil/Tablette pb-24, Laptop/Masaüstünde lg:pb-4) */}
          <div className="flex min-w-0 flex-1 flex-col">
            {(lastError || lastToast) && (
              <div aria-live="polite" className="w-full px-3 pt-2.5 lg:px-5">
                <div
                  className={`flex items-center justify-between gap-2 rounded-xl border px-3.5 py-2 text-[13px] font-medium ${
                    lastError
                      ? 'border-loss/40 bg-loss/10 text-loss'
                      : 'border-profit/40 bg-profit/10 text-profit'
                  }`}
                >
                  <span>{lastError ?? lastToast}</span>
                  <button
                    type="button"
                    aria-label="Bildirimi kapat"
                    onClick={clearFeedback}
                    className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg text-text-muted hover:text-text"
                  >
                    <X className="h-4 w-4" strokeWidth={1.75} />
                  </button>
                </div>
              </div>
            )}

            <main className="w-full flex-1 px-3 py-3 pb-24 lg:px-5 lg:py-3.5 lg:pb-4">
              <ActiveSectionContent tab={normalizedTab} />
            </main>
          </div>

          {/* MOBİL & TABLET ALT NAVİGASYON DOCK'U (SADECE lg:hidden) */}
          <nav
            aria-label="Mobil ana sekmeler"
            className="pb-safe pl-safe pr-safe pointer-events-none fixed inset-x-0 bottom-0 z-30 flex justify-center px-3 pb-2.5 lg:hidden"
          >
            <div className="pointer-events-auto grid w-full max-w-md grid-cols-4 gap-1.5 rounded-2xl border border-white/10 bg-surface p-1.5">
              {NAV_TABS.map(
                ({
                  id,
                  label,
                  Icon,
                  activeBorder,
                  activeBg,
                  activeText,
                  iconBg,
                }) => {
                  const active = normalizedTab === id;
                  return (
                    <button
                      key={id}
                      type="button"
                      onClick={() => setActiveTab(id)}
                      className={`flex min-h-[54px] flex-col items-center justify-center gap-1 rounded-xl border px-1.5 py-1.5 transition-colors duration-150 active:scale-[0.98] ${
                        active
                          ? `${activeBorder} ${activeBg} ${activeText}`
                          : 'border-transparent bg-transparent text-text-muted hover:bg-surface-2 hover:text-text'
                      }`}
                    >
                      <span
                        className={`flex h-7 w-7 items-center justify-center rounded-lg ${
                          active ? iconBg : 'bg-surface-2 text-text-muted'
                        }`}
                      >
                        <Icon className="h-4 w-4" strokeWidth={2} />
                      </span>
                      <span className="text-[11px] font-semibold leading-none whitespace-nowrap">
                        {label}
                      </span>
                    </button>
                  );
                },
              )}
            </div>
          </nav>
        </div>
      )}
    </div>
  );
}
