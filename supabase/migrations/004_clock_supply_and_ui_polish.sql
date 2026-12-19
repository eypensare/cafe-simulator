-- =============================================================================
-- 004_clock_supply_and_ui_polish.sql
-- Cafe Simulator (by nyxlabs) — GDD v0.4
-- 1) Kafe hammaddeleri (coffee, milk, sugar, cups) için "günlük borsa işlem hacmi
--    sınırı" (DAILY_LIMIT_EXCEEDED) tamamen kaldırıldı ve hammadde tedariki 7/24
--    açık hale getirildi (yalnızca USD/EUR döviz seansı 09:30–18:00 kilitli).
-- 2) Parçalı (Piecewise) Gündüz/Gece Oyun Saati:
--    - Gündüz (08:00 – 22:00, 14 saat): 1 oyun saati = 6 gerçek sn (toplam 84 sn;
--      09:30–18:00 döviz seansı = 51 sn)
--    - Gece   (22:00 – 08:00, 10 saat): 1 oyun saati = 3 gerçek sn (toplam 30 sn)
--    - 1 Tam Oyun Günü = 114 gerçek saniye (tüm oyuncularda UTC epoch senkronize).
-- =============================================================================

-- =============================================================================
-- 1. GAME_CLOCK_CONFIG PARÇALI GÜNDÜZ/GECE KOLONLARI & LİMİT İYİLEŞTİRMELERİ
-- =============================================================================

ALTER TABLE public.game_clock_config
  ADD COLUMN IF NOT EXISTS day_start_minute smallint NOT NULL DEFAULT 480
    CHECK (day_start_minute BETWEEN 0 AND 1438),
  ADD COLUMN IF NOT EXISTS night_start_minute smallint NOT NULL DEFAULT 1320
    CHECK (night_start_minute BETWEEN 1 AND 1439),
  ADD COLUMN IF NOT EXISTS day_sec_per_hour numeric(6,2) NOT NULL DEFAULT 6.00
    CHECK (day_sec_per_hour > 0),
  ADD COLUMN IF NOT EXISTS night_sec_per_hour numeric(6,2) NOT NULL DEFAULT 3.00
    CHECK (night_sec_per_hour > 0);

-- Mevcut oyun gününü geriye düşürmeden 114 sn'lik yeni döngüye (gündüz 10:00 = 36. sn) hizala
UPDATE public.game_clock_config
   SET day_start_minute = 480,
       night_start_minute = 1320,
       day_sec_per_hour = 6.00,
       night_sec_per_hour = 3.00,
       real_seconds_per_game_hour = 6.00,
       market_open_minute = 570,
       market_close_minute = 1080,
       epoch_utc = date_trunc('second', now())
                 - (((GREATEST(last_reset_game_day, 1) - 1) * 114 + 36) * interval '1 second')
 WHERE id = 1;

-- Büyüyen şubelerin tek seferde rahat tedarik ve döviz işlemi yapabilmesi için emir tavanlarını yükselt
UPDATE public.market_commodities
   SET max_order_qty = GREATEST(max_order_qty, 5000);

UPDATE public.fx_rates
   SET max_order_amount = GREATEST(max_order_amount, 250000.00);

-- Şubelerin son tahsilat zamanını yeni saat döngüsüne yumuşak hizala
UPDATE public.cafe_branches
   SET last_collected_at = LEAST(now(), GREATEST(last_collected_at, now() - interval '30 seconds'));

-- =============================================================================
-- 2. PARÇALI (PIECEWISE) OYUN SAATİ YARDIMCI FONKSİYONLARI (114 SN / GÜN)
-- =============================================================================

CREATE OR REPLACE FUNCTION private.minute_to_day_sec(
  p_min numeric,
  p_day_start integer DEFAULT 480,
  p_night_start integer DEFAULT 1320,
  p_day_sph numeric DEFAULT 6.00,
  p_night_sph numeric DEFAULT 3.00
)
RETURNS numeric
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_m numeric := LEAST(1440.0, GREATEST(0.0, p_min));
  v_pre_day_sec numeric := (p_day_start::numeric / 60.0) * p_night_sph; -- 00:00-08:00 = 24 sn
  v_day_span_sec numeric := ((p_night_start - p_day_start)::numeric / 60.0) * p_day_sph; -- 08:00-22:00 = 84 sn
BEGIN
  IF v_m <= p_day_start THEN
    RETURN (v_m / 60.0) * p_night_sph;
  ELSIF v_m <= p_night_start THEN
    RETURN v_pre_day_sec + ((v_m - p_day_start::numeric) / 60.0) * p_day_sph;
  ELSE
    RETURN v_pre_day_sec + v_day_span_sec + ((v_m - p_night_start::numeric) / 60.0) * p_night_sph;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION private.compute_game_clock(p_ts timestamptz DEFAULT now())
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cfg public.game_clock_config%ROWTYPE;
  v_pre_day_sec numeric;
  v_day_span_sec numeric;
  v_post_night_sec numeric;
  v_day_len_sec numeric;
  v_elapsed_sec numeric;
  v_game_day integer;
  v_sec_in_day numeric;
  v_min_float numeric;
  v_min_of_day integer;
  v_hour integer;
  v_min integer;
  v_cur_sph numeric(6,2);
  v_open_sec numeric;
  v_close_sec numeric;
  v_eod_sec numeric;
  v_is_open boolean;
  v_sec_to_open numeric(8,1);
  v_sec_to_close numeric(8,1);
  v_sec_to_eod numeric(8,1);
BEGIN
  SELECT * INTO v_cfg FROM public.game_clock_config WHERE id = 1;

  v_pre_day_sec    := (v_cfg.day_start_minute::numeric / 60.0) * v_cfg.night_sec_per_hour; -- 24.0 sn
  v_day_span_sec   := ((v_cfg.night_start_minute - v_cfg.day_start_minute)::numeric / 60.0) * v_cfg.day_sec_per_hour; -- 84.0 sn
  v_post_night_sec := ((1440 - v_cfg.night_start_minute)::numeric / 60.0) * v_cfg.night_sec_per_hour; -- 6.0 sn
  v_day_len_sec    := v_pre_day_sec + v_day_span_sec + v_post_night_sec; -- 114.0 sn

  v_elapsed_sec := GREATEST(0.0, extract(epoch FROM (p_ts - v_cfg.epoch_utc)));
  v_game_day    := floor(v_elapsed_sec / v_day_len_sec)::integer + 1;
  v_sec_in_day  := v_elapsed_sec - ((v_game_day - 1)::numeric * v_day_len_sec);

  IF v_sec_in_day < v_pre_day_sec THEN
    v_min_float := (v_sec_in_day / v_cfg.night_sec_per_hour) * 60.0;
    v_cur_sph   := v_cfg.night_sec_per_hour;
  ELSIF v_sec_in_day < (v_pre_day_sec + v_day_span_sec) THEN
    v_min_float := v_cfg.day_start_minute::numeric
                 + ((v_sec_in_day - v_pre_day_sec) / v_cfg.day_sec_per_hour) * 60.0;
    v_cur_sph   := v_cfg.day_sec_per_hour;
  ELSE
    v_min_float := v_cfg.night_start_minute::numeric
                 + ((v_sec_in_day - v_pre_day_sec - v_day_span_sec) / v_cfg.night_sec_per_hour) * 60.0;
    v_cur_sph   := v_cfg.night_sec_per_hour;
  END IF;

  v_min_of_day := LEAST(1439, GREATEST(0, floor(v_min_float)::integer));
  v_hour       := v_min_of_day / 60;
  v_min        := v_min_of_day % 60;

  v_open_sec  := private.minute_to_day_sec(
    v_cfg.market_open_minute,
    v_cfg.day_start_minute,
    v_cfg.night_start_minute,
    v_cfg.day_sec_per_hour,
    v_cfg.night_sec_per_hour
  ); -- 33.0 sn (09:30)
  v_close_sec := private.minute_to_day_sec(
    v_cfg.market_close_minute,
    v_cfg.day_start_minute,
    v_cfg.night_start_minute,
    v_cfg.day_sec_per_hour,
    v_cfg.night_sec_per_hour
  ); -- 84.0 sn (18:00) -> 51.0 sn seans
  v_eod_sec   := v_pre_day_sec + v_day_span_sec; -- 108.0 sn (22:00)

  v_is_open := (v_min_of_day >= v_cfg.market_open_minute AND v_min_of_day < v_cfg.market_close_minute);

  IF v_is_open THEN
    v_sec_to_open  := 0;
    v_sec_to_close := GREATEST(0.1, round((v_close_sec - v_sec_in_day)::numeric, 1));
  ELSIF v_sec_in_day < v_open_sec THEN
    v_sec_to_open  := GREATEST(0.1, round((v_open_sec - v_sec_in_day)::numeric, 1));
    v_sec_to_close := 0;
  ELSE
    v_sec_to_open  := GREATEST(0.1, round(((v_day_len_sec - v_sec_in_day) + v_open_sec)::numeric, 1));
    v_sec_to_close := 0;
  END IF;

  IF v_sec_in_day < v_eod_sec THEN
    v_sec_to_eod := round((v_eod_sec - v_sec_in_day)::numeric, 1);
  ELSE
    v_sec_to_eod := round(((v_day_len_sec - v_sec_in_day) + v_eod_sec)::numeric, 1);
  END IF;

  RETURN jsonb_build_object(
    'epoch_utc', v_cfg.epoch_utc,
    'server_now', p_ts,
    'real_seconds_per_game_hour', v_cur_sph,
    'day_start_minute', v_cfg.day_start_minute,
    'night_start_minute', v_cfg.night_start_minute,
    'day_sec_per_hour', v_cfg.day_sec_per_hour,
    'night_sec_per_hour', v_cfg.night_sec_per_hour,
    'day_length_sec', v_day_len_sec,
    'market_open_minute', v_cfg.market_open_minute,
    'market_close_minute', v_cfg.market_close_minute,
    'game_day', v_game_day,
    'minute_of_day', v_min_of_day,
    'hour', v_hour,
    'minute', v_min,
    'time_label', 'Gün #' || v_game_day || ' · ' || lpad(v_hour::text, 2, '0') || ':' || lpad(v_min::text, 2, '0'),
    'is_market_open', v_is_open,
    'seconds_to_open', v_sec_to_open,
    'seconds_to_close', v_sec_to_close,
    'seconds_to_eod', v_sec_to_eod,
    'is_weekend', (((v_game_day - 1) % 7) IN (5, 6))
  );
END;
$$;

CREATE OR REPLACE FUNCTION private.cumulative_game_hours(p_ts timestamptz DEFAULT now())
RETURNS numeric
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cfg public.game_clock_config%ROWTYPE;
  v_pre_day_sec numeric;
  v_day_span_sec numeric;
  v_post_night_sec numeric;
  v_day_len_sec numeric;
  v_elapsed_sec numeric;
  v_full_days numeric;
  v_sec_in_day numeric;
  v_hours_in_day numeric;
BEGIN
  SELECT * INTO v_cfg FROM public.game_clock_config WHERE id = 1;

  v_pre_day_sec    := (v_cfg.day_start_minute::numeric / 60.0) * v_cfg.night_sec_per_hour;
  v_day_span_sec   := ((v_cfg.night_start_minute - v_cfg.day_start_minute)::numeric / 60.0) * v_cfg.day_sec_per_hour;
  v_post_night_sec := ((1440 - v_cfg.night_start_minute)::numeric / 60.0) * v_cfg.night_sec_per_hour;
  v_day_len_sec    := v_pre_day_sec + v_day_span_sec + v_post_night_sec;

  v_elapsed_sec := GREATEST(0.0, extract(epoch FROM (p_ts - v_cfg.epoch_utc)));
  v_full_days   := floor(v_elapsed_sec / v_day_len_sec);
  v_sec_in_day  := v_elapsed_sec - (v_full_days * v_day_len_sec);

  IF v_sec_in_day < v_pre_day_sec THEN
    v_hours_in_day := v_sec_in_day / v_cfg.night_sec_per_hour;
  ELSIF v_sec_in_day < (v_pre_day_sec + v_day_span_sec) THEN
    v_hours_in_day := (v_cfg.day_start_minute::numeric / 60.0)
                    + ((v_sec_in_day - v_pre_day_sec) / v_cfg.day_sec_per_hour);
  ELSE
    v_hours_in_day := (v_cfg.night_start_minute::numeric / 60.0)
                    + ((v_sec_in_day - v_pre_day_sec - v_day_span_sec) / v_cfg.night_sec_per_hour);
  END IF;

  RETURN (v_full_days * 24.0) + v_hours_in_day;
END;
$$;

-- =============================================================================
-- 3. CANLI PİYASA MOTORU (7/24 EMTİA TOPTAN AKIŞI + 09:30–18:00 DÖVİZ SEANSI)
-- =============================================================================

CREATE OR REPLACE FUNCTION private.market_tick()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := now();
  v_cfg public.game_clock_config%ROWTYPE;
  v_clk jsonb;
  v_game_day integer;
  v_min_of_day integer;
  v_time_label text;
  v_is_open boolean;
  v_is_daytime boolean;
  v_has_history boolean;
  v_comm_amp numeric;
  v_fx record;
  v_comm record;
  v_bias jsonb;
  v_sym_bias numeric;
  v_swing numeric;
  v_target numeric(12,4);
  v_next numeric(12,4);
  v_usd_mid numeric(12,4) := 36.0000;
  v_npc_buy numeric(16,2);
  v_npc_sell numeric(16,2);

  v_pick integer;
  v_news_asset public.market_asset_type;
  v_news_sym text;
  v_news_headline text;
  v_news_pct numeric(6,2);
  v_shocked numeric(12,4);
BEGIN
  SELECT * INTO v_cfg FROM public.game_clock_config WHERE id = 1 FOR UPDATE;
  v_clk        := private.compute_game_clock(v_now);
  v_game_day   := (v_clk->>'game_day')::integer;
  v_min_of_day := (v_clk->>'minute_of_day')::integer;
  v_time_label := v_clk->>'time_label';
  v_is_open    := (v_clk->>'is_market_open')::boolean;
  v_is_daytime := (v_min_of_day >= v_cfg.day_start_minute AND v_min_of_day < v_cfg.night_start_minute);
  v_bias       := v_cfg.market_bias;
  v_has_history := EXISTS (SELECT 1 FROM public.market_price_history LIMIT 1);

  SELECT COALESCE(MAX(CASE WHEN currency = 'USD' THEN mid_rate END), 36.0000)
    INTO v_usd_mid
    FROM public.fx_rates;

  -- Yeni oyun gününe geçildiyse günlük açılış fiyatlarını (devre kesici bazını) ve trendi yenile
  IF v_game_day > v_cfg.last_reset_game_day THEN
    UPDATE public.fx_rates SET day_open_rate = mid_rate, updated_at = v_now;
    UPDATE public.market_commodities SET day_open_price = mid_price, updated_at = v_now;

    v_bias := jsonb_build_object(
      'USD',    round(((random() - 0.48) * 0.018)::numeric, 4),
      'EUR',    round(((random() - 0.48) * 0.018)::numeric, 4),
      'coffee', round(((random() - 0.47) * 0.032)::numeric, 4),
      'milk',   round(((random() - 0.48) * 0.028)::numeric, 4),
      'sugar',  round(((random() - 0.50) * 0.030)::numeric, 4),
      'cups',   round(((random() - 0.50) * 0.025)::numeric, 4)
    );

    UPDATE public.game_clock_config
       SET last_reset_game_day = v_game_day,
           news_count_today = 0,
           market_bias = v_bias
     WHERE id = 1;

    v_cfg.news_count_today := 0;
  END IF;

  -- 1) Döviz kurları (USD, EUR) YALNIZCA 09:30–18:00 borsa seansında hareket eder
  IF v_is_open OR NOT v_has_history THEN
    FOR v_fx IN SELECT * FROM public.fx_rates ORDER BY currency FOR UPDATE LOOP
      v_sym_bias := COALESCE((v_bias->>v_fx.currency::text)::numeric, 0);
      v_swing := ((random() - 0.5) * 0.030)
               + v_sym_bias
               + (((v_fx.base_rate - v_fx.mid_rate) / v_fx.base_rate) * 0.10);

      v_next := v_fx.mid_rate * (1.0 + v_swing);
      v_next := LEAST(
        round(v_fx.day_open_rate * 1.30, 4),
        GREATEST(round(v_fx.day_open_rate * 0.70, 4), round(v_next, 4))
      );

      v_npc_buy  := round((900 + random() * 4800)::numeric, 2);
      v_npc_sell := round((900 + random() * 4800)::numeric, 2);

      UPDATE public.fx_rates SET mid_rate = v_next, updated_at = v_now WHERE currency = v_fx.currency;
      PERFORM private.upsert_candle('fx', v_fx.currency::text, v_next, v_npc_buy, v_npc_sell);

      IF v_fx.currency = 'USD' THEN
        v_usd_mid := v_next;
      END IF;
    END LOOP;
  END IF;

  -- 2) Kafe Hammadde Emtiaları (7/24 Tedarik Piyasası — seans içi tam, seans dışı daha sakin oynaklık)
  v_comm_amp := CASE WHEN v_is_open THEN 1.00 WHEN v_is_daytime THEN 0.65 ELSE 0.40 END;

  FOR v_comm IN SELECT * FROM public.market_commodities ORDER BY code FOR UPDATE LOOP
    v_target := CASE
      WHEN v_comm.fx_reference_currency = 'USD' AND v_comm.fx_base_price IS NOT NULL
        THEN round(v_comm.fx_base_price * v_usd_mid, 4)
      ELSE v_comm.base_price
    END;

    v_sym_bias := COALESCE((v_bias->>v_comm.code::text)::numeric, 0) * v_comm_amp;
    v_swing := (((random() - 0.5) * 0.064) * v_comm_amp)
             + v_sym_bias
             + (((v_target - v_comm.mid_price) / v_target) * 0.14);

    IF v_is_open AND ABS(v_swing) < 0.008 THEN
      v_swing := CASE WHEN random() < 0.5 THEN -0.009 - (random() * 0.007) ELSE 0.009 + (random() * 0.007) END;
    END IF;

    v_next := v_comm.mid_price * (1.0 + v_swing);
    v_next := LEAST(
      round(v_comm.day_open_price * 1.30, 4),
      GREATEST(round(v_comm.day_open_price * 0.70, 4), round(v_next, 4))
    );

    v_npc_buy  := round(((260 + random() * 1800) * v_comm_amp)::numeric, 0);
    v_npc_sell := round(((260 + random() * 1800) * v_comm_amp)::numeric, 0);

    UPDATE public.market_commodities
       SET base_price = v_target,
           mid_price = v_next,
           updated_at = v_now
     WHERE code = v_comm.code;

    PERFORM private.upsert_candle('commodity', v_comm.code::text, v_next, v_npc_buy, v_npc_sell);
  END LOOP;

  -- 3) Rastgele Piyasa Haberleri (gündüz saatlerinde; döviz haberleri yalnızca seans açıkken)
  IF v_is_daytime AND v_cfg.news_count_today < 2 AND (v_cfg.news_count_today = 0 OR random() < 0.25) THEN
    IF v_is_open THEN
      v_pick := floor(random() * 12)::integer + 1;
    ELSE
      v_pick := floor(random() * 8)::integer + 1;
    END IF;

    CASE v_pick
      WHEN 1 THEN
        v_news_asset := 'commodity'; v_news_sym := 'coffee';
        v_news_pct := round((6.5 + random() * 4.0)::numeric, 2);
        v_news_headline := 'Brezilya Minas Gerais''te don uyarısı: Çekirdek +' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 2 THEN
        v_news_asset := 'commodity'; v_news_sym := 'coffee';
        v_news_pct := -round((5.0 + random() * 3.5)::numeric, 2);
        v_news_headline := 'Kolombiya''da rekor kahve hasadı: Çekirdek ' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 3 THEN
        v_news_asset := 'commodity'; v_news_sym := 'milk';
        v_news_pct := round((5.5 + random() * 3.8)::numeric, 2);
        v_news_headline := 'Çiğ süt referans fiyatına zam: Süt +' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 4 THEN
        v_news_asset := 'commodity'; v_news_sym := 'milk';
        v_news_pct := -round((4.2 + random() * 3.2)::numeric, 2);
        v_news_headline := 'Trakya mandıralarında arz fazlası: Süt ' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 5 THEN
        v_news_asset := 'commodity'; v_news_sym := 'sugar';
        v_news_pct := round((5.8 + random() * 3.8)::numeric, 2);
        v_news_headline := 'Vanilya ve şurup ithalatında konteyner sıkışıklığı: Şeker/Şurup +' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 6 THEN
        v_news_asset := 'commodity'; v_news_sym := 'sugar';
        v_news_pct := -round((4.5 + random() * 3.2)::numeric, 2);
        v_news_headline := 'Şeker pancarı kotası artırıldı: Şeker/Şurup ' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 7 THEN
        v_news_asset := 'commodity'; v_news_sym := 'cups';
        v_news_pct := round((5.0 + random() * 3.5)::numeric, 2);
        v_news_headline := 'Selüloz ve karton ambalaj maliyetleri arttı: Bardak +' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 8 THEN
        v_news_asset := 'commodity'; v_news_sym := 'cups';
        v_news_pct := -round((4.5 + random() * 2.8)::numeric, 2);
        v_news_headline := 'Yerli geri dönüşüm ambalaj teşviki: Bardak ' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 9 THEN
        v_news_asset := 'fx'; v_news_sym := 'USD';
        v_news_pct := round((2.4 + random() * 2.4)::numeric, 2);
        v_news_headline := 'Küresel dolar endeksi güçlendi: USD/TRY +' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 10 THEN
        v_news_asset := 'fx'; v_news_sym := 'USD';
        v_news_pct := -round((2.0 + random() * 2.2)::numeric, 2);
        v_news_headline := 'Merkez Bankası sıkılaşma adımı: USD/TRY ' || replace(v_news_pct::text, '.', ',') || '%';
      WHEN 11 THEN
        v_news_asset := 'fx'; v_news_sym := 'EUR';
        v_news_pct := round((2.2 + random() * 2.3)::numeric, 2);
        v_news_headline := 'Avrupa Merkez Bankası şahin mesaj verdi: EUR/TRY +' || replace(v_news_pct::text, '.', ',') || '%';
      ELSE
        v_news_asset := 'fx'; v_news_sym := 'EUR';
        v_news_pct := -round((1.9 + random() * 2.1)::numeric, 2);
        v_news_headline := 'Euro Bölgesi sanayi verisi beklenti altı: EUR/TRY ' || replace(v_news_pct::text, '.', ',') || '%';
    END CASE;

    IF v_news_asset = 'commodity' THEN
      SELECT LEAST(
               round(day_open_price * 1.30, 4),
               GREATEST(round(day_open_price * 0.70, 4), round(mid_price * (1.0 + v_news_pct / 100.0), 4))
             )
        INTO v_shocked
        FROM public.market_commodities
       WHERE code = v_news_sym::public.commodity_code;

      UPDATE public.market_commodities
         SET mid_price = v_shocked, updated_at = v_now
       WHERE code = v_news_sym::public.commodity_code;

      PERFORM private.upsert_candle('commodity', v_news_sym, v_shocked, 2200, 1400);
    ELSE
      SELECT LEAST(
               round(day_open_rate * 1.30, 4),
               GREATEST(round(day_open_rate * 0.70, 4), round(mid_rate * (1.0 + v_news_pct / 100.0), 4))
             )
        INTO v_shocked
        FROM public.fx_rates
       WHERE currency = v_news_sym::public.currency_code;

      UPDATE public.fx_rates
         SET mid_rate = v_shocked, updated_at = v_now
       WHERE currency = v_news_sym::public.currency_code;

      PERFORM private.upsert_candle('fx', v_news_sym, v_shocked, 8500, 6000);

      IF v_news_sym = 'USD' THEN
        UPDATE public.market_commodities
           SET base_price = round(COALESCE(fx_base_price, 0.5000) * v_shocked, 4),
               mid_price = LEAST(
                 round(day_open_price * 1.30, 4),
                 GREATEST(round(day_open_price * 0.70, 4), round(mid_price * (1.0 + (v_news_pct * 0.75) / 100.0), 4))
               ),
               updated_at = v_now
         WHERE code = 'coffee';
      END IF;
    END IF;

    INSERT INTO public.market_news (game_day, game_time_label, asset_type, symbol, headline_tr, impact_pct)
    VALUES (v_game_day, v_time_label, v_news_asset, v_news_sym, v_news_headline, v_news_pct);

    UPDATE public.game_clock_config
       SET last_news_game_day = v_game_day,
           news_count_today = news_count_today + 1
     WHERE id = 1;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.pulse_market()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := now();
  v_cfg public.game_clock_config%ROWTYPE;
  v_ticked boolean := false;
  v_fx jsonb;
  v_comm jsonb;
  v_news jsonb;
BEGIN
  SELECT * INTO v_cfg FROM public.game_clock_config WHERE id = 1 FOR UPDATE;

  -- 7/24 emtia tedariki ve gün devri için 3.5 sn throttle ile her saat diliminde çalışır
  IF (v_now - v_cfg.last_market_pulse_at >= interval '3.5 seconds') THEN
    PERFORM private.market_tick();
    UPDATE public.game_clock_config SET last_market_pulse_at = v_now WHERE id = 1;
    v_ticked := true;
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(f) ORDER BY f.currency), '[]'::jsonb)
    INTO v_fx
    FROM public.fx_rates f;

  SELECT COALESCE(jsonb_agg(to_jsonb(c) ORDER BY c.code), '[]'::jsonb)
    INTO v_comm
    FROM public.market_commodities c;

  SELECT COALESCE(jsonb_agg(to_jsonb(n) ORDER BY n.id DESC), '[]'::jsonb)
    INTO v_news
    FROM (
      SELECT id, game_day, game_time_label, asset_type, symbol, headline_tr, impact_pct, created_at
        FROM public.market_news
       ORDER BY id DESC
       LIMIT 10
    ) n;

  RETURN jsonb_build_object(
    'ticked', v_ticked,
    'clock', private.compute_game_clock(now()),
    'fx_rates', v_fx,
    'commodities', v_comm,
    'news', v_news
  );
END;
$$;

-- =============================================================================
-- 4. KAFE HAMMADDELERİ: 7/24 TEDARİK & GÜNLÜK HACMİ SINIRSIZ EMİR RPC'LERİ
-- =============================================================================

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
  v_new_qty integer;
  v_new_avg_cost numeric(12,4);
  v_game_day integer := ((private.compute_game_clock(now()))->>'game_day')::integer;
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  -- Kafe hammaddeleri (coffee, milk, sugar, cups) 7/24 tedarike açıktır ve günlük hacim limiti YOKTUR!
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

  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;
  SELECT * INTO v_inv FROM public.inventories WHERE user_id = v_uid AND commodity = p_commodity FOR UPDATE;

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

  UPDATE public.market_commodities SET mid_price = v_post, updated_at = now() WHERE code = p_commodity;
  PERFORM private.upsert_candle('commodity', p_commodity::text, v_post, p_quantity, 0);

  v_new_qty := v_inv.quantity + p_quantity;
  v_new_avg_cost := round(((v_inv.quantity * v_inv.avg_unit_cost) + v_total) / v_new_qty, 4);

  UPDATE public.inventories
     SET quantity = v_new_qty, avg_unit_cost = v_new_avg_cost, updated_at = now()
   WHERE user_id = v_uid AND commodity = p_commodity;

  v_try_bal := v_try_bal - v_subtotal;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'npc_market', 'commodity_buy',
    -v_subtotal, v_try_bal, p_commodity::text, p_quantity, v_avg,
    NULL, NULL, jsonb_build_object('game_day', v_game_day)
  );

  v_try_bal := v_try_bal - v_fee;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee, v_try_bal, p_commodity::text, p_quantity, v_avg,
    NULL, NULL, jsonb_build_object('game_day', v_game_day)
  );

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';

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
  v_new_qty integer;
  v_game_day integer := ((private.compute_game_clock(now()))->>'game_day')::integer;
  v_tx_id uuid := gen_random_uuid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'AUTH_REQUIRED';
  END IF;
  -- Kafe hammaddeleri 7/24 alım-satıma açıktır ve günlük işlem hacmi sınırı YOKTUR!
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

  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;
  SELECT * INTO v_inv FROM public.inventories WHERE user_id = v_uid AND commodity = p_commodity FOR UPDATE;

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

  UPDATE public.market_commodities SET mid_price = v_post, updated_at = now() WHERE code = p_commodity;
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
    v_subtotal, v_try_bal, p_commodity::text, p_quantity, v_avg,
    NULL, NULL, jsonb_build_object('game_day', v_game_day)
  );

  v_try_bal := v_try_bal - v_fee;
  PERFORM private.record_double_entry(
    v_tx_id, 'TRY', v_uid, 'fees_sink', 'trade_commission',
    -v_fee, v_try_bal, p_commodity::text, p_quantity, v_avg,
    NULL, NULL, jsonb_build_object('game_day', v_game_day)
  );

  UPDATE public.wallets SET balance = v_try_bal, updated_at = now() WHERE user_id = v_uid AND currency = 'TRY';

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'net_try', v_net,
    'fee_try', v_fee,
    'new_mid_price', v_post,
    'new_quantity', v_new_qty
  );
END;
$$;

-- =============================================================================
-- 5. PARÇALI SAAT İLE KAFE GELİR TAHSİLATI & GET_MY_STATE GÜNCELLEMESİ
-- =============================================================================

CREATE OR REPLACE FUNCTION public.collect_cafe_revenue(p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_now timestamptz := now();
  v_clk jsonb;
  v_epoch timestamptz;
  v_game_day integer;
  v_game_hour integer;
  v_is_weekend boolean;

  v_profile public.profiles%ROWTYPE;
  v_branch public.cafe_branches%ROWTYPE;
  v_district public.districts%ROWTYPE;
  v_owner uuid;
  v_try_bal numeric(16,2);

  v_elapsed_real_sec numeric;
  v_game_hours numeric(10,4);
  v_rush_mult numeric(6,3);
  v_day_mult numeric(6,3);
  v_credit_mult numeric(6,4);

  v_baristas integer := 1;
  v_waiters integer := 0;
  v_managers integer := 0;
  v_lv_espresso integer := 0;
  v_lv_decor integer := 0;
  v_lv_grinder integer := 0;
  v_lv_kiosk integer := 0;

  v_staff_speed_mult numeric(8,4);
  v_demand_boost_mult numeric(8,4);
  v_ticket_bonus_mult numeric(8,4);
  v_waste_saving_mult numeric(8,4);
  v_eff_sensitivity numeric(8,4);
  v_hourly_cap numeric(10,2);
  v_total_cap integer;

  v_p_lat numeric(10,2);
  v_p_esp numeric(10,2);
  v_p_syr numeric(10,2);
  v_f_lat numeric(8,4);
  v_f_esp numeric(8,4);
  v_f_syr numeric(8,4);
  v_dem_lat numeric(12,4);
  v_dem_esp numeric(12,4);
  v_dem_syr numeric(12,4);
  v_raw_cups integer;
  v_cap_scale numeric(8,4);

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
  v_total_sold integer;
  v_used_coffee integer;
  v_used_milk integer;
  v_used_sugar integer;
  v_used_cups integer;

  v_gross numeric(16,2);
  v_cogs numeric(16,2);
  v_daily_rent numeric(16,2);
  v_daily_payroll numeric(16,2);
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

  PERFORM private.process_due_bank_loans();

  v_clk        := private.compute_game_clock(v_now);
  v_epoch      := (v_clk->>'epoch_utc')::timestamptz;
  v_game_day   := (v_clk->>'game_day')::integer;
  v_game_hour  := (v_clk->>'hour')::integer;
  v_is_weekend := (v_clk->>'is_weekend')::boolean;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid FOR UPDATE;
  SELECT balance INTO v_try_bal FROM public.wallets WHERE user_id = v_uid AND currency = 'TRY' FOR UPDATE;
  PERFORM 1 FROM public.inventories WHERE user_id = v_uid ORDER BY commodity FOR UPDATE;

  SELECT br.id, br.cafe_id, br.city_code, br.district_code,
         br.menu_prices, br.demand_carry, br.unpaid_opex_try,
         br.last_collected_at, br.created_at, cf.owner_id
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

  v_elapsed_real_sec := extract(epoch FROM (v_now - v_branch.last_collected_at));
  IF v_elapsed_real_sec < 2.2 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'RATE_LIMITED';
  END IF;

  -- Parçalı gündüz (6 sn/saat) ve gece (3 sn/saat) eğrisinin kesin integrali; çevrimdışı tavan: 240 oyun saati (10 gün)
  v_game_hours := LEAST(
    240.0,
    GREATEST(
      0.05,
      round(
        (
          private.cumulative_game_hours(v_now)
          - private.cumulative_game_hours(GREATEST(v_branch.last_collected_at, v_epoch))
        )::numeric,
        4
      )
    )
  );

  SELECT * INTO v_district FROM public.districts WHERE code = v_branch.district_code;

  SELECT COALESCE(MAX(CASE WHEN role = 'barista' THEN count END), 0),
         COALESCE(MAX(CASE WHEN role = 'waiter'  THEN count END), 0),
         COALESCE(MAX(CASE WHEN role = 'manager' THEN count END), 0)
    INTO v_baristas, v_waiters, v_managers
    FROM public.branch_staff
   WHERE branch_id = p_branch_id;

  SELECT COALESCE(MAX(CASE WHEN upgrade_code = 'espresso_machine' THEN level END), 0),
         COALESCE(MAX(CASE WHEN upgrade_code = 'seating_decor'    THEN level END), 0),
         COALESCE(MAX(CASE WHEN upgrade_code = 'smart_grinder'    THEN level END), 0),
         COALESCE(MAX(CASE WHEN upgrade_code = 'pos_kiosk'        THEN level END), 0)
    INTO v_lv_espresso, v_lv_decor, v_lv_grinder, v_lv_kiosk
    FROM public.branch_upgrades
   WHERE branch_id = p_branch_id;

  v_rush_mult := CASE WHEN v_game_hours <= 8.0 THEN private.hourly_rush_multiplier(v_game_hour) ELSE 1.00 END;
  IF v_rush_mult >= 1.30 AND v_lv_kiosk > 0 THEN
    v_rush_mult := v_rush_mult * (1.0 + 0.16 * v_lv_kiosk);
  END IF;

  v_day_mult := CASE WHEN v_is_weekend THEN v_district.weekend_multiplier ELSE v_district.weekday_multiplier END;
  v_credit_mult := 0.90 + 0.20 * (v_profile.credit_score::numeric / 1000.0);

  v_staff_speed_mult := (CASE WHEN v_baristas = 0 THEN 0.75 ELSE 1.00 + (v_baristas - 1) * 0.18 END)
                      * (1.0 + v_managers * 0.20)
                      * (1.0 + v_lv_espresso * 0.15);

  v_demand_boost_mult := (1.0 + v_waiters * 0.12)
                       * (1.0 + v_lv_decor * 0.14)
                       * (1.0 + v_lv_grinder * 0.05)
                       * v_staff_speed_mult;

  v_ticket_bonus_mult := 1.0 + (v_waiters * 0.04);
  v_waste_saving_mult := GREATEST(0.65, 1.0 - (v_managers * 0.10) - (v_lv_grinder * 0.06));
  v_eff_sensitivity   := GREATEST(0.35, v_district.price_sensitivity * (1.0 - v_lv_decor * 0.10));

  v_hourly_cap := (6.0 + (v_baristas * 5.5) + (v_lv_espresso * 4.5)) * (1.0 + v_managers * 0.20);
  v_total_cap  := GREATEST(1, floor(v_hourly_cap * v_game_hours)::integer);

  v_p_lat := (v_branch.menu_prices->>'latte')::numeric;
  v_p_esp := (v_branch.menu_prices->>'espresso')::numeric;
  v_p_syr := (v_branch.menu_prices->>'syrup_latte')::numeric;

  v_f_lat := LEAST(1.65, GREATEST(0.10, 1.0 + (1.0 - (v_p_lat / 135.00)) * v_eff_sensitivity));
  v_f_esp := LEAST(1.65, GREATEST(0.10, 1.0 + (1.0 - (v_p_esp / 95.00))  * v_eff_sensitivity));
  v_f_syr := LEAST(1.65, GREATEST(0.10, 1.0 + (1.0 - (v_p_syr / 160.00)) * v_eff_sensitivity));

  v_dem_lat := v_district.base_hourly_customers * 0.50 * v_f_lat * v_credit_mult * v_day_mult * v_rush_mult * v_demand_boost_mult * v_game_hours
             + COALESCE((v_branch.demand_carry->>'latte')::numeric, 0);
  v_dem_esp := v_district.base_hourly_customers * 0.30 * v_f_esp * v_credit_mult * v_day_mult * v_rush_mult * v_demand_boost_mult * v_game_hours
             + COALESCE((v_branch.demand_carry->>'espresso')::numeric, 0);
  v_dem_syr := v_district.base_hourly_customers * 0.20 * v_f_syr * v_credit_mult * v_day_mult * v_rush_mult * v_demand_boost_mult * v_game_hours
             + COALESCE((v_branch.demand_carry->>'syrup_latte')::numeric, 0);

  v_raw_cups := floor(v_dem_lat)::integer + floor(v_dem_esp)::integer + floor(v_dem_syr)::integer;
  IF v_raw_cups > v_total_cap AND v_raw_cups > 0 THEN
    v_cap_scale := v_total_cap::numeric / v_raw_cups::numeric;
    v_dem_lat := v_dem_lat * v_cap_scale;
    v_dem_esp := v_dem_esp * v_cap_scale;
    v_dem_syr := v_dem_syr * v_cap_scale;
  END IF;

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

  v_total_sold  := v_sold_lat + v_sold_esp + v_sold_syr;
  v_used_coffee := v_total_sold;
  v_used_milk   := v_sold_lat + v_sold_syr;
  v_used_sugar  := v_sold_syr;
  v_used_cups   := v_total_sold;

  UPDATE public.inventories SET quantity = v_q_coffee, updated_at = v_now WHERE user_id = v_uid AND commodity = 'coffee';
  UPDATE public.inventories SET quantity = v_q_milk,   updated_at = v_now WHERE user_id = v_uid AND commodity = 'milk';
  UPDATE public.inventories SET quantity = v_q_sugar,  updated_at = v_now WHERE user_id = v_uid AND commodity = 'sugar';
  UPDATE public.inventories SET quantity = v_q_cups,   updated_at = v_now WHERE user_id = v_uid AND commodity = 'cups';

  v_gross := round(((v_sold_lat * v_p_lat) + (v_sold_esp * v_p_esp) + (v_sold_syr * v_p_syr)) * v_ticket_bonus_mult, 2);
  v_cogs  := round(((v_used_coffee * v_c_coffee) + (v_used_milk * v_c_milk) + (v_used_sugar * v_c_sugar) + (v_used_cups * v_c_cups)) * v_waste_saving_mult, 2);

  IF v_gross > 0 THEN
    v_try_bal := v_try_bal + v_gross;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'cafe_customers', 'cafe_revenue',
      v_gross, v_try_bal, NULL, v_total_sold, NULL, 'cafe_branches', p_branch_id::text,
      jsonb_build_object(
        'game_day', v_game_day,
        'game_hours', v_game_hours,
        'cogs_try', v_cogs,
        'cups_sold', v_total_sold,
        'rush_mult', v_rush_mult,
        'sold', jsonb_build_object('latte', v_sold_lat, 'espresso', v_sold_esp, 'syrup_latte', v_sold_syr)
      )
    );
  END IF;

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
          jsonb_build_object('source', 'garnishment_50pct', 'game_day', v_game_day)
        );
      END IF;

      IF v_pay_prin > 0 THEN
        v_try_bal := v_try_bal - v_pay_prin;
        PERFORM private.record_double_entry(
          v_tx_id, 'TRY', v_uid, v_lender_acct, 'loan_principal_repayment',
          -v_pay_prin, v_try_bal, NULL, NULL, NULL, 'bank_loans', v_loan.id::text,
          jsonb_build_object('source', 'garnishment_50pct', 'game_day', v_game_day)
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

    IF v_garnished_total < v_max_garnish AND v_branch.unpaid_opex_try > 0 THEN
      v_pay := LEAST(v_max_garnish - v_garnished_total, v_branch.unpaid_opex_try);
      v_try_bal := v_try_bal - v_pay;
      PERFORM private.record_double_entry(
        v_tx_id, 'TRY', v_uid, 'operating_costs', 'opex_arrears_settlement',
        -v_pay, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text,
        jsonb_build_object('game_day', v_game_day)
      );
      v_branch.unpaid_opex_try := v_branch.unpaid_opex_try - v_pay;
      v_garnished_total := v_garnished_total + v_pay;
    END IF;
  END IF;

  v_daily_rent    := round(v_district.monthly_rent / 30.0, 2);
  v_daily_payroll := (v_baristas * 1200.00) + (v_waiters * 950.00) + (v_managers * 2400.00);

  v_rent_due  := round((v_daily_rent / 24.0) * v_game_hours, 2);
  v_staff_due := round((v_daily_payroll / 24.0) * v_game_hours, 2);

  v_protected_cash := CASE WHEN v_garnished_total > 0 THEN (v_gross - v_garnished_total) ELSE 0 END;
  v_avail_for_opex := GREATEST(0, v_try_bal - v_protected_cash);

  v_paid_rent := LEAST(v_rent_due, v_avail_for_opex);
  IF v_paid_rent > 0 THEN
    v_try_bal := v_try_bal - v_paid_rent;
    v_avail_for_opex := v_avail_for_opex - v_paid_rent;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'operating_costs', 'rent_cost',
      -v_paid_rent, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text,
      jsonb_build_object('game_day', v_game_day, 'game_hours', v_game_hours)
    );
  END IF;

  v_paid_staff := LEAST(v_staff_due, v_avail_for_opex);
  IF v_paid_staff > 0 THEN
    v_try_bal := v_try_bal - v_paid_staff;
    PERFORM private.record_double_entry(
      v_tx_id, 'TRY', v_uid, 'operating_costs', 'staff_cost',
      -v_paid_staff, v_try_bal, NULL, NULL, NULL, 'cafe_branches', p_branch_id::text,
      jsonb_build_object('game_day', v_game_day, 'game_hours', v_game_hours)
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

  UPDATE public.wallets SET balance = v_try_bal, updated_at = v_now WHERE user_id = v_uid AND currency = 'TRY';
  UPDATE public.profiles SET lifetime_revenue = lifetime_revenue + v_gross, updated_at = v_now WHERE id = v_uid;

  RETURN jsonb_build_object(
    'tx_id', v_tx_id,
    'game_day', v_game_day,
    'game_hours_collected', v_game_hours,
    'cups_sold', v_total_sold,
    'sold_breakdown', jsonb_build_object('latte', v_sold_lat, 'espresso', v_sold_esp, 'syrup_latte', v_sold_syr),
    'used_stock', jsonb_build_object('coffee', v_used_coffee, 'milk', v_used_milk, 'sugar', v_used_sugar, 'cups', v_used_cups),
    'rush_multiplier', v_rush_mult,
    'hourly_capacity', round(v_hourly_cap, 1),
    'gross_revenue_try', v_gross,
    'cogs_try', v_cogs,
    'garnished_try', v_garnished_total,
    'rent_paid_try', v_paid_rent,
    'staff_paid_try', v_paid_staff,
    'spendable_try_balance', v_try_bal
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_my_state()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_clk jsonb := private.compute_game_clock(now());
  v_cur_day integer := (v_clk->>'game_day')::integer;
  v_prev_day integer := GREATEST(1, v_cur_day - 1);
  v_epoch timestamptz := (v_clk->>'epoch_utc')::timestamptz;
  v_day_len numeric := COALESCE((v_clk->>'day_length_sec')::numeric, 114.0);

  v_profile public.profiles%ROWTYPE;
  v_cafe jsonb;
  v_branches jsonb;
  v_primary_branch_id uuid;
  v_staff jsonb;
  v_upgrades jsonb;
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
  v_pnl_today jsonb;
  v_pnl_prev jsonb;
  v_today_headline text;
  v_prev_headline text;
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

  SELECT br.id
    INTO v_primary_branch_id
    FROM public.cafe_branches br
    JOIN public.cafes cf ON cf.id = br.cafe_id
   WHERE cf.owner_id = v_uid
   ORDER BY br.created_at
   LIMIT 1;

  IF v_primary_branch_id IS NOT NULL THEN
    SELECT jsonb_build_object(
             'barista', COALESCE(MAX(CASE WHEN role = 'barista' THEN count END), 1),
             'waiter',  COALESCE(MAX(CASE WHEN role = 'waiter'  THEN count END), 0),
             'manager', COALESCE(MAX(CASE WHEN role = 'manager' THEN count END), 0)
           )
      INTO v_staff
      FROM public.branch_staff
     WHERE branch_id = v_primary_branch_id;

    SELECT jsonb_build_object(
             'espresso_machine', COALESCE(MAX(CASE WHEN upgrade_code = 'espresso_machine' THEN level END), 0),
             'seating_decor',    COALESCE(MAX(CASE WHEN upgrade_code = 'seating_decor'    THEN level END), 0),
             'smart_grinder',    COALESCE(MAX(CASE WHEN upgrade_code = 'smart_grinder'    THEN level END), 0),
             'pos_kiosk',        COALESCE(MAX(CASE WHEN upgrade_code = 'pos_kiosk'        THEN level END), 0)
           )
      INTO v_upgrades
      FROM public.branch_upgrades
     WHERE branch_id = v_primary_branch_id;
  ELSE
    v_staff    := jsonb_build_object('barista', 1, 'waiter', 0, 'manager', 0);
    v_upgrades := jsonb_build_object('espresso_machine', 0, 'seating_decor', 0, 'smart_grinder', 0, 'pos_kiosk', 0);
  END IF;

  SELECT COALESCE(
           jsonb_object_agg(
             i.commodity::text,
             jsonb_build_object('commodity', i.commodity, 'quantity', i.quantity, 'avg_unit_cost', i.avg_unit_cost)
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
  v_net_status := round(v_try_bal + (v_usd_bal * v_usd_rate) + (v_eur_bal * v_eur_rate) - v_total_debt, 2);

  SELECT headline_tr INTO v_today_headline
    FROM public.market_news
   WHERE game_day = v_cur_day
   ORDER BY id DESC
   LIMIT 1;

  SELECT headline_tr INTO v_prev_headline
    FROM public.market_news
   WHERE game_day = v_prev_day
   ORDER BY id DESC
   LIMIT 1;

  SELECT jsonb_build_object(
           'game_day', v_cur_day,
           'gross_revenue_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN amount ELSE 0 END), 0),
           'cogs_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN COALESCE((metadata->>'cogs_try')::numeric, 0) ELSE 0 END), 0),
           'cups_sold', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN COALESCE((metadata->>'cups_sold')::integer, 0) ELSE 0 END), 0),
           'rent_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'rent_cost' THEN ABS(amount) ELSE 0 END), 0),
           'staff_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'staff_cost' THEN ABS(amount) ELSE 0 END), 0),
           'loan_interest_try', COALESCE(SUM(CASE WHEN entry_type = 'loan_interest' THEN ABS(amount) ELSE 0 END), 0),
           'commission_try', COALESCE(SUM(CASE WHEN entry_type = 'trade_commission' THEN ABS(amount) ELSE 0 END), 0),
           'event_headline', COALESCE(v_today_headline, 'Sakin piyasa akışı — arz ve talep dengede.')
         )
    INTO v_pnl_today
    FROM public.ledger_entries
   WHERE user_id = v_uid
     AND account_kind = 'user'
     AND currency = 'TRY'
     AND created_at >= now() - interval '24 hours'
     AND COALESCE(
           (metadata->>'game_day')::integer,
           floor(GREATEST(0, extract(epoch FROM (created_at - v_epoch))) / v_day_len)::integer + 1
         ) = v_cur_day;

  SELECT jsonb_build_object(
           'game_day', v_prev_day,
           'gross_revenue_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN amount ELSE 0 END), 0),
           'cogs_try', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN COALESCE((metadata->>'cogs_try')::numeric, 0) ELSE 0 END), 0),
           'cups_sold', COALESCE(SUM(CASE WHEN entry_type = 'cafe_revenue' THEN COALESCE((metadata->>'cups_sold')::integer, 0) ELSE 0 END), 0),
           'rent_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'rent_cost' THEN ABS(amount) ELSE 0 END), 0),
           'staff_cost_try', COALESCE(SUM(CASE WHEN entry_type = 'staff_cost' THEN ABS(amount) ELSE 0 END), 0),
           'loan_interest_try', COALESCE(SUM(CASE WHEN entry_type = 'loan_interest' THEN ABS(amount) ELSE 0 END), 0),
           'commission_try', COALESCE(SUM(CASE WHEN entry_type = 'trade_commission' THEN ABS(amount) ELSE 0 END), 0),
           'event_headline', COALESCE(v_prev_headline, 'Sakin piyasa günü — arz ve talep dengede tamamlandı.')
         )
    INTO v_pnl_prev
    FROM public.ledger_entries
   WHERE user_id = v_uid
     AND account_kind = 'user'
     AND currency = 'TRY'
     AND created_at >= now() - interval '24 hours'
     AND COALESCE(
           (metadata->>'game_day')::integer,
           floor(GREATEST(0, extract(epoch FROM (created_at - v_epoch))) / v_day_len)::integer + 1
         ) = v_prev_day;

  RETURN jsonb_build_object(
    'clock', v_clk,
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
    'staff', v_staff,
    'upgrades', v_upgrades,
    'wallets', v_wallets,
    'inventories', v_inventories,
    'loans', v_loans,
    'total_debt_try', v_total_debt,
    'net_status_try', v_net_status,
    'pnl_24h', v_pnl_today,
    'pnl_today', v_pnl_today,
    'pnl_prev_day', v_pnl_prev
  );
END;
$$;

-- =============================================================================
-- 6. YETKİLER & GÜVENLİK SIKILAŞTIRMASI
-- =============================================================================

GRANT SELECT (
  id,
  epoch_utc,
  real_seconds_per_game_hour,
  day_start_minute,
  night_start_minute,
  day_sec_per_hour,
  night_sec_per_hour,
  market_open_minute,
  market_close_minute,
  last_reset_game_day
) ON public.game_clock_config TO anon, authenticated;

REVOKE EXECUTE ON FUNCTION private.minute_to_day_sec(numeric, integer, integer, numeric, numeric)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION private.compute_game_clock(timestamptz)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION private.cumulative_game_hours(timestamptz)
  FROM PUBLIC, anon, authenticated;

SELECT private.market_tick();
