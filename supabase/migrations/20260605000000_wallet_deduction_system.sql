-- ============================================================
-- WALLET DEDUCTION SYSTEM MIGRATION
-- 
-- Adds atomic wallet deduction capability for marketplace purchases
-- with balance tracking, race-condition prevention, and audit trail.
--
-- Changes:
--   1. Adds previous_balance / new_balance columns to transactions
--   2. Creates atomic deduct_wallet_for_purchase RPC function
--      (verifies auth, locks row, checks balance, deducts, records)
-- ============================================================

-- ============================================================
-- 1. ADD BALANCE TRACKING COLUMNS TO TRANSACTIONS
-- ============================================================
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS previous_balance NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS new_balance      NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS buyer_id         UUID,
  ADD COLUMN IF NOT EXISTS listing_id       BIGINT;

COMMENT ON COLUMN public.transactions.previous_balance IS
  'Wallet balance before this transaction (for audit trail)';
COMMENT ON COLUMN public.transactions.new_balance IS
  'Wallet balance after this transaction (for audit trail)';

-- ============================================================
-- 2. ATOMIC WALLET DEDUCTION RPC FUNCTION
-- ============================================================
-- This function is the core of the wallet deduction system.
-- It runs as SECURITY DEFINER (bypasses RLS) to atomically:
--   1. Verify the caller is authenticated
--   2. Lock the user's profile row (prevents race conditions / double spending)
--   3. Check balance >= price
--   4. Deduct the exact price from wallet_balance
--   5. Insert a fully-detailed transaction record
--   6. Return previous_balance, new_balance, and transaction_id
--
-- If any step fails, the entire operation rolls back.
-- ============================================================
CREATE OR REPLACE FUNCTION public.deduct_wallet_for_purchase(
    p_listing_id   BIGINT,
    p_product_name TEXT,
    p_amount       NUMERIC,
    p_email        TEXT DEFAULT ''
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id          UUID;
    v_current_balance  NUMERIC;
    v_new_balance      NUMERIC;
    v_transaction_id   BIGINT;
    v_listing_status   TEXT;
BEGIN
    /* ── Step 1: Verify authentication ── */
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required. Please log in.';
    END IF;

    /* ── Step 2: Lock listing row & check availability ── */
    -- SELECT ... FOR UPDATE prevents the same listing from being
    -- purchased concurrently by another user.
    SELECT listing_status
    INTO   v_listing_status
    FROM   public.digital_listings
    WHERE  id = p_listing_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product not found.';
    END IF;

    IF v_listing_status != 'available' THEN
        RAISE EXCEPTION 'This product is no longer available for purchase.';
    END IF;

    /* ── Step 3: Lock profile row & fetch current balance ── */
    SELECT wallet_balance
    INTO   v_current_balance
    FROM   public.profiles
    WHERE  id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'User profile not found.';
    END IF;

    /* ── Step 4: Validate sufficient balance ── */
    IF v_current_balance < p_amount THEN
        RAISE EXCEPTION 'Insufficient wallet balance. Required: %, Available: %',
            p_amount, v_current_balance;
    END IF;

    /* ── Step 5: Calculate new balance ── */
    v_new_balance := v_current_balance - p_amount;

    /* ── Step 6: Deduct from wallet ── */
    UPDATE public.profiles
    SET    wallet_balance = v_new_balance
    WHERE  id = v_user_id;

    /* ── Step 7: Mark listing as sold ── */
    UPDATE public.digital_listings
    SET    listing_status = 'sold'
    WHERE  id = p_listing_id;

    /* ── Step 8: Record transaction with full audit details ── */
    INSERT INTO public.transactions (
        user_id,
        buyer_id,
        listing_id,
        amount,
        description,
        email,
        previous_balance,
        new_balance,
        status,
        created_at,
        updated_at
    ) VALUES (
        v_user_id,
        v_user_id,
        p_listing_id,
        -p_amount,
        'Purchase: ' || p_product_name,
        p_email,
        v_current_balance,
        v_new_balance,
        'approved',
        NOW(),
        NOW()
    )
    RETURNING id INTO v_transaction_id;

    /* ── Return success result ── */
    RETURN jsonb_build_object(
        'success',          true,
        'transaction_id',   v_transaction_id,
        'previous_balance', v_current_balance,
        'new_balance',      v_new_balance,
        'deducted_amount',  p_amount
    );
END;
$$;

-- ============================================================
-- 3. REVOKE PUBLIC ACCESS, GRANT EXECUTION TO AUTHENTICATED USERS
-- ============================================================
-- Only logged-in users can call this function.
-- The function itself validates auth.uid() matches the caller.
REVOKE EXECUTE ON FUNCTION public.deduct_wallet_for_purchase FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.deduct_wallet_for_purchase TO authenticated;

COMMENT ON FUNCTION public.deduct_wallet_for_purchase IS
  'Atomically deducts wallet balance for a purchase. Locks profile row to prevent race conditions. Rolls back entire operation if any step fails.';
