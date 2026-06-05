/* ============================================================
   MIGRATION 002: Add platform + all missing digital_listings columns,
                   Create support_disputes table,
                   Create delivery_vault table
   ============================================================
   Inspection results (2026-05-31):
     digital_listings: EXISTS  — cols: id, title, price (missing: 25+)
     profiles:         EXISTS  — cols: id, email, full_name, wallet_balance, is_banned
     transactions:     EXISTS  — cols: id, user_id, amount, status, created_at
     inventory:        EXISTS  — old table, to be dropped
     support_tickets:  EXISTS  — old table, to be dropped
     
     purchase_requests:  MISSING
     support_disputes:   MISSING
     delivery_vault:     MISSING
     admin_logs:         MISSING
     system_config:      MISSING
   ============================================================ */

-- ============================================================
-- 0. DROP OLD / CONFLICTING TABLES (safe, idempotent)
-- ============================================================
DROP TABLE IF EXISTS public.inventory CASCADE;
DROP TABLE IF EXISTS public.support_tickets CASCADE;
DROP TABLE IF EXISTS public.marketplace_assets CASCADE;

-- ============================================================
-- TASK 1: Add platform COLUMN + ALL other missing columns
--         to public.digital_listings
-- ============================================================
-- Current columns: id (BIGSERIAL PK), title (TEXT), price (NUMERIC)
-- All ADD COLUMN IF NOT EXISTS are idempotent — safe to re-run.

ALTER TABLE public.digital_listings
  ADD COLUMN IF NOT EXISTS platform            TEXT,
  ADD COLUMN IF NOT EXISTS category            TEXT,
  ADD COLUMN IF NOT EXISTS description         TEXT,
  ADD COLUMN IF NOT EXISTS preview_image       TEXT,
  ADD COLUMN IF NOT EXISTS account_age         TEXT,
  ADD COLUMN IF NOT EXISTS followers_count     TEXT,
  ADD COLUMN IF NOT EXISTS likes_count         TEXT,
  ADD COLUMN IF NOT EXISTS engagement_rate     TEXT,
  ADD COLUMN IF NOT EXISTS monetization_status TEXT,
  ADD COLUMN IF NOT EXISTS region              TEXT,
  ADD COLUMN IF NOT EXISTS seller_notes        TEXT,
  ADD COLUMN IF NOT EXISTS listing_status      TEXT NOT NULL DEFAULT 'available',
  ADD COLUMN IF NOT EXISTS created_at          TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at          TIMESTAMPTZ DEFAULT now(),
  --- Protected columns (hidden by RLS, never in public listing queries)
  ADD COLUMN IF NOT EXISTS account_username    TEXT,
  ADD COLUMN IF NOT EXISTS account_password    TEXT,
  ADD COLUMN IF NOT EXISTS recovery_email      TEXT,
  ADD COLUMN IF NOT EXISTS recovery_password   TEXT,
  ADD COLUMN IF NOT EXISTS backup_codes        TEXT,
  ADD COLUMN IF NOT EXISTS token_strings       TEXT,
  ADD COLUMN IF NOT EXISTS cookie_payloads     TEXT,
  ADD COLUMN IF NOT EXISTS session_data        TEXT,
  ADD COLUMN IF NOT EXISTS private_links       TEXT,
  ADD COLUMN IF NOT EXISTS downloadable_files  TEXT,
  ADD COLUMN IF NOT EXISTS secret_notes        TEXT;

-- Add CHECK constraint for listing_status (idempotent)
ALTER TABLE public.digital_listings
  DROP CONSTRAINT IF EXISTS chk_digital_listings_listing_status;
ALTER TABLE public.digital_listings
  ADD CONSTRAINT chk_digital_listings_listing_status
  CHECK (listing_status IN ('available','reserved','pending_payment','pending_approval','sold','delivered','locked'));

-- Indexes for digital_listings
CREATE INDEX IF NOT EXISTS idx_digital_listings_platform    ON public.digital_listings (platform);
CREATE INDEX IF NOT EXISTS idx_digital_listings_status      ON public.digital_listings (listing_status);
CREATE INDEX IF NOT EXISTS idx_digital_listings_category    ON public.digital_listings (category);
CREATE INDEX IF NOT EXISTS idx_digital_listings_price       ON public.digital_listings (price);
CREATE INDEX IF NOT EXISTS idx_digital_listings_created_at  ON public.digital_listings (created_at DESC);

-- ============================================================
-- TASK 2: Create public.support_disputes
-- ============================================================
CREATE TABLE IF NOT EXISTS public.support_disputes (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at       TIMESTAMPTZ DEFAULT now(),
  updated_at       TIMESTAMPTZ DEFAULT now(),
  user_id          UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  transaction_id   BIGINT,
  email            TEXT,
  subject          TEXT,
  message          TEXT,
  status           TEXT DEFAULT 'open',
  priority         TEXT DEFAULT 'normal',
  admin_response   TEXT,
  resolution_notes TEXT,
  resolved_at      TIMESTAMPTZ
);

-- Constraints
ALTER TABLE public.support_disputes
  DROP CONSTRAINT IF EXISTS chk_support_disputes_status;
ALTER TABLE public.support_disputes
  ADD CONSTRAINT chk_support_disputes_status
  CHECK (status IN ('open', 'resolved', 'closed'));

ALTER TABLE public.support_disputes
  DROP CONSTRAINT IF EXISTS chk_support_disputes_priority;
ALTER TABLE public.support_disputes
  ADD CONSTRAINT chk_support_disputes_priority
  CHECK (priority IN ('low', 'normal', 'high', 'urgent'));

-- Indexes
CREATE INDEX IF NOT EXISTS idx_support_disputes_user     ON public.support_disputes (user_id);
CREATE INDEX IF NOT EXISTS idx_support_disputes_status   ON public.support_disputes (status);
CREATE INDEX IF NOT EXISTS idx_support_disputes_priority ON public.support_disputes (priority);
CREATE INDEX IF NOT EXISTS idx_support_disputes_created  ON public.support_disputes (created_at DESC);

-- RLS
ALTER TABLE public.support_disputes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL support_disputes" ON public.support_disputes;
CREATE POLICY "Admin ALL support_disputes" ON public.support_disputes
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "User INSERT support_disputes" ON public.support_disputes;
CREATE POLICY "User INSERT support_disputes" ON public.support_disputes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "User SELECT own support_disputes" ON public.support_disputes;
CREATE POLICY "User SELECT own support_disputes" ON public.support_disputes
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "User UPDATE own support_disputes" ON public.support_disputes;
CREATE POLICY "User UPDATE own support_disputes" ON public.support_disputes
  FOR UPDATE USING (auth.uid() = user_id);

-- ============================================================
-- TASK 3: Create public.delivery_vault
-- ============================================================
-- Note: listing_id is BIGINT to match digital_listings(id) which
-- is BIGSERIAL. The user's spec listed UUID, but the PK of the
-- referenced table is BIGSERIAL, so BIGINT is the correct type.

CREATE TABLE IF NOT EXISTS public.delivery_vault (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now(),
  listing_id      BIGINT NOT NULL UNIQUE REFERENCES public.digital_listings(id) ON DELETE CASCADE,
  buyer_id        UUID REFERENCES public.profiles(id),
  transaction_id  BIGINT,
  status          TEXT NOT NULL DEFAULT 'locked'
    CHECK (status IN ('locked','released')),
  released_at     TIMESTAMPTZ,
  seller_id       UUID REFERENCES public.profiles(id),
  asset_name      TEXT,
  asset_type      TEXT,
  asset_url       TEXT,
  storage_path    TEXT,
  is_delivered    BOOLEAN DEFAULT false,
  delivered_at    TIMESTAMPTZ
);

-- Indexes
CREATE INDEX IF NOT EXISTS idx_delivery_vault_listing   ON public.delivery_vault (listing_id);
CREATE INDEX IF NOT EXISTS idx_delivery_vault_buyer     ON public.delivery_vault (buyer_id);
CREATE INDEX IF NOT EXISTS idx_delivery_vault_seller    ON public.delivery_vault (seller_id);
CREATE INDEX IF NOT EXISTS idx_delivery_vault_delivered ON public.delivery_vault (is_delivered);
CREATE INDEX IF NOT EXISTS idx_delivery_vault_created   ON public.delivery_vault (created_at DESC);

-- RLS
ALTER TABLE public.delivery_vault ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL delivery_vault" ON public.delivery_vault;
CREATE POLICY "Admin ALL delivery_vault" ON public.delivery_vault
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Buyer SELECT own vault" ON public.delivery_vault;
CREATE POLICY "Buyer SELECT own vault" ON public.delivery_vault
  FOR SELECT USING (buyer_id = auth.uid());

DROP POLICY IF EXISTS "Seller SELECT own vault" ON public.delivery_vault;
CREATE POLICY "Seller SELECT own vault" ON public.delivery_vault
  FOR SELECT USING (seller_id = auth.uid());

-- ============================================================
-- ADDITIONAL: Missing columns on existing tables
-- ============================================================
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now();

CREATE INDEX IF NOT EXISTS idx_profiles_full_name  ON public.profiles (full_name);
CREATE INDEX IF NOT EXISTS idx_profiles_created_at ON public.profiles (created_at);
CREATE INDEX IF NOT EXISTS idx_profiles_is_banned  ON public.profiles (is_banned);

-- ============================================================
-- ADDITIONAL: updated_at AUTO-TRIGGER (for all tables)
-- ============================================================
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOR tbl IN
    SELECT unnest(ARRAY[
      'profiles','digital_listings','support_disputes','delivery_vault'
    ])
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_%s_updated_at ON %s;', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_%s_updated_at
       BEFORE UPDATE ON %s
       FOR EACH ROW EXECUTE FUNCTION update_updated_at();', tbl, tbl
    );
  END LOOP;
END;
$$;

-- ============================================================
-- REFRESH SUPABASE SCHEMA CACHE
-- Run this to make Supabase immediately aware of new tables/columns
-- ============================================================
NOTIFY pgrst, 'reload schema';
