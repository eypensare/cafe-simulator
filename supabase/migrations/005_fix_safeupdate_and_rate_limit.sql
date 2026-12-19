-- =============================================================================
-- Migration 005: Fix pg_safeupdate (21000) in private.market_tick & daily_reset
-- =============================================================================
-- Supabase enforces pg_safeupdate (UPDATE/DELETE requires a WHERE clause).
-- Both private.market_tick() and private.daily_reset() updated all rows of
-- public.fx_rates and public.market_commodities without a WHERE clause on day
-- rollover, causing 21000 errors on every pulse_market() call.

CREATE OR REPLACE FUNCTION private.daily_reset()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.fx_rates SET day_open_rate = mid_rate, updated_at = now() WHERE true;
  UPDATE public.market_commodities SET day_open_price = mid_price, updated_at = now() WHERE true;
END;
$$;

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
    UPDATE public.fx_rates SET day_open_rate = mid_rate, updated_at = v_now WHERE true;
    UPDATE public.market_commodities SET day_open_price = mid_price, updated_at = v_now WHERE true;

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

REVOKE ALL ON FUNCTION private.daily_reset() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.market_tick() FROM PUBLIC;
