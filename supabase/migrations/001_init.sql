-- =============================================================================
-- nyxlabs CafeSimulator — Faz 1 Çekirdek Şema & Ekonomi Motoru (001_init.sql)
-- Kaynak Anayasa: GDD.md v0.2
-- UYARI: Uzak veritabanında yalnızca kullanıcı onayından sonra çalıştırılır.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- İç / cron fonksiyonları için Data API'ye kapalı özel şema
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA private TO postgres, service_role;

-- =============================================================================
-- 1. ENUM TİPLERİ (GDD §5.1)
-- =============================================================================

CREATE TYPE public.app_role AS ENUM ('player', 'admin');
CREATE TYPE public.currency_code AS ENUM ('TRY', 'USD', 'EUR');
CREATE TYPE public.onboarding_choice AS ENUM ('bootstrapped', 'family_backed');
CREATE TYPE public.commodity_code AS ENUM ('coffee', 'milk', 'sugar', 'cups');
CREATE TYPE public.market_asset_type AS ENUM ('commodity', 'fx');
CREATE TYPE public.loan_kind AS ENUM ('bank', 'family');
CREATE TYPE public.loan_status AS ENUM ('active', 'repaid', 'in_enforcement', 'settled');
CREATE TYPE public.chat_channel AS ENUM ('general', 'market');
CREATE TYPE public.report_reason AS ENUM ('spam', 'harassment', 'hate', 'sexual', 'scam', 'other');
CREATE TYPE public.report_status AS ENUM ('pending', 'actioned', 'dismissed');
CREATE TYPE public.ledger_account_kind AS ENUM ('user', 'system');

CREATE TYPE public.system_account AS ENUM (
  'starting_grants',
  'family_lender',
  'bank_lending',
  'branch_setup',
  'npc_market',
  'npc_fx',
  'cafe_customers',
  'operating_costs',
  'fees_sink',
  'admin'
);

CREATE TYPE public.ledger_entry_type AS ENUM (
  'starting_grant',
  'family_loan_disbursement',
  'branch_setup_deposit_rent',
  'branch_setup_renovation',
  'branch_setup_equipment',
  'branch_opening_stock',
  'commodity_buy',
  'commodity_sell',
  'fx_buy',
  'fx_sell',
  'trade_commission',
  'cafe_revenue',
  'rent_cost',
  'staff_cost',
  'opex_arrears_settlement',
  'loan_disbursement',
  'loan_principal_repayment',
  'loan_interest',
  'admin_adjustment'
);

-- =============================================================================
-- 2. TABLOLAR (GDD §5.2)
-- =============================================================================

-- 2.1 Şehirler (Faz 1 İstanbul; Türkiye'nin diğer illerine genişlemeye hazır)
CREATE TABLE public.cities (
  code text PRIMARY KEY CHECK (code ~ '^[a-z0-9_]{2,32}$'),
  name_tr text NOT NULL,
  country_code text NOT NULL DEFAULT 'TR',
  is_active boolean NOT NULL DEFAULT true,
  sort_order smallint NOT NULL DEFAULT 1
);

-- 2.2 Semtler (İstanbul 5 Başlangıç Semti + Açılış Gider Kalemleri + Çarpanlar)
CREATE TABLE public.districts (
  code text PRIMARY KEY CHECK (code ~ '^[a-z0-9_]{2,40}$'),
  city_code text NOT NULL REFERENCES public.cities(code) ON DELETE RESTRICT,
  name_tr text NOT NULL,
  tagline_tr text NOT NULL,
  setup_deposit_rent numeric(16,2) NOT NULL CHECK (setup_deposit_rent >= 0),
  setup_renovation numeric(16,2) NOT NULL CHECK (setup_renovation >= 0),
  setup_equipment numeric(16,2) NOT NULL CHECK (setup_equipment >= 0),
  setup_initial_stock numeric(16,2) NOT NULL CHECK (setup_initial_stock >= 0),
  initial_stock jsonb NOT NULL,
  monthly_rent numeric(16,2) NOT NULL CHECK (monthly_rent >= 0),
  monthly_staff_cost numeric(16,2) NOT NULL CHECK (monthly_staff_cost >= 0),
  base_hourly_customers numeric(8,2) NOT NULL CHECK (base_hourly_customers > 0),
  price_sensitivity numeric(5,2) NOT NULL DEFAULT 1.00 CHECK (price_sensitivity BETWEEN 0.20 AND 3.00),
  weekday_multiplier numeric(5,2) NOT NULL DEFAULT 1.00 CHECK (weekday_multiplier BETWEEN 0.20 AND 3.00),
  weekend_multiplier numeric(5,2) NOT NULL DEFAULT 1.00 CHECK (weekend_multiplier BETWEEN 0.20 AND 3.00),
  is_active boolean NOT NULL DEFAULT true,
  sort_order smallint NOT NULL DEFAULT 1
);
CREATE INDEX districts_city_code_idx ON public.districts (city_code);

-- 2.3 Oyuncu Profilleri
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  username text NOT NULL UNIQUE CHECK (username ~ '^[a-zA-Z0-9_]{3,20}$'),
  role public.app_role NOT NULL DEFAULT 'player',
  credit_score smallint NOT NULL DEFAULT 500 CHECK (credit_score BETWEEN 0 AND 1000),
  lifetime_revenue numeric(16,2) NOT NULL DEFAULT 0 CHECK (lifetime_revenue >= 0),
  onboarding_choice public.onboarding_choice NULL,
  onboarding_completed_at timestamptz NULL,
  terms_accepted_at timestamptz NULL,
  muted_until timestamptz NULL,
  username_changed_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 2.4 Çoklu Para Birimi Cüzdanları (TRY / USD / EUR — soft-lock yok, balance >= 0)
CREATE TABLE public.wallets (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency public.currency_code NOT NULL,
  balance numeric(16,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, currency)
);

-- 2.5 Kafe Şirketi
CREATE TABLE public.cafes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 3 AND 32),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 2.6 Kafe Şubeleri
CREATE TABLE public.cafe_branches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cafe_id uuid NOT NULL REFERENCES public.cafes(id) ON DELETE CASCADE,
  city_code text NOT NULL REFERENCES public.cities(code) ON DELETE RESTRICT,
  district_code text NOT NULL REFERENCES public.districts(code) ON DELETE RESTRICT,
  menu_prices jsonb NOT NULL DEFAULT '{"espresso": 95.00, "latte": 135.00, "syrup_latte": 160.00}'::jsonb,
  demand_carry jsonb NOT NULL DEFAULT '{"espresso": 0, "latte": 0, "syrup_latte": 0}'::jsonb,
  unpaid_opex_try numeric(16,2) NOT NULL DEFAULT 0 CHECK (unpaid_opex_try >= 0),
  last_collected_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (cafe_id, district_code),
  CONSTRAINT cafe_branches_menu_prices_chk CHECK (
    (menu_prices ? 'espresso') AND (menu_prices ? 'latte') AND (menu_prices ? 'syrup_latte')
    AND ((menu_prices->>'espresso')::numeric BETWEEN 47.50 AND 190.00)
    AND ((menu_prices->>'latte')::numeric BETWEEN 67.50 AND 270.00)
    AND ((menu_prices->>'syrup_latte')::numeric BETWEEN 80.00 AND 320.00)
  )
);
CREATE INDEX cafe_branches_cafe_id_idx ON public.cafe_branches (cafe_id);
CREATE INDEX cafe_branches_city_code_idx ON public.cafe_branches (city_code);
CREATE INDEX cafe_branches_district_code_idx ON public.cafe_branches (district_code);

-- 2.7 Döviz Kurları (USD/TRY, EUR/TRY — ±%30 günlük devre kesici)
CREATE TABLE public.fx_rates (
  currency public.currency_code PRIMARY KEY CHECK (currency IN ('USD', 'EUR')),
  name_tr text NOT NULL,
  base_rate numeric(12,4) NOT NULL CHECK (base_rate > 0),
  mid_rate numeric(12,4) NOT NULL CHECK (mid_rate > 0),
  day_open_rate numeric(12,4) NOT NULL CHECK (day_open_rate > 0),
  liquidity_depth numeric(16,2) NOT NULL CHECK (liquidity_depth > 0),
  reversion_rate numeric(5,4) NOT NULL DEFAULT 0.0300 CHECK (reversion_rate BETWEEN 0 AND 0.5000),
  max_order_amount numeric(16,2) NOT NULL DEFAULT 25000.00 CHECK (max_order_amount > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT fx_rates_circuit_breaker_chk CHECK (
    mid_rate BETWEEN round(day_open_rate * 0.70, 4) AND round(day_open_rate * 1.30, 4)
  )
);

-- 2.8 Emtia Borsası (İthal kahve USD/TRY kuruna duyarlı — ±%30 günlük devre kesici)
CREATE TABLE public.market_commodities (
  code public.commodity_code PRIMARY KEY,
  name_tr text NOT NULL,
  unit_label text NOT NULL,
  base_price numeric(12,4) NOT NULL CHECK (base_price > 0),
  fx_reference_currency public.currency_code NULL CHECK (fx_reference_currency IS NULL OR fx_reference_currency = 'USD'),
  fx_base_price numeric(12,4) NULL CHECK (fx_base_price IS NULL OR fx_base_price > 0),
  mid_price numeric(12,4) NOT NULL CHECK (mid_price > 0),
  day_open_price numeric(12,4) NOT NULL CHECK (day_open_price > 0),
  liquidity_depth integer NOT NULL CHECK (liquidity_depth > 0),
  reversion_rate numeric(5,4) NOT NULL DEFAULT 0.0300 CHECK (reversion_rate BETWEEN 0 AND 0.5000),
  max_order_qty integer NOT NULL DEFAULT 1000 CHECK (max_order_qty > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT market_commodities_circuit_breaker_chk CHECK (
    mid_price BETWEEN round(day_open_price * 0.70, 4) AND round(day_open_price * 1.30, 4)
  )
);

-- 2.9 Oyuncu Hammadde Deposu (Ağırlıklı ortalama maliyet ile gerçek COGS takibi)
CREATE TABLE public.inventories (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  commodity public.commodity_code NOT NULL,
  quantity integer NOT NULL DEFAULT 0 CHECK (quantity BETWEEN 0 AND 10000),
  avg_unit_cost numeric(12,4) NOT NULL DEFAULT 0 CHECK (avg_unit_cost >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, commodity)
);

-- 2.10 5 Dakikalık OHLC Mum Geçmişi (Döviz + Emtia ortak)
CREATE TABLE public.market_price_history (
  asset_type public.market_asset_type NOT NULL,
  symbol text NOT NULL,
  bucket_start timestamptz NOT NULL,
  open numeric(12,4) NOT NULL,
  high numeric(12,4) NOT NULL,
  low numeric(12,4) NOT NULL,
  close numeric(12,4) NOT NULL,
  volume_buy numeric(16,2) NOT NULL DEFAULT 0,
  volume_sell numeric(16,2) NOT NULL DEFAULT 0,
  PRIMARY KEY (asset_type, symbol, bucket_start)
);
CREATE INDEX market_price_history_lookup_idx
  ON public.market_price_history (asset_type, symbol, bucket_start DESC);

-- 2.11 TL Banka Kredisi & Akraba Borcu (Soft-lock'suz ayrı borç/icra takibi)
CREATE TABLE public.bank_loans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  loan_kind public.loan_kind NOT NULL DEFAULT 'bank',
  principal numeric(16,2) NOT NULL CHECK (principal > 0),
  daily_rate_bps integer NOT NULL CHECK (daily_rate_bps BETWEEN 0 AND 500),
  term_days smallint NOT NULL CHECK (term_days BETWEEN 1 AND 30),
  scheduled_interest numeric(16,2) NOT NULL CHECK (scheduled_interest >= 0),
  total_due numeric(16,2) NOT NULL CHECK (total_due >= principal),
  principal_paid numeric(16,2) NOT NULL DEFAULT 0 CHECK (principal_paid >= 0),
  interest_paid numeric(16,2) NOT NULL DEFAULT 0 CHECK (interest_paid >= 0),
  remaining_total numeric(16,2) NOT NULL CHECK (remaining_total >= 0),
  status public.loan_status NOT NULL DEFAULT 'active',
  due_at timestamptz NOT NULL,
  repaid_at timestamptz NULL,
  enforcement_started_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX bank_loans_user_status_idx
  ON public.bank_loans (user_id, status, enforcement_started_at, due_at);

-- 2.12 Değiştirilemez Çift Kayıtlı Çoklu-Döviz Hareket Defteri
CREATE TABLE public.ledger_entries (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tx_id uuid NOT NULL,
  currency public.currency_code NOT NULL DEFAULT 'TRY',
  account_kind public.ledger_account_kind NOT NULL,
  user_id uuid NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
  system_account public.system_account NULL,
  entry_type public.ledger_entry_type NOT NULL,
  amount numeric(16,2) NOT NULL CHECK (amount <> 0),
  balance_after numeric(16,2) NULL,
  asset_symbol text NULL,
  quantity numeric(16,2) NULL,
  unit_price numeric(12,4) NULL,
  ref_table text NULL CHECK (ref_table IS NULL OR ref_table IN ('cafe_branches', 'bank_loans')),
  ref_id text NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ledger_entries_account_owner_chk CHECK (
    (account_kind = 'user' AND user_id IS NOT NULL AND system_account IS NULL)
    OR (account_kind = 'system' AND system_account IS NOT NULL AND user_id IS NULL)
  )
);
CREATE INDEX ledger_entries_user_created_idx ON public.ledger_entries (user_id, created_at DESC);
CREATE INDEX ledger_entries_tx_id_idx ON public.ledger_entries (tx_id);

-- 2.13 Canlı Sohbet & UGC Moderasyon Tabloları
CREATE TABLE public.chat_messages (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  channel public.chat_channel NOT NULL,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (
    char_length(btrim(body)) >= 1
    AND (
      (channel = 'general' AND char_length(body) <= 500)
      OR (channel = 'market' AND char_length(body) <= 300)
    )
  ),
  is_hidden boolean NOT NULL DEFAULT false,
  hidden_reason text NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX chat_messages_channel_created_idx ON public.chat_messages (channel, created_at DESC);
CREATE INDEX chat_messages_user_created_idx ON public.chat_messages (user_id, created_at DESC);

CREATE TABLE public.message_reports (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  target_message_id bigint NOT NULL REFERENCES public.chat_messages(id) ON DELETE CASCADE,
  reason public.report_reason NOT NULL,
  note text NULL CHECK (note IS NULL OR char_length(note) <= 300),
  status public.report_status NOT NULL DEFAULT 'pending',
  reviewed_by uuid NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (reporter_id, target_message_id)
);
CREATE INDEX message_reports_target_idx ON public.message_reports (target_message_id);
CREATE INDEX message_reports_reviewed_by_idx ON public.message_reports (reviewed_by);
CREATE INDEX message_reports_status_idx ON public.message_reports (status, created_at DESC);

CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE INDEX user_blocks_blocked_id_idx ON public.user_blocks (blocked_id);

-- =============================================================================
-- 3. DEFTER DEĞİŞMEZLİK & ÇİFT KAYIT (SUM = 0) TETİKLEYİCİLERİ
-- =============================================================================

CREATE OR REPLACE FUNCTION private.prevent_ledger_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORBIDDEN';
END;
$$;

CREATE TRIGGER trg_ledger_immutable
BEFORE UPDATE OR DELETE ON public.ledger_entries
FOR EACH ROW EXECUTE FUNCTION private.prevent_ledger_mutation();

CREATE OR REPLACE FUNCTION private.assert_tx_zero_sum()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_sum numeric(16,2);
BEGIN
  SELECT COALESCE(SUM(amount), 0)
    INTO v_sum
    FROM public.ledger_entries
   WHERE tx_id = NEW.tx_id
     AND currency = NEW.currency;

  IF v_sum <> 0 THEN
    RAISE EXCEPTION 'Ledger imbalance for tx_id=% currency=% sum=%', NEW.tx_id, NEW.currency, v_sum;
  END IF;
  RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER trg_ledger_zero_sum
AFTER INSERT ON public.ledger_entries
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION private.assert_tx_zero_sum();

-- =============================================================================
-- 4. BAŞLANGIÇ VERİLERİ (İSTANBUL 5 SEMT, DÖVİZ & EMTİA SEED)
-- =============================================================================

INSERT INTO public.cities (code, name_tr, country_code, is_active, sort_order)
VALUES ('istanbul', 'İstanbul', 'TR', true, 1);

INSERT INTO public.districts (
  code, city_code, name_tr, tagline_tr,
  setup_deposit_rent, setup_renovation, setup_equipment, setup_initial_stock,
  initial_stock, monthly_rent, monthly_staff_cost,
  base_hourly_customers, price_sensitivity, weekday_multiplier, weekend_multiplier,
  is_active, sort_order
) VALUES
  (
    'uskudar', 'istanbul', 'Üsküdar',
    'Kira makul, vapur ve mahalle akışı sabit, güvenli başlangıç.',
    180000.00, 260000.00, 250000.00, 60000.00,
    '{"coffee": 1800, "milk": 1500, "sugar": 800, "cups": 2200}'::jsonb,
    60000.00, 90000.00,
    18.00, 1.05, 1.00, 1.05, true, 1
  ),
  (
    'besiktas', 'istanbul', 'Beşiktaş',
    'Öğrenci yoğun, sürümden kazandırır, yüksek fiyat sevmez.',
    255000.00, 335000.00, 290000.00, 70000.00,
    '{"coffee": 2100, "milk": 1750, "sugar": 900, "cups": 2600}'::jsonb,
    85000.00, 115000.00,
    26.00, 1.40, 1.05, 1.10, true, 2
  ),
  (
    'kadikoy_moda', 'istanbul', 'Kadıköy / Moda',
    '3. nesil kahve kitlesi, kâr marjı yüksek, rekabet sert.',
    330000.00, 400000.00, 340000.00, 80000.00,
    '{"coffee": 2400, "milk": 2000, "sugar": 1000, "cups": 3000}'::jsonb,
    110000.00, 135000.00,
    22.00, 0.75, 0.95, 1.25, true, 3
  ),
  (
    'beyoglu_karakoy', 'istanbul', 'Beyoğlu / Karaköy',
    'Kiralar pahalı ama turist ve ayak trafiği durmaz.',
    435000.00, 465000.00, 360000.00, 90000.00,
    '{"coffee": 2700, "milk": 2250, "sugar": 1100, "cups": 3400}'::jsonb,
    145000.00, 155000.00,
    30.00, 0.85, 1.05, 1.20, true, 4
  ),
  (
    'maslak', 'istanbul', 'Maslak',
    'Hafta içi plaza yoğunluğu ve sepet tutarı yüksek, hafta sonu sakin.',
    495000.00, 515000.00, 390000.00, 100000.00,
    '{"coffee": 3000, "milk": 2500, "sugar": 1200, "cups": 3800}'::jsonb,
    165000.00, 170000.00,
    34.00, 0.65, 1.30, 0.45, true, 5
  );

INSERT INTO public.fx_rates (
  currency, name_tr, base_rate, mid_rate, day_open_rate,
  liquidity_depth, reversion_rate, max_order_amount
) VALUES
  ('USD', 'ABD Doları (USD/TRY)', 36.0000, 36.0000, 36.0000, 500000.00, 0.0300, 25000.00),
  ('EUR', 'Euro (EUR/TRY)', 39.0000, 39.0000, 39.0000, 500000.00, 0.0300, 25000.00);

INSERT INTO public.market_commodities (
  code, name_tr, unit_label, base_price, fx_reference_currency, fx_base_price,
  mid_price, day_open_price, liquidity_depth, reversion_rate, max_order_qty
) VALUES
  ('coffee', 'İthal Kahve Çekirdeği', 'shot', 18.0000, 'USD', 0.5000, 18.0000, 18.0000, 40000, 0.0300, 1000),
  ('milk', 'Günlük Süt', 'porsiyon', 9.0000, NULL, NULL, 9.0000, 9.0000, 40000, 0.0300, 1000),
  ('sugar', 'Şeker & Şurup', 'pompa', 5.0000, NULL, NULL, 5.0000, 5.0000, 30000, 0.0300, 1000),
  ('cups', 'Bardak & Kapak', 'adet', 3.0000, NULL, NULL, 3.0000, 3.0000, 60000, 0.0300, 1000);

-- =============================================================================
-- 5. İÇ YARDIMCI FONKSİYONLAR (private ŞEMASI)
-- =============================================================================

CREATE OR REPLACE FUNCTION private.current_5m_bucket(p_ts timestamptz DEFAULT now())
RETURNS timestamptz
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT to_timestamp(floor(extract(epoch FROM p_ts) / 300.0) * 300.0);
$$;

CREATE OR REPLACE FUNCTION private.upsert_candle(
  p_asset_type public.market_asset_type,
  p_symbol text,
  p_price numeric(12,4),
  p_vol_buy numeric(16,2),
  p_vol_sell numeric(16,2)
)
RETURNS void
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_bucket timestamptz := private.current_5m_bucket(now());
BEGIN
  INSERT INTO public.market_price_history (
    asset_type, symbol, bucket_start, open, high, low, close, volume_buy, volume_sell
  ) VALUES (
    p_asset_type, p_symbol, v_bucket, p_price, p_price, p_price, p_price, p_vol_buy, p_vol_sell
  )
  ON CONFLICT (asset_type, symbol, bucket_start) DO UPDATE
     SET high = GREATEST(public.market_price_history.high, EXCLUDED.close),
         low = LEAST(public.market_price_history.low, EXCLUDED.close),
         close = EXCLUDED.close,
         volume_buy = public.market_price_history.volume_buy + EXCLUDED.volume_buy,
         volume_sell = public.market_price_history.volume_sell + EXCLUDED.volume_sell;
END;
$$;

-- Çift kayıtlı defter yazıcı (her zaman kullanıcı + karşı sistem hesabı, toplam = 0)
CREATE OR REPLACE FUNCTION private.record_double_entry(
  p_tx_id uuid,
  p_currency public.currency_code,
  p_user_id uuid,
  p_system_account public.system_account,
  p_entry_type public.ledger_entry_type,
  p_user_delta numeric(16,2),
  p_balance_after numeric(16,2),
  p_asset_symbol text DEFAULT NULL,
  p_quantity numeric(16,2) DEFAULT NULL,
  p_unit_price numeric(12,4) DEFAULT NULL,
  p_ref_table text DEFAULT NULL,
  p_ref_id text DEFAULT NULL,
  p_metadata jsonb DEFAULT '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF p_user_delta = 0 THEN
    RETURN;
  END IF;

  INSERT INTO public.ledger_entries (
    tx_id, currency, account_kind, user_id, system_account, entry_type,
    amount, balance_after, asset_symbol, quantity, unit_price, ref_table, ref_id, metadata
  ) VALUES
    (
      p_tx_id, p_currency, 'user', p_user_id, NULL, p_entry_type,
      p_user_delta, p_balance_after, p_asset_symbol, p_quantity, p_unit_price,
      p_ref_table, p_ref_id, COALESCE(p_metadata, '{}'::jsonb)
    ),
    (
      p_tx_id, p_currency, 'system', NULL, p_system_account, p_entry_type,
      -p_user_delta, NULL, p_asset_symbol, p_quantity, p_unit_price,
      p_ref_table, p_ref_id, COALESCE(p_metadata, '{}'::jsonb)
    );
END;
$$;

-- Temel küfür/spam/link filtresi (UGC Moderasyon)
CREATE OR REPLACE FUNCTION private.contains_banned_terms(p_text text)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT COALESCE(p_text, '') ~* '(https?://|www\.|\.com/|\.net/|discord\.gg/|t\.me/|amk|aq|orospu|sikik|siktir|piç|yavşak|ibne|götveren)';
$$;

-- Yeni kullanıcı kaydında boş profil + 3 cüzdan (TRY/USD/EUR) + 4 envanter satırı oluşturma
CREATE OR REPLACE FUNCTION private.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_username text;
BEGIN
  v_username := 'oyuncu_' || substr(replace(NEW.id::text, '-', ''), 1, 8);

  INSERT INTO public.profiles (id, username)
  VALUES (NEW.id, v_username)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.wallets (user_id, currency, balance)
  VALUES
    (NEW.id, 'TRY', 0),
    (NEW.id, 'USD', 0),
    (NEW.id, 'EUR', 0)
  ON CONFLICT (user_id, currency) DO NOTHING;

  INSERT INTO public.inventories (user_id, commodity, quantity, avg_unit_cost)
  VALUES
    (NEW.id, 'coffee', 0, 0),
    (NEW.id, 'milk', 0, 0),
    (NEW.id, 'sugar', 0, 0),
    (NEW.id, 'cups', 0, 0)
  ON CONFLICT (user_id, commodity) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION private.handle_new_user();

-- =============================================================================
-- 6. OYUNCU & ADMİN RPC FONKSİYONLARI (SECURITY DEFINER + SELECT ... FOR UPDATE)
-- =============================================================================

CREATE OR REPLACE FUNCTION public.get_server_time()
RETURNS timestamptz
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT now();
$$;

CREATE OR REPLACE FUNCTION public.get_my_state()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_profile public.profiles%ROWTYPE;
  v_cafe jsonb;
  v_branches jsonb;
  v_wallets jsonb;
  v_inventories jsonb;
  v_loans jsonb;
  v_try_bal numeric(16,2) := 0;
  v_usd_bal numeric(16,2) := 0;
  v_eur_bal numeric(16,2) := 0;
  v_usd_rate numeric(12,4) := 36;
  v_eur_rate numeric(12,4) := 39;
  v_loan_debt numeric(16,2) := 0;
  v_opex_debt numeric(16,2) := 0;
  v_total_debt numeric(16,2) := 0;
  v_net_status numeric(16,2) := 0;
  v_pnl jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;

  SELECT COALESCE(MAX(CASE WHEN currency = 'TRY' THEN balance END), 0),
         COALESCE(MAX(CASE WHEN currency = 'USD' THEN balance END), 0),
         COALESCE(MAX(CASE WHEN currency = 'EUR' THEN balance END), 0)
    INTO v_try_bal, v_usd_bal, v_eur_bal
    FROM public.wallets
   WHERE user_id = v_uid;

  v_wallets := jsonb_build_object('TRY', v_try_bal, 'USD', v_usd_bal, 'EUR', v_eur_bal);

  SELECT COALESCE(MAX(CASE WHEN currency = 'USD' THEN mid_rate END), 36),
         COALESCE(MAX(CASE WHEN currency = 'EUR' THEN mid_rate END), 39)
    INTO v_usd_rate, v_eur_rate
    FROM public.fx_rates;

  SELECT to_jsonb(c) INTO v_cafe
    FROM (SELECT id, name FROM public.cafes WHERE owner_id = v_uid) c;

  SELECT COALESCE(jsonb_agg(to_jsonb(b) ORDER BY b.created_at), '[]'::jsonb),
         COALESCE(SUM(b.unpaid_opex_try), 0)
    INTO v_branches, v_opex_debt
    FROM (
      SELECT br.id, br.cafe_id, br.city_code, br.district_code,
             br.menu_prices, br.unpaid_opex_try, br.last_collected_at, br.created_at
        FROM public.cafe_branches br
        JOIN public.cafes cf ON cf.id = br.cafe_id
       WHERE cf.owner_id = v_uid
    ) b;

  SELECT COALESCE(
           jsonb_object_agg(
             i.commodity::text,
             jsonb_build_object(
               'commodity', i.commodity,
               'quantity', i.quantity,
               'avg_unit_cost', i.avg_unit_cost
             )
           ),
           '{}'::jsonb
         )
    INTO v_inventories
    FROM public.inventories i
   WHERE i.user_id = v_uid;

  SELECT COALESCE(jsonb_agg(to_jsonb(l) ORDER BY l.due_at), '[]'::jsonb),
         COALESCE(SUM(l.remaining_total), 0)
    INTO v_loans, v_loan_debt
    FROM (
      SELECT id, loan_kind, principal, daily_rate_bps, term_days,
             scheduled_interest, total_due, principal_paid, interest_paid,
             remaining_total, status, due_at, enforcement_started_at, created_at
        FROM public.bank_loans
       WHERE user_id = v_uid
         AND status IN ('active', 'in_enforcement')
    ) l;

  v_total_debt := round(v_loan_debt + v_opex_debt, 2);
  v_net_status := round(
    v_try_bal + (v_usd_bal * v_usd_rate) + (v_eur_bal * v_eur_rate) - v_total_debt,
    2
  );

  SELECT jsonb_build_object(
           'gross_revenue_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN amount ELSE 0 END), 0),
           'cogs_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN COALESCE((metadata->>'cogs_try')::numeric, 0) ELSE 0 END), 0),
           'rent_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'rent_cost' THEN ABS(amount) ELSE 0 END), 0),
           'staff_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'staff_cost' THEN ABS(amount) ELSE 0 END), 0),
           'loan_interest_try', COALESCE(SUM(CASE WHEN entry_type = 'loan_interest' THEN ABS(amount) ELSE 0 END), 0),
           'commission_try', COALESCE(SUM(CASE WHEN entry_type = 'trade_commission' THEN ABS(amount) ELSE 0 END), 0)
         )
    INTO v_pnl
    FROM public.ledger_entries
   WHERE user_id = v_uid
     AND account_kind = 'user'
     AND currency = 'TRY'
     AND created_at >= now() - interval '24 hours';

  RETURN jsonb_build_object(
    'profile', jsonb_build_object(
      'id', v_profile.id,
      'username', v_profile.username,
      'role', v_profile.role,
      'credit_score', v_profile.credit_score,
      'lifetime_revenue', v_profile.lifetime_revenue,
      'onboarding_choice', v_profile.onboarding_choice,
      'onboarding_completed_at', v_profile.onboarding_completed_at,
      'terms_accepted_at', v_profile.terms_accepted_at,
      'muted_until', v_profile.muted_until,
      'created_at', v_profile.created_at
    ),
    'cafe', v_cafe,
    'branches', v_branches,
    'wallets', v_wallets,
    'inventories', v_inventories,
    'loans', v_loans,
    'total_debt_try', v_total_debt,
    'net_status_try', v_net_status,
    'pnl_24h', v_pnl
  );
END;
$$;

-- 6.1 3 Adımlı Onboarding & İlk Şube Açılışı (GDD §3)
CREATE OR REPLACE FUNCTION public.complete_onboarding(
  p_cafe_name text,
  p_choice public.onboarding_choice,
  p_city_code text,
  p_district_code text,
  p_username text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_profile public.profiles%ROWTYPE;
  v_district public.districts%ROWTYPE;
  v_clean_cafe text := btrim(COALESCE(p_cafe_name, ''));
  v_clean_user text := NULLIF(btrim(COALESCE(p_username, '')), '');
  v_tx_id uuid := gen_random_uuid();
  v_try_bal numeric(16,2);
  v_setup_total numeric(16,2);
  v_cafe_id uuid;
  v_branch_id uuid;
  v_loan_id uuid;
  v_coffee_mid numeric(12,4);
  v_milk_mid numeric(12,4);
  v_sugar_mid numeric(12,4);
  v_cups_mid numeric(12,4);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;

  IF char_length(v_clean_cafe) < 3 OR char_length(v_clean_cafe) > 32
     OR private.contains_banned_terms(v_clean_cafe) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CONTENT_REJECTED';
  END IF;

  IF v_clean_user IS NOT NULL AND (v_clean_user !~ '^[a-zA-Z0-9_]{3,20}$' OR private.contains_banned_terms(v_clean_user)) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CONTENT_REJECTED';
  END IF;

  SELECT * INTO v_district
    FROM public.districts
   WHERE code = p_district_code
     AND city_code = p_city_code
     AND is_active = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;

  SELECT MAX(CASE WHEN code = 'coffee' THEN mid_price END),
         MAX(CASE WHEN code = 'milk' THEN mid_price END),
         MAX(CASE WHEN code = 'sugar' THEN mid_price END),
         MAX(CASE WHEN code = 'cups' THEN mid_price END)
    INTO v_coffee_mid, v_milk_mid, v_sugar_mid, v_cups_mid
    FROM public.market_commodities;

  -- Kilit sırası: profiles -> wallets -> inventories
  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF v_profile.onboarding_completed_at IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ALREADY_ONBOARDED';
  END IF;

  PERFORM 1 FROM public.wallets WHERE user_id = v_uid ORDER BY currency FOR UPDATE;
  PERFORM 1 FROM public.inventories WHERE user_id = v_uid ORDER BY commodity FOR UPDATE;

  v_setup_total := v_district.setup_deposit_rent
                 + v_district.setup_renovation
                 + v_district.setup_equipment
                 + v_district.setup_initial_stock;

  -- 1) Eşit özsermaye: 1.250.000 ₺ birikim
  v_try_bal := 1250000.00;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'starting_grants', 'starting_grant',
    1250000.00, v_try_bal, NULL, NULL, NULL, NULL, NULL,
    jsonb_build_object('choice', p_choice)
  );

  -- 2) Seçenek B ise +500.000 ₺ 7 gün vadeli %4 düşük faizli akraba borcu (520.000 ₺ geri ödeme)
  IF p_choice = 'family_backed' THEN
    INSERT INTO public.bank_loans (
      user_id, loan_kind, principal, daily_rate_bps, term_days,
      scheduled_interest, total_due, remaining_total, status, due_at
    ) VALUES (
      v_uid, 'family', 500000.00, 57, 7,
      20000.00, 520000.00, 520000.00, 'active', now() + interval '7 days'
    ) RETURNING id INTO v_loan_id;

    v_try_bal := v_try_bal + 500000.00;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'family_lender', 'family_loan_disbursement',
      500000.00, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan_id::text,
      jsonb_build_object('due_days', 7, 'total_due', 520000.00)
    );
  END IF;

  IF v_try_bal < v_setup_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_FUNDS';
  END IF;

  -- 3) Kafe ve ilk şube kaydı
  INSERT INTO public.cafes (owner_id, name)
  VALUES (v_uid, v_clean_cafe)
  RETURNING id INTO v_cafe_id;

  INSERT INTO public.cafe_branches (cafe_id, city_code, district_code, last_collected_at)
  VALUES (v_cafe_id, v_district.city_code, v_district.code, now())
  RETURNING id INTO v_branch_id;

  -- 4) Gerçekçi 4 kalem şube açılış gider dökümünün düşülmesi
  v_try_bal := v_try_bal - v_district.setup_deposit_rent;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'branch_setup', 'branch_setup_deposit_rent',
    -v_district.setup_deposit_rent, v_try_bal, NULL, NULL, NULL,
    'cafe_branches', v_branch_id::text, jsonb_build_object('district', v_district.code)
  );

  v_try_bal := v_try_bal - v_district.setup_renovation;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'branch_setup', 'branch_setup_renovation',
    -v_district.setup_renovation, v_try_bal, NULL, NULL, NULL,
    'cafe_branches', v_branch_id::text, jsonb_build_object('district', v_district.code)
  );

  v_try_bal := v_try_bal - v_district.setup_equipment;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'branch_setup', 'branch_setup_equipment',
    -v_district.setup_equipment, v_try_bal, NULL, NULL, NULL,
    'cafe_branches', v_branch_id::text, jsonb_build_object('district', v_district.code)
  );

  v_try_bal := v_try_bal - v_district.setup_initial_stock;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'branch_setup', 'branch_opening_stock',
    -v_district.setup_initial_stock, v_try_bal, NULL, NULL, NULL,
    'cafe_branches', v_branch_id::text, v_district.initial_stock
  );

  UPDATE public.wallets
     SET balance = v_try_bal,
         updated_at = now()
   WHERE user_id = v_uid AND currency = 'TRY';

  -- 5) İlk stoğun depoya yüklenmesi
  UPDATE public.inventories
     SET quantity = COALESCE((v_district.initial_stock->>'coffee')::integer, 0),
         avg_unit_cost = v_coffee_mid,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = 'coffee';

  UPDATE public.inventories
     SET quantity = COALESCE((v_district.initial_stock->>'milk')::integer, 0),
         avg_unit_cost = v_milk_mid,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = 'milk';

  UPDATE public.inventories
     SET quantity = COALESCE((v_district.initial_stock->>'sugar')::integer, 0),
         avg_unit_cost = v_sugar_mid,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = 'sugar';

  UPDATE public.inventories
     SET quantity = COALESCE((v_district.initial_stock->>'cups')::integer, 0),
         avg_unit_cost = v_cups_mid,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = 'cups';

  UPDATE public.profiles
     SET username = COALESCE(v_clean_user, username),
         onboarding_choice = p_choice,
         onboarding_completed_at = now(),
         terms_accepted_at = COALESCE(terms_accepted_at, now()),
         updated_at = now()
   WHERE id = v_uid;

  RETURN public.get_my_state();
END;
$$;

CREATE OR REPLACE FUNCTION public.accept_terms()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  UPDATE public.profiles
     SET terms_accepted_at = COALESCE(terms_accepted_at, now()),
         updated_at = now()
   WHERE id = v_uid;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_username(p_username text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_clean text := btrim(COALESCE(p_username, ''));
  v_last timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF v_clean !~ '^[a-zA-Z0-9_]{3,20}$' OR private.contains_banned_terms(v_clean) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CONTENT_REJECTED';
  END IF;

  SELECT username_changed_at INTO v_last FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_last IS NOT NULL AND v_last > now() - interval '7 days' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;

  UPDATE public.profiles
     SET username = v_clean,
         username_changed_at = now(),
         updated_at = now()
   WHERE id = v_uid;
END;
$$;

-- 6.2 Emtia Alım / Satım (%2 toplam spread = %1 komisyon, ±%30 devre kesici)
CREATE OR REPLACE FUNCTION public.buy_commodity(
  p_commodity public.commodity_code,
  p_quantity integer,
  p_max_total numeric(16,2)
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_comm public.market_commodities%ROWTYPE;
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_inv public.inventories%ROWTYPE;
  v_floor numeric(12,4);
  v_ceil numeric(12,4);
  v_post numeric(12,4);
  v_avg numeric(12,4);
  v_subtotal numeric(16,2);
  v_fee numeric(16,2);
  v_total numeric(16,2);
  v_daily_vol numeric(16,2);
  v_new_qty integer;
  v_new_avg_cost numeric(12,4);
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  -- Kilit sırası: market_commodities -> profiles -> wallets -> inventories
  SELECT * INTO v_comm FROM public.market_commodities WHERE code = p_commodity FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF p_quantity > v_comm.max_order_qty THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ORDER_TOO_LARGE';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_profile.onboarding_completed_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ONBOARDING_REQUIRED';
  END IF;

  SELECT balance INTO v_try_bal
    FROM public.wallets
   WHERE user_id = v_uid AND currency = 'TRY'
     FOR UPDATE;

  SELECT * INTO v_inv
    FROM public.inventories
   WHERE user_id = v_uid AND commodity = p_commodity
     FOR UPDATE;

  IF v_inv.quantity + p_quantity > 10000 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CAPACITY_EXCEEDED';
  END IF;

  v_floor := round(v_comm.day_open_price * 0.70, 4);
  v_ceil  := round(v_comm.day_open_price * 1.30, 4);
  v_post  := LEAST(v_ceil, GREATEST(v_floor, round(v_comm.mid_price * (1.0 + (p_quantity::numeric / v_comm.liquidity_depth)), 4)));
  v_avg   := round((v_comm.mid_price + v_post) / 2.0, 4);

  v_subtotal := round(p_quantity * v_avg, 2);
  v_fee      := GREATEST(0.01, round(v_subtotal * 0.01, 2));
  v_total    := v_subtotal + v_fee;

  IF p_max_total IS NOT NULL AND v_total > p_max_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SLIPPAGE_EXCEEDED';
  END IF;
  IF v_try_bal < v_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_FUNDS';
  END IF;

  -- Yeni hesap günlük borsa hacim sınırı (500.000 ₺)
  IF (now() - v_profile.created_at < interval '24 hours') OR v_profile.lifetime_revenue < 50000.00 THEN
    SELECT COALESCE(SUM(ABS(amount)), 0)
      INTO v_daily_vol
      FROM public.ledger_entries
     WHERE user_id = v_uid
       AND account_kind = 'user'
       AND currency = 'TRY'
       AND entry_type IN ('commodity_buy', 'commodity_sell', 'fx_buy', 'fx_sell')
       AND created_at >= now() - interval '24 hours';

    IF v_daily_vol + v_subtotal > 500000.00 THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'DAILY_LIMIT_EXCEEDED';
    END IF;
  END IF;

  UPDATE public.market_commodities
     SET mid_price = v_post,
         updated_at = now()
   WHERE code = p_commodity;

  PERFORM private.upsert_candle('commodity', p_commodity::text, v_post, p_quantity, 0);

  v_new_qty := v_inv.quantity + p_quantity;
  v_new_avg_cost := round(((v_inv.quantity * v_inv.avg_unit_cost) + v_total) / v_new_qty, 4);

  UPDATE public.inventories
     SET quantity = v_new_qty,
         avg_unit_cost = v_new_avg_cost,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = p_commodity;

  v_try_bal := v_try_bal - v_subtotal;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'npc_market', 'commodity_buy',
    -v_subtotal, v_try_bal, p_commodity::text, p_quantity, v_avg
  );

  v_try_bal := v_try_bal - v_fee;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee, v_try_bal, p_commodity::text, p_quantity, v_avg
  );

  UPDATE public.wallets
     SET balance = v_try_bal,
         updated_at = now()
   WHERE user_id = v_uid AND currency = 'TRY';

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'total_try', v_total,
    'fee_try', v_fee,
    'new_mid_price', v_post,
    'new_quantity', v_new_qty
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.sell_commodity(
  p_commodity public.commodity_code,
  p_quantity integer,
  p_min_total numeric(16,2)
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_comm public.market_commodities%ROWTYPE;
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_inv public.inventories%ROWTYPE;
  v_floor numeric(12,4);
  v_ceil numeric(12,4);
  v_post numeric(12,4);
  v_avg numeric(12,4);
  v_subtotal numeric(16,2);
  v_fee numeric(16,2);
  v_net numeric(16,2);
  v_daily_vol numeric(16,2);
  v_new_qty integer;
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF p_quantity IS NULL OR p_quantity <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  SELECT * INTO v_comm FROM public.market_commodities WHERE code = p_commodity FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF p_quantity > v_comm.max_order_qty THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ORDER_TOO_LARGE';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_profile.onboarding_completed_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ONBOARDING_REQUIRED';
  END IF;

  SELECT balance INTO v_try_bal
    FROM public.wallets
   WHERE user_id = v_uid AND currency = 'TRY'
     FOR UPDATE;

  SELECT * INTO v_inv
    FROM public.inventories
   WHERE user_id = v_uid AND commodity = p_commodity
     FOR UPDATE;

  IF v_inv.quantity < p_quantity THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_STOCK';
  END IF;

  v_floor := round(v_comm.day_open_price * 0.70, 4);
  v_ceil  := round(v_comm.day_open_price * 1.30, 4);
  v_post  := LEAST(v_ceil, GREATEST(v_floor, round(v_comm.mid_price * (1.0 - (p_quantity::numeric / v_comm.liquidity_depth)), 4)));
  v_avg   := round((v_comm.mid_price + v_post) / 2.0, 4);

  v_subtotal := round(p_quantity * v_avg, 2);
  v_fee      := LEAST(v_subtotal, GREATEST(0.01, round(v_subtotal * 0.01, 2)));
  v_net      := v_subtotal - v_fee;

  IF p_min_total IS NOT NULL AND v_net < p_min_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SLIPPAGE_EXCEEDED';
  END IF;

  IF (now() - v_profile.created_at < interval '24 hours') OR v_profile.lifetime_revenue < 50000.00 THEN
    SELECT COALESCE(SUM(ABS(amount)), 0)
      INTO v_daily_vol
      FROM public.ledger_entries
     WHERE user_id = v_uid
       AND account_kind = 'user'
       AND currency = 'TRY'
       AND entry_type IN ('commodity_buy', 'commodity_sell', 'fx_buy', 'fx_sell')
       AND created_at >= now() - interval '24 hours';

    IF v_daily_vol + v_subtotal > 500000.00 THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'DAILY_LIMIT_EXCEEDED';
    END IF;
  END IF;

  UPDATE public.market_commodities
     SET mid_price = v_post,
         updated_at = now()
   WHERE code = p_commodity;

  PERFORM private.upsert_candle('commodity', p_commodity::text, v_post, 0, p_quantity);

  v_new_qty := v_inv.quantity - p_quantity;
  UPDATE public.inventories
     SET quantity = v_new_qty,
         avg_unit_cost = CASE WHEN v_new_qty = 0 THEN 0 ELSE avg_unit_cost END,
         updated_at = now()
   WHERE user_id = v_uid AND commodity = p_commodity;

  v_try_bal := v_try_bal + v_subtotal;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'npc_market', 'commodity_sell',
    v_subtotal, v_try_bal, p_commodity::text, p_quantity, v_avg
  );

  v_try_bal := v_try_bal - v_fee;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee, v_try_bal, p_commodity::text, p_quantity, v_avg
  );

  UPDATE public.wallets
     SET balance = v_try_bal,
         updated_at = now()
   WHERE user_id = v_uid AND currency = 'TRY';

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'net_try', v_net,
    'fee_try', v_fee,
    'new_mid_price', v_post,
    'new_quantity', v_new_qty
  );
END;
$$;

-- 6.3 Döviz Alım / Satım (USD/TRY hareketi ithal kahve fiyatına doğrudan yansır)
CREATE OR REPLACE FUNCTION public.buy_fx(
  p_currency public.currency_code,
  p_amount numeric(16,2),
  p_max_try_total numeric(16,2)
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_fx public.fx_rates%ROWTYPE;
  v_coffee public.market_commodities%ROWTYPE;
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_fx_bal numeric(16,2);
  v_floor numeric(12,4);
  v_ceil numeric(12,4);
  v_post numeric(12,4);
  v_avg numeric(12,4);
  v_subtotal_try numeric(16,2);
  v_fee_try numeric(16,2);
  v_total_try numeric(16,2);
  v_coffee_post numeric(12,4);
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF p_currency NOT IN ('USD', 'EUR') OR p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  -- Kilit sırası: fx_rates -> market_commodities -> profiles -> wallets
  SELECT * INTO v_fx FROM public.fx_rates WHERE currency = p_currency FOR UPDATE;
  IF p_amount > v_fx.max_order_amount THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ORDER_TOO_LARGE';
  END IF;

  IF p_currency = 'USD' THEN
    SELECT * INTO v_coffee FROM public.market_commodities WHERE code = 'coffee' FOR UPDATE;
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_profile.onboarding_completed_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ONBOARDING_REQUIRED';
  END IF;

  PERFORM 1 FROM public.wallets WHERE user_id = v_uid ORDER BY currency FOR UPDATE;
  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY';
  SELECT balance INTO v_fx_bal  FROM public.wallets WHERE user_id = v_uid AND currency = p_currency;

  v_floor := round(v_fx.day_open_rate * 0.70, 4);
  v_ceil  := round(v_fx.day_open_rate * 1.30, 4);
  v_post  := LEAST(v_ceil, GREATEST(v_floor, round(v_fx.mid_rate * (1.0 + (p_amount / v_fx.liquidity_depth)), 4)));
  v_avg   := round((v_fx.mid_rate + v_post) / 2.0, 4);

  v_subtotal_try := round(p_amount * v_avg, 2);
  v_fee_try      := GREATEST(0.01, round(v_subtotal_try * 0.01, 2));
  v_total_try    := v_subtotal_try + v_fee_try;

  IF p_max_try_total IS NOT NULL AND v_total_try > p_max_try_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SLIPPAGE_EXCEEDED';
  END IF;
  IF v_try_bal < v_total_try THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_FUNDS';
  END IF;

  UPDATE public.fx_rates SET mid_rate = v_post, updated_at = now() WHERE currency = p_currency;
  PERFORM private.upsert_candle('fx', p_currency::text, v_post, p_amount, 0);

  -- USD/TRY kur hareketinin ithal kahve fiyatına geçişkenliği (devre kesici bandı içinde)
  IF p_currency = 'USD' AND v_coffee.code IS NOT NULL AND v_fx.mid_rate > 0 THEN
    v_coffee_post := LEAST(
      round(v_coffee.day_open_price * 1.30, 4),
      GREATEST(
        round(v_coffee.day_open_price * 0.70, 4),
        round(v_coffee.mid_price * (v_post / v_fx.mid_rate), 4)
      )
    );
    UPDATE public.market_commodities
       SET base_price = round(COALESCE(v_coffee.fx_base_price, 0.5000) * v_post, 4),
           mid_price = v_coffee_post,
           updated_at = now()
     WHERE code = 'coffee';
    PERFORM private.upsert_candle('commodity', 'coffee', v_coffee_post, 0, 0);
  END IF;

  v_fx_bal := v_fx_bal + p_amount;
  PERFORM private.record_double_entry(
    v_tx_id, p_currency, v_uid, 'npc_fx', 'fx_buy',
    p_amount, v_fx_bal, p_currency::text, p_amount, v_avg
  );

  v_try_bal := v_try_bal - v_subtotal_try;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'npc_fx', 'fx_buy',
    -v_subtotal_try, v_try_bal, p_currency::text, p_amount, v_avg
  );

  v_try_bal := v_try_bal - v_fee_try;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee_try, v_try_bal, p_currency::text, p_amount, v_avg
  );

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';
  UPDATE public.wallets SET balance = v_fx_bal,  updated_at = now() WHERE user_id = v_uid AND currency = p_currency;

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'total_try', v_total_try,
    'new_mid_rate', v_post,
    'new_fx_balance', v_fx_bal
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.sell_fx(
  p_currency public.currency_code,
  p_amount numeric(16,2),
  p_min_try_total numeric(16,2)
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_fx public.fx_rates%ROWTYPE;
  v_coffee public.market_commodities%ROWTYPE;
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_fx_bal numeric(16,2);
  v_floor numeric(12,4);
  v_ceil numeric(12,4);
  v_post numeric(12,4);
  v_avg numeric(12,4);
  v_subtotal_try numeric(16,2);
  v_fee_try numeric(16,2);
  v_net_try numeric(16,2);
  v_coffee_post numeric(12,4);
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF p_currency NOT IN ('USD', 'EUR') OR p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  SELECT * INTO v_fx FROM public.fx_rates WHERE currency = p_currency FOR UPDATE;
  IF p_amount > v_fx.max_order_amount THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ORDER_TOO_LARGE';
  END IF;

  IF p_currency = 'USD' THEN
    SELECT * INTO v_coffee FROM public.market_commodities WHERE code = 'coffee' FOR UPDATE;
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_profile.onboarding_completed_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ONBOARDING_REQUIRED';
  END IF;

  PERFORM 1 FROM public.wallets WHERE user_id = v_uid ORDER BY currency FOR UPDATE;
  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY';
  SELECT balance INTO v_fx_bal  FROM public.wallets WHERE user_id = v_uid AND currency = p_currency;

  IF v_fx_bal < p_amount THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_FUNDS';
  END IF;

  v_floor := round(v_fx.day_open_rate * 0.70, 4);
  v_ceil  := round(v_fx.day_open_rate * 1.30, 4);
  v_post  := LEAST(v_ceil, GREATEST(v_floor, round(v_fx.mid_rate * (1.0 - (p_amount / v_fx.liquidity_depth)), 4)));
  v_avg   := round((v_fx.mid_rate + v_post) / 2.0, 4);

  v_subtotal_try := round(p_amount * v_avg, 2);
  v_fee_try      := LEAST(v_subtotal_try, GREATEST(0.01, round(v_subtotal_try * 0.01, 2)));
  v_net_try      := v_subtotal_try - v_fee_try;

  IF p_min_try_total IS NOT NULL AND v_net_try < p_min_try_total THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SLIPPAGE_EXCEEDED';
  END IF;

  UPDATE public.fx_rates SET mid_rate = v_post, updated_at = now() WHERE currency = p_currency;
  PERFORM private.upsert_candle('fx', p_currency::text, v_post, 0, p_amount);

  IF p_currency = 'USD' AND v_coffee.code IS NOT NULL AND v_fx.mid_rate > 0 THEN
    v_coffee_post := LEAST(
      round(v_coffee.day_open_price * 1.30, 4),
      GREATEST(
        round(v_coffee.day_open_price * 0.70, 4),
        round(v_coffee.mid_price * (v_post / v_fx.mid_rate), 4)
      )
    );
    UPDATE public.market_commodities
       SET base_price = round(COALESCE(v_coffee.fx_base_price, 0.5000) * v_post, 4),
           mid_price = v_coffee_post,
           updated_at = now()
     WHERE code = 'coffee';
    PERFORM private.upsert_candle('commodity', 'coffee', v_coffee_post, 0, 0);
  END IF;

  v_fx_bal := v_fx_bal - p_amount;
  PERFORM private.record_double_entry(
    v_tx_id, p_currency, v_uid, 'npc_fx', 'fx_sell',
    -p_amount, v_fx_bal, p_currency::text, p_amount, v_avg
  );

  v_try_bal := v_try_bal + v_subtotal_try;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'npc_fx', 'fx_sell',
    v_subtotal_try, v_try_bal, p_currency::text, p_amount, v_avg
  );

  v_try_bal := v_try_bal - v_fee_try;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee_try, v_try_bal, p_currency::text, p_amount, v_avg
  );

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';
  UPDATE public.wallets SET balance = v_fx_bal,  updated_at = now() WHERE user_id = v_uid AND currency = p_currency;

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'net_try', v_net_try,
    'new_mid_rate', v_post,
    'new_fx_balance', v_fx_bal
  );
END;
$$;

-- 6.4 Menü Fiyatı Güncelleme
CREATE OR REPLACE FUNCTION public.set_menu_prices(
  p_branch_id uuid,
  p_prices jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_owner uuid;
  v_esp numeric(10,2);
  v_lat numeric(10,2);
  v_syr numeric(10,2);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;

  SELECT cf.owner_id
    INTO v_owner
    FROM public.cafe_branches br
    JOIN public.cafes cf ON cf.id = br.cafe_id
   WHERE br.id = p_branch_id
     FOR UPDATE OF br;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF v_owner <> v_uid THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORBIDDEN';
  END IF;

  v_esp := round((p_prices->>'espresso')::numeric, 2);
  v_lat := round((p_prices->>'latte')::numeric, 2);
  v_syr := round((p_prices->>'syrup_latte')::numeric, 2);

  IF v_esp IS NULL OR v_esp < 47.50 OR v_esp > 190.00
     OR v_lat IS NULL OR v_lat < 67.50 OR v_lat > 270.00
     OR v_syr IS NULL OR v_syr < 80.00 OR v_syr > 320.00 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_PRICE';
  END IF;

  UPDATE public.cafe_branches
     SET menu_prices = jsonb_build_object(
           'espresso', v_esp,
           'latte', v_lat,
           'syrup_latte', v_syr
         )
   WHERE id = p_branch_id;
END;
$$;

-- 6.5 Şube Geliri Tahsilatı (24 Saat Tavanı + Gerçek COGS + Soft-Lock'suz %50 Haciz)
CREATE OR REPLACE FUNCTION public.collect_cafe_revenue(p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_now timestamptz := now();
  v_profile public.profiles%ROWTYPE;
  v_branch public.cafe_branches%ROWTYPE;
  v_district public.districts%ROWTYPE;
  v_owner uuid;
  v_try_bal numeric(16,2);
  v_elapsed_sec numeric;
  v_hours numeric(10,4);
  v_eff_start timestamptz;
  v_is_weekend boolean;
  v_day_mult numeric(6,3);
  v_credit_mult numeric(6,4);
  v_h_effective numeric(10,4);

  v_p_lat numeric(10,2);
  v_p_esp numeric(10,2);
  v_p_syr numeric(10,2);
  v_f_lat numeric(8,4);
  v_f_esp numeric(8,4);
  v_f_syr numeric(8,4);
  v_dem_lat numeric(12,4);
  v_dem_esp numeric(12,4);
  v_dem_syr numeric(12,4);

  v_q_coffee integer;
  v_q_milk integer;
  v_q_sugar integer;
  v_q_cups integer;
  v_c_coffee numeric(12,4);
  v_c_milk numeric(12,4);
  v_c_sugar numeric(12,4);
  v_c_cups numeric(12,4);

  v_sold_lat integer;
  v_sold_esp integer;
  v_sold_syr integer;
  v_used_coffee integer;
  v_used_milk integer;
  v_used_sugar integer;
  v_used_cups integer;

  v_gross numeric(16,2);
  v_cogs numeric(16,2);
  v_rent_due numeric(16,2);
  v_staff_due numeric(16,2);
  v_max_garnish numeric(16,2);
  v_garnished_total numeric(16,2) := 0;
  v_loan record;
  v_pay numeric(16,2);
  v_interest_rem numeric(16,2);
  v_pay_int numeric(16,2);
  v_pay_prin numeric(16,2);
  v_lender_acct public.system_account;
  v_protected_cash numeric(16,2);
  v_avail_for_opex numeric(16,2);
  v_paid_rent numeric(16,2);
  v_paid_staff numeric(16,2);
  v_unpaid_added numeric(16,2);
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;

  -- Vadesi geçmiş aktif kredileri tahsilat öncesi icra durumuna geçir
  PERFORM private.process_due_bank_loans();

  -- Kilit sırası: profiles -> wallets -> inventories -> cafe_branches -> bank_loans
  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;
  PERFORM 1 FROM public.inventories WHERE user_id = v_uid ORDER BY commodity FOR UPDATE;

  SELECT br.*, cf.owner_id
    INTO v_branch.id, v_branch.cafe_id, v_branch.city_code, v_branch.district_code,
         v_branch.menu_prices, v_branch.demand_carry, v_branch.unpaid_opex_try,
         v_branch.last_collected_at, v_branch.created_at, v_owner
    FROM public.cafe_branches br
    JOIN public.cafes cf ON cf.id = br.cafe_id
   WHERE br.id = p_branch_id
     FOR UPDATE OF br;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF v_owner <> v_uid THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORBIDDEN';
  END IF;

  v_elapsed_sec := extract(epoch FROM (v_now - v_branch.last_collected_at));
  IF v_elapsed_sec < 60 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;

  -- Çevrimdışı birikim üst sınırı: en fazla son 24 saat (GDD §4.2)
  v_hours := LEAST(24.0, round((v_elapsed_sec / 3600.0)::numeric, 4));
  v_eff_start := v_now - make_interval(secs => LEAST(v_elapsed_sec, 86400.0));

  SELECT * INTO v_district FROM public.districts WHERE code = v_branch.district_code;

  -- Orta nokta İstanbul gününe göre hafta içi / hafta sonu çarpanı
  v_is_weekend := extract(isodow FROM ((v_eff_start + (v_now - v_eff_start) / 2) AT TIME ZONE 'Europe/Istanbul')) IN (6, 7);
  v_day_mult := CASE WHEN v_is_weekend THEN v_district.weekend_multiplier ELSE v_district.weekday_multiplier END;
  v_credit_mult := 0.90 + 0.20 * (v_profile.credit_score::numeric / 1000.0);
  v_h_effective := v_hours * v_day_mult;

  v_p_lat := (v_branch.menu_prices->>'latte')::numeric;
  v_p_esp := (v_branch.menu_prices->>'espresso')::numeric;
  v_p_syr := (v_branch.menu_prices->>'syrup_latte')::numeric;

  v_f_lat := LEAST(1.60, GREATEST(0.10, 1.0 + (1.0 - (v_p_lat / 135.00)) * v_district.price_sensitivity));
  v_f_esp := LEAST(1.60, GREATEST(0.10, 1.0 + (1.0 - (v_p_esp / 95.00))  * v_district.price_sensitivity));
  v_f_syr := LEAST(1.60, GREATEST(0.10, 1.0 + (1.0 - (v_p_syr / 160.00)) * v_district.price_sensitivity));

  v_dem_lat := v_district.base_hourly_customers * 0.50 * v_f_lat * v_credit_mult * v_h_effective
             + COALESCE((v_branch.demand_carry->>'latte')::numeric, 0);
  v_dem_esp := v_district.base_hourly_customers * 0.30 * v_f_esp * v_credit_mult * v_h_effective
             + COALESCE((v_branch.demand_carry->>'espresso')::numeric, 0);
  v_dem_syr := v_district.base_hourly_customers * 0.20 * v_f_syr * v_credit_mult * v_h_effective
             + COALESCE((v_branch.demand_carry->>'syrup_latte')::numeric, 0);

  SELECT MAX(CASE WHEN commodity = 'coffee' THEN quantity END),
         MAX(CASE WHEN commodity = 'milk'   THEN quantity END),
         MAX(CASE WHEN commodity = 'sugar'  THEN quantity END),
         MAX(CASE WHEN commodity = 'cups'   THEN quantity END),
         MAX(CASE WHEN commodity = 'coffee' THEN avg_unit_cost END),
         MAX(CASE WHEN commodity = 'milk'   THEN avg_unit_cost END),
         MAX(CASE WHEN commodity = 'sugar'  THEN avg_unit_cost END),
         MAX(CASE WHEN commodity = 'cups'   THEN avg_unit_cost END)
    INTO v_q_coffee, v_q_milk, v_q_sugar, v_q_cups,
         v_c_coffee, v_c_milk, v_c_sugar, v_c_cups
    FROM public.inventories
   WHERE user_id = v_uid;

  -- Stok tahsisi sırası: latte -> espresso -> syrup_latte
  v_sold_lat := LEAST(floor(v_dem_lat)::integer, v_q_coffee, v_q_milk, v_q_cups);
  v_q_coffee := v_q_coffee - v_sold_lat;
  v_q_milk   := v_q_milk   - v_sold_lat;
  v_q_cups   := v_q_cups   - v_sold_lat;

  v_sold_esp := LEAST(floor(v_dem_esp)::integer, v_q_coffee, v_q_cups);
  v_q_coffee := v_q_coffee - v_sold_esp;
  v_q_cups   := v_q_cups   - v_sold_esp;

  v_sold_syr := LEAST(floor(v_dem_syr)::integer, v_q_coffee, v_q_milk, v_q_sugar, v_q_cups);
  v_q_coffee := v_q_coffee - v_sold_syr;
  v_q_milk   := v_q_milk   - v_sold_syr;
  v_q_sugar  := v_q_sugar  - v_sold_syr;
  v_q_cups   := v_q_cups   - v_sold_syr;

  v_used_coffee := v_sold_lat + v_sold_esp + v_sold_syr;
  v_used_milk   := v_sold_lat + v_sold_syr;
  v_used_sugar  := v_sold_syr;
  v_used_cups   := v_sold_lat + v_sold_esp + v_sold_syr;

  UPDATE public.inventories SET quantity = v_q_coffee, updated_at = v_now WHERE user_id = v_uid AND commodity = 'coffee';
  UPDATE public.inventories SET quantity = v_q_milk,   updated_at = v_now WHERE user_id = v_uid AND commodity = 'milk';
  UPDATE public.inventories SET quantity = v_q_sugar,  updated_at = v_now WHERE user_id = v_uid AND commodity = 'sugar';
  UPDATE public.inventories SET quantity = v_q_cups,   updated_at = v_now WHERE user_id = v_uid AND commodity = 'cups';

  v_gross := round((v_sold_lat * v_p_lat) + (v_sold_esp * v_p_esp) + (v_sold_syr * v_p_syr), 2);
  v_cogs  := round((v_used_coffee * v_c_coffee) + (v_used_milk * v_c_milk) + (v_used_sugar * v_c_sugar) + (v_used_cups * v_c_cups), 2);

  IF v_gross > 0 THEN
    v_try_bal := v_try_bal + v_gross;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'cafe_customers', 'cafe_revenue',
      v_gross, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text,
      jsonb_build_object(
        'cogs_try', v_cogs,
        'hours', v_hours,
        'sold', jsonb_build_object('latte', v_sold_lat, 'espresso', v_sold_esp, 'syrup_latte', v_sold_syr)
      )
    );
  END IF;

  -- Soft-lock'suz %50 gelir haczi (FIFO: önce icradaki krediler, sonra birikmiş işletme borcu)
  v_max_garnish := round(v_gross * 0.50, 2);

  IF v_max_garnish > 0 THEN
    FOR v_loan IN
      SELECT *
        FROM public.bank_loans
       WHERE user_id = v_uid
         AND status = 'in_enforcement'
         AND remaining_total > 0
       ORDER BY enforcement_started_at NULLS LAST, due_at, id
         FOR UPDATE
    LOOP
      EXIT WHEN v_garnished_total >= v_max_garnish;
      v_pay := LEAST(v_max_garnish - v_garnished_total, v_loan.remaining_total);
      v_interest_rem := GREATEST(0, (v_loan.total_due - v_loan.principal) - v_loan.interest_paid);
      v_pay_int := LEAST(v_pay, v_interest_rem);
      v_pay_prin := v_pay - v_pay_int;
      v_lender_acct := CASE WHEN v_loan.loan_kind = 'family' THEN 'family_lender'::public.system_account ELSE 'bank_lending'::public.system_account END;

      IF v_pay_int > 0 THEN
        v_try_bal := v_try_bal - v_pay_int;
        PERFORM private.record_double_entry(
          v_tx_id, 'TRY', v_uid, v_lender_acct, 'loan_interest',
          -v_pay_int, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan.id::text,
          jsonb_build_object('source', 'garnishment_50pct')
        );
      END IF;

      IF v_pay_prin > 0 THEN
        v_try_bal := v_try_bal - v_pay_prin;
        PERFORM private.record_double_entry(
          v_tx_id, 'TRY', v_uid, v_lender_acct, 'loan_principal_repayment',
          -v_pay_prin, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan.id::text,
          jsonb_build_object('source', 'garnishment_50pct')
        );
      END IF;

      UPDATE public.bank_loans
         SET interest_paid = interest_paid + v_pay_int,
             principal_paid = principal_paid + v_pay_prin,
             remaining_total = remaining_total - v_pay,
             status = CASE WHEN remaining_total - v_pay <= 0 THEN 'settled'::public.loan_status ELSE status END,
             repaid_at = CASE WHEN remaining_total - v_pay <= 0 THEN v_now ELSE repaid_at END,
             updated_at = v_now
       WHERE id = v_loan.id;

      v_garnished_total := v_garnished_total + v_pay;
    END LOOP;

    -- Kalan haciz dilimi varsa geçmiş ödenmemiş işletme giderine mahsup et
    IF v_garnished_total < v_max_garnish AND v_branch.unpaid_opex_try > 0 THEN
      v_pay := LEAST(v_max_garnish - v_garnished_total, v_branch.unpaid_opex_try);
      v_try_bal := v_try_bal - v_pay;
      PERFORM private.record_double_entry(
        v_tx_id, 'TRY', v_uid, 'operating_costs', 'opex_arrears_settlement',
        -v_pay, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text
      );
      v_branch.unpaid_opex_try := v_branch.unpaid_opex_try - v_pay;
      v_garnished_total := v_garnished_total + v_pay;
    END IF;
  END IF;

  -- Dönem kira ve personel gideri (icra varken oyuncuya kalan %50 yeni gelir korunur; aşan kısım unpaid_opex_try olur)
  v_rent_due  := round((v_district.monthly_rent / 720.0) * v_hours, 2);
  v_staff_due := round((v_district.monthly_staff_cost / 720.0) * v_hours, 2);

  v_protected_cash := CASE WHEN v_garnished_total > 0 THEN (v_gross - v_garnished_total) ELSE 0 END;
  v_avail_for_opex := GREATEST(0, v_try_bal - v_protected_cash);

  v_paid_rent := LEAST(v_rent_due, v_avail_for_opex);
  IF v_paid_rent > 0 THEN
    v_try_bal := v_try_bal - v_paid_rent;
    v_avail_for_opex := v_avail_for_opex - v_paid_rent;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'operating_costs', 'rent_cost',
      -v_paid_rent, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text
    );
  END IF;

  v_paid_staff := LEAST(v_staff_due, v_avail_for_opex);
  IF v_paid_staff > 0 THEN
    v_try_bal := v_try_bal - v_paid_staff;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'operating_costs', 'staff_cost',
      -v_paid_staff, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text
    );
  END IF;

  v_unpaid_added := (v_rent_due - v_paid_rent) + (v_staff_due - v_paid_staff);

  UPDATE public.cafe_branches
     SET demand_carry = jsonb_build_object(
           'latte', round(v_dem_lat - floor(v_dem_lat), 4),
           'espresso', round(v_dem_esp - floor(v_dem_esp), 4),
           'syrup_latte', round(v_dem_syr - floor(v_dem_syr), 4)
         ),
         unpaid_opex_try = v_branch.unpaid_opex_try + v_unpaid_added,
         last_collected_at = v_now
   WHERE id = p_branch_id;

  UPDATE public.wallets
     SET balance = v_try_bal,
         updated_at = v_now
   WHERE user_id = v_uid AND currency = 'TRY';

  UPDATE public.profiles
     SET lifetime_revenue = lifetime_revenue + v_gross,
         updated_at = v_now
   WHERE id = v_uid;

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'hours_collected', v_hours,
    'gross_revenue_try', v_gross,
    'cogs_try', v_cogs,
    'garnished_try', v_garnished_total,
    'rent_paid_try', v_paid_rent,
    'staff_paid_try', v_paid_staff,
    'unpaid_opex_added_try', v_unpaid_added,
    'spendable_try_balance', v_try_bal
  );
END;
$$;

-- 6.6 TL Banka Kredisi Çekme & Erken/Kısmi Ödeme (GDD §4.4)
CREATE OR REPLACE FUNCTION public.take_bank_loan(
  p_principal numeric(16,2),
  p_term_days integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_is_anon boolean := COALESCE(((SELECT auth.jwt())->>'is_anonymous')::boolean, false);
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_tier_cap numeric(16,2);
  v_daily_bps integer;
  v_max_allowed numeric(16,2);
  v_active_bank_count integer;
  v_active_bank_principal numeric(16,2);
  v_has_enforcement boolean;
  v_interest numeric(16,2);
  v_total_due numeric(16,2);
  v_loan_id uuid;
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF v_is_anon THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ANON_NOT_ALLOWED';
  END IF;
  IF p_principal IS NULL OR p_principal < 25000.00 OR p_term_days NOT IN (3, 7, 14) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  PERFORM private.process_due_bank_loans();

  -- Kilit sırası: profiles -> wallets -> bank_loans
  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  IF v_profile.onboarding_completed_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ONBOARDING_REQUIRED';
  END IF;
  IF (now() - v_profile.created_at < interval '24 hours') OR v_profile.lifetime_revenue < 50000.00 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ACCOUNT_TOO_NEW';
  END IF;
  IF v_profile.credit_score < 300 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CREDIT_SCORE_TOO_LOW';
  END IF;

  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;

  PERFORM 1 FROM public.bank_loans WHERE user_id = v_uid ORDER BY due_at, id FOR UPDATE;

  SELECT EXISTS(SELECT 1 FROM public.bank_loans WHERE user_id = v_uid AND status = 'in_enforcement'),
         COUNT(*) FILTER (WHERE loan_kind = 'bank' AND status = 'active'),
         COALESCE(SUM(principal - principal_paid) FILTER (WHERE loan_kind = 'bank' AND status = 'active'), 0)
    INTO v_has_enforcement, v_active_bank_count, v_active_bank_principal
    FROM public.bank_loans
   WHERE user_id = v_uid;

  IF v_has_enforcement OR v_active_bank_count >= 2 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'LOAN_LIMIT_EXCEEDED';
  END IF;

  IF v_profile.credit_score >= 850 THEN
    v_tier_cap := 2500000.00; v_daily_bps := 45;
  ELSIF v_profile.credit_score >= 700 THEN
    v_tier_cap := 1250000.00; v_daily_bps := 65;
  ELSIF v_profile.credit_score >= 500 THEN
    v_tier_cap := 600000.00;  v_daily_bps := 90;
  ELSE
    v_tier_cap := 250000.00;  v_daily_bps := 120;
  END IF;

  v_max_allowed := LEAST(v_tier_cap, GREATEST(150000.00, round(v_profile.lifetime_revenue * 1.50, 2)));
  IF v_active_bank_principal + round(p_principal, 2) > v_max_allowed THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'LOAN_LIMIT_EXCEEDED';
  END IF;

  p_principal := round(p_principal, 2);
  v_interest  := round(p_principal * v_daily_bps * p_term_days / 10000.0, 2);
  v_total_due := p_principal + v_interest;

  INSERT INTO public.bank_loans (
    user_id, loan_kind, principal, daily_rate_bps, term_days,
    scheduled_interest, total_due, remaining_total, status, due_at
  ) VALUES (
    v_uid, 'bank', p_principal, v_daily_bps, p_term_days::smallint,
    v_interest, v_total_due, v_total_due, 'active', now() + make_interval(days => p_term_days)
  ) RETURNING id INTO v_loan_id;

  v_try_bal := v_try_bal + p_principal;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'bank_lending', 'loan_disbursement',
    p_principal, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan_id::text,
    jsonb_build_object('term_days', p_term_days, 'daily_rate_bps', v_daily_bps, 'total_due', v_total_due)
  );

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';

  RETURN jsonb_build_object(
    'loan_id', v_loan_id,
    'principal', p_principal,
    'total_due', v_total_due,
    'new_try_balance', v_try_bal
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.repay_bank_loan(
  p_loan_id uuid,
  p_amount numeric(16,2)
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_profile public.profiles%ROWTYPE;
  v_try_bal numeric(16,2);
  v_loan public.bank_loans%ROWTYPE;
  v_elapsed_days integer;
  v_effective_interest numeric(16,2);
  v_interest_due_now numeric(16,2);
  v_principal_rem numeric(16,2);
  v_full_payoff_now numeric(16,2);
  v_pay numeric(16,2);
  v_pay_int numeric(16,2);
  v_pay_prin numeric(16,2);
  v_is_full_close boolean := false;
  v_lender_acct public.system_account;
  v_recent_repaid_bonus integer;
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_AMOUNT';
  END IF;

  PERFORM private.process_due_bank_loans();

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;
  SELECT * INTO v_loan FROM public.bank_loans WHERE id = p_loan_id FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;
  IF v_loan.user_id <> v_uid THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORBIDDEN';
  END IF;
  IF v_loan.status NOT IN ('active', 'in_enforcement') OR v_loan.remaining_total <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_STATE';
  END IF;

  v_principal_rem := GREATEST(0, v_loan.principal - v_loan.principal_paid);

  -- Vadesi geçmemiş aktif kredide tam erken kapatma için gün bazlı faiz indirimi
  IF v_loan.status = 'active' AND now() < v_loan.due_at THEN
    v_elapsed_days := LEAST(
      v_loan.term_days::integer,
      GREATEST(1, ceil(extract(epoch FROM (now() - v_loan.created_at)) / 86400.0)::integer)
    );
    v_effective_interest := GREATEST(
      v_loan.interest_paid,
      round(v_loan.scheduled_interest * (v_elapsed_days::numeric / v_loan.term_days::numeric), 2)
    );
  ELSE
    v_effective_interest := v_loan.scheduled_interest;
  END IF;

  v_interest_due_now := GREATEST(0, v_effective_interest - v_loan.interest_paid);
  v_full_payoff_now  := v_principal_rem + v_interest_due_now;

  IF round(p_amount, 2) >= v_full_payoff_now THEN
    v_pay := v_full_payoff_now;
    v_is_full_close := true;
  ELSE
    -- Kısmi ödemede tam planlanan faiz üzerinden önce birikmiş faiz, sonra anapara düşülür
    v_interest_due_now := GREATEST(0, v_loan.scheduled_interest - v_loan.interest_paid);
    v_pay := round(p_amount, 2);
  END IF;

  IF v_try_bal < v_pay THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INSUFFICIENT_FUNDS';
  END IF;

  v_pay_int  := LEAST(v_pay, v_interest_due_now);
  v_pay_prin := v_pay - v_pay_int;
  v_lender_acct := CASE WHEN v_loan.loan_kind = 'family' THEN 'family_lender'::public.system_account ELSE 'bank_lending'::public.system_account END;

  IF v_pay_int > 0 THEN
    v_try_bal := v_try_bal - v_pay_int;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, v_lender_acct, 'loan_interest',
      -v_pay_int, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan.id::text
    );
  END IF;

  IF v_pay_prin > 0 THEN
    v_try_bal := v_try_bal - v_pay_prin;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, v_lender_acct, 'loan_principal_repayment',
      -v_pay_prin, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan.id::text
    );
  END IF;

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';

  IF v_is_full_close THEN
    UPDATE public.bank_loans
       SET interest_paid = interest_paid + v_pay_int,
           principal_paid = principal_paid + v_pay_prin,
           total_due = principal + (interest_paid + v_pay_int),
           remaining_total = 0,
           status = CASE WHEN v_loan.status = 'in_enforcement' THEN 'settled'::public.loan_status ELSE 'repaid'::public.loan_status END,
           repaid_at = now(),
           updated_at = now()
     WHERE id = v_loan.id;

    -- Vadesinde kapatılan krediye kredi puanı ödülü (+15, haftada en fazla 2 kez = +30)
    IF v_loan.status = 'active'
       AND v_loan.principal >= 50000.00
       AND (now() - v_loan.created_at >= interval '24 hours') THEN
      SELECT COUNT(*)
        INTO v_recent_repaid_bonus
        FROM public.bank_loans
       WHERE user_id = v_uid
         AND status = 'repaid'
         AND principal >= 50000.00
         AND repaid_at >= now() - interval '7 days';

      IF v_recent_repaid_bonus <= 2 THEN
        UPDATE public.profiles
           SET credit_score = LEAST(1000, credit_score + 15),
               updated_at = now()
         WHERE id = v_uid;
      END IF;
    END IF;
  ELSE
    UPDATE public.bank_loans
       SET interest_paid = interest_paid + v_pay_int,
           principal_paid = principal_paid + v_pay_prin,
           remaining_total = GREATEST(0, remaining_total - v_pay),
           updated_at = now()
     WHERE id = v_loan.id;
  END IF;

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'paid_try', v_pay,
    'closed', v_is_full_close,
    'new_try_balance', v_try_bal
  );
END;
$$;

-- 6.7 Sohbet & UGC Moderasyon RPC'leri
CREATE OR REPLACE FUNCTION public.send_chat_message(
  p_channel public.chat_channel,
  p_body text
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_is_anon boolean := COALESCE(((SELECT auth.jwt())->>'is_anonymous')::boolean, false);
  v_profile public.profiles%ROWTYPE;
  v_clean text := btrim(COALESCE(p_body, ''));
  v_last_at timestamptz;
  v_recent_count integer;
  v_dup_exists boolean;
  v_msg_id bigint;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF v_is_anon THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ANON_NOT_ALLOWED';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid;
  IF v_profile.terms_accepted_at IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'TERMS_REQUIRED';
  END IF;
  IF v_profile.muted_until IS NOT NULL AND v_profile.muted_until > now() THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'MUTED';
  END IF;

  IF char_length(v_clean) < 1
     OR (p_channel = 'general' AND char_length(v_clean) > 500)
     OR (p_channel = 'market' AND char_length(v_clean) > 300)
     OR private.contains_banned_terms(v_clean) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'CONTENT_REJECTED';
  END IF;

  SELECT MAX(created_at),
         COUNT(*) FILTER (WHERE created_at >= now() - interval '60 seconds'),
          COALESCE(BOOL_OR(body = v_clean AND created_at >= now() - interval '60 seconds'), false)
    INTO v_last_at, v_recent_count, v_dup_exists
    FROM public.chat_messages
   WHERE user_id = v_uid
     AND channel = p_channel
     AND created_at >= now() - interval '60 seconds';

  IF v_dup_exists THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;
  IF p_channel = 'general' AND ((v_last_at IS NOT NULL AND v_last_at > now() - interval '3 seconds') OR v_recent_count >= 15) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;
  IF p_channel = 'market' AND v_last_at IS NOT NULL AND v_last_at > now() - interval '60 seconds' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;

  INSERT INTO public.chat_messages (channel, user_id, body)
  VALUES (p_channel, v_uid, v_clean)
  RETURNING id INTO v_msg_id;

  RETURN v_msg_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.report_content(
  p_message_id bigint,
  p_reason public.report_reason,
  p_note text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_is_anon boolean := COALESCE(((SELECT auth.jwt())->>'is_anonymous')::boolean, false);
  v_qualified_reports integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  IF v_is_anon THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'ANON_NOT_ALLOWED';
  END IF;

  INSERT INTO public.message_reports (reporter_id, target_message_id, reason, note)
  VALUES (v_uid, p_message_id, p_reason, NULLIF(btrim(COALESCE(p_note, '')), ''))
  ON CONFLICT (reporter_id, target_message_id) DO NOTHING;

  SELECT COUNT(*)
    INTO v_qualified_reports
    FROM public.message_reports mr
    JOIN public.profiles pr ON pr.id = mr.reporter_id
   WHERE mr.target_message_id = p_message_id
     AND mr.status = 'pending'
     AND (now() - pr.created_at >= interval '24 hours' OR pr.lifetime_revenue >= 50000.00);

  IF v_qualified_reports >= 3 THEN
    UPDATE public.chat_messages
       SET is_hidden = true,
           hidden_reason = COALESCE(hidden_reason, 'auto_reports')
     WHERE id = p_message_id;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_review_report(
  p_report_id bigint,
  p_action text,
  p_mute_hours integer DEFAULT 0
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_role public.app_role;
  v_msg_id bigint;
  v_author_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  SELECT role INTO v_role FROM public.profiles WHERE id = v_uid;
  IF v_role <> 'admin' THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FORBIDDEN';
  END IF;

  SELECT mr.target_message_id, cm.user_id
    INTO v_msg_id, v_author_id
    FROM public.message_reports mr
    JOIN public.chat_messages cm ON cm.id = mr.target_message_id
   WHERE mr.id = p_report_id
     FOR UPDATE OF mr;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'NOT_FOUND';
  END IF;

  IF p_action = 'dismiss' THEN
    UPDATE public.message_reports
       SET status = 'dismissed', reviewed_by = v_uid, reviewed_at = now()
     WHERE target_message_id = v_msg_id AND status = 'pending';
  ELSIF p_action IN ('hide', 'mute') THEN
    UPDATE public.chat_messages
       SET is_hidden = true, hidden_reason = 'moderator'
     WHERE id = v_msg_id;

    UPDATE public.message_reports
       SET status = 'actioned', reviewed_by = v_uid, reviewed_at = now()
     WHERE target_message_id = v_msg_id AND status = 'pending';

    UPDATE public.profiles
       SET credit_score = GREATEST(0, credit_score - 25),
           muted_until = CASE
             WHEN p_action = 'mute' AND COALESCE(p_mute_hours, 0) BETWEEN 1 AND 168
               THEN now() + make_interval(hours => p_mute_hours)
             ELSE muted_until
           END,
           updated_at = now()
     WHERE id = v_author_id;
  ELSE
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'INVALID_STATE';
  END IF;
END;
$$;

-- =============================================================================
-- 7. SUNUCU ZAMANLAYICI (CRON) FONKSİYONLARI (private ŞEMASI)
-- =============================================================================

-- 7.1 Vadesi dolan kredileri icra durumuna geçirir (-120 kredi puanı; soft-lock yok)
CREATE OR REPLACE FUNCTION private.process_due_bank_loans()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row record;
  v_count integer := 0;
BEGIN
  FOR v_row IN
    SELECT id, user_id
      FROM public.bank_loans
     WHERE status = 'active'
       AND due_at < now()
       AND remaining_total > 0
     ORDER BY user_id, due_at, id
       FOR UPDATE SKIP LOCKED
  LOOP
    UPDATE public.bank_loans
       SET status = 'in_enforcement',
           enforcement_started_at = COALESCE(enforcement_started_at, now()),
           updated_at = now()
     WHERE id = v_row.id;

    UPDATE public.profiles
       SET credit_score = GREATEST(0, credit_score - 120),
           updated_at = now()
     WHERE id = v_row.user_id;

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- 7.2 NPC Piyasa Yapıcı Likidite Tiki (5 dk: FX + USD->Kahve geçişkenliği + Emtia)
CREATE OR REPLACE FUNCTION private.market_tick()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_fx record;
  v_comm record;
  v_noise numeric;
  v_target numeric(12,4);
  v_next numeric(12,4);
  v_usd_mid numeric(12,4) := 36.0000;
BEGIN
  FOR v_fx IN SELECT * FROM public.fx_rates ORDER BY currency FOR UPDATE LOOP
    v_noise := (random() * 0.006) - 0.003;
    v_next := (v_fx.mid_rate + (v_fx.base_rate - v_fx.mid_rate) * v_fx.reversion_rate) * (1.0 + v_noise);
    v_next := LEAST(round(v_fx.day_open_rate * 1.30, 4), GREATEST(round(v_fx.day_open_rate * 0.70, 4), round(v_next, 4)));

    UPDATE public.fx_rates SET mid_rate = v_next, updated_at = now() WHERE currency = v_fx.currency;
    PERFORM private.upsert_candle('fx', v_fx.currency::text, v_next, 0, 0);

    IF v_fx.currency = 'USD' THEN
      v_usd_mid := v_next;
    END IF;
  END LOOP;

  FOR v_comm IN SELECT * FROM public.market_commodities ORDER BY code FOR UPDATE LOOP
    v_target := CASE
      WHEN v_comm.fx_reference_currency = 'USD' AND v_comm.fx_base_price IS NOT NULL
        THEN round(v_comm.fx_base_price * v_usd_mid, 4)
      ELSE v_comm.base_price
    END;

    v_noise := (random() * 0.006) - 0.003;
    v_next := (v_comm.mid_price + (v_target - v_comm.mid_price) * v_comm.reversion_rate) * (1.0 + v_noise);
    v_next := LEAST(round(v_comm.day_open_price * 1.30, 4), GREATEST(round(v_comm.day_open_price * 0.70, 4), round(v_next, 4)));

    UPDATE public.market_commodities
       SET base_price = v_target,
           mid_price = v_next,
           updated_at = now()
     WHERE code = v_comm.code;

    PERFORM private.upsert_candle('commodity', v_comm.code::text, v_next, 0, 0);
  END LOOP;
END;
$$;

-- 7.3 Günlük Devre Kesici Sıfırlaması (00:00 Europe/Istanbul = 21:00 UTC)
CREATE OR REPLACE FUNCTION private.daily_reset()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.fx_rates SET day_open_rate = mid_rate, updated_at = now();
  UPDATE public.market_commodities SET day_open_price = mid_price, updated_at = now();
END;
$$;

-- 7.4 Veri Saklama Temizliği (30 gün)
CREATE OR REPLACE FUNCTION private.prune_old_data()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM public.market_price_history WHERE bucket_start < now() - interval '30 days';
  DELETE FROM public.chat_messages cm
   WHERE cm.created_at < now() - interval '30 days'
     AND NOT EXISTS (
       SELECT 1 FROM public.message_reports mr
        WHERE mr.target_message_id = cm.id AND mr.status = 'pending'
     );
END;
$$;

-- İlk 5 dakikalık mumların oluşturulması
SELECT private.market_tick();

-- =============================================================================
-- 8. ROW LEVEL SECURITY (RLS) & EN AZ YETKİ İLKESİ (GDD §6)
-- =============================================================================

ALTER TABLE public.cities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.districts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cafes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cafe_branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_commodities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.market_price_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bank_loans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ledger_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.message_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

-- Tüm tablolardan doğrudan yazma yetkilerini kaldır (yalnızca user_blocks hariç)
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, anon, authenticated;

GRANT SELECT ON public.cities, public.districts, public.fx_rates, public.market_commodities, public.market_price_history
  TO anon, authenticated;

-- profiles tablosunda yalnızca genel kolonlar diğer oyunculara açıktır; özel alanlar get_my_state() ile okunur
GRANT SELECT (id, username, credit_score, created_at) ON public.profiles TO authenticated;
GRANT SELECT ON public.cafes, public.cafe_branches, public.wallets, public.inventories,
                public.bank_loans, public.ledger_entries, public.chat_messages, public.message_reports
  TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.user_blocks TO authenticated;

-- RLS Politikaları ((select auth.uid()) initPlan optimizasyonu ile)
CREATE POLICY cities_read_all ON public.cities
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY districts_read_all ON public.districts
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY fx_rates_read_all ON public.fx_rates
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY market_commodities_read_all ON public.market_commodities
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY market_price_history_read_all ON public.market_price_history
  FOR SELECT TO anon, authenticated USING (true);

CREATE POLICY profiles_read_authenticated ON public.profiles
  FOR SELECT TO authenticated USING (true);

CREATE POLICY cafes_read_authenticated ON public.cafes
  FOR SELECT TO authenticated USING (true);

CREATE POLICY cafe_branches_read_authenticated ON public.cafe_branches
  FOR SELECT TO authenticated USING (true);

CREATE POLICY wallets_read_own ON public.wallets
  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);

CREATE POLICY inventories_read_own ON public.inventories
  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);

CREATE POLICY bank_loans_read_own ON public.bank_loans
  FOR SELECT TO authenticated USING ((SELECT auth.uid()) = user_id);

CREATE POLICY ledger_entries_read_own ON public.ledger_entries
  FOR SELECT TO authenticated USING (account_kind = 'user' AND (SELECT auth.uid()) = user_id);

CREATE POLICY chat_messages_read_visible ON public.chat_messages
  FOR SELECT TO authenticated
  USING (
    is_hidden = false
    AND NOT EXISTS (
      SELECT 1 FROM public.user_blocks ub
       WHERE ub.blocker_id = (SELECT auth.uid())
         AND ub.blocked_id = public.chat_messages.user_id
    )
  );

CREATE POLICY message_reports_read_own_or_admin ON public.message_reports
  FOR SELECT TO authenticated
  USING (
    reporter_id = (SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.profiles p
       WHERE p.id = (SELECT auth.uid()) AND p.role = 'admin'
    )
  );

CREATE POLICY user_blocks_select_own ON public.user_blocks
  FOR SELECT TO authenticated USING (blocker_id = (SELECT auth.uid()));

CREATE POLICY user_blocks_insert_own ON public.user_blocks
  FOR INSERT TO authenticated WITH CHECK (blocker_id = (SELECT auth.uid()));

CREATE POLICY user_blocks_delete_own ON public.user_blocks
  FOR DELETE TO authenticated USING (blocker_id = (SELECT auth.uid()));

-- RPC Çalıştırma Yetkileri (PUBLIC ve anon kapalı, yalnızca authenticated)
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.get_server_time() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_state() TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_onboarding(text, public.onboarding_choice, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.accept_terms() TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_username(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.buy_commodity(public.commodity_code, integer, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sell_commodity(public.commodity_code, integer, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.buy_fx(public.currency_code, numeric, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sell_fx(public.currency_code, numeric, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_menu_prices(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.collect_cafe_revenue(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.take_bank_loan(numeric, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.repay_bank_loan(uuid, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_chat_message(public.chat_channel, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.report_content(bigint, public.report_reason, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_review_report(bigint, text, integer) TO authenticated;

-- =============================================================================
-- 9. REALTIME & PG_CRON KAYITLARI (Eklenti aktifse otomatik tanımlanır)
-- =============================================================================

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.fx_rates;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.market_commodities;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_messages;
    ALTER PUBLICATION supabase_realtime ADD TABLE public.ledger_entries;
  END IF;
EXCEPTION WHEN duplicate_object THEN
  NULL;
END;
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule('nyxlabs_due_loans_1m', '* * * * *', $cron$SELECT private.process_due_bank_loans();$cron$);
    PERFORM cron.schedule('nyxlabs_market_tick_5m', '*/5 * * * *', $cron$SELECT private.market_tick();$cron$);
    PERFORM cron.schedule('nyxlabs_daily_reset_ist', '0 21 * * *', $cron$SELECT private.daily_reset();$cron$);
    PERFORM cron.schedule('nyxlabs_prune_daily', '15 21 * * *', $cron$SELECT private.prune_old_data();$cron$);
  END IF;
END;
$$;
