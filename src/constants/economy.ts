import type {
  CommodityCode,
  DistrictInfo,
  FxRateItem,
  MarketCommodityItem,
  MenuItemCode,
  StaffRole,
  UpgradeCode,
} from '../types/game';

export const ONBOARDING_BASE_EQUITY_TRY = 1_250_000;
export const ONBOARDING_FAMILY_LOAN_TRY = 500_000;
export const ONBOARDING_FAMILY_LOAN_TOTAL_DUE_TRY = 520_000;
export const ONBOARDING_FAMILY_LOAN_DAYS = 7;
export const OFFLINE_GAME_DAYS_CAP = 10; // 10 oyun günü = 12 gerçek dakika
export const TRADE_COMMISSION_RATE = 0.01; // %1 alış + %1 satış = toplam %2 spread
export const GARNISHMENT_SHARE = 0.5; // Yeni brüt gelirin %50'si

export const ISTANBUL_DISTRICTS: DistrictInfo[] = [
  {
    code: 'uskudar',
    city_code: 'istanbul',
    name_tr: 'Üsküdar',
    tagline_tr: 'Kira makul, vapur ve mahalle akışı sabit, güvenli başlangıç.',
    setup_deposit_rent: 180_000,
    setup_renovation: 260_000,
    setup_equipment: 250_000,
    setup_initial_stock: 60_000,
    monthly_rent: 60_000,
    monthly_staff_cost: 90_000,
    base_hourly_customers: 5.0,
    price_sensitivity: 1.05,
    weekday_multiplier: 1.0,
    weekend_multiplier: 1.05,
    initial_stock: { coffee: 1800, milk: 1500, sugar: 800, cups: 2200 },
  },
  {
    code: 'besiktas',
    city_code: 'istanbul',
    name_tr: 'Beşiktaş',
    tagline_tr: 'Öğrenci yoğun, sürümden kazandırır, yüksek fiyat sevmez.',
    setup_deposit_rent: 255_000,
    setup_renovation: 335_000,
    setup_equipment: 290_000,
    setup_initial_stock: 70_000,
    monthly_rent: 85_000,
    monthly_staff_cost: 115_000,
    base_hourly_customers: 7.2,
    price_sensitivity: 1.4,
    weekday_multiplier: 1.05,
    weekend_multiplier: 1.1,
    initial_stock: { coffee: 2100, milk: 1750, sugar: 900, cups: 2600 },
  },
  {
    code: 'kadikoy_moda',
    city_code: 'istanbul',
    name_tr: 'Kadıköy / Moda',
    tagline_tr: '3. nesil kahve kitlesi, kâr marjı yüksek, rekabet sert.',
    setup_deposit_rent: 330_000,
    setup_renovation: 400_000,
    setup_equipment: 340_000,
    setup_initial_stock: 80_000,
    monthly_rent: 110_000,
    monthly_staff_cost: 135_000,
    base_hourly_customers: 6.2,
    price_sensitivity: 0.75,
    weekday_multiplier: 0.95,
    weekend_multiplier: 1.25,
    initial_stock: { coffee: 2400, milk: 2000, sugar: 1000, cups: 3000 },
  },
  {
    code: 'beyoglu_karakoy',
    city_code: 'istanbul',
    name_tr: 'Beyoğlu / Karaköy',
    tagline_tr: 'Kiralar pahalı ama turist ve ayak trafiği durmaz.',
    setup_deposit_rent: 435_000,
    setup_renovation: 465_000,
    setup_equipment: 360_000,
    setup_initial_stock: 90_000,
    monthly_rent: 145_000,
    monthly_staff_cost: 155_000,
    base_hourly_customers: 8.5,
    price_sensitivity: 0.85,
    weekday_multiplier: 1.05,
    weekend_multiplier: 1.2,
    initial_stock: { coffee: 2700, milk: 2250, sugar: 1100, cups: 3400 },
  },
  {
    code: 'maslak',
    city_code: 'istanbul',
    name_tr: 'Maslak',
    tagline_tr: 'Hafta içi plaza yoğunluğu ve sepet tutarı yüksek, hafta sonu sakin.',
    setup_deposit_rent: 495_000,
    setup_renovation: 515_000,
    setup_equipment: 390_000,
    setup_initial_stock: 100_000,
    monthly_rent: 165_000,
    monthly_staff_cost: 170_000,
    base_hourly_customers: 9.8,
    price_sensitivity: 0.65,
    weekday_multiplier: 1.3,
    weekend_multiplier: 0.45,
    initial_stock: { coffee: 3000, milk: 2500, sugar: 1200, cups: 3800 },
  },
];

export const STAFF_CATALOG: Record<
  StaffRole,
  {
    role: StaffRole;
    name_tr: string;
    max_count: number;
    hire_fee_try: number;
    daily_salary_try: number;
    contribution_tr: string;
  }
> = {
  barista: {
    role: 'barista',
    name_tr: 'Barista',
    max_count: 4,
    hire_fee_try: 15_000,
    daily_salary_try: 1_200,
    contribution_tr: '+%18 çekim hızı ve +5,5 fincan/oyun saati servis kapasitesi',
  },
  waiter: {
    role: 'waiter',
    name_tr: 'Garson',
    max_count: 4,
    hire_fee_try: 12_000,
    daily_salary_try: 950,
    contribution_tr: '+%12 müşteri dönüş hızı ve +%4 sepet ciro katkısı',
  },
  manager: {
    role: 'manager',
    name_tr: 'Şube Müdürü',
    max_count: 1,
    hire_fee_try: 35_000,
    daily_salary_try: 2_400,
    contribution_tr: '+%20 tüm ekip verimi ve −%10 hammadde fire tasarrufu',
  },
};

export const UPGRADE_CATALOG: Record<
  UpgradeCode,
  {
    code: UpgradeCode;
    name_tr: string;
    max_level: 3;
    costs_try: [number, number, number];
    effect_tr: string;
  }
> = {
  espresso_machine: {
    code: 'espresso_machine',
    name_tr: 'Çift Kazanlı Espresso Makinesi',
    max_level: 3,
    costs_try: [85_000, 190_000, 360_000],
    effect_tr: 'Seviye başına +%15 çekim hızı ve +4,5 fincan/saat kapasite',
  },
  seating_decor: {
    code: 'seating_decor',
    name_tr: 'Akustik Dekorasyon & Oturma Kapasitesi',
    max_level: 3,
    costs_try: [95_000, 210_000, 400_000],
    effect_tr: 'Seviye başına +%14 müşteri çekimi ve yüksek menü fiyatına tolerans',
  },
  smart_grinder: {
    code: 'smart_grinder',
    name_tr: 'Hassas Öğütücü & Süt Köpürtme Sistemi',
    max_level: 3,
    costs_try: [65_000, 145_000, 280_000],
    effect_tr: 'Seviye başına +%5 kalite talebi ve −%6 hammadde fire avantajı',
  },
  pos_kiosk: {
    code: 'pos_kiosk',
    name_tr: 'Hızlı Sipariş & Gel-Al Tezgâhı',
    max_level: 3,
    costs_try: [75_000, 165_000, 310_000],
    effect_tr: 'Sabah/Öğle/Akşam yoğun saatlerinde seviye başına +%16 ek satış',
  },
};

export const MENU_CATALOG: Record<
  MenuItemCode,
  {
    code: MenuItemCode;
    name_tr: string;
    ref_price: number;
    min_price: number;
    max_price: number;
    share: number;
    recipe: Partial<Record<CommodityCode, number>>;
  }
> = {
  espresso: {
    code: 'espresso',
    name_tr: 'Espresso',
    ref_price: 95,
    min_price: 47.5,
    max_price: 190,
    share: 0.3,
    recipe: { coffee: 1, cups: 1 },
  },
  latte: {
    code: 'latte',
    name_tr: 'Latte',
    ref_price: 135,
    min_price: 67.5,
    max_price: 270,
    share: 0.5,
    recipe: { coffee: 1, milk: 1, cups: 1 },
  },
  syrup_latte: {
    code: 'syrup_latte',
    name_tr: 'Şuruplu Latte',
    ref_price: 160,
    min_price: 80,
    max_price: 320,
    share: 0.2,
    recipe: { coffee: 1, milk: 1, sugar: 1, cups: 1 },
  },
};

export const INITIAL_FX_RATES: FxRateItem[] = [
  {
    currency: 'USD',
    name_tr: 'ABD Doları (USD/TRY)',
    base_rate: 36,
    mid_rate: 36,
    day_open_rate: 36,
    max_order_amount: 250_000,
  },
  {
    currency: 'EUR',
    name_tr: 'Euro (EUR/TRY)',
    base_rate: 39,
    mid_rate: 39,
    day_open_rate: 39,
    max_order_amount: 250_000,
  },
];

export const INITIAL_COMMODITIES: MarketCommodityItem[] = [
  {
    code: 'coffee',
    name_tr: 'İthal Kahve Çekirdeği',
    unit_label: 'shot',
    base_price: 18,
    fx_reference_currency: 'USD',
    fx_base_price: 0.5,
    mid_price: 18,
    day_open_price: 18,
    max_order_qty: 5000,
  },
  {
    code: 'milk',
    name_tr: 'Günlük Süt',
    unit_label: 'porsiyon',
    base_price: 9,
    fx_reference_currency: null,
    fx_base_price: null,
    mid_price: 9,
    day_open_price: 9,
    max_order_qty: 5000,
  },
  {
    code: 'sugar',
    name_tr: 'Şeker & Şurup',
    unit_label: 'pompa',
    base_price: 5,
    fx_reference_currency: null,
    fx_base_price: null,
    mid_price: 5,
    day_open_price: 5,
    max_order_qty: 5000,
  },
  {
    code: 'cups',
    name_tr: 'Bardak & Kapak',
    unit_label: 'adet',
    base_price: 3,
    fx_reference_currency: null,
    fx_base_price: null,
    mid_price: 3,
    day_open_price: 3,
    max_order_qty: 5000,
  },
];

export const CREDIT_SCORE_TIERS = [
  { min: 850, max: 1000, cap_try: 2_500_000, daily_bps: 45 },
  { min: 700, max: 849, cap_try: 1_250_000, daily_bps: 65 },
  { min: 500, max: 699, cap_try: 600_000, daily_bps: 90 },
  { min: 300, max: 499, cap_try: 250_000, daily_bps: 120 },
  { min: 0, max: 299, cap_try: 0, daily_bps: 0 },
] as const;

export const LEDGER_ENTRY_LABELS_TR: Record<string, string> = {
  starting_grant: 'Başlangıç Özsermayesi',
  family_loan_disbursement: 'Akraba Destek Borcu Girişi',
  branch_setup_deposit_rent: 'Şube Kuruluş · Depozito & İlk Kira',
  branch_setup_renovation: 'Şube Kuruluş · Tadilat & Mobilya',
  branch_setup_equipment: 'Şube Kuruluş · Kahve Ekipmanı',
  branch_opening_stock: 'Şube Kuruluş · İlk Hammadde Stoğu',
  commodity_buy: 'Emtia Alımı',
  commodity_sell: 'Emtia Satışı',
  fx_buy: 'Döviz Alımı',
  fx_sell: 'Döviz Satışı',
  trade_commission: 'Borsa İşlem Komisyonu (%1)',
  cafe_revenue: 'Kafe Kahve Satış Geliri',
  rent_cost: 'Şube Kira Gideri',
  staff_cost: 'Eleman Maaş Gideri',
  staff_hire_fee: 'Yeni Eleman İşe Alım Bedeli',
  equipment_upgrade: 'Şube Ekipman Yükseltmesi',
  opex_arrears_settlement: 'Birikmiş İşletme Borcu Tahsilatı',
  loan_disbursement: 'TL Banka Kredisi Kullanımı',
  loan_principal_repayment: 'Kredi Anapara Ödemesi',
  loan_interest: 'Kredi Faiz Ödemesi',
  admin_adjustment: 'Sistem Düzeltmesi',
};

export const RPC_ERROR_MESSAGES_TR: Record<string, string> = {
  AUTH_REQUIRED: 'İşlem için oturum açmanız gerekiyor.',
  ANON_NOT_ALLOWED: 'Misafir hesaplar bu işlemi yapamaz. Ayarlardan kalıcı hesap bağlayın.',
  ONBOARDING_REQUIRED: 'Önce dükkan ve cüzdan kurulumunu tamamlayın.',
  ALREADY_ONBOARDED: 'Kurulum zaten tamamlanmış.',
  ACCOUNT_TOO_NEW: 'Banka kredisi için en az 24 saat hesap yaşı ve 50.000,00 ₺ toplam ciro gerekir.',
  TERMS_REQUIRED: 'Devam etmek için kullanım şartlarını onaylayın.',
  FORBIDDEN: 'Bu işlem için yetkiniz yok.',
  NOT_FOUND: 'Kayıt bulunamadı.',
  INVALID_STATE: 'Kayıt durumu bu işleme uygun değil.',
  INVALID_AMOUNT: 'Geçersiz miktar veya tutar.',
  INSUFFICIENT_FUNDS: 'Harcanabilir cüzdan bakiyesi yetersiz.',
  INSUFFICIENT_STOCK: 'Depoda yeterli hammadde stoğu yok.',
  CAPACITY_EXCEEDED: 'Depo kapasitesi (10.000 birim) aşılıyor.',
  ORDER_TOO_LARGE: 'Tek emir üst sınırını aştınız.',
  SLIPPAGE_EXCEEDED: 'Fiyat kayma sınırını aştı; emir iptal edildi.',
  DAILY_LIMIT_EXCEEDED: 'Yeni hesap günlük borsa işlem hacmi sınırına ulaştınız.',
  INVALID_PRICE: 'Menü fiyatı izin verilen aralığın dışında.',
  RATE_LIMITED: 'Son tahsilatın üzerinden kısa bir süre geçmesini bekleyin.',
  CONTENT_REJECTED: 'Metin yasaklı ifade veya bağlantı içeriyor.',
  MUTED: 'Sohbet erişiminiz geçici olarak kısıtlandı.',
  CREDIT_SCORE_TOO_LOW: 'Kredi puanınız (en az 300) banka kredisi için yetersiz.',
  LOAN_LIMIT_EXCEEDED: 'Aktif kredi adedi, icra kaydı veya kredi tavanınız yeni krediye izin vermiyor.',
  MARKET_CLOSED: 'Döviz seansı kapalıdır (09:30–18:00). Kafe hammaddeleri 7/24 tedarike açıktır.',
  STAFF_LIMIT_REACHED: 'Bu pozisyon için maksimum kadro sınırına ulaştınız.',
  MAX_LEVEL_REACHED: 'Bu ekipman zaten maksimum seviyede (Seviye 3/3).',
};

interface SupabaseLikeError {
  message?: unknown;
  details?: unknown;
  hint?: unknown;
  code?: unknown;
  error_description?: unknown;
}

export function extractErrorMessage(err: unknown): string {
  if (!err) return 'Sunucu işlemi tamamlanamadı.';
  if (typeof err === 'string') return err.trim() || 'Sunucu işlemi tamamlanamadı.';
  if (err instanceof Error) return err.message || 'Sunucu işlemi tamamlanamadı.';

  if (typeof err === 'object') {
    const obj = err as SupabaseLikeError;
    const parts: string[] = [];
    if (typeof obj.message === 'string' && obj.message.trim()) {
      parts.push(obj.message.trim());
    } else if (typeof obj.error_description === 'string' && obj.error_description.trim()) {
      parts.push(obj.error_description.trim());
    }
    if (typeof obj.details === 'string' && obj.details.trim() && obj.details !== 'null') {
      parts.push(obj.details.trim());
    }
    if (typeof obj.hint === 'string' && obj.hint.trim() && obj.hint !== 'null') {
      parts.push(`İpucu: ${obj.hint.trim()}`);
    }
    if (parts.length > 0) return parts.join(' — ');
    if (typeof obj.code === 'string' && obj.code.trim()) {
      return `Hata kodu: ${obj.code.trim()}`;
    }
    try {
      const serialized = JSON.stringify(err);
      if (serialized && serialized !== '{}') return serialized;
    } catch {
      // ignore circular structures
    }
  }

  return 'Beklenmeyen bir hata oluştu.';
}

export function mapRpcErrorToTurkish(err: unknown): string {
  const rawMessage = extractErrorMessage(err);
  const code = Object.keys(RPC_ERROR_MESSAGES_TR).find((key) => rawMessage.includes(key));
  return code ? RPC_ERROR_MESSAGES_TR[code] : rawMessage;
}

export function getDistrictSetupTotal(d: DistrictInfo): number {
  return (
    d.setup_deposit_rent +
    d.setup_renovation +
    d.setup_equipment +
    d.setup_initial_stock
  );
}
