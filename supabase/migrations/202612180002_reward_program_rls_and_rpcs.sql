-- Reward Program: RLS Policies & Atomic RPC Functions
-- Note: Distributors have ZERO access to any reward tables or functions.

-- 1. Enable RLS on all reward tables
ALTER TABLE public.reward_program_configs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_qr_lots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_qr_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_claims ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.carpenter_reward_balances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_redemptions ENABLE ROW LEVEL SECURITY;

-- 2. Helper: Check if a Manufacturer has admin_allowed = true
CREATE OR REPLACE FUNCTION public.is_reward_allowed_for_manufacturer(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.reward_program_configs c
    WHERE c.manufacturer_business_id = p_business_id
      AND c.admin_allowed = true
  );
$$;

REVOKE ALL ON FUNCTION public.is_reward_allowed_for_manufacturer(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_reward_allowed_for_manufacturer(uuid) TO authenticated;

-- 3. RLS Policies
-- reward_program_configs: Manufacturers can only view if admin_allowed = true.
-- Carpenters can view enabled configs for manufacturers where they have a balance or claim.
CREATE POLICY "mfg_select_allowed_reward_config"
  ON public.reward_program_configs FOR SELECT
  TO authenticated
  USING (
    admin_allowed = true
    AND (
      manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
      OR (
        is_enabled = true
        AND EXISTS (
          SELECT 1 FROM public.profiles p
          WHERE p.id = (select auth.uid()) AND p.user_type = 'CARPENTER' AND p.user_status = 'ACTIVE'
        )
      )
    )
  );

-- reward_qr_lots: Manufacturer only (and only when admin_allowed)
CREATE POLICY "mfg_select_reward_qr_lots"
  ON public.reward_qr_lots FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    AND public.is_reward_allowed_for_manufacturer(manufacturer_business_id)
  );

-- reward_qr_codes: Manufacturer only (and only when admin_allowed)
CREATE POLICY "mfg_select_reward_qr_codes"
  ON public.reward_qr_codes FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    AND public.is_reward_allowed_for_manufacturer(manufacturer_business_id)
  );

-- reward_claims: Manufacturer (own) or Carpenter (own)
CREATE POLICY "select_reward_claims"
  ON public.reward_claims FOR SELECT
  TO authenticated
  USING (
    (
      manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
      AND public.is_reward_allowed_for_manufacturer(manufacturer_business_id)
    )
    OR carpenter_user_id = (select auth.uid())
  );

-- carpenter_reward_balances: Manufacturer (own) or Carpenter (own)
CREATE POLICY "select_carpenter_reward_balances"
  ON public.carpenter_reward_balances FOR SELECT
  TO authenticated
  USING (
    (
      manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
      AND public.is_reward_allowed_for_manufacturer(manufacturer_business_id)
    )
    OR carpenter_user_id = (select auth.uid())
  );

-- reward_redemptions: Manufacturer (own) or Carpenter (own)
CREATE POLICY "select_reward_redemptions"
  ON public.reward_redemptions FOR SELECT
  TO authenticated
  USING (
    (
      manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
      AND public.is_reward_allowed_for_manufacturer(manufacturer_business_id)
    )
    OR carpenter_user_id = (select auth.uid())
  );

-- 4. RPC: Get Manufacturer Reward Config (returns NULL when admin_allowed = false)
CREATE OR REPLACE FUNCTION public.get_manufacturer_reward_config(p_business_id uuid)
RETURNS public.reward_program_configs
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row public.reward_program_configs;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m WHERE m = p_business_id
  ) THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_row
  FROM public.reward_program_configs c
  WHERE c.manufacturer_business_id = p_business_id
    AND c.admin_allowed = true;

  RETURN v_row;
END;
$$;

-- 5. RPC: Update Manufacturer Reward Config (cannot modify admin_allowed or auto_approve_claims)
CREATE OR REPLACE FUNCTION public.upsert_manufacturer_reward_config(
  p_business_id uuid,
  p_is_enabled boolean,
  p_min_redeem_points integer,
  p_max_redeem_points integer,
  p_rupees_per_point numeric
)
RETURNS public.reward_program_configs
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row public.reward_program_configs;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m WHERE m = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized: not an active member of this manufacturer';
  END IF;

  IF p_min_redeem_points < 1 OR p_max_redeem_points < p_min_redeem_points THEN
    RAISE EXCEPTION 'Invalid redeem range: max must be >= min and min >= 1';
  END IF;

  IF p_rupees_per_point <= 0 THEN
    RAISE EXCEPTION 'Conversion rate must be greater than zero';
  END IF;

  UPDATE public.reward_program_configs
  SET
    is_enabled = p_is_enabled,
    min_redeem_points = p_min_redeem_points,
    max_redeem_points = p_max_redeem_points,
    rupees_per_point = p_rupees_per_point
  WHERE manufacturer_business_id = p_business_id
    AND admin_allowed = true
  RETURNING * INTO v_row;

  IF v_row.manufacturer_business_id IS NULL THEN
    RAISE EXCEPTION 'Reward program is not enabled for this business by admin';
  END IF;

  RETURN v_row;
END;
$$;

-- 6. RPC: Generate QR Code Lot + Bulk Tokens in PostgreSQL
CREATE OR REPLACE FUNCTION public.generate_reward_qr_lot(
  p_business_id uuid,
  p_product_id uuid,
  p_quantity integer,
  p_points integer DEFAULT NULL,
  p_expires_at timestamptz DEFAULT NULL,
  p_notes text DEFAULT NULL
)
RETURNS public.reward_qr_lots
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_lot public.reward_qr_lots;
  v_product_points integer;
  v_final_points integer;
  v_lot_code text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m WHERE m = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized manufacturer';
  END IF;

  IF NOT public.is_reward_allowed_for_manufacturer(p_business_id) THEN
    RAISE EXCEPTION 'Reward program is not allowed for this business';
  END IF;

  IF p_quantity IS NULL OR p_quantity < 1 OR p_quantity > 5000 THEN
    RAISE EXCEPTION 'Quantity must be between 1 and 5000';
  END IF;

  SELECT p.reward_points INTO v_product_points
  FROM public.products p
  WHERE p.id = p_product_id
    AND p.manufacturer_business_id = p_business_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Product not found for this manufacturer';
  END IF;

  v_final_points := COALESCE(p_points, v_product_points);
  IF v_final_points IS NULL OR v_final_points <= 0 THEN
    RAISE EXCEPTION 'Points per QR must be greater than 0';
  END IF;

  v_lot_code := 'LOT-' || to_char(now(), 'YYYYMM') || '-' ||
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  INSERT INTO public.reward_qr_lots (
    lot_code,
    manufacturer_business_id,
    product_id,
    points,
    quantity,
    expires_at,
    status,
    notes,
    created_by
  ) VALUES (
    v_lot_code,
    p_business_id,
    p_product_id,
    v_final_points,
    p_quantity,
    p_expires_at,
    'ACTIVE',
    NULLIF(trim(COALESCE(p_notes, '')), ''),
    (select auth.uid())
  )
  RETURNING * INTO v_lot;

  INSERT INTO public.reward_qr_codes (
    lot_id,
    manufacturer_business_id,
    product_id,
    token,
    status
  )
  SELECT
    v_lot.id,
    p_business_id,
    p_product_id,
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 20)),
    'ACTIVE'
  FROM generate_series(1, p_quantity);

  RETURN v_lot;
END;
$$;

-- 7. RPC: Revoke a Lot or an individual QR Code (Fraud control)
CREATE OR REPLACE FUNCTION public.revoke_reward_qr_target(
  p_business_id uuid,
  p_lot_id uuid DEFAULT NULL,
  p_qr_code_id uuid DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m WHERE m = p_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized manufacturer';
  END IF;

  IF p_qr_code_id IS NOT NULL THEN
    UPDATE public.reward_qr_codes
    SET status = 'REVOKED'
    WHERE id = p_qr_code_id
      AND manufacturer_business_id = p_business_id
      AND claimed_by_carpenter_id IS NULL;
  ELSIF p_lot_id IS NOT NULL THEN
    UPDATE public.reward_qr_lots
    SET status = 'REVOKED'
    WHERE id = p_lot_id
      AND manufacturer_business_id = p_business_id;

    UPDATE public.reward_qr_codes
    SET status = 'REVOKED'
    WHERE lot_id = p_lot_id
      AND manufacturer_business_id = p_business_id
      AND claimed_by_carpenter_id IS NULL;
  ELSE
    RAISE EXCEPTION 'Either lot_id or qr_code_id is required';
  END IF;
END;
$$;

-- 8. RPC: Claim Reward QR (Carpenter instant scan; backend auto_approve_claims switch; ZERO notifications)
CREATE OR REPLACE FUNCTION public.claim_reward_qr(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (select auth.uid());
  v_profile public.profiles;
  v_qr public.reward_qr_codes;
  v_lot public.reward_qr_lots;
  v_config public.reward_program_configs;
  v_product_name text;
  v_mfg_name text;
  v_claim_status public.reward_claim_status;
  v_claim_id uuid;
  v_new_balance integer;
  v_clean_token text := upper(trim(COALESCE(p_token, '')));
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_profile FROM public.profiles WHERE id = v_uid;
  IF NOT FOUND OR v_profile.user_type <> 'CARPENTER' THEN
    RAISE EXCEPTION 'Only carpenter accounts can claim reward QR codes';
  END IF;
  IF v_profile.user_status <> 'ACTIVE' THEN
    RAISE EXCEPTION 'Your account must be active to claim rewards';
  END IF;

  IF v_clean_token = '' THEN
    RAISE EXCEPTION 'Invalid QR code';
  END IF;

  SELECT * INTO v_qr
  FROM public.reward_qr_codes
  WHERE token = v_clean_token
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'QR code not found or invalid';
  END IF;

  IF v_qr.claimed_by_carpenter_id IS NOT NULL THEN
    RAISE EXCEPTION 'This QR code has already been claimed';
  END IF;

  IF v_qr.status <> 'ACTIVE' THEN
    RAISE EXCEPTION 'This QR code has been deactivated';
  END IF;

  SELECT * INTO v_lot
  FROM public.reward_qr_lots
  WHERE id = v_qr.lot_id;

  IF NOT FOUND OR v_lot.status <> 'ACTIVE' THEN
    RAISE EXCEPTION 'This QR lot has been deactivated';
  END IF;

  IF v_lot.expires_at IS NOT NULL AND v_lot.expires_at <= now() THEN
    RAISE EXCEPTION 'This QR code has expired';
  END IF;

  SELECT * INTO v_config
  FROM public.reward_program_configs
  WHERE manufacturer_business_id = v_qr.manufacturer_business_id;

  IF NOT FOUND OR NOT v_config.admin_allowed OR NOT v_config.is_enabled THEN
    RAISE EXCEPTION 'This manufacturer reward program is currently inactive';
  END IF;

  SELECT name INTO v_product_name FROM public.products WHERE id = v_qr.product_id;
  SELECT business_name INTO v_mfg_name FROM public.businesses WHERE id = v_qr.manufacturer_business_id;

  v_claim_status := CASE WHEN v_config.auto_approve_claims THEN 'APPROVED'::public.reward_claim_status ELSE 'PENDING'::public.reward_claim_status END;

  UPDATE public.reward_qr_codes
  SET
    claimed_by_carpenter_id = v_uid,
    claimed_at = now()
  WHERE id = v_qr.id;

  INSERT INTO public.reward_claims (
    qr_code_id,
    lot_id,
    manufacturer_business_id,
    product_id,
    carpenter_user_id,
    points,
    status,
    reviewed_at
  ) VALUES (
    v_qr.id,
    v_lot.id,
    v_qr.manufacturer_business_id,
    v_qr.product_id,
    v_uid,
    v_lot.points,
    v_claim_status,
    CASE WHEN v_claim_status = 'APPROVED' THEN now() ELSE NULL END
  )
  RETURNING id INTO v_claim_id;

  IF v_claim_status = 'APPROVED' THEN
    INSERT INTO public.carpenter_reward_balances (
      carpenter_user_id,
      manufacturer_business_id,
      available_points,
      lifetime_earned_points
    ) VALUES (
      v_uid,
      v_qr.manufacturer_business_id,
      v_lot.points,
      v_lot.points
    )
    ON CONFLICT (carpenter_user_id, manufacturer_business_id)
    DO UPDATE SET
      available_points = public.carpenter_reward_balances.available_points + EXCLUDED.available_points,
      lifetime_earned_points = public.carpenter_reward_balances.lifetime_earned_points + EXCLUDED.lifetime_earned_points
    RETURNING available_points INTO v_new_balance;
  ELSE
    SELECT COALESCE(available_points, 0) INTO v_new_balance
    FROM public.carpenter_reward_balances
    WHERE carpenter_user_id = v_uid
      AND manufacturer_business_id = v_qr.manufacturer_business_id;
  END IF;

  RETURN jsonb_build_object(
    'claim_id', v_claim_id,
    'status', v_claim_status::text,
    'points', v_lot.points,
    'lot_code', v_lot.lot_code,
    'product_id', v_qr.product_id,
    'product_name', COALESCE(v_product_name, 'Product'),
    'manufacturer_business_id', v_qr.manufacturer_business_id,
    'manufacturer_name', COALESCE(v_mfg_name, 'Manufacturer'),
    'available_points', COALESCE(v_new_balance, 0)
  );
END;
$$;

-- 9. RPC: Manufacturer reviews a PENDING claim (when auto_approve_claims = false)
CREATE OR REPLACE FUNCTION public.review_reward_claim(
  p_claim_id uuid,
  p_approve boolean,
  p_reason text DEFAULT NULL
)
RETURNS public.reward_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_claim public.reward_claims;
BEGIN
  SELECT * INTO v_claim
  FROM public.reward_claims
  WHERE id = p_claim_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reward claim not found';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m
    WHERE m = v_claim.manufacturer_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  IF v_claim.status <> 'PENDING' THEN
    RAISE EXCEPTION 'Only pending claims can be reviewed';
  END IF;

  UPDATE public.reward_claims
  SET
    status = CASE WHEN p_approve THEN 'APPROVED'::public.reward_claim_status ELSE 'REJECTED'::public.reward_claim_status END,
    reviewed_by = (select auth.uid()),
    reviewed_at = now(),
    rejection_reason = CASE WHEN p_approve THEN NULL ELSE NULLIF(trim(COALESCE(p_reason, '')), '') END
  WHERE id = p_claim_id
  RETURNING * INTO v_claim;

  IF p_approve THEN
    INSERT INTO public.carpenter_reward_balances (
      carpenter_user_id,
      manufacturer_business_id,
      available_points,
      lifetime_earned_points
    ) VALUES (
      v_claim.carpenter_user_id,
      v_claim.manufacturer_business_id,
      v_claim.points,
      v_claim.points
    )
    ON CONFLICT (carpenter_user_id, manufacturer_business_id)
    DO UPDATE SET
      available_points = public.carpenter_reward_balances.available_points + EXCLUDED.available_points,
      lifetime_earned_points = public.carpenter_reward_balances.lifetime_earned_points + EXCLUDED.lifetime_earned_points;
  END IF;

  RETURN v_claim;
END;
$$;

-- 10. RPC: Carpenter requests point redemption (within min/max bounds)
CREATE OR REPLACE FUNCTION public.request_reward_redemption(
  p_manufacturer_business_id uuid,
  p_points integer,
  p_notes text DEFAULT NULL
)
RETURNS public.reward_redemptions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (select auth.uid());
  v_config public.reward_program_configs;
  v_balance public.carpenter_reward_balances;
  v_redemption public.reward_redemptions;
  v_rupees numeric(12, 2);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_config
  FROM public.reward_program_configs
  WHERE manufacturer_business_id = p_manufacturer_business_id;

  IF NOT FOUND OR NOT v_config.admin_allowed OR NOT v_config.is_enabled THEN
    RAISE EXCEPTION 'Reward program is not active for this manufacturer';
  END IF;

  IF p_points < v_config.min_redeem_points OR p_points > v_config.max_redeem_points THEN
    RAISE EXCEPTION 'Redeem points must be between % and %', v_config.min_redeem_points, v_config.max_redeem_points;
  END IF;

  SELECT * INTO v_balance
  FROM public.carpenter_reward_balances
  WHERE carpenter_user_id = v_uid
    AND manufacturer_business_id = p_manufacturer_business_id
  FOR UPDATE;

  IF NOT FOUND OR v_balance.available_points < p_points THEN
    RAISE EXCEPTION 'Insufficient points balance';
  END IF;

  v_rupees := round(p_points * v_config.rupees_per_point, 2);

  UPDATE public.carpenter_reward_balances
  SET
    available_points = available_points - p_points,
    lifetime_redeemed_points = lifetime_redeemed_points + p_points
  WHERE carpenter_user_id = v_uid
    AND manufacturer_business_id = p_manufacturer_business_id;

  INSERT INTO public.reward_redemptions (
    manufacturer_business_id,
    carpenter_user_id,
    points,
    rupees_amount,
    status,
    notes
  ) VALUES (
    p_manufacturer_business_id,
    v_uid,
    p_points,
    v_rupees,
    'PENDING',
    NULLIF(trim(COALESCE(p_notes, '')), '')
  )
  RETURNING * INTO v_redemption;

  RETURN v_redemption;
END;
$$;

-- 11. RPC: Manufacturer updates redemption status (with automatic refund on REJECTED)
CREATE OR REPLACE FUNCTION public.review_reward_redemption(
  p_redemption_id uuid,
  p_status public.reward_redemption_status,
  p_reason text DEFAULT NULL
)
RETURNS public.reward_redemptions
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_row public.reward_redemptions;
BEGIN
  SELECT * INTO v_row
  FROM public.reward_redemptions
  WHERE id = p_redemption_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Redemption request not found';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.my_active_business_ids_by_type('MANUFACTURER') m
    WHERE m = v_row.manufacturer_business_id
  ) THEN
    RAISE EXCEPTION 'Unauthorized';
  END IF;

  IF v_row.status IN ('PAID', 'REJECTED') THEN
    RAISE EXCEPTION 'Redemption request is already finalized';
  END IF;

  IF p_status = 'PENDING' THEN
    RAISE EXCEPTION 'Cannot revert redemption back to PENDING';
  END IF;

  UPDATE public.reward_redemptions
  SET
    status = p_status,
    reviewed_by = (select auth.uid()),
    reviewed_at = now(),
    rejection_reason = CASE WHEN p_status = 'REJECTED' THEN NULLIF(trim(COALESCE(p_reason, '')), '') ELSE rejection_reason END
  WHERE id = p_redemption_id
  RETURNING * INTO v_row;

  IF p_status = 'REJECTED' THEN
    UPDATE public.carpenter_reward_balances
    SET
      available_points = available_points + v_row.points,
      lifetime_redeemed_points = GREATEST(0, lifetime_redeemed_points - v_row.points)
    WHERE carpenter_user_id = v_row.carpenter_user_id
      AND manufacturer_business_id = v_row.manufacturer_business_id;
  END IF;

  RETURN v_row;
END;
$$;

-- 12. Harden EXECUTE privileges
REVOKE ALL ON FUNCTION public.get_manufacturer_reward_config(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_manufacturer_reward_config(uuid, boolean, integer, integer, numeric) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.generate_reward_qr_lot(uuid, uuid, integer, integer, timestamptz, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_reward_qr_target(uuid, uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.claim_reward_qr(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_reward_claim(uuid, boolean, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_reward_redemption(uuid, integer, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_reward_redemption(uuid, public.reward_redemption_status, text) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_manufacturer_reward_config(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_manufacturer_reward_config(uuid, boolean, integer, integer, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.generate_reward_qr_lot(uuid, uuid, integer, integer, timestamptz, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_reward_qr_target(uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_reward_qr(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_reward_claim(uuid, boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_reward_redemption(uuid, integer, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_reward_redemption(uuid, public.reward_redemption_status, text) TO authenticated;
