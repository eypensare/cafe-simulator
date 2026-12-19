import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import type {
  AppTab,
  CandleBar,
  ChatChannel,
  ChatMessageItem,
  CommodityCode,
  CompanySubTab,
  DistrictInfo,
  EndOfDayReport,
  FxRateItem,
  LedgerEntryItem,
  LiveCafeTickResult,
  MarketAssetType,
  MarketCommodityItem,
  MarketNewsItem,
  MenuItemCode,
  OnboardingChoice,
  PlayerState,
  PnlSummary,
  ServerClockPayload,
  StaffRole,
  UpgradeCode,
} from '../types/game';
import {
  INITIAL_COMMODITIES,
  INITIAL_FX_RATES,
  ISTANBUL_DISTRICTS,
  MENU_CATALOG,
  mapRpcErrorToTurkish,
} from '../constants/economy';
import {
  type ClockConfigState,
  DEFAULT_CLOCK_CONFIG,
} from '../lib/gameClock';
import { supabase } from '../lib/supabase';

interface OnboardingDraft {
  step: 1 | 2 | 3;
  cafeName: string;
  username: string;
  termsAccepted: boolean;
  choice: OnboardingChoice;
  cityCode: string;
  districtCode: string;
}

interface TradeDraft {
  assetType: MarketAssetType;
  symbol: string;
  side: 'buy' | 'sell';
  quantity: string;
}

interface LoanDraft {
  principal: string;
  termDays: 3 | 7 | 14;
}

const COLLECT_MIN_INTERVAL_MS = 4000; // Server collect_cafe_revenue rate limit is 2.2s
const PULSE_MIN_INTERVAL_MS = 1500;
const COLLECT_LOCK_STORAGE_KEY = 'nyxlabs-cafe-last-collect-ms';

let pulseMarketInFlight = false;
let lastPulseMarketAtMs = 0;
let autoTickInFlight = false;
let lastCollectAttemptAtMs = 0;

function readSharedLastCollectMs(branchId: string): number {
  try {
    const raw = window.localStorage.getItem(`${COLLECT_LOCK_STORAGE_KEY}:${branchId}`);
    const parsed = raw ? Number(raw) : 0;
    return Number.isFinite(parsed) ? parsed : 0;
  } catch {
    return 0;
  }
}

function writeSharedLastCollectMs(branchId: string, nowMs: number): void {
  lastCollectAttemptAtMs = nowMs;
  try {
    window.localStorage.setItem(`${COLLECT_LOCK_STORAGE_KEY}:${branchId}`, String(nowMs));
  } catch {
    // Ignore storage quota / privacy mode errors
  }
}

function buildClockConfig(
  payload: ServerClockPayload | undefined,
  prev: ClockConfigState,
): ClockConfigState {
  if (!payload?.epoch_utc) return prev;
  const epochMs = Date.parse(payload.epoch_utc);
  const serverNowMs = payload.server_now ? Date.parse(payload.server_now) : Date.now();
  if (!Number.isFinite(epochMs)) return prev;
  return {
    epochUtcMs: epochMs,
    serverOffsetMs: Number.isFinite(serverNowMs) ? serverNowMs - Date.now() : 0,
    dayStartMinute: Number(payload.day_start_minute) || 480,
    nightStartMinute: Number(payload.night_start_minute) || 1320,
    daySecPerHour: Number(payload.day_sec_per_hour) || 6,
    nightSecPerHour: Number(payload.night_sec_per_hour) || 3,
    marketOpenMinute: Number(payload.market_open_minute) || 570,
    marketCloseMinute: Number(payload.market_close_minute) || 1080,
  };
}

function makeEodReportFromPnl(
  day: number,
  pnl: PnlSummary | undefined,
  fallbackHeadline: string,
): EndOfDayReport {
  const gross = Number(pnl?.gross_revenue_try ?? 0);
  const cogs = Number(pnl?.cogs_try ?? 0);
  const rent = Number(pnl?.rent_cost_try ?? 0);
  const payroll = Number(pnl?.staff_cost_try ?? 0);
  const interest = Number(pnl?.loan_interest_try ?? 0);
  const net = gross - cogs - rent - payroll - interest;

  return {
    gameDay: day,
    grossSalesTry: gross,
    cogsTry: cogs,
    rentTry: rent,
    payrollTry: payroll,
    netProfitTry: net,
    cupsSold: Number(pnl?.cups_sold ?? 0),
    eventHeadline: pnl?.event_headline || fallbackHeadline,
    pinned: false,
    expiresAtMs: Date.now() + 6000,
  };
}

interface AppStoreState {
  // UI & Drafts (persisted in localStorage; zero authoritative economic data)
  activeTab: AppTab;
  companySubTab: CompanySubTab;
  previewOnboarding: boolean;
  onboardingDraft: OnboardingDraft;
  tradeDraft: TradeDraft;
  menuPriceDrafts: Record<string, Record<MenuItemCode, string>>;
  chatChannel: ChatChannel;
  chatDraft: string;
  loanDraft: LoanDraft;

  // Non-persisted runtime state (sourced strictly from Supabase)
  isLoading: boolean;
  hasSession: boolean;
  isAnonymousSession: boolean;
  busyAction: string | null;
  lastError: string | null;
  lastToast: string | null;
  clockConfig: ClockConfigState;
  playerState: PlayerState | null;
  districts: DistrictInfo[];
  fxRates: FxRateItem[];
  commodities: MarketCommodityItem[];
  marketNews: MarketNewsItem[];
  candles: CandleBar[];
  chatMessages: ChatMessageItem[];
  ledgerEntries: LedgerEntryItem[];
  lastCafeTick: LiveCafeTickResult | null;
  eodReport: EndOfDayReport | null;
  lastReportedGameDay: number;

  // UI mutations
  setActiveTab: (tab: AppTab) => void;
  setCompanySubTab: (subTab: CompanySubTab) => void;
  setPreviewOnboarding: (open: boolean) => void;
  updateOnboardingDraft: (patch: Partial<OnboardingDraft>) => void;
  updateTradeDraft: (patch: Partial<TradeDraft>) => void;
  setMenuPriceDraft: (branchId: string, item: MenuItemCode, value: string) => void;
  setChatChannel: (channel: ChatChannel) => void;
  setChatDraft: (text: string) => void;
  updateLoanDraft: (patch: Partial<LoanDraft>) => void;
  clearFeedback: () => void;
  togglePinEodReport: () => void;
  dismissEodReport: () => void;

  // Server actions
  bootstrapFromServer: () => Promise<void>;
  loadLedgerHistory: () => Promise<void>;
  loadCandles: (assetType: MarketAssetType, symbol: string) => Promise<void>;
  pulseMarket: () => Promise<void>;
  autoTickCafe: (triggerEodForDay?: number) => Promise<void>;
  signOut: () => Promise<void>;
  submitOnboarding: () => Promise<void>;
  executeTrade: () => Promise<void>;
  quickBuyCommodity: (commodity: CommodityCode, quantity: number) => Promise<void>;
  saveMenuPrices: (branchId: string) => Promise<void>;
  collectRevenue: (branchId: string) => Promise<void>;
  hireStaff: (branchId: string, role: StaffRole) => Promise<void>;
  fireStaff: (branchId: string, role: StaffRole) => Promise<void>;
  upgradeEquipment: (branchId: string, code: UpgradeCode) => Promise<void>;
  takeLoan: () => Promise<void>;
  repayLoan: (loanId: string, amount: number) => Promise<void>;
  sendChat: () => Promise<void>;
}

export const useAppStore = create<AppStoreState>()(
  persist(
    (set, get) => ({
      activeTab: 'cafe',
      companySubTab: 'finance',
      previewOnboarding: true,
      onboardingDraft: {
        step: 1,
        cafeName: '',
        username: '',
        termsAccepted: false,
        choice: 'bootstrapped',
        cityCode: 'istanbul',
        districtCode: 'uskudar',
      },
      tradeDraft: {
        assetType: 'commodity',
        symbol: 'coffee',
        side: 'buy',
        quantity: '100',
      },
      menuPriceDrafts: {},
      chatChannel: 'general',
      chatDraft: '',
      loanDraft: {
        principal: '100000',
        termDays: 7,
      },

      isLoading: false,
      hasSession: false,
      isAnonymousSession: false,
      busyAction: null,
      lastError: null,
      lastToast: null,
      clockConfig: DEFAULT_CLOCK_CONFIG,
      playerState: null,
      districts: ISTANBUL_DISTRICTS,
      fxRates: INITIAL_FX_RATES,
      commodities: INITIAL_COMMODITIES,
      marketNews: [],
      candles: [],
      chatMessages: [],
      ledgerEntries: [],
      lastCafeTick: null,
      eodReport: null,
      lastReportedGameDay: 0,

      setActiveTab: (activeTab) => {
        set({ activeTab, lastError: null });
        if (activeTab === 'company' && get().companySubTab === 'history') {
          void get().loadLedgerHistory();
        }
      },
      setCompanySubTab: (companySubTab) => {
        set({ companySubTab });
        if (companySubTab === 'history') {
          void get().loadLedgerHistory();
        }
      },
      setPreviewOnboarding: (previewOnboarding) => set({ previewOnboarding }),
      updateOnboardingDraft: (patch) =>
        set((s) => ({
          onboardingDraft: { ...s.onboardingDraft, ...patch },
          lastError: null,
        })),
      updateTradeDraft: (patch) =>
        set((s) => ({
          tradeDraft: { ...s.tradeDraft, ...patch },
          lastError: null,
        })),
      setMenuPriceDraft: (branchId, item, value) =>
        set((s) => {
          const existing = s.menuPriceDrafts[branchId] ?? {
            espresso: String(MENU_CATALOG.espresso.ref_price),
            latte: String(MENU_CATALOG.latte.ref_price),
            syrup_latte: String(MENU_CATALOG.syrup_latte.ref_price),
          };
          return {
            menuPriceDrafts: {
              ...s.menuPriceDrafts,
              [branchId]: { ...existing, [item]: value },
            },
          };
        }),
      setChatChannel: (chatChannel) => set({ chatChannel }),
      setChatDraft: (chatDraft) => set({ chatDraft }),
      updateLoanDraft: (patch) =>
        set((s) => ({ loanDraft: { ...s.loanDraft, ...patch }, lastError: null })),
      clearFeedback: () => set({ lastError: null, lastToast: null }),
      togglePinEodReport: () =>
        set((s) =>
          s.eodReport
            ? { eodReport: { ...s.eodReport, pinned: !s.eodReport.pinned } }
            : {},
        ),
      dismissEodReport: () => set({ eodReport: null }),

      loadLedgerHistory: async () => {
        if (!supabase || !get().hasSession) return;
        const { data } = await supabase
          .from('ledger_entries')
          .select('id, tx_id, currency, entry_type, amount, balance_after, created_at')
          .eq('account_kind', 'user')
          .order('created_at', { ascending: false })
          .limit(60);
        if (data) {
          set({ ledgerEntries: data as LedgerEntryItem[] });
        }
      },

      bootstrapFromServer: async () => {
        if (!supabase) return;
        set({ isLoading: true });
        try {
          const [districtsRes, pulseRes] = await Promise.all([
            supabase
              .from('districts')
              .select('*')
              .eq('is_active', true)
              .order('sort_order', { ascending: true }),
            supabase.rpc('pulse_market'),
          ]);

          if (districtsRes.data && districtsRes.data.length > 0) {
            set({ districts: districtsRes.data as DistrictInfo[] });
          }
          if (pulseRes.data) {
            const p = pulseRes.data as {
              clock?: ServerClockPayload;
              fx_rates?: FxRateItem[];
              commodities?: MarketCommodityItem[];
              news?: MarketNewsItem[];
            };
            set((s) => ({
              clockConfig: buildClockConfig(p.clock, s.clockConfig),
              fxRates: p.fx_rates && p.fx_rates.length > 0 ? p.fx_rates : s.fxRates,
              commodities:
                p.commodities && p.commodities.length > 0 ? p.commodities : s.commodities,
              marketNews: p.news ?? s.marketNews,
            }));
          }

          const { data: sessionData } = await supabase.auth.getSession();
          if (sessionData.session) {
            const isAnon = Boolean(sessionData.session.user.is_anonymous);
            const [stateRes, chatRes] = await Promise.all([
              supabase.rpc('get_my_state'),
              supabase
                .from('chat_messages')
                .select('id, channel, user_id, body, created_at, profiles(username)')
                .order('created_at', { ascending: false })
                .limit(50),
            ]);
            if (stateRes.error) throw stateRes.error;
            const parsedState = stateRes.data as PlayerState;
            const formattedChat: ChatMessageItem[] = (
              (chatRes.data ?? []) as Array<{
                id: number;
                channel: ChatChannel;
                user_id: string;
                body: string;
                created_at: string;
                profiles: { username?: string } | Array<{ username?: string }> | null;
              }>
            )
              .map((row) => {
                const prof = Array.isArray(row.profiles) ? row.profiles[0] : row.profiles;
                return {
                  id: row.id,
                  channel: row.channel,
                  user_id: row.user_id,
                  username: prof?.username ?? 'oyuncu',
                  body: row.body,
                  created_at: row.created_at,
                };
              })
              .reverse();

            set((s) => ({
              hasSession: true,
              isAnonymousSession: isAnon,
              clockConfig: buildClockConfig(parsedState.clock, s.clockConfig),
              playerState: parsedState,
              previewOnboarding: !parsedState.profile.onboarding_completed_at,
              chatMessages: formattedChat,
              lastReportedGameDay:
                s.lastReportedGameDay || (parsedState.clock?.game_day ?? 1),
            }));

            await get().loadCandles(get().tradeDraft.assetType, get().tradeDraft.symbol);
            if (get().activeTab === 'company' && get().companySubTab === 'history') {
              await get().loadLedgerHistory();
            }
          } else {
            set({
              hasSession: false,
              isAnonymousSession: false,
              playerState: null,
              previewOnboarding: false,
            });
          }
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ isLoading: false });
        }
      },

      loadCandles: async (assetType, symbol) => {
        if (!supabase) return;
        const { data } = await supabase
          .from('market_price_history')
          .select('bucket_start, open, high, low, close')
          .eq('asset_type', assetType)
          .eq('symbol', symbol)
          .order('bucket_start', { ascending: true })
          .limit(120);
        if (data) {
          set({
            candles: data.map((row) => ({
              time: Math.floor(new Date(row.bucket_start as string).getTime() / 1000),
              open: Number(row.open),
              high: Number(row.high),
              low: Number(row.low),
              close: Number(row.close),
            })),
          });
        }
      },

      pulseMarket: async () => {
        if (!supabase) return;
        const nowMs = Date.now();
        if (pulseMarketInFlight || nowMs - lastPulseMarketAtMs < PULSE_MIN_INTERVAL_MS) {
          return;
        }
        pulseMarketInFlight = true;
        lastPulseMarketAtMs = nowMs;
        try {
          const { data, error } = await supabase.rpc('pulse_market');
          if (error || !data) return;
          const p = data as {
            ticked?: boolean;
            clock?: ServerClockPayload;
            fx_rates?: FxRateItem[];
            commodities?: MarketCommodityItem[];
            news?: MarketNewsItem[];
          };
          set((s) => ({
            clockConfig: buildClockConfig(p.clock, s.clockConfig),
            fxRates: p.fx_rates && p.fx_rates.length > 0 ? p.fx_rates : s.fxRates,
            commodities:
              p.commodities && p.commodities.length > 0 ? p.commodities : s.commodities,
            marketNews: p.news ?? s.marketNews,
          }));
          if (p.ticked) {
            const { assetType, symbol } = get().tradeDraft;
            await get().loadCandles(assetType, symbol);
          }
        } catch {
          // Sessiz arka plan yenilemesi
        } finally {
          pulseMarketInFlight = false;
        }
      },

      autoTickCafe: async (triggerEodForDay) => {
        if (!supabase) return;
        const state = get().playerState;
        const branch = state?.branches[0];
        if (!state || !branch || get().busyAction) return;
        if (autoTickInFlight && !triggerEodForDay) return;

        autoTickInFlight = true;
        try {
          const nowMs = Date.now();
          const serverNowMs = nowMs + get().clockConfig.serverOffsetMs;
          const lastCollectedMs = Date.parse(branch.last_collected_at);
          const serverElapsedMs = Number.isFinite(lastCollectedMs)
            ? serverNowMs - lastCollectedMs
            : COLLECT_MIN_INTERVAL_MS;
          const sharedLastAttemptMs = Math.max(
            lastCollectAttemptAtMs,
            readSharedLastCollectMs(branch.id),
          );
          const canCollect =
            serverElapsedMs >= COLLECT_MIN_INTERVAL_MS &&
            nowMs - sharedLastAttemptMs >= COLLECT_MIN_INTERVAL_MS;

          if (canCollect) {
            writeSharedLastCollectMs(branch.id, nowMs);
            const tickRes = await supabase.rpc('collect_cafe_revenue', {
              p_branch_id: branch.id,
            });
            if (!tickRes.error && tickRes.data) {
              set({ lastCafeTick: tickRes.data as LiveCafeTickResult });
            }
          }

          const stateRes = await supabase.rpc('get_my_state');
          if (!stateRes.error && stateRes.data) {
            const nextState = stateRes.data as PlayerState;
            set((s) => {
              let nextEod = s.eodReport;
              let nextReportedDay = s.lastReportedGameDay;

              if (
                triggerEodForDay &&
                triggerEodForDay > s.lastReportedGameDay
              ) {
                const pnlSource =
                  nextState.pnl_today?.game_day === triggerEodForDay
                    ? nextState.pnl_today
                    : nextState.pnl_prev_day;
                const fallbackNews =
                  s.marketNews.find((n) => n.game_day === triggerEodForDay)
                    ?.headline_tr ??
                  'Sakin piyasa günü — arz ve talep dengede tamamlandı.';

                nextEod = makeEodReportFromPnl(
                  triggerEodForDay,
                  pnlSource,
                  fallbackNews,
                );
                nextReportedDay = triggerEodForDay;
              }

              return {
                playerState: nextState,
                clockConfig: buildClockConfig(nextState.clock, s.clockConfig),
                eodReport: nextEod,
                lastReportedGameDay: nextReportedDay,
              };
            });

            if (get().activeTab === 'company' && get().companySubTab === 'history') {
              await get().loadLedgerHistory();
            }
          }
        } catch {
          // Arka plan akışı sessiz çalışır
        } finally {
          autoTickInFlight = false;
        }
      },

      signOut: async () => {
        if (!supabase) return;
        await supabase.auth.signOut();
        set({
          hasSession: false,
          isAnonymousSession: false,
          playerState: null,
          previewOnboarding: false,
          ledgerEntries: [],
          lastCafeTick: null,
          eodReport: null,
        });
      },

      submitOnboarding: async () => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const { onboardingDraft } = get();
        set({ busyAction: 'onboarding', lastError: null });
        try {
          const { data, error } = await supabase.rpc('complete_onboarding', {
            p_cafe_name: onboardingDraft.cafeName.trim(),
            p_choice: onboardingDraft.choice,
            p_city_code: onboardingDraft.cityCode,
            p_district_code: onboardingDraft.districtCode,
            p_username: onboardingDraft.username.trim() || null,
          });
          if (error) throw error;
          const nextState = data as PlayerState;
          set((s) => ({
            playerState: nextState,
            clockConfig: buildClockConfig(nextState.clock, s.clockConfig),
            previewOnboarding: false,
            lastToast: 'Şube açılışı tamamlandı.',
          }));
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      executeTrade: async () => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const { tradeDraft, fxRates, commodities } = get();
        const qty = Number(tradeDraft.quantity);
        if (!Number.isFinite(qty) || qty <= 0) {
          set({ lastError: mapRpcErrorToTurkish('INVALID_AMOUNT') });
          return;
        }
        set({ busyAction: 'trade', lastError: null });
        try {
          if (tradeDraft.assetType === 'commodity') {
            const item = commodities.find((c) => c.code === tradeDraft.symbol);
            const refMid = item?.mid_price ?? 10;
            if (tradeDraft.side === 'buy') {
              const maxTotal = Number((qty * refMid * 1.12).toFixed(2));
              const { error } = await supabase.rpc('buy_commodity', {
                p_commodity: tradeDraft.symbol,
                p_quantity: Math.trunc(qty),
                p_max_total: maxTotal,
              });
              if (error) throw error;
            } else {
              const minTotal = Number((qty * refMid * 0.88).toFixed(2));
              const { error } = await supabase.rpc('sell_commodity', {
                p_commodity: tradeDraft.symbol,
                p_quantity: Math.trunc(qty),
                p_min_total: minTotal,
              });
              if (error) throw error;
            }
          } else {
            const fx = fxRates.find((f) => f.currency === tradeDraft.symbol);
            const refRate = fx?.mid_rate ?? 36;
            if (tradeDraft.side === 'buy') {
              const maxTry = Number((qty * refRate * 1.12).toFixed(2));
              const { error } = await supabase.rpc('buy_fx', {
                p_currency: tradeDraft.symbol,
                p_amount: Number(qty.toFixed(2)),
                p_max_try_total: maxTry,
              });
              if (error) throw error;
            } else {
              const minTry = Number((qty * refRate * 0.88).toFixed(2));
              const { error } = await supabase.rpc('sell_fx', {
                p_currency: tradeDraft.symbol,
                p_amount: Number(qty.toFixed(2)),
                p_min_try_total: minTry,
              });
              if (error) throw error;
            }
          }
          set({ lastToast: 'Emir gerçekleşti.' });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      quickBuyCommodity: async (commodity, quantity) => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const qty = Math.trunc(quantity);
        if (!Number.isFinite(qty) || qty <= 0) return;
        const item = get().commodities.find((c) => c.code === commodity);
        const refMid = item?.mid_price ?? 18;
        const maxTotal = Number((qty * refMid * 1.15).toFixed(2));
        set({ busyAction: `supply-${commodity}-${qty}`, lastError: null });
        try {
          const { error } = await supabase.rpc('buy_commodity', {
            p_commodity: commodity,
            p_quantity: qty,
            p_max_total: maxTotal,
          });
          if (error) throw error;
          set({
            lastToast: `+${qty} ${item?.unit_label ?? 'birim'} ${item?.name_tr ?? commodity} depoya eklendi.`,
          });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      saveMenuPrices: async (branchId) => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const draft = get().menuPriceDrafts[branchId];
        if (!draft) return;
        set({ busyAction: 'menu', lastError: null });
        try {
          const { error } = await supabase.rpc('set_menu_prices', {
            p_branch_id: branchId,
            p_prices: {
              espresso: Number(draft.espresso),
              latte: Number(draft.latte),
              syrup_latte: Number(draft.syrup_latte),
            },
          });
          if (error) throw error;
          set({ lastToast: 'Menü fiyatları güncellendi.' });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      collectRevenue: async (branchId) => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        set({ busyAction: 'collect', lastError: null });
        writeSharedLastCollectMs(branchId, Date.now());
        try {
          const { data, error } = await supabase.rpc('collect_cafe_revenue', {
            p_branch_id: branchId,
          });
          if (error) throw error;
          set({
            lastCafeTick: data as LiveCafeTickResult,
            lastToast: 'Şube geliri tahsil edildi.',
          });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      hireStaff: async (branchId, role) => {
        if (!supabase) return;
        set({ busyAction: `hire-${role}`, lastError: null });
        try {
          const { data, error } = await supabase.rpc('hire_staff', {
            p_branch_id: branchId,
            p_role: role,
          });
          if (error) throw error;
          set({
            playerState: data as PlayerState,
            lastToast: 'Yeni eleman kadroya katıldı.',
          });
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      fireStaff: async (branchId, role) => {
        if (!supabase) return;
        set({ busyAction: `fire-${role}`, lastError: null });
        try {
          const { data, error } = await supabase.rpc('fire_staff', {
            p_branch_id: branchId,
            p_role: role,
          });
          if (error) throw error;
          set({
            playerState: data as PlayerState,
            lastToast: 'Eleman kadrodan çıkarıldı.',
          });
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      upgradeEquipment: async (branchId, code) => {
        if (!supabase) return;
        set({ busyAction: `upg-${code}`, lastError: null });
        try {
          const { data, error } = await supabase.rpc('upgrade_branch_equipment', {
            p_branch_id: branchId,
            p_upgrade_code: code,
          });
          if (error) throw error;
          set({
            playerState: data as PlayerState,
            lastToast: 'Ekipman yükseltmesi tamamlandı.',
          });
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      takeLoan: async () => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const { loanDraft } = get();
        set({ busyAction: 'loan', lastError: null });
        try {
          const { error } = await supabase.rpc('take_bank_loan', {
            p_principal: Number(loanDraft.principal),
            p_term_days: loanDraft.termDays,
          });
          if (error) throw error;
          set({ lastToast: 'TL banka kredisi hesabınıza aktarıldı.' });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      repayLoan: async (loanId, amount) => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        set({ busyAction: `repay-${loanId}`, lastError: null });
        try {
          const { error } = await supabase.rpc('repay_bank_loan', {
            p_loan_id: loanId,
            p_amount: amount,
          });
          if (error) throw error;
          set({ lastToast: 'Kredi ödemesi işlendi.' });
          await get().bootstrapFromServer();
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },

      sendChat: async () => {
        if (!supabase) {
          set({ lastError: 'Supabase projesi henüz bağlanmadı (.env bekleniyor).' });
          return;
        }
        const { chatChannel, chatDraft } = get();
        if (!chatDraft.trim()) return;
        set({ busyAction: 'chat', lastError: null });
        try {
          const { error } = await supabase.rpc('send_chat_message', {
            p_channel: chatChannel,
            p_body: chatDraft.trim(),
          });
          if (error) throw error;
          set({ chatDraft: '' });
        } catch (err) {
          set({ lastError: mapRpcErrorToTurkish(err) });
        } finally {
          set({ busyAction: null });
        }
      },
    }),
    {
      name: 'nyxlabs-cafe-ui-v1',
      partialize: (state) => ({
        activeTab: state.activeTab,
        companySubTab: state.companySubTab,
        onboardingDraft: state.onboardingDraft,
        tradeDraft: state.tradeDraft,
        menuPriceDrafts: state.menuPriceDrafts,
        chatChannel: state.chatChannel,
        chatDraft: state.chatDraft,
        loanDraft: state.loanDraft,
      }),
    },
  ),
);
