export type CurrencyCode = 'TRY' | 'USD' | 'EUR';
export type CommodityCode = 'coffee' | 'milk' | 'sugar' | 'cups';
export type MarketAssetType = 'fx' | 'commodity';
export type OnboardingChoice = 'bootstrapped' | 'family_backed';
export type LoanKind = 'bank' | 'family';
export type LoanStatus = 'active' | 'repaid' | 'in_enforcement' | 'settled';
export type ChatChannel = 'general' | 'market';
export type ReportReason = 'spam' | 'harassment' | 'hate' | 'sexual' | 'scam' | 'other';
export type AppTab = 'cafe' | 'market' | 'court' | 'chat' | 'company';
export type CompanySubTab = 'finance' | 'history';
export type MenuItemCode = 'espresso' | 'latte' | 'syrup_latte';
export type StaffRole = 'barista' | 'waiter' | 'manager';
export type UpgradeCode =
  | 'espresso_machine'
  | 'seating_decor'
  | 'smart_grinder'
  | 'pos_kiosk';

export interface ServerClockPayload {
  epoch_utc: string;
  server_now: string;
  real_seconds_per_game_hour: number;
  day_start_minute?: number;
  night_start_minute?: number;
  day_sec_per_hour?: number;
  night_sec_per_hour?: number;
  day_length_sec?: number;
  market_open_minute: number;
  market_close_minute: number;
  game_day: number;
  minute_of_day: number;
  hour: number;
  minute: number;
  time_label: string;
  is_market_open: boolean;
  seconds_to_open: number;
  seconds_to_close: number;
  seconds_to_eod?: number;
  is_weekend: boolean;
}

export interface DistrictInfo {
  code: string;
  city_code: string;
  name_tr: string;
  tagline_tr: string;
  setup_deposit_rent: number;
  setup_renovation: number;
  setup_equipment: number;
  setup_initial_stock: number;
  monthly_rent: number;
  monthly_staff_cost: number;
  base_hourly_customers: number;
  price_sensitivity: number;
  weekday_multiplier: number;
  weekend_multiplier: number;
  initial_stock: Record<CommodityCode, number>;
}

export interface WalletBalance {
  currency: CurrencyCode;
  balance: number;
}

export interface InventoryItem {
  commodity: CommodityCode;
  quantity: number;
  avg_unit_cost: number;
}

export interface CafeBranch {
  id: string;
  cafe_id: string;
  city_code: string;
  district_code: string;
  menu_prices: Record<MenuItemCode, number>;
  unpaid_opex_try: number;
  last_collected_at: string;
}

export interface BankLoan {
  id: string;
  loan_kind: LoanKind;
  principal: number;
  daily_rate_bps: number;
  term_days: number;
  scheduled_interest: number;
  total_due: number;
  principal_paid: number;
  interest_paid: number;
  remaining_total: number;
  status: LoanStatus;
  due_at: string;
  enforcement_started_at: string | null;
  created_at: string;
}

export interface PnlSummary {
  game_day?: number;
  gross_revenue_try: number;
  cogs_try: number;
  cups_sold?: number;
  rent_cost_try: number;
  staff_cost_try: number;
  loan_interest_try: number;
  commission_try: number;
  event_headline?: string;
}

export interface PlayerState {
  clock?: ServerClockPayload;
  profile: {
    id: string;
    username: string;
    role: 'player' | 'admin';
    credit_score: number;
    lifetime_revenue: number;
    onboarding_choice: OnboardingChoice | null;
    onboarding_completed_at: string | null;
    terms_accepted_at: string | null;
    muted_until: string | null;
    created_at: string;
  };
  cafe: {
    id: string;
    name: string;
  } | null;
  branches: CafeBranch[];
  staff?: Record<StaffRole, number>;
  upgrades?: Record<UpgradeCode, number>;
  wallets: Record<CurrencyCode, number>;
  inventories: Record<CommodityCode, InventoryItem>;
  loans: BankLoan[];
  total_debt_try: number;
  net_status_try: number;
  pnl_24h: PnlSummary;
  pnl_today?: PnlSummary;
  pnl_prev_day?: PnlSummary;
}

export interface LiveCafeTickResult {
  game_day: number;
  game_hours_collected: number;
  cups_sold: number;
  sold_breakdown: Record<MenuItemCode, number>;
  used_stock: Record<CommodityCode, number>;
  rush_multiplier: number;
  hourly_capacity: number;
  gross_revenue_try: number;
  cogs_try: number;
  rent_paid_try: number;
  staff_paid_try: number;
}

export interface EndOfDayReport {
  gameDay: number;
  grossSalesTry: number;
  cogsTry: number;
  rentTry: number;
  payrollTry: number;
  netProfitTry: number;
  cupsSold: number;
  eventHeadline: string;
  pinned: boolean;
  expiresAtMs: number;
}

export interface MarketNewsItem {
  id: number;
  game_day: number;
  game_time_label: string;
  asset_type: MarketAssetType;
  symbol: string;
  headline_tr: string;
  impact_pct: number;
  created_at: string;
}

export interface FxRateItem {
  currency: 'USD' | 'EUR';
  name_tr: string;
  base_rate: number;
  mid_rate: number;
  day_open_rate: number;
  max_order_amount: number;
}

export interface MarketCommodityItem {
  code: CommodityCode;
  name_tr: string;
  unit_label: string;
  base_price: number;
  fx_reference_currency: 'USD' | null;
  fx_base_price: number | null;
  mid_price: number;
  day_open_price: number;
  max_order_qty: number;
}

export interface CandleBar {
  time: number;
  open: number;
  high: number;
  low: number;
  close: number;
}

export interface ChatMessageItem {
  id: number;
  channel: ChatChannel;
  user_id: string;
  username: string;
  body: string;
  created_at: string;
}

export interface LedgerEntryItem {
  id: number;
  tx_id: string;
  currency: CurrencyCode;
  entry_type: string;
  amount: number;
  balance_after: number | null;
  created_at: string;
}
