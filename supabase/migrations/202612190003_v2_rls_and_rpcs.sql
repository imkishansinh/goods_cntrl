-- v2 Phase 1c: RLS Policies, Storage Access Control & Atomic v2 RPC Functions
-- Strict Privacy Invariant: Distributors and Dealers have ZERO access to guests, order_guests, and reward_* tables.

-- ============================================================================
-- 1. Non-Recursive SECURITY DEFINER Helper Functions
-- ============================================================================

CREATE OR REPLACE FUNCTION public.my_owned_business_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ub.business_id
  FROM public.user_businesses ub
  JOIN public.businesses b ON b.id = ub.business_id
  WHERE ub.user_id = (select auth.uid())
    AND ub.access_status = 'ACTIVE'
    AND ub.user_role IN ('MO', 'DO', 'DLO')
    AND b.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.my_dealer_distributor_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dd.distributor_business_id
  FROM public.distributor_dealers dd
  WHERE dd.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'));
$$;

CREATE OR REPLACE FUNCTION public.my_distributor_dealer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dd.dealer_business_id
  FROM public.distributor_dealers dd
  WHERE dd.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'));
$$;

CREATE OR REPLACE FUNCTION public.my_carpenter_dealer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dc.dealer_business_id
  FROM public.dealer_carpenters dc
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.my_carpenter_via_dealer_distributor_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dd.distributor_business_id
  FROM public.dealer_carpenters dc
  JOIN public.distributor_dealers dd ON dd.dealer_business_id = dc.dealer_business_id
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE'
    AND dd.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.my_manufacturer_dealer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dd.dealer_business_id
  FROM public.distributor_dealers dd
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dd.distributor_business_id
  WHERE md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'));
$$;

CREATE OR REPLACE FUNCTION public.my_visible_manufacturer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  -- Own manufacturer businesses
  SELECT id FROM public.my_active_business_ids_by_type('MANUFACTURER') AS id
  UNION
  -- Connected manufacturers for my distributor businesses
  SELECT md.manufacturer_business_id
  FROM public.manufacturer_distributors md
  WHERE md.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    AND md.status = 'ACTIVE'
  UNION
  -- Connected manufacturers for my dealer businesses (via active distributor connections)
  SELECT md.manufacturer_business_id
  FROM public.distributor_dealers dd
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dd.distributor_business_id
  WHERE dd.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
    AND dd.status = 'ACTIVE'
    AND md.status = 'ACTIVE'
  UNION
  -- Connected manufacturers via my carpenter -> distributor connections
  SELECT md.manufacturer_business_id
  FROM public.distributor_carpenters dc
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dc.distributor_business_id
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE'
    AND md.status = 'ACTIVE'
  UNION
  -- Connected manufacturers via my carpenter -> dealer -> distributor connections
  SELECT md.manufacturer_business_id
  FROM public.dealer_carpenters dc
  JOIN public.distributor_dealers dd
    ON dd.dealer_business_id = dc.dealer_business_id
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dd.distributor_business_id
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE'
    AND dd.status = 'ACTIVE'
    AND md.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.is_manufacturer_of_user(target_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    -- Target is member of a distributor connected to my manufacturer
    SELECT 1
    FROM public.user_businesses ub
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = ub.business_id
    WHERE ub.user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is member of a dealer connected via a distributor of my manufacturer
    SELECT 1
    FROM public.user_businesses ub
    JOIN public.distributor_dealers dd ON dd.dealer_business_id = ub.business_id
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = dd.distributor_business_id
    WHERE ub.user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is a carpenter connected to a distributor of my manufacturer
    SELECT 1
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = dc.distributor_business_id
    WHERE dc.carpenter_user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is a carpenter connected to a dealer of a distributor of my manufacturer
    SELECT 1
    FROM public.dealer_carpenters dc
    JOIN public.distributor_dealers dd ON dd.dealer_business_id = dc.dealer_business_id
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = dd.distributor_business_id
    WHERE dc.carpenter_user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is a colleague in the same manufacturer business
    SELECT 1
    FROM public.user_businesses ub
    WHERE ub.user_id = target_user_id
      AND ub.business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  );
$$;

CREATE OR REPLACE FUNCTION public.is_distributor_of_user(target_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    -- Member of a dealer connected to my distributor
    SELECT 1
    FROM public.user_businesses ub
    JOIN public.distributor_dealers dd ON dd.dealer_business_id = ub.business_id
    WHERE ub.user_id = target_user_id
      AND dd.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  OR EXISTS (
    -- Direct carpenter of my distributor
    SELECT 1
    FROM public.distributor_carpenters dc
    WHERE dc.carpenter_user_id = target_user_id
      AND dc.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  OR EXISTS (
    -- Carpenter connected via a dealer of my distributor
    SELECT 1
    FROM public.dealer_carpenters dc
    JOIN public.distributor_dealers dd ON dd.dealer_business_id = dc.dealer_business_id
    WHERE dc.carpenter_user_id = target_user_id
      AND dd.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  OR EXISTS (
    -- Carpenter on any order routed through my distributor
    SELECT 1
    FROM public.orders o
    WHERE o.carpenter_user_id = target_user_id
      AND o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  );
$$;

CREATE OR REPLACE FUNCTION public.is_dealer_of_carpenter(target_carpenter_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.dealer_carpenters dc
    WHERE dc.carpenter_user_id = target_carpenter_id
      AND dc.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
  )
  OR EXISTS (
    SELECT 1
    FROM public.orders o
    WHERE o.carpenter_user_id = target_carpenter_id
      AND o.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
  );
$$;

CREATE OR REPLACE FUNCTION public.can_read_business_card(p_object_name text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    (storage.foldername(p_object_name))[1] = (select auth.uid())::text
    OR EXISTS (
      SELECT 1
      FROM public.businesses b
      WHERE (b.visiting_card_front_path = p_object_name OR b.visiting_card_back_path = p_object_name)
        AND (
          b.id IN (SELECT public.my_all_business_ids())
          OR b.id IN (SELECT public.my_manufacturer_distributor_ids())
          OR b.id IN (SELECT public.my_manufacturer_dealer_ids())
          OR b.id IN (SELECT public.my_distributor_manufacturer_ids())
          OR b.id IN (SELECT public.my_distributor_dealer_ids())
          OR b.id IN (SELECT public.my_dealer_distributor_ids())
          OR b.id IN (SELECT public.my_carpenter_distributor_ids())
          OR b.id IN (SELECT public.my_carpenter_dealer_ids())
          OR b.id IN (SELECT public.my_visible_manufacturer_ids())
        )
    );
$$;

REVOKE ALL ON FUNCTION public.my_dealer_distributor_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_distributor_dealer_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_carpenter_dealer_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_carpenter_via_dealer_distributor_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_manufacturer_dealer_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_distributor_of_user(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_dealer_of_carpenter(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_read_business_card(text) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.my_dealer_distributor_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_distributor_dealer_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_carpenter_dealer_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_carpenter_via_dealer_distributor_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_manufacturer_dealer_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_distributor_of_user(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_dealer_of_carpenter(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_read_business_card(text) TO authenticated;

-- ============================================================================
-- 2. Updated & New RLS Policies (Zero-DROP via ALTER POLICY + CREATE POLICY)
-- ============================================================================

-- PROFILES: Extend Distributor read policy to include Dealers reading their Carpenters & Distributors reading connected Dealers
ALTER POLICY "Distributors can read connected carpenters profiles"
  ON public.profiles
  USING (
    public.is_distributor_of_user(id)
    OR public.is_dealer_of_carpenter(id)
  );

-- BUSINESSES: Extend connected businesses read policy across all 4 tiers
ALTER POLICY "Users can read connected businesses"
  ON public.businesses
  USING (
    id IN (SELECT public.my_manufacturer_distributor_ids())
    OR id IN (SELECT public.my_manufacturer_dealer_ids())
    OR id IN (SELECT public.my_distributor_manufacturer_ids())
    OR id IN (SELECT public.my_distributor_dealer_ids())
    OR id IN (SELECT public.my_dealer_distributor_ids())
    OR id IN (SELECT public.my_carpenter_distributor_ids())
    OR id IN (SELECT public.my_carpenter_dealer_ids())
    OR id IN (SELECT public.my_visible_manufacturer_ids())
  );

-- USER_BUSINESSES: Allow Manufacturers to read Dealer memberships and Distributors to read connected Dealer memberships
ALTER POLICY "Manufacturers can read connected distributor memberships"
  ON public.user_businesses
  USING (
    business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR business_id IN (SELECT public.my_manufacturer_distributor_ids())
    OR business_id IN (SELECT public.my_manufacturer_dealer_ids())
    OR business_id IN (SELECT public.my_distributor_dealer_ids())
  );

-- MANUFACTURER_DISTRIBUTORS: Allow Dealers and Dealer-connected Carpenters to read active upstream connections
ALTER POLICY "Manufacturers and Distributors can read their connections"
  ON public.manufacturer_distributors
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (SELECT public.my_dealer_distributor_ids())
    OR distributor_business_id IN (SELECT public.my_carpenter_distributor_ids())
    OR distributor_business_id IN (SELECT public.my_carpenter_via_dealer_distributor_ids())
  );

-- DISTRIBUTOR_DEALERS (New Table)
CREATE POLICY "dist_deal_select"
  ON public.distributor_dealers FOR SELECT
  TO authenticated
  USING (
    dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (SELECT public.my_manufacturer_distributor_ids())
    OR dealer_business_id IN (SELECT public.my_carpenter_dealer_ids())
  );

CREATE POLICY "dist_deal_distributor_update"
  ON public.distributor_dealers FOR UPDATE
  TO authenticated
  USING (
    distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  WITH CHECK (
    distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  );

-- DEALER_CARPENTERS (New Table)
CREATE POLICY "deal_carp_select"
  ON public.dealer_carpenters FOR SELECT
  TO authenticated
  USING (
    carpenter_user_id = (select auth.uid())
    OR dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
    OR dealer_business_id IN (SELECT public.my_distributor_dealer_ids())
    OR dealer_business_id IN (SELECT public.my_manufacturer_dealer_ids())
  );

-- ORDERS: 4-tier visibility & strict single-owner actionability
ALTER POLICY "Participants can read relevant orders"
  ON public.orders
  USING (
    carpenter_user_id = (select auth.uid())
    OR manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
  );

ALTER POLICY "Distributors can update carpenter orders for their business"
  ON public.orders
  USING (
    distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    AND (
      (order_type = 'CARPENTER' AND dealer_business_id IS NULL)
      OR order_type = 'DEALER'
    )
  )
  WITH CHECK (
    distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    AND (
      (order_type = 'CARPENTER' AND dealer_business_id IS NULL)
      OR order_type = 'DEALER'
    )
  );

CREATE POLICY "Dealers can update carpenter orders for their business"
  ON public.orders FOR UPDATE
  TO authenticated
  USING (
    order_type = 'CARPENTER'
    AND dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
  )
  WITH CHECK (
    order_type = 'CARPENTER'
    AND dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
  );

-- ORDER_ITEMS & ORDER_STATUS_HISTORY: Include Dealer participants
ALTER POLICY "Participants can read order items"
  ON public.order_items
  USING (
    EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = order_id
        AND (
          o.carpenter_user_id = (select auth.uid())
          OR o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
          OR o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
          OR o.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
        )
    )
  );

ALTER POLICY "Participants can read order status history"
  ON public.order_status_history
  USING (
    EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = order_id
        AND (
          o.carpenter_user_id = (select auth.uid())
          OR o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
          OR o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
          OR o.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
        )
    )
  );

-- MANUFACTURER_ORDER_OFFERS & SLABS (New Tables)
CREATE POLICY "select_visible_mfg_order_offers"
  ON public.manufacturer_order_offers FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR (
      is_enabled = true
      AND manufacturer_business_id IN (SELECT public.my_visible_manufacturer_ids())
    )
  );

CREATE POLICY "select_visible_mfg_order_offer_slabs"
  ON public.manufacturer_order_offer_slabs FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR EXISTS (
      SELECT 1
      FROM public.manufacturer_order_offers o
      WHERE o.manufacturer_business_id = manufacturer_order_offer_slabs.manufacturer_business_id
        AND o.is_enabled = true
        AND o.manufacturer_business_id IN (SELECT public.my_visible_manufacturer_ids())
    )
  );

-- STORAGE.OBJECTS Policies for 'business-cards'
CREATE POLICY "business_cards_partner_read"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'business-cards'
    AND public.can_read_business_card(name)
  );

CREATE POLICY "business_cards_user_insert"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'business-cards'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "business_cards_user_update"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'business-cards'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  )
  WITH CHECK (
    bucket_id = 'business-cards'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "business_cards_user_delete"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'business-cards'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ============================================================================
-- 3. Updated & New Atomic v2 RPC Functions
-- ============================================================================

-- 3.1 Update get_order_status_history to allow Dealer participants
CREATE OR REPLACE FUNCTION public.get_order_status_history(p_order_id uuid)
RETURNS TABLE (
  id uuid,
  order_id uuid,
  from_status public.order_status,
  to_status public.order_status,
  changed_by_user_id uuid,
  changed_by_name text,
  changed_by_user_type public.user_type,
  note text,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (select auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.orders o
    WHERE o.id = p_order_id
      AND (
        o.carpenter_user_id = (select auth.uid())
        OR o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
        OR o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
        OR o.dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))
      )
  ) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  SELECT
    h.id,
    h.order_id,
    h.from_status,
    h.to_status,
    h.changed_by_user_id,
    NULLIF(trim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), '') AS changed_by_name,
    p.user_type AS changed_by_user_type,
    h.note,
    h.created_at
  FROM public.order_status_history h
  LEFT JOIN public.profiles p ON p.id = h.changed_by_user_id
  WHERE h.order_id = p_order_id
  ORDER BY h.created_at ASC;
END;
$$;

-- 3.2 Update validate_invite_code for MANUFACTURER, DISTRIBUTOR, and DEALER codes
CREATE OR REPLACE FUNCTION public.validate_invite_code(p_code text)
RETURNS TABLE (
  business_id uuid,
  business_name text,
  business_type public.business_type,
  effective_kyc_policy public.kyc_policy
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN QUERY
  SELECT
    b.id,
    b.business_name,
    b.business_type,
    CASE
      WHEN b.business_type = 'MANUFACTURER' THEN b.kyc_policy
      WHEN b.business_type = 'DISTRIBUTOR' THEN COALESCE(
        (
          SELECT
            CASE
              WHEN bool_or(m.kyc_policy = 'MANDATORY') THEN 'MANDATORY'::public.kyc_policy
              WHEN bool_or(m.kyc_policy = 'OPTIONAL') THEN 'OPTIONAL'::public.kyc_policy
              ELSE 'DISABLED'::public.kyc_policy
            END
          FROM public.manufacturer_distributors md
          JOIN public.businesses m ON m.id = md.manufacturer_business_id
          WHERE md.distributor_business_id = b.id
            AND md.status = 'ACTIVE'
            AND m.status = 'ACTIVE'
        ),
        'OPTIONAL'::public.kyc_policy
      )
      ELSE COALESCE(
        (
          SELECT
            CASE
              WHEN bool_or(m.kyc_policy = 'MANDATORY') THEN 'MANDATORY'::public.kyc_policy
              WHEN bool_or(m.kyc_policy = 'OPTIONAL') THEN 'OPTIONAL'::public.kyc_policy
              ELSE 'DISABLED'::public.kyc_policy
            END
          FROM public.distributor_dealers dd
          JOIN public.manufacturer_distributors md
            ON md.distributor_business_id = dd.distributor_business_id
          JOIN public.businesses m ON m.id = md.manufacturer_business_id
          WHERE dd.dealer_business_id = b.id
            AND dd.status = 'ACTIVE'
            AND md.status = 'ACTIVE'
            AND m.status = 'ACTIVE'
        ),
        'OPTIONAL'::public.kyc_policy
      )
    END AS effective_kyc_policy
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_code))
    AND b.status = 'ACTIVE'
  LIMIT 1;
END;
$$;

-- 3.3 Update get_my_kyc_context for DISTRIBUTOR, DEALER, and CARPENTER (direct or via Dealer)
CREATE OR REPLACE FUNCTION public.get_my_kyc_context()
RETURNS TABLE (
  effective_kyc_policy public.kyc_policy,
  user_id uuid,
  aadhaar_number text,
  document_type public.kyc_document_type,
  front_storage_path text,
  back_storage_path text,
  pdf_storage_path text,
  consent_accepted_at timestamptz,
  status public.kyc_status,
  rejection_reason text,
  submitted_at timestamptz,
  reviewed_by uuid,
  reviewed_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (select auth.uid());
  v_user_type public.user_type;
  v_policy public.kyc_policy := 'DISABLED';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT p.user_type INTO v_user_type FROM public.profiles p WHERE p.id = v_uid;

  IF v_user_type IN ('DISTRIBUTOR', 'DEALER', 'CARPENTER') THEN
    SELECT
      CASE
        WHEN bool_or(m.kyc_policy = 'MANDATORY') THEN 'MANDATORY'::public.kyc_policy
        WHEN bool_or(m.kyc_policy = 'OPTIONAL') THEN 'OPTIONAL'::public.kyc_policy
        ELSE 'DISABLED'::public.kyc_policy
      END
    INTO v_policy
    FROM public.businesses m
    WHERE m.id IN (SELECT public.my_visible_manufacturer_ids())
      AND m.status = 'ACTIVE';
  END IF;

  v_policy := COALESCE(v_policy, 'DISABLED'::public.kyc_policy);

  RETURN QUERY
  SELECT
    v_policy AS effective_kyc_policy,
    k.user_id,
    k.aadhaar_number,
    k.document_type,
    k.front_storage_path,
    k.back_storage_path,
    k.pdf_storage_path,
    k.consent_accepted_at,
    k.status,
    k.rejection_reason,
    k.submitted_at,
    k.reviewed_by,
    k.reviewed_at
  FROM (SELECT 1) AS dummy
  LEFT JOIN public.user_kyc k ON k.user_id = v_uid;
END;
$$;

-- 3.4 Onboarding v2 RPCs (enforcing Birth Date & Mandatory Business Details)
CREATE OR REPLACE FUNCTION public.complete_manufacturer_onboarding_v2(
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_pincode text,
  p_birth_date date,
  p_business_name text,
  p_business_address text,
  p_business_pincode text,
  p_business_short_code text,
  p_gst_number text,
  p_latitude double precision,
  p_longitude double precision,
  p_visiting_card_front_path text,
  p_visiting_card_back_path text,
  p_nick_name text DEFAULT NULL,
  p_anniversary_date date DEFAULT NULL,
  p_photo_url text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (select auth.uid());
  v_email text;
  v_business_id uuid;
  v_short text := upper(trim(COALESCE(p_business_short_code, '')));
  v_gst text := upper(trim(COALESCE(p_gst_number, '')));
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF p_birth_date IS NULL THEN
    RAISE EXCEPTION 'Birth date is required';
  END IF;
  IF v_short !~ '^[A-Z0-9]{3,5}$' THEN
    RAISE EXCEPTION 'Business short code must be 3 to 5 alphanumeric characters';
  END IF;
  IF v_gst !~ '^[A-Z0-9]{15}$' THEN
    RAISE EXCEPTION 'GST number must be 15 alphanumeric characters';
  END IF;
  IF p_latitude IS NULL OR p_longitude IS NULL THEN
    RAISE EXCEPTION 'Current GPS location is required';
  END IF;
  IF NULLIF(trim(COALESCE(p_visiting_card_front_path, '')), '') IS NULL
     OR NULLIF(trim(COALESCE(p_visiting_card_back_path, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Visiting card front and back photos are required';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    birth_date, anniversary_date, photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    p_birth_date, p_anniversary_date, NULLIF(trim(p_photo_url), ''), 'MANUFACTURER', 'PENDING'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    birth_date = EXCLUDED.birth_date,
    anniversary_date = EXCLUDED.anniversary_date,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.businesses (
    business_name, business_type, status, address, pincode,
    short_code, gst_number, latitude, longitude, location_captured_at,
    visiting_card_front_path, visiting_card_back_path, created_by
  ) VALUES (
    trim(p_business_name), 'MANUFACTURER', 'PENDING',
    NULLIF(trim(p_business_address), ''), NULLIF(trim(p_business_pincode), ''),
    v_short, v_gst, p_latitude, p_longitude, now(),
    trim(p_visiting_card_front_path), trim(p_visiting_card_back_path), v_user_id
  )
  RETURNING id INTO v_business_id;

  INSERT INTO public.user_businesses (
    user_id, business_id, user_role, access_status
  ) VALUES (
    v_user_id, v_business_id, 'MO', 'PENDING'
  );

  RETURN v_business_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_distributor_onboarding_v2(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_pincode text,
  p_birth_date date,
  p_business_name text,
  p_business_address text,
  p_business_pincode text,
  p_business_short_code text,
  p_gst_number text,
  p_latitude double precision,
  p_longitude double precision,
  p_visiting_card_front_path text,
  p_visiting_card_back_path text,
  p_nick_name text DEFAULT NULL,
  p_anniversary_date date DEFAULT NULL,
  p_photo_url text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (select auth.uid());
  v_email text;
  v_mfg_business_id uuid;
  v_dist_business_id uuid;
  v_short text := upper(trim(COALESCE(p_business_short_code, '')));
  v_gst text := upper(trim(COALESCE(p_gst_number, '')));
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF p_birth_date IS NULL THEN
    RAISE EXCEPTION 'Birth date is required';
  END IF;
  IF v_short !~ '^[A-Z0-9]{3,5}$' THEN
    RAISE EXCEPTION 'Business short code must be 3 to 5 alphanumeric characters';
  END IF;
  IF v_gst !~ '^[A-Z0-9]{15}$' THEN
    RAISE EXCEPTION 'GST number must be 15 alphanumeric characters';
  END IF;
  IF p_latitude IS NULL OR p_longitude IS NULL THEN
    RAISE EXCEPTION 'Current GPS location is required';
  END IF;
  IF NULLIF(trim(COALESCE(p_visiting_card_front_path, '')), '') IS NULL
     OR NULLIF(trim(COALESCE(p_visiting_card_back_path, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Visiting card front and back photos are required';
  END IF;

  SELECT b.id INTO v_mfg_business_id
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_invite_code))
    AND b.business_type = 'MANUFACTURER'
    AND b.status = 'ACTIVE'
  LIMIT 1;

  IF v_mfg_business_id IS NULL THEN
    RAISE EXCEPTION 'Invalid or inactive Manufacturer invite code';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    birth_date, anniversary_date, photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    p_birth_date, p_anniversary_date, NULLIF(trim(p_photo_url), ''), 'DISTRIBUTOR', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    birth_date = EXCLUDED.birth_date,
    anniversary_date = EXCLUDED.anniversary_date,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.businesses (
    business_name, business_type, status, address, pincode,
    short_code, gst_number, latitude, longitude, location_captured_at,
    visiting_card_front_path, visiting_card_back_path, created_by
  ) VALUES (
    trim(p_business_name), 'DISTRIBUTOR', 'ACTIVE',
    NULLIF(trim(p_business_address), ''), NULLIF(trim(p_business_pincode), ''),
    v_short, v_gst, p_latitude, p_longitude, now(),
    trim(p_visiting_card_front_path), trim(p_visiting_card_back_path), v_user_id
  )
  RETURNING id INTO v_dist_business_id;

  INSERT INTO public.user_businesses (
    user_id, business_id, user_role, access_status
  ) VALUES (
    v_user_id, v_dist_business_id, 'DO', 'ACTIVE'
  );

  INSERT INTO public.manufacturer_distributors (
    manufacturer_business_id, distributor_business_id, status, invited_by
  ) VALUES (
    v_mfg_business_id, v_dist_business_id, 'PENDING', v_user_id
  );

  RETURN v_dist_business_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_dealer_onboarding(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_pincode text,
  p_birth_date date,
  p_business_name text,
  p_business_address text,
  p_business_pincode text,
  p_business_short_code text,
  p_gst_number text,
  p_latitude double precision,
  p_longitude double precision,
  p_visiting_card_front_path text,
  p_visiting_card_back_path text,
  p_nick_name text DEFAULT NULL,
  p_anniversary_date date DEFAULT NULL,
  p_photo_url text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (select auth.uid());
  v_email text;
  v_dist_business_id uuid;
  v_dealer_business_id uuid;
  v_short text := upper(trim(COALESCE(p_business_short_code, '')));
  v_gst text := upper(trim(COALESCE(p_gst_number, '')));
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF p_birth_date IS NULL THEN
    RAISE EXCEPTION 'Birth date is required';
  END IF;
  IF v_short !~ '^[A-Z0-9]{3,5}$' THEN
    RAISE EXCEPTION 'Business short code must be 3 to 5 alphanumeric characters';
  END IF;
  IF v_gst !~ '^[A-Z0-9]{15}$' THEN
    RAISE EXCEPTION 'GST number must be 15 alphanumeric characters';
  END IF;
  IF p_latitude IS NULL OR p_longitude IS NULL THEN
    RAISE EXCEPTION 'Current GPS location is required';
  END IF;
  IF NULLIF(trim(COALESCE(p_visiting_card_front_path, '')), '') IS NULL
     OR NULLIF(trim(COALESCE(p_visiting_card_back_path, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Visiting card front and back photos are required';
  END IF;

  SELECT b.id INTO v_dist_business_id
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_invite_code))
    AND b.business_type = 'DISTRIBUTOR'
    AND b.status = 'ACTIVE'
  LIMIT 1;

  IF v_dist_business_id IS NULL THEN
    RAISE EXCEPTION 'Invalid or inactive Distributor invite code';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    birth_date, anniversary_date, photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    p_birth_date, p_anniversary_date, NULLIF(trim(p_photo_url), ''), 'DEALER', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    birth_date = EXCLUDED.birth_date,
    anniversary_date = EXCLUDED.anniversary_date,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.businesses (
    business_name, business_type, status, address, pincode,
    short_code, gst_number, latitude, longitude, location_captured_at,
    visiting_card_front_path, visiting_card_back_path, created_by
  ) VALUES (
    trim(p_business_name), 'DEALER', 'ACTIVE',
    NULLIF(trim(p_business_address), ''), NULLIF(trim(p_business_pincode), ''),
    v_short, v_gst, p_latitude, p_longitude, now(),
    trim(p_visiting_card_front_path), trim(p_visiting_card_back_path), v_user_id
  )
  RETURNING id INTO v_dealer_business_id;

  INSERT INTO public.user_businesses (
    user_id, business_id, user_role, access_status
  ) VALUES (
    v_user_id, v_dealer_business_id, 'DLO', 'ACTIVE'
  );

  INSERT INTO public.distributor_dealers (
    distributor_business_id, dealer_business_id, status, invited_by
  ) VALUES (
    v_dist_business_id, v_dealer_business_id, 'PENDING', v_user_id
  );

  RETURN v_dealer_business_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_carpenter_onboarding_v2(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_pincode text,
  p_birth_date date,
  p_nick_name text DEFAULT NULL,
  p_anniversary_date date DEFAULT NULL,
  p_photo_url text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (select auth.uid());
  v_email text;
  v_partner_business_id uuid;
  v_partner_type public.business_type;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF p_birth_date IS NULL THEN
    RAISE EXCEPTION 'Birth date is required';
  END IF;

  SELECT b.id, b.business_type
  INTO v_partner_business_id, v_partner_type
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_invite_code))
    AND b.business_type IN ('DISTRIBUTOR', 'DEALER')
    AND b.status = 'ACTIVE'
  LIMIT 1;

  IF v_partner_business_id IS NULL THEN
    RAISE EXCEPTION 'Invalid or inactive Distributor / Dealer invite code';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    birth_date, anniversary_date, photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    p_birth_date, p_anniversary_date, NULLIF(trim(p_photo_url), ''), 'CARPENTER', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    birth_date = EXCLUDED.birth_date,
    anniversary_date = EXCLUDED.anniversary_date,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  IF v_partner_type = 'DISTRIBUTOR' THEN
    INSERT INTO public.distributor_carpenters (
      distributor_business_id, carpenter_user_id, status, invited_by
    ) VALUES (
      v_partner_business_id, v_user_id, 'ACTIVE', v_user_id
    )
    ON CONFLICT (distributor_business_id, carpenter_user_id) DO NOTHING;
  ELSE
    INSERT INTO public.dealer_carpenters (
      dealer_business_id, carpenter_user_id, status, invited_by
    ) VALUES (
      v_partner_business_id, v_user_id, 'ACTIVE', v_user_id
    )
    ON CONFLICT (dealer_business_id, carpenter_user_id) DO NOTHING;
  END IF;

  RETURN v_partner_business_id;
END;
$$;

-- 3.5 Connect Existing Distributor, Dealer, or Carpenter to an Additional Business
CREATE OR REPLACE FUNCTION public.connect_business_by_code(p_invite_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := (select auth.uid());
  v_user_type public.user_type;
  v_target_business_id uuid;
  v_target_business_type public.business_type;
  v_my_business_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT user_type INTO v_user_type FROM public.profiles WHERE id = v_user_id;

  SELECT b.id, b.business_type
  INTO v_target_business_id, v_target_business_type
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_invite_code))
    AND b.status = 'ACTIVE'
  LIMIT 1;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Invalid or inactive invite code';
  END IF;

  IF v_user_type = 'DISTRIBUTOR' AND v_target_business_type = 'MANUFACTURER' THEN
    SELECT ub.business_id INTO v_my_business_id
    FROM public.user_businesses ub
    JOIN public.businesses b ON b.id = ub.business_id
    WHERE ub.user_id = v_user_id
      AND ub.access_status = 'ACTIVE'
      AND b.business_type = 'DISTRIBUTOR'
    LIMIT 1;

    IF v_my_business_id IS NULL THEN
      RAISE EXCEPTION 'Active distributor business not found';
    END IF;

    INSERT INTO public.manufacturer_distributors (
      manufacturer_business_id, distributor_business_id, status, invited_by
    ) VALUES (
      v_target_business_id, v_my_business_id, 'PENDING', v_user_id
    )
    ON CONFLICT (manufacturer_business_id, distributor_business_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSIF v_user_type = 'DEALER' AND v_target_business_type = 'DISTRIBUTOR' THEN
    SELECT ub.business_id INTO v_my_business_id
    FROM public.user_businesses ub
    JOIN public.businesses b ON b.id = ub.business_id
    WHERE ub.user_id = v_user_id
      AND ub.access_status = 'ACTIVE'
      AND b.business_type = 'DEALER'
    LIMIT 1;

    IF v_my_business_id IS NULL THEN
      RAISE EXCEPTION 'Active dealer business not found';
    END IF;

    INSERT INTO public.distributor_dealers (
      distributor_business_id, dealer_business_id, status, invited_by
    ) VALUES (
      v_target_business_id, v_my_business_id, 'PENDING', v_user_id
    )
    ON CONFLICT (distributor_business_id, dealer_business_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSIF v_user_type = 'CARPENTER' AND v_target_business_type = 'DISTRIBUTOR' THEN
    INSERT INTO public.distributor_carpenters (
      distributor_business_id, carpenter_user_id, status, invited_by
    ) VALUES (
      v_target_business_id, v_user_id, 'ACTIVE', v_user_id
    )
    ON CONFLICT (distributor_business_id, carpenter_user_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSIF v_user_type = 'CARPENTER' AND v_target_business_type = 'DEALER' THEN
    INSERT INTO public.dealer_carpenters (
      dealer_business_id, carpenter_user_id, status, invited_by
    ) VALUES (
      v_target_business_id, v_user_id, 'ACTIVE', v_user_id
    )
    ON CONFLICT (dealer_business_id, carpenter_user_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSE
    RAISE EXCEPTION 'Invite code is not compatible with your account role';
  END IF;
END;
$$;

-- 3.6 Update Business Details (for Business Owners MO, DO, DLO)
CREATE OR REPLACE FUNCTION public.update_business_details_v2(
  p_business_id uuid,
  p_business_name text,
  p_address text,
  p_pincode text,
  p_short_code text,
  p_gst_number text,
  p_latitude double precision DEFAULT NULL,
  p_longitude double precision DEFAULT NULL,
  p_visiting_card_front_path text DEFAULT NULL,
  p_visiting_card_back_path text DEFAULT NULL
)
RETURNS public.businesses
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_short text := upper(trim(COALESCE(p_short_code, '')));
  v_gst text := upper(trim(COALESCE(p_gst_number, '')));
  v_row public.businesses;
BEGIN
  IF NOT (p_business_id IN (SELECT public.my_owned_business_ids())) THEN
    RAISE EXCEPTION 'Unauthorized: only active business owners can update business details';
  END IF;
  IF v_short !~ '^[A-Z0-9]{3,5}$' THEN
    RAISE EXCEPTION 'Business short code must be 3 to 5 alphanumeric characters';
  END IF;
  IF v_gst !~ '^[A-Z0-9]{15}$' THEN
    RAISE EXCEPTION 'GST number must be 15 alphanumeric characters';
  END IF;

  UPDATE public.businesses
  SET
    business_name = trim(p_business_name),
    address = NULLIF(trim(COALESCE(p_address, '')), ''),
    pincode = NULLIF(trim(COALESCE(p_pincode, '')), ''),
    short_code = v_short,
    gst_number = v_gst,
    latitude = COALESCE(p_latitude, latitude),
    longitude = COALESCE(p_longitude, longitude),
    location_captured_at = CASE
      WHEN p_latitude IS NOT NULL AND p_longitude IS NOT NULL THEN now()
      ELSE location_captured_at
    END,
    visiting_card_front_path = COALESCE(NULLIF(trim(COALESCE(p_visiting_card_front_path, '')), ''), visiting_card_front_path),
    visiting_card_back_path = COALESCE(NULLIF(trim(COALESCE(p_visiting_card_back_path, '')), ''), visiting_card_back_path)
  WHERE id = p_business_id
  RETURNING * INTO v_row;

  RETURN v_row;
END;
$$;

-- 3.7 Create Carpenter Order v2 (Mandatory Guest on Carpenter Self-Order; Supports Distributor & Dealer routing)
CREATE OR REPLACE FUNCTION public.create_order_with_items_v2(
  p_manufacturer_business_id uuid,
  p_carpenter_user_id uuid,
  p_items jsonb,
  p_distributor_business_id uuid DEFAULT NULL,
  p_dealer_business_id uuid DEFAULT NULL,
  p_notes text DEFAULT NULL,
  p_guest_name text DEFAULT NULL,
  p_guest_mobile text DEFAULT NULL,
  p_guest_address text DEFAULT NULL,
  p_guest_notes text DEFAULT NULL,
  p_guest_pincode text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid := (select auth.uid());
  v_caller_type public.user_type;
  v_mfg_kyc_policy public.kyc_policy;
  v_caller_kyc_status public.kyc_status;
  v_resolved_dist_id uuid := p_distributor_business_id;
  v_order_id uuid;
  v_guest_id uuid;
  v_item jsonb;
  v_product_id uuid;
  v_qty numeric(10, 2);
BEGIN
  IF v_caller_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Order must include at least one item';
  END IF;

  SELECT user_type INTO v_caller_type FROM public.profiles WHERE id = v_caller_id;

  -- Resolve & verify upstream Distributor <-> Manufacturer chain
  IF p_dealer_business_id IS NOT NULL THEN
    IF v_resolved_dist_id IS NULL THEN
      SELECT dd.distributor_business_id INTO v_resolved_dist_id
      FROM public.distributor_dealers dd
      JOIN public.manufacturer_distributors md
        ON md.distributor_business_id = dd.distributor_business_id
      WHERE dd.dealer_business_id = p_dealer_business_id
        AND dd.status = 'ACTIVE'
        AND md.manufacturer_business_id = p_manufacturer_business_id
        AND md.status = 'ACTIVE'
      ORDER BY dd.created_at ASC
      LIMIT 1;
    ELSE
      IF NOT EXISTS (
        SELECT 1
        FROM public.distributor_dealers dd
        WHERE dd.dealer_business_id = p_dealer_business_id
          AND dd.distributor_business_id = v_resolved_dist_id
          AND dd.status = 'ACTIVE'
      ) THEN
        RAISE EXCEPTION 'Dealer and Distributor are not actively connected';
      END IF;
    END IF;

    IF v_resolved_dist_id IS NULL THEN
      RAISE EXCEPTION 'Selected Dealer has no active Distributor connection for this Manufacturer';
    END IF;
  END IF;

  IF v_resolved_dist_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.manufacturer_distributors md
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
      AND md.distributor_business_id = v_resolved_dist_id
      AND md.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Manufacturer and Distributor are not actively connected';
  END IF;

  -- Enforce Manufacturer MANDATORY KYC policy
  SELECT b.kyc_policy INTO v_mfg_kyc_policy
  FROM public.businesses b
  WHERE b.id = p_manufacturer_business_id;

  IF v_mfg_kyc_policy = 'MANDATORY' THEN
    SELECT k.status INTO v_caller_kyc_status
    FROM public.user_kyc k
    WHERE k.user_id = v_caller_id;

    IF v_caller_kyc_status IS DISTINCT FROM 'VERIFIED'::public.kyc_status THEN
      RAISE EXCEPTION 'KYC verification by the Manufacturer is required before placing orders';
    END IF;
  END IF;

  -- Role-specific caller & connection checks
  IF v_caller_type = 'CARPENTER' THEN
    IF p_carpenter_user_id <> v_caller_id THEN
      RAISE EXCEPTION 'Carpenters can only place orders for themselves';
    END IF;

    IF p_dealer_business_id IS NOT NULL THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.dealer_carpenters dc
        WHERE dc.dealer_business_id = p_dealer_business_id
          AND dc.carpenter_user_id = v_caller_id
          AND dc.status = 'ACTIVE'
      ) THEN
        RAISE EXCEPTION 'Carpenter is not connected to this Dealer';
      END IF;
    ELSE
      IF NOT EXISTS (
        SELECT 1 FROM public.distributor_carpenters dc
        WHERE dc.distributor_business_id = v_resolved_dist_id
          AND dc.carpenter_user_id = v_caller_id
          AND dc.status = 'ACTIVE'
      ) THEN
        RAISE EXCEPTION 'Carpenter is not connected to this Distributor';
      END IF;
    END IF;

    -- Mandatory Guest details on Carpenter self-placed orders
    IF NULLIF(trim(COALESCE(p_guest_name, '')), '') IS NULL
       OR NULLIF(trim(COALESCE(p_guest_mobile, '')), '') IS NULL
       OR NULLIF(trim(COALESCE(p_guest_address, '')), '') IS NULL
       OR trim(COALESCE(p_guest_pincode, '')) !~ '^[0-9]{6}$' THEN
      RAISE EXCEPTION 'Customer / Guest name, mobile, site address, and 6-digit pincode are required';
    END IF;

  ELSIF v_caller_type = 'DISTRIBUTOR' THEN
    IF p_dealer_business_id IS NOT NULL THEN
      RAISE EXCEPTION 'Distributors place direct carpenter orders without a dealer';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.user_businesses ub
      WHERE ub.user_id = v_caller_id
        AND ub.business_id = v_resolved_dist_id
        AND ub.access_status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'You do not belong to this Distributor business';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.distributor_carpenters dc
      WHERE dc.distributor_business_id = v_resolved_dist_id
        AND dc.carpenter_user_id = p_carpenter_user_id
        AND dc.status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'Selected Carpenter is not connected to your Distributor business';
    END IF;

  ELSIF v_caller_type = 'DEALER' THEN
    IF p_dealer_business_id IS NULL THEN
      RAISE EXCEPTION 'Dealer business ID is required';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.user_businesses ub
      WHERE ub.user_id = v_caller_id
        AND ub.business_id = p_dealer_business_id
        AND ub.access_status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'You do not belong to this Dealer business';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.dealer_carpenters dc
      WHERE dc.dealer_business_id = p_dealer_business_id
        AND dc.carpenter_user_id = p_carpenter_user_id
        AND dc.status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'Selected Carpenter is not connected to your Dealer business';
    END IF;

  ELSE
    RAISE EXCEPTION 'Only Carpenters, Dealers, or Distributors can create carpenter orders';
  END IF;

  INSERT INTO public.orders (
    order_number,
    order_type,
    manufacturer_business_id,
    distributor_business_id,
    dealer_business_id,
    carpenter_user_id,
    placed_by_user_id,
    status,
    notes
  ) VALUES (
    public.generate_order_number_for_type('CARPENTER'::public.order_type),
    'CARPENTER'::public.order_type,
    p_manufacturer_business_id,
    v_resolved_dist_id,
    p_dealer_business_id,
    p_carpenter_user_id,
    v_caller_id,
    'ORDERED',
    NULLIF(trim(p_notes), '')
  )
  RETURNING id INTO v_order_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_product_id := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'quantity')::numeric(10, 2);

    IF NOT EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = v_product_id
        AND p.manufacturer_business_id = p_manufacturer_business_id
        AND p.is_active = true
    ) THEN
      RAISE EXCEPTION 'Product % does not belong to the selected Manufacturer or is inactive', v_product_id;
    END IF;

    INSERT INTO public.order_items (order_id, product_id, quantity, unit_note)
    VALUES (
      v_order_id,
      v_product_id,
      v_qty,
      NULLIF(trim(v_item->>'unit_note'), '')
    );
  END LOOP;

  IF v_caller_type = 'CARPENTER' THEN
    INSERT INTO public.guests (name, mobile, address, pincode, notes, created_by_carpenter_id)
    VALUES (
      trim(p_guest_name),
      trim(p_guest_mobile),
      trim(p_guest_address),
      trim(p_guest_pincode),
      NULLIF(trim(p_guest_notes), ''),
      v_caller_id
    )
    RETURNING id INTO v_guest_id;

    INSERT INTO public.order_guests (order_id, guest_id)
    VALUES (v_order_id, v_guest_id);
  END IF;

  RETURN v_order_id;
END;
$$;

-- 3.8 Create Dealer Stock Order (Dealer -> Distributor, ORD-DL- prefix, actionable by Distributor)
CREATE OR REPLACE FUNCTION public.create_dealer_order_with_items(
  p_manufacturer_business_id uuid,
  p_distributor_business_id uuid,
  p_dealer_business_id uuid,
  p_items jsonb,
  p_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid := (select auth.uid());
  v_caller_type public.user_type;
  v_mfg_kyc_policy public.kyc_policy;
  v_caller_kyc_status public.kyc_status;
  v_order_id uuid;
  v_item jsonb;
  v_product_id uuid;
  v_qty numeric(10, 2);
BEGIN
  IF v_caller_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Order must include at least one item';
  END IF;

  SELECT user_type INTO v_caller_type FROM public.profiles WHERE id = v_caller_id;
  IF v_caller_type <> 'DEALER' THEN
    RAISE EXCEPTION 'Only Dealers can create dealer order requests';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_businesses ub
    WHERE ub.user_id = v_caller_id
      AND ub.business_id = p_dealer_business_id
      AND ub.access_status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'You do not belong to this Dealer business';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.distributor_dealers dd
    WHERE dd.distributor_business_id = p_distributor_business_id
      AND dd.dealer_business_id = p_dealer_business_id
      AND dd.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Dealer and Distributor are not actively connected';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.manufacturer_distributors md
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
      AND md.distributor_business_id = p_distributor_business_id
      AND md.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Distributor is not actively connected to the selected Manufacturer';
  END IF;

  SELECT b.kyc_policy INTO v_mfg_kyc_policy
  FROM public.businesses b
  WHERE b.id = p_manufacturer_business_id;

  IF v_mfg_kyc_policy = 'MANDATORY' THEN
    SELECT k.status INTO v_caller_kyc_status
    FROM public.user_kyc k
    WHERE k.user_id = v_caller_id;

    IF v_caller_kyc_status IS DISTINCT FROM 'VERIFIED'::public.kyc_status THEN
      RAISE EXCEPTION 'KYC verification by the Manufacturer is required before placing orders';
    END IF;
  END IF;

  INSERT INTO public.orders (
    order_number,
    order_type,
    manufacturer_business_id,
    distributor_business_id,
    dealer_business_id,
    carpenter_user_id,
    placed_by_user_id,
    status,
    notes
  ) VALUES (
    public.generate_order_number_for_type('DEALER'::public.order_type),
    'DEALER'::public.order_type,
    p_manufacturer_business_id,
    p_distributor_business_id,
    p_dealer_business_id,
    NULL,
    v_caller_id,
    'ORDERED',
    NULLIF(trim(p_notes), '')
  )
  RETURNING id INTO v_order_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_product_id := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'quantity')::numeric(10, 2);

    IF NOT EXISTS (
      SELECT 1 FROM public.products p
      WHERE p.id = v_product_id
        AND p.manufacturer_business_id = p_manufacturer_business_id
        AND p.is_active = true
    ) THEN
      RAISE EXCEPTION 'Product % does not belong to the selected Manufacturer or is inactive', v_product_id;
    END IF;

    INSERT INTO public.order_items (order_id, product_id, quantity, unit_note)
    VALUES (
      v_order_id,
      v_product_id,
      v_qty,
      NULLIF(trim(v_item->>'unit_note'), '')
    );
  END LOOP;

  RETURN v_order_id;
END;
$$;

-- 3.9 Carpenter Order Partners RPC (Connected Distributors & Dealers with their reachable active Manufacturers)
CREATE OR REPLACE FUNCTION public.get_carpenter_order_partners()
RETURNS TABLE (
  partner_business_id uuid,
  partner_business_name text,
  partner_business_type public.business_type,
  partner_short_code text,
  upstream_distributor_id uuid,
  manufacturer_ids uuid[]
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (select auth.uid());
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  RETURN QUERY
  -- Direct connected Distributors
  SELECT
    b.id AS partner_business_id,
    b.business_name AS partner_business_name,
    b.business_type AS partner_business_type,
    b.short_code AS partner_short_code,
    b.id AS upstream_distributor_id,
    ARRAY_AGG(DISTINCT md.manufacturer_business_id) AS manufacturer_ids
  FROM public.distributor_carpenters dc
  JOIN public.businesses b ON b.id = dc.distributor_business_id
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = b.id
   AND md.status = 'ACTIVE'
  JOIN public.businesses m
    ON m.id = md.manufacturer_business_id
   AND m.status = 'ACTIVE'
  WHERE dc.carpenter_user_id = v_uid
    AND dc.status = 'ACTIVE'
    AND b.status = 'ACTIVE'
  GROUP BY b.id, b.business_name, b.business_type, b.short_code

  UNION ALL

  -- Connected Dealers (with >= 1 active Distributor -> active Manufacturer chain)
  SELECT
    dl.id AS partner_business_id,
    dl.business_name AS partner_business_name,
    dl.business_type AS partner_business_type,
    dl.short_code AS partner_short_code,
    (ARRAY_AGG(dd.distributor_business_id ORDER BY dd.created_at ASC))[1] AS upstream_distributor_id,
    ARRAY_AGG(DISTINCT md.manufacturer_business_id) AS manufacturer_ids
  FROM public.dealer_carpenters dc
  JOIN public.businesses dl ON dl.id = dc.dealer_business_id
  JOIN public.distributor_dealers dd
    ON dd.dealer_business_id = dl.id
   AND dd.status = 'ACTIVE'
  JOIN public.businesses dist
    ON dist.id = dd.distributor_business_id
   AND dist.status = 'ACTIVE'
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dist.id
   AND md.status = 'ACTIVE'
  JOIN public.businesses m
    ON m.id = md.manufacturer_business_id
   AND m.status = 'ACTIVE'
  WHERE dc.carpenter_user_id = v_uid
    AND dc.status = 'ACTIVE'
    AND dl.status = 'ACTIVE'
  GROUP BY dl.id, dl.business_name, dl.business_type, dl.short_code;
END;
$$;

-- 3.10 Manufacturer Network Members v2 (Distributors, Dealers, and Carpenters + v2 dates & business metadata)
CREATE OR REPLACE FUNCTION public.get_manufacturer_network_members_v2(
  p_manufacturer_business_id uuid,
  p_include_distributors boolean DEFAULT true,
  p_include_dealers boolean DEFAULT true,
  p_include_carpenters boolean DEFAULT true,
  p_search text DEFAULT NULL,
  p_limit int DEFAULT 20,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  user_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  gender public.gender_type,
  mobile text,
  email text,
  address text,
  pincode text,
  birth_date date,
  anniversary_date date,
  photo_url text,
  user_type public.user_type,
  user_status public.user_status,
  profile_created_at timestamptz,
  business_id uuid,
  business_name text,
  business_type public.business_type,
  business_status public.business_status,
  business_unique_code text,
  business_short_code text,
  business_gst_number text,
  business_address text,
  business_pincode text,
  business_latitude double precision,
  business_longitude double precision,
  visiting_card_front_path text,
  visiting_card_back_path text,
  parent_distributor_name text,
  connection_id uuid,
  connection_status public.access_status
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_search text := NULLIF(trim(p_search), '');
BEGIN
  IF NOT (p_manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  WITH dist_members AS (
    SELECT
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.pincode,
      p.birth_date,
      p.anniversary_date,
      p.photo_url,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      b.id AS business_id,
      b.business_name,
      b.business_type,
      b.status AS business_status,
      b.business_unique_code,
      b.short_code AS business_short_code,
      b.gst_number AS business_gst_number,
      b.address AS business_address,
      b.pincode AS business_pincode,
      b.latitude AS business_latitude,
      b.longitude AS business_longitude,
      b.visiting_card_front_path,
      b.visiting_card_back_path,
      NULL::text AS parent_distributor_name,
      md.id AS connection_id,
      md.status AS connection_status
    FROM public.manufacturer_distributors md
    JOIN public.businesses b ON b.id = md.distributor_business_id
    JOIN public.user_businesses ub ON ub.business_id = b.id
    JOIN public.profiles p ON p.id = ub.user_id
    WHERE p_include_distributors = true
      AND md.manufacturer_business_id = p_manufacturer_business_id
      AND p.user_type = 'DISTRIBUTOR'
  ),
  dealer_members AS (
    SELECT DISTINCT ON (p.id, dl.id)
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.pincode,
      p.birth_date,
      p.anniversary_date,
      p.photo_url,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      dl.id AS business_id,
      dl.business_name,
      dl.business_type,
      dl.status AS business_status,
      dl.business_unique_code,
      dl.short_code AS business_short_code,
      dl.gst_number AS business_gst_number,
      dl.address AS business_address,
      dl.pincode AS business_pincode,
      dl.latitude AS business_latitude,
      dl.longitude AS business_longitude,
      dl.visiting_card_front_path,
      dl.visiting_card_back_path,
      dist.business_name AS parent_distributor_name,
      NULL::uuid AS connection_id,
      dd.status AS connection_status
    FROM public.manufacturer_distributors md
    JOIN public.businesses dist ON dist.id = md.distributor_business_id
    JOIN public.distributor_dealers dd ON dd.distributor_business_id = dist.id
    JOIN public.businesses dl ON dl.id = dd.dealer_business_id
    JOIN public.user_businesses ub ON ub.business_id = dl.id
    JOIN public.profiles p ON p.id = ub.user_id
    WHERE p_include_dealers = true
      AND md.manufacturer_business_id = p_manufacturer_business_id
      AND p.user_type = 'DEALER'
  ),
  carp_union AS (
    SELECT dc.carpenter_user_id
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dc.distributor_business_id
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
    UNION
    SELECT dlc.carpenter_user_id
    FROM public.dealer_carpenters dlc
    JOIN public.distributor_dealers dd
      ON dd.dealer_business_id = dlc.dealer_business_id
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dd.distributor_business_id
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
  ),
  carp_members AS (
    SELECT
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.pincode,
      p.birth_date,
      p.anniversary_date,
      p.photo_url,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      NULL::uuid AS business_id,
      NULL::text AS business_name,
      NULL::public.business_type AS business_type,
      NULL::public.business_status AS business_status,
      NULL::text AS business_unique_code,
      NULL::text AS business_short_code,
      NULL::text AS business_gst_number,
      NULL::text AS business_address,
      NULL::text AS business_pincode,
      NULL::double precision AS business_latitude,
      NULL::double precision AS business_longitude,
      NULL::text AS visiting_card_front_path,
      NULL::text AS visiting_card_back_path,
      NULL::text AS parent_distributor_name,
      NULL::uuid AS connection_id,
      NULL::public.access_status AS connection_status
    FROM carp_union cu
    JOIN public.profiles p ON p.id = cu.carpenter_user_id
    WHERE p_include_carpenters = true
      AND p.user_type = 'CARPENTER'
  ),
  combined AS (
    SELECT * FROM dist_members
    UNION ALL
    SELECT * FROM dealer_members
    UNION ALL
    SELECT * FROM carp_members
  )
  SELECT c.*
  FROM combined c
  WHERE v_search IS NULL
     OR c.first_name ILIKE '%' || v_search || '%'
     OR c.last_name ILIKE '%' || v_search || '%'
     OR (c.first_name || ' ' || c.last_name) ILIKE '%' || v_search || '%'
     OR c.mobile ILIKE '%' || v_search || '%'
     OR COALESCE(c.business_name, '') ILIKE '%' || v_search || '%'
     OR COALESCE(c.business_short_code, '') ILIKE '%' || v_search || '%'
  ORDER BY
    (c.connection_id IS NOT NULL AND c.connection_status = 'PENDING') DESC NULLS LAST,
    c.profile_created_at DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

-- 3.11 Distributor Dealers Directory RPC (with approval status & full Dealer business metadata)
CREATE OR REPLACE FUNCTION public.get_distributor_dealers(
  p_distributor_business_id uuid,
  p_search text DEFAULT NULL,
  p_limit int DEFAULT 20,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  user_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  gender public.gender_type,
  mobile text,
  email text,
  address text,
  pincode text,
  birth_date date,
  anniversary_date date,
  photo_url text,
  user_status public.user_status,
  dealer_business_id uuid,
  business_name text,
  business_unique_code text,
  business_short_code text,
  business_gst_number text,
  business_address text,
  business_pincode text,
  business_latitude double precision,
  business_longitude double precision,
  visiting_card_front_path text,
  visiting_card_back_path text,
  connection_id uuid,
  connection_status public.access_status,
  connected_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_search text := NULLIF(trim(p_search), '');
BEGIN
  IF NOT (p_distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  SELECT
    p.id AS user_id,
    p.first_name,
    p.last_name,
    p.nick_name,
    p.gender,
    p.mobile,
    p.email,
    p.address,
    p.pincode,
    p.birth_date,
    p.anniversary_date,
    p.photo_url,
    p.user_status,
    dl.id AS dealer_business_id,
    dl.business_name,
    dl.business_unique_code,
    dl.short_code AS business_short_code,
    dl.gst_number AS business_gst_number,
    dl.address AS business_address,
    dl.pincode AS business_pincode,
    dl.latitude AS business_latitude,
    dl.longitude AS business_longitude,
    dl.visiting_card_front_path,
    dl.visiting_card_back_path,
    dd.id AS connection_id,
    dd.status AS connection_status,
    dd.created_at AS connected_at
  FROM public.distributor_dealers dd
  JOIN public.businesses dl ON dl.id = dd.dealer_business_id
  JOIN public.user_businesses ub ON ub.business_id = dl.id AND ub.user_role = 'DLO'
  JOIN public.profiles p ON p.id = ub.user_id
  WHERE dd.distributor_business_id = p_distributor_business_id
    AND (
      v_search IS NULL
      OR p.first_name ILIKE '%' || v_search || '%'
      OR p.last_name ILIKE '%' || v_search || '%'
      OR (p.first_name || ' ' || p.last_name) ILIKE '%' || v_search || '%'
      OR p.mobile ILIKE '%' || v_search || '%'
      OR dl.business_name ILIKE '%' || v_search || '%'
      OR COALESCE(dl.short_code, '') ILIKE '%' || v_search || '%'
    )
  ORDER BY
    (dd.status = 'PENDING') DESC,
    dd.created_at DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

-- 3.12 Dealer Carpenters Directory & Server-Side Search RPCs
CREATE OR REPLACE FUNCTION public.get_dealer_ordering_carpenters(
  p_dealer_business_id uuid,
  p_limit int DEFAULT 20,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  carpenter_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  mobile text,
  address text,
  pincode text,
  photo_url text,
  order_count bigint,
  last_order_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT (p_dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    p.nick_name,
    p.mobile,
    p.address,
    p.pincode,
    p.photo_url,
    count(o.id) AS order_count,
    max(o.created_at) AS last_order_at
  FROM public.orders o
  JOIN public.profiles p ON p.id = o.carpenter_user_id
  WHERE o.dealer_business_id = p_dealer_business_id
  GROUP BY p.id, p.first_name, p.last_name, p.nick_name, p.mobile, p.address, p.pincode, p.photo_url
  ORDER BY max(o.created_at) DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

CREATE OR REPLACE FUNCTION public.search_dealer_carpenters(
  p_dealer_business_id uuid,
  p_search text DEFAULT NULL,
  p_limit int DEFAULT 20
)
RETURNS TABLE (
  id uuid,
  first_name text,
  last_name text,
  nick_name text,
  gender public.gender_type,
  mobile text,
  email text,
  address text,
  pincode text,
  user_type public.user_type,
  user_status public.user_status,
  photo_url text,
  created_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_search text := NULLIF(trim(p_search), '');
BEGIN
  IF NOT (p_dealer_business_id IN (SELECT public.my_active_business_ids_by_type('DEALER'))) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    p.nick_name,
    p.gender,
    p.mobile,
    p.email,
    p.address,
    p.pincode,
    p.user_type,
    p.user_status,
    p.photo_url,
    p.created_at
  FROM public.dealer_carpenters dc
  JOIN public.profiles p ON p.id = dc.carpenter_user_id
  WHERE dc.dealer_business_id = p_dealer_business_id
    AND dc.status = 'ACTIVE'
    AND (
      v_search IS NULL
      OR p.first_name ILIKE '%' || v_search || '%'
      OR p.last_name ILIKE '%' || v_search || '%'
      OR (p.first_name || ' ' || p.last_name) ILIKE '%' || v_search || '%'
      OR COALESCE(p.nick_name, '') ILIKE '%' || v_search || '%'
      OR p.mobile ILIKE '%' || v_search || '%'
    )
  ORDER BY p.first_name ASC, p.last_name ASC
  LIMIT GREATEST(1, LEAST(p_limit, 50));
END;
$$;

-- 3.13 Manufacturer Order Offer Discount Configuration RPCs
CREATE OR REPLACE FUNCTION public.upsert_manufacturer_order_offer(
  p_business_id uuid,
  p_is_enabled boolean,
  p_min_bill_amount numeric,
  p_slabs jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_slab jsonb;
  v_days int;
  v_pct numeric(5, 2);
BEGIN
  IF NOT (p_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))) THEN
    RAISE EXCEPTION 'Unauthorized manufacturer';
  END IF;

  IF COALESCE(p_min_bill_amount, 0) < 0 THEN
    RAISE EXCEPTION 'Minimum order bill amount cannot be negative';
  END IF;

  INSERT INTO public.manufacturer_order_offers (
    manufacturer_business_id,
    is_enabled,
    min_bill_amount
  ) VALUES (
    p_business_id,
    COALESCE(p_is_enabled, false),
    COALESCE(p_min_bill_amount, 0)
  )
  ON CONFLICT (manufacturer_business_id) DO UPDATE SET
    is_enabled = EXCLUDED.is_enabled,
    min_bill_amount = EXCLUDED.min_bill_amount;

  DELETE FROM public.manufacturer_order_offer_slabs
  WHERE manufacturer_business_id = p_business_id;

  IF p_slabs IS NOT NULL AND jsonb_typeof(p_slabs) = 'array' THEN
    FOR v_slab IN SELECT * FROM jsonb_array_elements(p_slabs) LOOP
      v_days := (v_slab->>'pay_within_days')::int;
      v_pct := (v_slab->>'discount_percent')::numeric(5, 2);

      IF v_days IS NULL OR v_days <= 0 THEN
        RAISE EXCEPTION 'Payment window days must be greater than 0';
      END IF;
      IF v_pct IS NULL OR v_pct <= 0 OR v_pct > 100 THEN
        RAISE EXCEPTION 'Discount percentage must be between 0.01 and 100';
      END IF;

      INSERT INTO public.manufacturer_order_offer_slabs (
        manufacturer_business_id,
        pay_within_days,
        discount_percent
      ) VALUES (
        p_business_id,
        v_days,
        v_pct
      );
    END LOOP;
  END IF;

  RETURN (
    SELECT jsonb_build_object(
      'manufacturer_business_id', o.manufacturer_business_id,
      'is_enabled', o.is_enabled,
      'min_bill_amount', o.min_bill_amount,
      'slabs', COALESCE(
        (
          SELECT jsonb_agg(
            jsonb_build_object(
              'pay_within_days', s.pay_within_days,
              'discount_percent', s.discount_percent
            )
            ORDER BY s.pay_within_days ASC
          )
          FROM public.manufacturer_order_offer_slabs s
          WHERE s.manufacturer_business_id = o.manufacturer_business_id
        ),
        '[]'::jsonb
      )
    )
    FROM public.manufacturer_order_offers o
    WHERE o.manufacturer_business_id = p_business_id
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_manufacturer_order_offers(
  p_manufacturer_ids uuid[] DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (select auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  RETURN COALESCE(
    (
      SELECT jsonb_agg(
        jsonb_build_object(
          'manufacturer_business_id', o.manufacturer_business_id,
          'manufacturer_name', b.business_name,
          'is_enabled', o.is_enabled,
          'min_bill_amount', o.min_bill_amount,
          'slabs', COALESCE(
            (
              SELECT jsonb_agg(
                jsonb_build_object(
                  'pay_within_days', s.pay_within_days,
                  'discount_percent', s.discount_percent
                )
                ORDER BY s.pay_within_days ASC
              )
              FROM public.manufacturer_order_offer_slabs s
              WHERE s.manufacturer_business_id = o.manufacturer_business_id
            ),
            '[]'::jsonb
          )
        )
        ORDER BY b.business_name ASC
      )
      FROM public.manufacturer_order_offers o
      JOIN public.businesses b ON b.id = o.manufacturer_business_id
      WHERE (p_manufacturer_ids IS NULL OR o.manufacturer_business_id = ANY(p_manufacturer_ids))
        AND (
          o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
          OR (
            o.is_enabled = true
            AND o.manufacturer_business_id IN (SELECT public.my_visible_manufacturer_ids())
          )
        )
    ),
    '[]'::jsonb
  );
END;
$$;

-- 3.14 Manufacturer Single-QR Investigation & Carpenter Reward Summary RPCs
CREATE OR REPLACE FUNCTION public.investigate_reward_qr(
  p_business_id uuid,
  p_query text
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_clean text := upper(trim(COALESCE(p_query, '')));
BEGIN
  IF NOT (p_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))) THEN
    RAISE EXCEPTION 'Unauthorized manufacturer';
  END IF;

  IF NOT public.is_reward_allowed_for_manufacturer(p_business_id) THEN
    RAISE EXCEPTION 'Reward program is not enabled for this business';
  END IF;

  -- Strip QR URL prefix if scanned or pasted as full link
  v_clean := regexp_replace(v_clean, '^.*/REWARD/', '');
  v_clean := regexp_replace(v_clean, '[^A-Z0-9]', '', 'g');

  IF length(v_clean) < 6 THEN
    RAISE EXCEPTION 'Enter at least 6 characters of the QR code token';
  END IF;

  RETURN COALESCE(
    (
      SELECT jsonb_agg(row_json ORDER BY is_exact DESC, created_at DESC)
      FROM (
        SELECT
          (qr.token = v_clean) AS is_exact,
          qr.created_at,
          jsonb_build_object(
            'qr_code_id', qr.id,
            'token', qr.token,
            'qr_status', qr.status::text,
            'claimed_at', qr.claimed_at,
            'lot_id', lot.id,
            'lot_code', lot.lot_code,
            'lot_points', lot.points,
            'lot_status', lot.status::text,
            'lot_expires_at', lot.expires_at,
            'product_id', prod.id,
            'product_name', prod.name,
            'product_sku', prod.sku,
            'product_finishing_code', prod.finishing_code,
            'product_dimension', prod.dimension,
            'product_thickness', prod.thickness,
            'claim_id', cl.id,
            'claim_status', cl.status::text,
            'claim_points', cl.points,
            'claim_created_at', cl.created_at,
            'carpenter', CASE
              WHEN carp.id IS NULL THEN NULL
              ELSE jsonb_build_object(
                'id', carp.id,
                'first_name', carp.first_name,
                'last_name', carp.last_name,
                'nick_name', carp.nick_name,
                'gender', carp.gender::text,
                'mobile', carp.mobile,
                'email', carp.email,
                'address', carp.address,
                'pincode', carp.pincode,
                'birth_date', carp.birth_date,
                'anniversary_date', carp.anniversary_date,
                'user_type', carp.user_type::text,
                'user_status', carp.user_status::text,
                'photo_url', carp.photo_url,
                'created_at', carp.created_at,
                'available_points', COALESCE(bal.available_points, 0),
                'lifetime_earned_points', COALESCE(bal.lifetime_earned_points, 0),
                'lifetime_redeemed_points', COALESCE(bal.lifetime_redeemed_points, 0)
              )
            END
          ) AS row_json
        FROM public.reward_qr_codes qr
        JOIN public.reward_qr_lots lot ON lot.id = qr.lot_id
        JOIN public.products prod ON prod.id = qr.product_id
        LEFT JOIN public.reward_claims cl ON cl.qr_code_id = qr.id
        LEFT JOIN public.profiles carp ON carp.id = COALESCE(cl.carpenter_user_id, qr.claimed_by_carpenter_id)
        LEFT JOIN public.carpenter_reward_balances bal
          ON bal.carpenter_user_id = carp.id
         AND bal.manufacturer_business_id = p_business_id
        WHERE qr.manufacturer_business_id = p_business_id
          AND (qr.token = v_clean OR qr.token LIKE v_clean || '%')
        ORDER BY (qr.token = v_clean) DESC, qr.created_at DESC
        LIMIT 10
      ) sub
    ),
    '[]'::jsonb
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_manufacturer_carpenter_reward_summary(
  p_business_id uuid,
  p_carpenter_user_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_available int := 0;
  v_earned int := 0;
  v_redeemed int := 0;
  v_paid_rupees numeric(12, 2) := 0;
  v_pending_rupees numeric(12, 2) := 0;
  v_claims_count bigint := 0;
  v_redemptions_count bigint := 0;
BEGIN
  IF NOT (p_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))) THEN
    RAISE EXCEPTION 'Unauthorized manufacturer';
  END IF;

  SELECT
    COALESCE(b.available_points, 0),
    COALESCE(b.lifetime_earned_points, 0),
    COALESCE(b.lifetime_redeemed_points, 0)
  INTO v_available, v_earned, v_redeemed
  FROM public.carpenter_reward_balances b
  WHERE b.manufacturer_business_id = p_business_id
    AND b.carpenter_user_id = p_carpenter_user_id;

  SELECT COUNT(*)
  INTO v_claims_count
  FROM public.reward_claims c
  WHERE c.manufacturer_business_id = p_business_id
    AND c.carpenter_user_id = p_carpenter_user_id;

  SELECT
    COUNT(*),
    COALESCE(SUM(CASE WHEN r.status = 'PAID' THEN r.rupees_amount ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN r.status IN ('PENDING', 'APPROVED') THEN r.rupees_amount ELSE 0 END), 0)
  INTO v_redemptions_count, v_paid_rupees, v_pending_rupees
  FROM public.reward_redemptions r
  WHERE r.manufacturer_business_id = p_business_id
    AND r.carpenter_user_id = p_carpenter_user_id;

  RETURN jsonb_build_object(
    'available_points', COALESCE(v_available, 0),
    'lifetime_earned_points', COALESCE(v_earned, 0),
    'lifetime_redeemed_points', COALESCE(v_redeemed, 0),
    'paid_redemptions_rupees', COALESCE(v_paid_rupees, 0),
    'pending_redemptions_rupees', COALESCE(v_pending_rupees, 0),
    'claims_count', COALESCE(v_claims_count, 0),
    'redemptions_count', COALESCE(v_redemptions_count, 0)
  );
END;
$$;

-- ============================================================================
-- 4. Harden EXECUTE Privileges (Revoke legacy unvalidated v1 overloads & grant v2)
-- ============================================================================

-- Revoke legacy v1 onboarding & order creation signatures so mandatory v2 fields cannot be bypassed
REVOKE ALL ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text, text) FROM PUBLIC, anon, authenticated;

-- Harden & grant new v2 RPCs
REVOKE ALL ON FUNCTION public.complete_manufacturer_onboarding_v2(text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_manufacturer_onboarding_v2(text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_distributor_onboarding_v2(text, text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_distributor_onboarding_v2(text, text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_dealer_onboarding(text, text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_dealer_onboarding(text, text, text, public.gender_type, text, text, text, date, text, text, text, text, text, double precision, double precision, text, text, text, date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_carpenter_onboarding_v2(text, text, text, public.gender_type, text, text, text, date, text, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_carpenter_onboarding_v2(text, text, text, public.gender_type, text, text, text, date, text, date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.update_business_details_v2(uuid, text, text, text, text, text, double precision, double precision, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_business_details_v2(uuid, text, text, text, text, text, double precision, double precision, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.create_order_with_items_v2(uuid, uuid, jsonb, uuid, uuid, text, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_order_with_items_v2(uuid, uuid, jsonb, uuid, uuid, text, text, text, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.create_dealer_order_with_items(uuid, uuid, uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_dealer_order_with_items(uuid, uuid, uuid, jsonb, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_carpenter_order_partners() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_carpenter_order_partners() TO authenticated;

REVOKE ALL ON FUNCTION public.get_manufacturer_network_members_v2(uuid, boolean, boolean, boolean, text, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manufacturer_network_members_v2(uuid, boolean, boolean, boolean, text, int, int) TO authenticated;

REVOKE ALL ON FUNCTION public.get_distributor_dealers(uuid, text, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_distributor_dealers(uuid, text, int, int) TO authenticated;

REVOKE ALL ON FUNCTION public.get_dealer_ordering_carpenters(uuid, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_dealer_ordering_carpenters(uuid, int, int) TO authenticated;

REVOKE ALL ON FUNCTION public.search_dealer_carpenters(uuid, text, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_dealer_carpenters(uuid, text, int) TO authenticated;

REVOKE ALL ON FUNCTION public.upsert_manufacturer_order_offer(uuid, boolean, numeric, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_manufacturer_order_offer(uuid, boolean, numeric, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.get_manufacturer_order_offers(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manufacturer_order_offers(uuid[]) TO authenticated;

REVOKE ALL ON FUNCTION public.investigate_reward_qr(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.investigate_reward_qr(uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_manufacturer_carpenter_reward_summary(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manufacturer_carpenter_reward_summary(uuid, uuid) TO authenticated;
