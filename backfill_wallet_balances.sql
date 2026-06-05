-- ============================================================
-- BACKFILL WALLET BALANCES for existing approved funding
-- ============================================================
-- Run this AFTER applying approve_wallet_funding RPC.
-- It credits profiles.wallet_balance for all previously
-- approved wallet funding transactions so the displayed
-- balance matches what the deduct RPC reads.
-- ============================================================

UPDATE public.profiles p
SET    wallet_balance = COALESCE(p.wallet_balance, 0) + t.total_funded
FROM (
    SELECT user_id, SUM(amount) AS total_funded
    FROM   public.transactions
    WHERE  description LIKE 'Wallet Funding%'
      AND  status = 'approved'
    GROUP BY user_id
) t
WHERE p.id = t.user_id;

-- Verify the update worked
SELECT p.id, p.email, p.wallet_balance
FROM   public.profiles p
WHERE  p.wallet_balance > 0
ORDER BY p.wallet_balance DESC;
