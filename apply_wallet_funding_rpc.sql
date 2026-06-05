-- ============================================================
-- APPLY WALLET FUNDING APPROVAL RPC (run in Supabase SQL Editor)
-- ============================================================
-- Run this entire script in your Supabase Dashboard SQL Editor
-- (https://supabase.com/dashboard/project/nxwkwkjykyvhnkhblshn/sql/new)
-- ============================================================

CREATE OR REPLACE FUNCTION public.approve_wallet_funding(
    p_transaction_id BIGINT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_amount     NUMERIC;
    v_user_id    UUID;
    v_tx_status  TEXT;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT amount, user_id, status
    INTO   v_amount, v_user_id, v_tx_status
    FROM   public.transactions
    WHERE  id = p_transaction_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Transaction not found.';
    END IF;

    IF v_tx_status != 'pending' THEN
        RAISE EXCEPTION 'Transaction is already %.', v_tx_status;
    END IF;

    UPDATE public.transactions
    SET    status = 'approved', approved_at = NOW()
    WHERE  id = p_transaction_id;

    UPDATE public.profiles
    SET    wallet_balance = COALESCE(wallet_balance, 0) + v_amount
    WHERE  id = v_user_id;

    RETURN jsonb_build_object(
        'success',  true,
        'user_id',  v_user_id,
        'amount',   v_amount
    );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.approve_wallet_funding FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.approve_wallet_funding TO authenticated;

SELECT proname, pronargs, proargnames
FROM pg_proc
WHERE proname = 'approve_wallet_funding'
  AND pronamespace = 'public'::regnamespace;
