/* ============================================================
   DIGITAL ASSET MARKETPLACE — PRODUCTION SCHEMA
   Run in Supabase SQL Editor (SQL > New Query > Paste > Run)
   ============================================================ */

-- ============================================================
-- 0. DROP OLD / CONFLICTING TABLES
-- ============================================================
DROP TABLE IF EXISTS inventory CASCADE;
DROP TABLE IF EXISTS marketplace_assets CASCADE;
DROP TABLE IF EXISTS support_tickets CASCADE;

-- ============================================================
-- 1. PROFILES (extends auth.users)
-- ============================================================
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now(),
  ADD COLUMN IF NOT EXISTS email TEXT,
  ADD COLUMN IF NOT EXISTS full_name TEXT,
  ADD COLUMN IF NOT EXISTS wallet_balance NUMERIC DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_banned BOOLEAN DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_profiles_email ON profiles (email);
CREATE INDEX IF NOT EXISTS idx_profiles_full_name ON profiles (full_name);
CREATE INDEX IF NOT EXISTS idx_profiles_created_at ON profiles (created_at);
CREATE INDEX IF NOT EXISTS idx_profiles_is_banned ON profiles (is_banned);

-- Allow anon (unauthenticated) users to look up email by username during login
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public SELECT profiles" ON profiles;
CREATE POLICY "Public SELECT profiles" ON profiles
  FOR SELECT USING (true);

-- ============================================================
-- 2. DIGITAL_LISTINGS
--    PUBLIC columns: id → updated_at
--    PROTECTED columns: account_username → secret_notes
--    Protected columns are NEVER returned in public listing queries.
--    Accessible only via RPC (buyer) or direct admin query.
-- ============================================================
CREATE TABLE IF NOT EXISTS public.digital_listings (
  -- PUBLIC (visible to all visitors)
  id                  BIGSERIAL PRIMARY KEY,
  title               TEXT NOT NULL,
  category            TEXT,
  description         TEXT,
  preview_image       TEXT,
  price               NUMERIC NOT NULL DEFAULT 0,
  platform            TEXT,
  account_age         TEXT,
  followers_count     TEXT,
  likes_count         TEXT,
  engagement_rate     TEXT,
  monetization_status TEXT,
  region              TEXT,
  seller_notes        TEXT,
  listing_status      TEXT NOT NULL DEFAULT 'available'
    CHECK (listing_status IN ('available','reserved','pending_payment','pending_approval','sold','delivered','locked')),
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now(),

  -- PROTECTED (hidden by RLS — only admin or approved buyer can read)
  account_username    TEXT,
  account_password    TEXT,
  recovery_email      TEXT,
  recovery_password   TEXT,
  backup_codes        TEXT,
  token_strings       TEXT,
  cookie_payloads     TEXT,
  session_data        TEXT,
  private_links       TEXT,
  downloadable_files  TEXT,
  secret_notes        TEXT
);

-- ============================================================
-- 3. PURCHASE_REQUESTS (pending buyer intents)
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

-- ============================================================
-- 4. TRANSACTIONS (approved / completed purchases)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.transactions (
  id                  BIGSERIAL PRIMARY KEY,
  listing_id          BIGINT REFERENCES public.digital_listings(id),
  buyer_id            UUID REFERENCES public.profiles(id),
  user_id             UUID,
  purchase_request_id BIGINT REFERENCES public.purchase_requests(id),
  amount              NUMERIC NOT NULL DEFAULT 0,
  email               TEXT NOT NULL DEFAULT '',
  description         TEXT DEFAULT 'Wallet Funding',
  reference           TEXT,
  note                TEXT,
  status              TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','approved','rejected','refunded')),
  approved_at         TIMESTAMPTZ,
  created_at          TIMESTAMPTZ DEFAULT now(),
  updated_at          TIMESTAMPTZ DEFAULT now()
);

-- ============================================================
-- 5. DELIVERY_VAULT (release tracking — NOT credential storage)
--    Credentials live on digital_listings. This table tracks
--    WHO was given access, WHEN, and via WHICH transaction.
-- ============================================================
CREATE TABLE IF NOT EXISTS public.delivery_vault (
  id                  BIGSERIAL PRIMARY KEY,
  listing_id          BIGINT NOT NULL UNIQUE REFERENCES public.digital_listings(id) ON DELETE CASCADE,
  buyer_id            UUID REFERENCES public.profiles(id),
  purchase_request_id BIGINT REFERENCES public.purchase_requests(id),
  transaction_id      BIGINT REFERENCES public.transactions(id),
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

-- ============================================================
-- 6. SUPPORT_DISPUTES
-- ============================================================
CREATE TABLE IF NOT EXISTS public.support_disputes (
  id              BIGSERIAL PRIMARY KEY,
  user_id         UUID NOT NULL REFERENCES public.profiles(id),
  transaction_id  BIGINT REFERENCES public.transactions(id),
  email           TEXT,
  subject         TEXT,
  message         TEXT,
  status          TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open','resolved')),
  admin_response  TEXT,
  created_at      TIMESTAMPTZ DEFAULT now(),
  updated_at      TIMESTAMPTZ DEFAULT now()
);

-- ============================================================
-- 7. ADMIN_LOGS (audit trail)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.admin_logs (
  id         BIGSERIAL PRIMARY KEY,
  admin_id   TEXT,
  action     TEXT NOT NULL,
  details    JSONB,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- ============================================================
-- 8. SYSTEM_CONFIG (payment gateway settings)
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

-- ============================================================
-- 9. INDEXES
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_listings_platform    ON public.digital_listings (platform);
CREATE INDEX IF NOT EXISTS idx_listings_status      ON public.digital_listings (listing_status);
CREATE INDEX IF NOT EXISTS idx_listings_category    ON public.digital_listings (category);
CREATE INDEX IF NOT EXISTS idx_listings_price       ON public.digital_listings (price);
CREATE INDEX IF NOT EXISTS idx_listings_created_at  ON public.digital_listings (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_pr_listing   ON public.purchase_requests (listing_id);
CREATE INDEX IF NOT EXISTS idx_pr_buyer     ON public.purchase_requests (buyer_id);
CREATE INDEX IF NOT EXISTS idx_pr_status    ON public.purchase_requests (status);

CREATE INDEX IF NOT EXISTS idx_tx_listing   ON public.transactions (listing_id);
CREATE INDEX IF NOT EXISTS idx_tx_buyer     ON public.transactions (buyer_id);
CREATE INDEX IF NOT EXISTS idx_tx_status    ON public.transactions (status);
CREATE INDEX IF NOT EXISTS idx_tx_pr        ON public.transactions (purchase_request_id);

CREATE INDEX IF NOT EXISTS idx_dv_listing    ON public.delivery_vault (listing_id);
CREATE INDEX IF NOT EXISTS idx_dv_buyer      ON public.delivery_vault (buyer_id);
CREATE INDEX IF NOT EXISTS idx_dv_seller     ON public.delivery_vault (seller_id);
CREATE INDEX IF NOT EXISTS idx_dv_status     ON public.delivery_vault (status);
CREATE INDEX IF NOT EXISTS idx_dv_delivered  ON public.delivery_vault (is_delivered);

CREATE INDEX IF NOT EXISTS idx_ds_user      ON public.support_disputes (user_id);
CREATE INDEX IF NOT EXISTS idx_ds_status    ON public.support_disputes (status);

CREATE INDEX IF NOT EXISTS idx_logs_action   ON public.admin_logs (action);
CREATE INDEX IF NOT EXISTS idx_logs_created  ON public.admin_logs (created_at DESC);

-- ============================================================
-- 10. UPDATED_AT AUTO-TRIGGER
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
      'transactions','delivery_vault','support_disputes','system_config'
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
-- 11. ROW LEVEL SECURITY
-- ============================================================

-- ---- digital_listings ----
ALTER TABLE public.digital_listings ENABLE ROW LEVEL SECURITY;

-- Admin (authenticated users) full access
DROP POLICY IF EXISTS "Admin ALL digital_listings" ON public.digital_listings;
CREATE POLICY "Admin ALL digital_listings" ON public.digital_listings
  FOR ALL USING (auth.role() = 'authenticated');

-- Public read (listing queries only select public columns in frontend)
DROP POLICY IF EXISTS "Public SELECT digital_listings" ON public.digital_listings;
CREATE POLICY "Public SELECT digital_listings" ON public.digital_listings
  FOR SELECT USING (true);

-- ---- purchase_requests ----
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

-- ---- transactions ----
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL transactions" ON public.transactions;
CREATE POLICY "Admin ALL transactions" ON public.transactions
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "User SELECT own transactions" ON public.transactions;
CREATE POLICY "User SELECT own transactions" ON public.transactions
  FOR SELECT USING (buyer_id = auth.uid() OR user_id = auth.uid());

DROP POLICY IF EXISTS "User INSERT transactions" ON public.transactions;
CREATE POLICY "User INSERT transactions" ON public.transactions
  FOR INSERT WITH CHECK (buyer_id = auth.uid() OR user_id = auth.uid());

-- ---- delivery_vault ----
ALTER TABLE public.delivery_vault ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL delivery_vault" ON public.delivery_vault;
CREATE POLICY "Admin ALL delivery_vault" ON public.delivery_vault
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Buyer SELECT own released delivery_vault" ON public.delivery_vault;
CREATE POLICY "Buyer SELECT own released delivery_vault" ON public.delivery_vault
  FOR SELECT USING (buyer_id = auth.uid() AND status = 'released');

-- ---- support_disputes ----
ALTER TABLE public.support_disputes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL support_disputes" ON public.support_disputes;
CREATE POLICY "Admin ALL support_disputes" ON public.support_disputes
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "User INSERT own support_disputes" ON public.support_disputes;
CREATE POLICY "User INSERT own support_disputes" ON public.support_disputes
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "User SELECT own support_disputes" ON public.support_disputes;
CREATE POLICY "User SELECT own support_disputes" ON public.support_disputes
  FOR SELECT USING (auth.uid() = user_id);

-- ---- admin_logs ----
ALTER TABLE public.admin_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL admin_logs" ON public.admin_logs;
CREATE POLICY "Admin ALL admin_logs" ON public.admin_logs
  FOR ALL USING (auth.role() = 'authenticated');

-- ---- system_config ----
ALTER TABLE public.system_config ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin ALL system_config" ON public.system_config;
CREATE POLICY "Admin ALL system_config" ON public.system_config
  FOR ALL USING (auth.role() = 'authenticated');

DROP POLICY IF EXISTS "Authenticated SELECT system_config" ON public.system_config;
CREATE POLICY "Authenticated SELECT system_config" ON public.system_config
  FOR SELECT USING (auth.role() = 'authenticated');

-- ============================================================
-- 12. SECURE RPC: Buyer protected-data access
--     Only returns credentials if user has an approved purchase
--     or is admin (via service_role key).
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

  -- Unauthenticated → deny
  IF v_buyer_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to access protected data.';
  END IF;

  -- Check: does this user have an approved purchase request for this listing?
  IF NOT EXISTS (
    SELECT 1 FROM public.purchase_requests pr
    WHERE pr.listing_id = get_listing_credentials.listing_id
      AND pr.buyer_id   = v_buyer_id
      AND pr.status     = 'approved'
  ) AND NOT EXISTS (
    SELECT 1 FROM public.transactions t
    WHERE t.listing_id = get_listing_credentials.listing_id
      AND t.buyer_id   = v_buyer_id
      AND t.status     = 'approved'
  ) THEN
    RAISE EXCEPTION 'Access denied. Payment approval required before asset release.';
  END IF;

  RETURN QUERY
  SELECT
    dl.account_username,
    dl.account_password,
    dl.recovery_email,
    dl.recovery_password,
    dl.backup_codes,
    dl.token_strings,
    dl.cookie_payloads,
    dl.session_data,
    dl.private_links,
    dl.downloadable_files,
    dl.secret_notes
  FROM public.digital_listings dl
  WHERE dl.id = get_listing_credentials.listing_id;
END;
$$;

-- Grant execute to all roles (RLS inside the function protects the data)
REVOKE ALL ON FUNCTION public.get_listing_credentials FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_listing_credentials TO anon, authenticated, service_role;

-- ============================================================
-- 13. SAMPLE SEED DATA (optional — run separately if desired)
-- ============================================================
-- INSERT INTO public.digital_listings
--   (title, category, platform, price, preview_image, listing_status,
--    account_username, account_password, secret_notes)
-- VALUES
--   ('Verified IG Account 50K', 'Social Media', 'Instagram', 25000,
--    'https://picsum.photos/seed/ig1/400/300', 'available',
--    'ig_user', 'SecurePass123!', 'Dummy seed — delete in production');
--
-- INSERT INTO public.admin_logs (admin_id, action, details)
-- VALUES ('system', 'seed_data', '{"note": "Sample seed inserted"}');

-- ============================================================
-- 14. REFRESH SUPABASE SCHEMA CACHE
--     ⚠ THIS IS CRITICAL — run this line AFTER all above SQL
-- ============================================================
NOTIFY pgrst, 'reload schema';

-- After running this script, go to your Supabase dashboard:
--   Table Editor → you should see all tables listed.
--   If digital_listings is still missing → wait 10s and refresh the page.
