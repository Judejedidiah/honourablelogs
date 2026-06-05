-- ============================================================
-- COMPREHENSIVE SCHEMA ALIGNMENT MIGRATION
-- Fixes all identified schema mismatches across the project
-- ============================================================
--
-- Fixes applied:
--   1. approved_at column on transactions (was conditional-only)
--   2. UNIQUE constraint on delivery_vault.listing_id (was missing)
--   3. updated_at column on purchases (missing — crashes UPDATE triggers)
--   4. Index on transactions.user_id (missing — slow user queries)
--   5. Index on purchases.purchased_at (missing — slow sort in locker)
--   6. support_disputes.subject DROP NOT NULL (app.js omits subject)
--   7. email column on transactions (missing in marketplace schema path)
--   8. Schema cache refresh
-- ============================================================

-- ============================================================
-- 1. TRANSACTIONS: Add approved_at column (idempotent)
-- ============================================================
ALTER TABLE IF EXISTS public.transactions
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_transactions_approved_at
  ON public.transactions (approved_at DESC);

-- ============================================================
-- 2. TRANSACTIONS: Add index on user_id
--    Queried by: dashboard.html, purchaselogs.html via .eq('user_id', ...)
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_transactions_user_id
  ON public.transactions (user_id);

-- ============================================================
-- 3. TRANSACTIONS: Add email column if running marketplace schema
--    (setup.sql defines it; marketplace-schema.sql omits it)
-- ============================================================
ALTER TABLE IF EXISTS public.transactions
  ADD COLUMN IF NOT EXISTS email TEXT NOT NULL DEFAULT '';

-- ============================================================
-- 4. DELIVERY_VAULT: Add UNIQUE constraint on listing_id
--    Required by: script.js .upsert({...}, {onConflict: 'listing_id'})
--    First deduplicate: keep newest row per listing_id
-- ============================================================
DELETE FROM public.delivery_vault dv
  USING (
    SELECT listing_id, MAX(created_at) AS max_ts
    FROM public.delivery_vault
    GROUP BY listing_id
    HAVING COUNT(*) > 1
  ) dup
  WHERE dv.listing_id = dup.listing_id
    AND dv.created_at < dup.max_ts;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'idx_delivery_vault_listing_unique'
      AND connamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'public')
  ) THEN
    ALTER TABLE public.delivery_vault
      ADD CONSTRAINT idx_delivery_vault_listing_unique
      UNIQUE (listing_id);
  END IF;
END $$;

-- ============================================================
-- 5. PURCHASES: Add updated_at column (CRASH BUG)
--    The trg_purchases_updated_at trigger tries SET NEW.updated_at
--    but the column doesn't exist → any UPDATE crashes
-- ============================================================
ALTER TABLE IF EXISTS public.purchases
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now();

-- ============================================================
-- 6. PURCHASES: Add index on purchased_at
--    Queried by: locker.html .order('purchased_at', {ascending: false})
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_purchases_purchased_at
  ON public.purchases (purchased_at DESC);

-- ============================================================
-- 7. SUPPORT_DISPUTES: Make subject nullable
--    app.js submitTicket() inserts user_id + email + message
--    but does NOT set subject. migrate-002.sql defined it NOT NULL.
-- ============================================================
ALTER TABLE IF EXISTS public.support_disputes
  ALTER COLUMN subject DROP NOT NULL;

-- ============================================================
-- 8. Refresh PostgREST schema cache
-- ============================================================
NOTIFY pgrst, 'reload schema';
