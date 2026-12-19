-- =============================================================================
-- 002_fix_ledger_trigger_security_definer.sql
-- Deferred constraint trigger COMMIT anında çağıran (authenticated) rolüyle
-- çalıştığından RLS yüzünden system ledger satırlarını göremiyordu.
-- private.assert_tx_zero_sum() SECURITY DEFINER yapılarak çift kayıt
-- sıfır-toplam kontrolü tüm satırlar üzerinde doğru çalışır.
-- =============================================================================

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

REVOKE EXECUTE ON FUNCTION private.assert_tx_zero_sum() FROM PUBLIC, anon, authenticated;
