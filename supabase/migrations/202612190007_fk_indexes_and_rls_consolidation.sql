-- Performance Optimization Migration:
-- 1. Add covering indexes for all 10 unindexed foreign keys flagged by Supabase Performance Advisor.
-- 2. Consolidate multiple permissive RLS policies on businesses, profiles, user_businesses, user_kyc, and orders
--    into single policies per (table, action) with identical security semantics.

-- ============================================================================
-- 1. Covering Indexes for Unindexed Foreign Keys
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_distributor_carpenters_invited_by
  ON public.distributor_carpenters (invited_by)
  WHERE invited_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_manufacturer_distributors_approved_by
  ON public.manufacturer_distributors (approved_by)
  WHERE approved_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_manufacturer_distributors_invited_by
  ON public.manufacturer_distributors (invited_by)
  WHERE invited_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reward_claims_lot_id
  ON public.reward_claims (lot_id);

CREATE INDEX IF NOT EXISTS idx_reward_claims_product_id
  ON public.reward_claims (product_id);

CREATE INDEX IF NOT EXISTS idx_reward_claims_reviewed_by
  ON public.reward_claims (reviewed_by)
  WHERE reviewed_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reward_qr_codes_claimed_by
  ON public.reward_qr_codes (claimed_by_carpenter_id)
  WHERE claimed_by_carpenter_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reward_qr_codes_product_id
  ON public.reward_qr_codes (product_id);

CREATE INDEX IF NOT EXISTS idx_reward_qr_lots_created_by
  ON public.reward_qr_lots (created_by)
  WHERE created_by IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reward_redemptions_reviewed_by
  ON public.reward_redemptions (reviewed_by)
  WHERE reviewed_by IS NOT NULL;

-- ============================================================================
-- 2. Unified Readable Business IDs Helper (single InitPlan for businesses RLS)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.my_readable_business_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.my_all_business_ids()
  UNION
  SELECT public.my_manufacturer_distributor_ids()
  UNION
  SELECT public.my_manufacturer_dealer_ids()
  UNION
  SELECT public.my_distributor_manufacturer_ids()
  UNION
  SELECT public.my_distributor_dealer_ids()
  UNION
  SELECT public.my_dealer_distributor_ids()
  UNION
  SELECT public.my_carpenter_distributor_ids()
  UNION
  SELECT public.my_carpenter_dealer_ids()
  UNION
  SELECT public.my_visible_manufacturer_ids();
$$;

REVOKE ALL ON FUNCTION public.my_readable_business_ids() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.my_readable_business_ids() TO authenticated;

-- ============================================================================
-- 3. Consolidate Multiple Permissive RLS Policies (identical access rules)
-- ============================================================================

-- 3a. public.businesses (SELECT)
DROP POLICY IF EXISTS "Users can read their own businesses" ON public.businesses;
DROP POLICY IF EXISTS "Users can read connected businesses" ON public.businesses;
CREATE POLICY "Users can read own or connected businesses"
  ON public.businesses FOR SELECT
  TO authenticated
  USING (id IN (SELECT public.my_readable_business_ids()));

-- 3b. public.profiles (SELECT & UPDATE)
DROP POLICY IF EXISTS "Users can read own profile" ON public.profiles;
DROP POLICY IF EXISTS "Manufacturers can read connected users profiles" ON public.profiles;
DROP POLICY IF EXISTS "Distributors can read connected carpenters profiles" ON public.profiles;
CREATE POLICY "Users can read own or connected profiles"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (
    id = (SELECT auth.uid())
    OR public.is_manufacturer_of_user(id)
    OR public.is_distributor_of_user(id)
    OR public.is_dealer_of_carpenter(id)
  );

DROP POLICY IF EXISTS "Users can update own profile" ON public.profiles;
DROP POLICY IF EXISTS "Manufacturers can update connected users profiles" ON public.profiles;
CREATE POLICY "Users can update own or connected profiles"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (
    id = (SELECT auth.uid())
    OR public.is_manufacturer_of_user(id)
  )
  WITH CHECK (
    id = (SELECT auth.uid())
    OR public.is_manufacturer_of_user(id)
  );

-- 3c. public.user_businesses (SELECT)
DROP POLICY IF EXISTS "Users can read own memberships" ON public.user_businesses;
DROP POLICY IF EXISTS "Manufacturers can read connected distributor memberships" ON public.user_businesses;
CREATE POLICY "Users can read own or connected memberships"
  ON public.user_businesses FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'::public.business_type))
    OR business_id IN (SELECT public.my_manufacturer_distributor_ids())
    OR business_id IN (SELECT public.my_manufacturer_dealer_ids())
    OR business_id IN (SELECT public.my_distributor_dealer_ids())
  );

-- 3d. public.user_kyc (SELECT & UPDATE)
DROP POLICY IF EXISTS "Users can read own KYC" ON public.user_kyc;
DROP POLICY IF EXISTS "Manufacturers can read connected users KYC" ON public.user_kyc;
CREATE POLICY "Users can read own or connected KYC"
  ON public.user_kyc FOR SELECT
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR public.is_manufacturer_of_user(user_id)
  );

DROP POLICY IF EXISTS "Users can resubmit own KYC" ON public.user_kyc;
DROP POLICY IF EXISTS "Manufacturers can review connected users KYC" ON public.user_kyc;
CREATE POLICY "Users can resubmit own or review connected KYC"
  ON public.user_kyc FOR UPDATE
  TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR public.is_manufacturer_of_user(user_id)
  )
  WITH CHECK (
    (
      user_id = (SELECT auth.uid())
      AND status = 'SUBMITTED'::public.kyc_status
      AND reviewed_by IS NULL
      AND reviewed_at IS NULL
    )
    OR public.is_manufacturer_of_user(user_id)
  );

-- 3e. public.orders (UPDATE)
DROP POLICY IF EXISTS "Manufacturers can update distributor orders for their business" ON public.orders;
DROP POLICY IF EXISTS "Distributors can update carpenter orders for their business" ON public.orders;
DROP POLICY IF EXISTS "Dealers can update carpenter orders for their business" ON public.orders;
CREATE POLICY "Role owners can update their actionable orders"
  ON public.orders FOR UPDATE
  TO authenticated
  USING (
    (
      order_type = 'DISTRIBUTOR'::public.order_type
      AND manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'::public.business_type))
    )
    OR (
      distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'::public.business_type))
      AND (
        (order_type = 'CARPENTER'::public.order_type AND dealer_business_id IS NULL)
        OR order_type = 'DEALER'::public.order_type
      )
    )
    OR (
      order_type = 'CARPENTER'::public.order_type
      AND dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'::public.business_type))
    )
  )
  WITH CHECK (
    (
      order_type = 'DISTRIBUTOR'::public.order_type
      AND manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'::public.business_type))
    )
    OR (
      distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'::public.business_type))
      AND (
        (order_type = 'CARPENTER'::public.order_type AND dealer_business_id IS NULL)
        OR order_type = 'DEALER'::public.order_type
      )
    )
    OR (
      order_type = 'CARPENTER'::public.order_type
      AND dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'::public.business_type))
    )
  );
