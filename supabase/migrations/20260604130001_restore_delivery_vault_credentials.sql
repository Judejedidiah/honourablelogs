-- ============================================================
-- FIX: Restore credential columns dropped from delivery_vault
--      + fix code to not rely on UNIQUE constraint
--
-- The comprehensive_fix.sql redefined delivery_vault without
-- credential columns that existed in the original schema:
--   seller_id, asset_name, asset_type, asset_url, storage_path,
--   is_delivered, delivered_at
--
-- Also: .upsert({onConflict:'listing_id'}) at script.js:439
-- fails because no UNIQUE constraint exists. Instead of adding
-- one (which requires risky deduplication), the JS code is
-- changed to use explicit select-then-update-or-insert.
-- ============================================================

-- 1. Restore credential columns dropped from delivery_vault
ALTER TABLE public.delivery_vault
  ADD COLUMN IF NOT EXISTS seller_id      UUID REFERENCES public.profiles(id),
  ADD COLUMN IF NOT EXISTS asset_name     TEXT,
  ADD COLUMN IF NOT EXISTS asset_type     TEXT,
  ADD COLUMN IF NOT EXISTS asset_url      TEXT,
  ADD COLUMN IF NOT EXISTS storage_path   TEXT,
  ADD COLUMN IF NOT EXISTS is_delivered   BOOLEAN DEFAULT false,
  ADD COLUMN IF NOT EXISTS delivered_at   TIMESTAMPTZ;

-- 2. Restore seller_id index if missing (was in migrate-002)
CREATE INDEX IF NOT EXISTS idx_delivery_vault_seller
  ON public.delivery_vault (seller_id);

CREATE INDEX IF NOT EXISTS idx_delivery_vault_delivered
  ON public.delivery_vault (is_delivered);

-- 3. Refresh PostgREST schema cache
NOTIFY pgrst, 'reload schema';
