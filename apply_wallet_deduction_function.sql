-- ============================================================
-- APPLY WALLET DEDUCTION FUNCTION (run in Supabase SQL Editor)
-- ============================================================
-- Run this entire script in your Supabase Dashboard SQL Editor
-- (https://supabase.com/dashboard/project/nxwkwkjykyvhnkhblshn/sql/new)
-- ============================================================

-- ── 1. Add balance tracking and reference columns (idempotent) ──
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS previous_balance NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS new_balance      NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS buyer_id         UUID,
  ADD COLUMN IF NOT EXISTS listing_id       BIGINT;

-- ── 2. Create/replace the function with exact parameter names ──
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
    v_user_id := auth.uid();
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required. Please log in.';
    END IF;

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

    SELECT wallet_balance
    INTO   v_current_balance
    FROM   public.profiles
    WHERE  id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'User profile not found.';
    END IF;

    IF v_current_balance < p_amount THEN
        RAISE EXCEPTION 'Insufficient wallet balance. Required: %, Available: %',
            p_amount, v_current_balance;
    END IF;

    v_new_balance := v_current_balance - p_amount;

    UPDATE public.profiles
    SET    wallet_balance = v_new_balance
    WHERE  id = v_user_id;

    UPDATE public.digital_listings
    SET    listing_status = 'sold'
    WHERE  id = p_listing_id;

    INSERT INTO public.transactions (
        user_id, buyer_id, listing_id, amount, description, email,
        previous_balance, new_balance, status, created_at, updated_at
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

    RETURN jsonb_build_object(
        'success',          true,
        'transaction_id',   v_transaction_id,
        'previous_balance', v_current_balance,
        'new_balance',      v_new_balance,
        'deducted_amount',  p_amount
    );
END;
$$;

-- ── 3. Set permissions ──
REVOKE EXECUTE ON FUNCTION public.deduct_wallet_for_purchase FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.deduct_wallet_for_purchase TO authenticated;

-- ── 4. Verify the function exists ──
SELECT proname, pronargs, proargnames
FROM pg_proc
WHERE proname = 'deduct_wallet_for_purchase'
  AND pronamespace = 'public'::regnamespace;
