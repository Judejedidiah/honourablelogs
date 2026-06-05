-- ============================================================
-- COMPREHENSIVE FIX MIGRATION
-- Fixes all schema issues, adds missing tables/columns,
-- standardizes RLS policies, adds missing triggers
-- ============================================================

-- ============================================================
-- 0. DROP OLD TABLES (safe, idempotent)
-- ============================================================
DROP TABLE IF EXISTS public.inventory CASCADE;
DROP TABLE IF EXISTS public.support_tickets CASCADE;
DROP TABLE IF EXISTS public.marketplace_assets CASCADE;

-- ============================================================
-- 1. ENSURE PROFILES TABLE HAS ALL COLUMNS
-- ============================================================
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS email TEXT,
  ADD COLUMN IF NOT EXISTS full_name TEXT,
  ADD COLUMN IF NOT EXISTS wallet_balance NUMERIC DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_banned BOOLEAN DEFAULT false;

-- Ensure RLS is enabled
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Replace overly permissive policies
DROP POLICY IF EXISTS "anon all profiles" ON public.profiles;
DROP POLICY IF EXISTS "Public SELECT profiles" ON public.profiles;

CREATE POLICY "Public SELECT profiles" ON public.profiles
  FOR SELECT USING (true);

CREATE POLICY "User UPDATE own profile" ON public.profiles
  FOR UPDATE USING (auth.uid() = id);

-- ============================================================
-- 2. ENSURE DIGITAL_LISTINGS HAS ALL COLUMNS
-- ============================================================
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
  -- Admin form fields that were missing
  ADD COLUMN IF NOT EXISTS linked_email_status TEXT,
  ADD COLUMN IF NOT EXISTS recovery_status     TEXT,
  ADD COLUMN IF NOT EXISTS can_create_pages    TEXT,
  -- Protected columns (hidden by RLS)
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

-- Indexes
CREATE INDEX IF NOT EXISTS idx_digital_listings_platform    ON public.digital_listings (platform);
CREATE INDEX IF NOT EXISTS idx_digital_listings_status      ON public.digital_listings (listing_status);
CREATE INDEX IF NOT EXISTS idx_digital_listings_category    ON public.digital_listings (category);
CREATE INDEX IF NOT EXISTS idx_digital_listings_price       ON public.digital_listings (price);
CREATE INDEX IF NOT EXISTS idx_digital_listings_created_at  ON public.digital_listings (created_at DESC);

-- RLS for digital_listings (admin can do all, public can only see non-sensitive columns)
ALTER TABLE public.digital_listings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL digital_listings" ON public.digital_listings;
DROP POLICY IF EXISTS "Public SELECT digital_listings" ON public.digital_listings;
DROP POLICY IF EXISTS "anon all" ON public.digital_listings;

-- Admin (authenticated users) full access
CREATE POLICY "Admin ALL digital_listings" ON public.digital_listings
  FOR ALL USING (auth.role() = 'authenticated');

-- Public read (only non-sensitive columns used in SELECT)
CREATE POLICY "Public SELECT digital_listings" ON public.digital_listings
  FOR SELECT USING (true);

-- Block anon from reading credential columns directly
REVOKE SELECT (account_username, account_password, recovery_email,
               recovery_password, backup_codes, token_strings,
               cookie_payloads, session_data, private_links,
               downloadable_files, secret_notes)
  ON public.digital_listings FROM anon;

-- ============================================================
-- 3. CREATE PURCHASE_REQUESTS (if not exists)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.purchase_requests (
  id          BIGSERIAL PRIMARY KEY,
  listing_id  BIGINT NOT NULL REFERENCES public.digital_listings(id) ON DELETE CASCADE,
  buyer_id    UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  amount      NUMERIC NOT NULL DEFAULT 0,
  reference   TEXT,
  note        TEXT,
  status      TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected','refunded')),
  created_at  TIMESTAMPTZ DEFAULT now(),
  updated_at  TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_pr_listing   ON public.purchase_requests (listing_id);
CREATE INDEX IF NOT EXISTS idx_pr_buyer     ON public.purchase_requests (buyer_id);
CREATE INDEX IF NOT EXISTS idx_pr_status    ON public.purchase_requests (status);

ALTER TABLE public.purchase_requests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL purchase_requests" ON public.purchase_requests;
CREATE POLICY "Admin ALL purchase_requests" ON public.purchase_requests
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "User SELECT own purchase_requests" ON public.purchase_requests;
CREATE POLICY "User SELECT own purchase_requests" ON public.purchase_requests
  FOR SELECT USING (buyer_id = auth.uid());

DROP POLICY IF EXISTS "User INSERT purchase_requests" ON public.purchase_requests;
CREATE POLICY "User INSERT purchase_requests" ON public.purchase_requests
  FOR INSERT WITH CHECK (buyer_id = auth.uid());

-- ============================================================
-- 4. STANDARDIZE TRANSACTIONS TABLE
-- ============================================================
-- Check which version of transactions exists and reconcile
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'transactions' AND column_name = 'user_id') THEN
    ALTER TABLE public.transactions
      ADD COLUMN IF NOT EXISTS listing_id BIGINT,
      ADD COLUMN IF NOT EXISTS buyer_id UUID,
      ADD COLUMN IF NOT EXISTS purchase_request_id BIGINT,
      ADD COLUMN IF NOT EXISTS reference TEXT,
      ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;
  END IF;

  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'transactions' AND column_name = 'buyer_id') THEN
    ALTER TABLE public.transactions
      ADD COLUMN IF NOT EXISTS user_id UUID,
      ADD COLUMN IF NOT EXISTS description TEXT DEFAULT 'Wallet Funding';
  END IF;
END $$;

-- Ensure RLS
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL transactions" ON public.transactions;
DROP POLICY IF EXISTS "User SELECT own transactions" ON public.transactions;
DROP POLICY IF EXISTS "User INSERT transactions" ON public.transactions;
DROP POLICY IF EXISTS "anon all" ON public.transactions;

CREATE POLICY "Admin ALL transactions" ON public.transactions
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User SELECT own transactions" ON public.transactions
  FOR SELECT USING (auth.uid() = user_id OR auth.uid() = buyer_id);

CREATE POLICY "User INSERT transactions" ON public.transactions
  FOR INSERT WITH CHECK (auth.uid() = user_id OR auth.uid() = buyer_id);

-- ============================================================
-- 5. CREATE MISSING TABLES
-- ============================================================

-- BOOST_REQUESTS (referenced by boostsocial.html)
CREATE TABLE IF NOT EXISTS public.boost_requests (
  id                BIGSERIAL PRIMARY KEY,
  user_id           UUID NOT NULL REFERENCES public.profiles(id),
  email             TEXT,
  account_url       TEXT NOT NULL,
  social_media      TEXT NOT NULL,
  likes             INTEGER DEFAULT 0,
  followers         INTEGER DEFAULT 0,
  additional_notes  TEXT,
  status            TEXT NOT NULL DEFAULT 'Pending',
  admin_response    TEXT,
  created_at        TIMESTAMPTZ DEFAULT now(),
  updated_at        TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_boost_user    ON public.boost_requests (user_id);
CREATE INDEX IF NOT EXISTS idx_boost_status  ON public.boost_requests (status);

ALTER TABLE public.boost_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL boost_requests" ON public.boost_requests
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User INSERT boost_requests" ON public.boost_requests
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "User SELECT own boost_requests" ON public.boost_requests
  FOR SELECT USING (auth.uid() = user_id);

-- PURCHASES (referenced by locker.html and purchaseslogs.html)
CREATE TABLE IF NOT EXISTS public.purchases (
  id                   BIGSERIAL PRIMARY KEY,
  user_id              UUID NOT NULL REFERENCES public.profiles(id),
  inventory_id         BIGINT,
  title                TEXT NOT NULL,
  category             TEXT,
  price                NUMERIC NOT NULL DEFAULT 0,
  status               TEXT NOT NULL DEFAULT 'delivered',
  email_credential     TEXT,
  password_credential  TEXT,
  additional_details   TEXT,
  purchased_at         TIMESTAMPTZ DEFAULT now(),
  created_at           TIMESTAMPTZ DEFAULT now(),
  updated_at           TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_purchases_user    ON public.purchases (user_id);
CREATE INDEX IF NOT EXISTS idx_purchases_status  ON public.purchases (status);

ALTER TABLE public.purchases ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL purchases" ON public.purchases
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User SELECT own purchases" ON public.purchases
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "User INSERT purchases" ON public.purchases
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- PURCHASE_LOGS (referenced by script.js sendPurchaseLog and purchasesadmin.html)
CREATE TABLE IF NOT EXISTS public.purchase_logs (
  id             BIGSERIAL PRIMARY KEY,
  action_type    TEXT,
  message        TEXT,
  product_id     BIGINT,
  product_name   TEXT,
  buyer_email    TEXT,
  amount         NUMERIC,
  status         TEXT DEFAULT 'pending',
  created_at     TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_purchase_logs_created ON public.purchase_logs (created_at DESC);

ALTER TABLE public.purchase_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admin ALL purchase_logs" ON public.purchase_logs
  FOR ALL USING (auth.role() = 'authenticated');

-- ============================================================
-- 6. STANDARDIZE SUPPORT_DISPUTES
-- ============================================================
-- Ensure support_disputes exists with consistent schema
CREATE TABLE IF NOT EXISTS public.support_disputes (
  id              BIGSERIAL PRIMARY KEY,
  user_id         UUID NOT NULL REFERENCES public.profiles(id),
  transaction_id  BIGINT,
  email           TEXT,
  subject         TEXT,
  message         TEXT,
  status          TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open','resolved','closed')),
  admin_response  TEXT,
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE public.support_disputes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL support_disputes" ON public.support_disputes;
DROP POLICY IF EXISTS "User INSERT own support_disputes" ON public.support_disputes;
DROP POLICY IF EXISTS "User SELECT own support_disputes" ON public.support_disputes;

CREATE POLICY "Admin ALL support_disputes" ON public.support_disputes
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "User INSERT own support_disputes" ON public.support_disputes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "User SELECT own support_disputes" ON public.support_disputes
  FOR SELECT USING (auth.uid() = user_id);

-- ============================================================
-- 7. STANDARDIZE DELIVERY_VAULT
-- ============================================================
CREATE TABLE IF NOT EXISTS public.delivery_vault (
  id                  BIGSERIAL PRIMARY KEY,
  listing_id          BIGINT NOT NULL UNIQUE REFERENCES public.digital_listings(id) ON DELETE CASCADE,
  buyer_id            UUID REFERENCES public.profiles(id),
  purchase_request_id BIGINT,
  transaction_id      BIGINT,
  status              TEXT NOT NULL DEFAULT 'locked'
    CHECK (status IN ('locked','released')),
  released_at         TIMESTAMPTZ,
  seller_id           UUID REFERENCES public.profiles(id),
  asset_name          TEXT,
  asset_type          TEXT,
  asset_url           TEXT,
  storage_path        TEXT,
  is_delivered        BOOLEAN DEFAULT false,
  delivered_at        TIMESTAMPTZ,
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE public.delivery_vault ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL delivery_vault" ON public.delivery_vault;
DROP POLICY IF EXISTS "Buyer SELECT own released delivery_vault" ON public.delivery_vault;

CREATE POLICY "Admin ALL delivery_vault" ON public.delivery_vault
  FOR ALL USING (auth.role() = 'authenticated');

CREATE POLICY "Buyer SELECT own released delivery_vault" ON public.delivery_vault
  FOR SELECT USING (buyer_id = auth.uid() AND status = 'released');

-- ============================================================
-- 8. STANDARDIZE ADMIN_LOGS
-- ============================================================
CREATE TABLE IF NOT EXISTS public.admin_logs (
  id         BIGSERIAL PRIMARY KEY,
  admin_id   TEXT,
  action     TEXT NOT NULL,
  details    JSONB,
  created_at TIMESTAMPTZ DEFAULT now()
);

ALTER TABLE public.admin_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL admin_logs" ON public.admin_logs;
CREATE POLICY "Admin ALL admin_logs" ON public.admin_logs
  FOR ALL USING (auth.role() = 'authenticated');

-- ============================================================
-- 9. STANDARDIZE SYSTEM_CONFIG
-- ============================================================
CREATE TABLE IF NOT EXISTS public.system_config (
  id                    BIGSERIAL PRIMARY KEY,
  bank_name             TEXT,
  account_number        TEXT,
  account_holder_name   TEXT,
  crypto_wallet_address TEXT,
  created_at            TIMESTAMPTZ DEFAULT now(),
  updated_at            TIMESTAMPTZ DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_system_config_singleton
  ON public.system_config ((true));

ALTER TABLE public.system_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL system_config" ON public.system_config;
DROP POLICY IF EXISTS "Public SELECT system_config" ON public.system_config;
DROP POLICY IF EXISTS "anon all config" ON public.system_config;

CREATE POLICY "Admin ALL system_config" ON public.system_config
  FOR ALL USING (auth.role() = 'authenticated');

-- Only show config to authenticated users, not anon
CREATE POLICY "Authenticated SELECT system_config" ON public.system_config
  FOR SELECT USING (auth.role() = 'authenticated');

-- ============================================================
-- 10. HANDLE NEW USER TRIGGER
-- ============================================================
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, wallet_balance)
  VALUES (NEW.id, NEW.email, '', 0)
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- 11. UPDATED_AT AUTO-TRIGGER (for all tables)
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
      'profiles','digital_listings','purchase_requests',
      'transactions','delivery_vault','support_disputes',
      'system_config','boost_requests','purchases'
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
-- 12. SECURE RPC FOR PROTECTED DATA ACCESS
-- ============================================================
CREATE OR REPLACE FUNCTION public.get_listing_credentials(listing_id BIGINT)
RETURNS TABLE (
  account_username   TEXT,
  account_password   TEXT,
  recovery_email     TEXT,
  recovery_password  TEXT,
  backup_codes       TEXT,
  token_strings      TEXT,
  cookie_payloads    TEXT,
  session_data       TEXT,
  private_links      TEXT,
  downloadable_files TEXT,
  secret_notes       TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_buyer_id UUID;
BEGIN
  v_buyer_id := auth.uid();
  IF v_buyer_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to access protected data.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_requests pr
    WHERE pr.listing_id = get_listing_credentials.listing_id
      AND pr.buyer_id   = v_buyer_id
      AND pr.status     = 'approved'
  ) AND NOT EXISTS (
    SELECT 1 FROM public.transactions t
    WHERE t.listing_id = get_listing_credentials.listing_id
      AND (t.buyer_id = v_buyer_id OR t.user_id = v_buyer_id)
      AND t.status     = 'approved'
  ) THEN
    RAISE EXCEPTION 'Access denied. Payment approval required before asset release.';
  END IF;
  RETURN QUERY
  SELECT
    dl.account_username, dl.account_password,
    dl.recovery_email, dl.recovery_password,
    dl.backup_codes, dl.token_strings,
    dl.cookie_payloads, dl.session_data,
    dl.private_links, dl.downloadable_files, dl.secret_notes
  FROM public.digital_listings dl
  WHERE dl.id = get_listing_credentials.listing_id;
END;
$$;

REVOKE ALL ON FUNCTION public.get_listing_credentials FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_listing_credentials TO authenticated, service_role;

-- ============================================================
-- 13. REFRESH SCHEMA CACHE
-- ============================================================
NOTIFY pgrst, 'reload schema';
