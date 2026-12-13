-- Milestone 1: Atomic RPC Functions for Onboarding, Invite Validation, Orders & Queries

-- 1. Validate Invite Code (safe lookup without exposing businesses table)
CREATE OR REPLACE FUNCTION public.validate_invite_code(p_code text)
RETURNS TABLE (
  business_id uuid,
  business_name text,
  business_type public.business_type
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN QUERY
  SELECT b.id, b.business_name, b.business_type
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_code))
    AND b.status = 'ACTIVE'
  LIMIT 1;
END;
$$;

GRANT EXECUTE ON FUNCTION public.validate_invite_code(text) TO anon, authenticated;

-- 2. Complete Manufacturer Onboarding (sets PENDING until Admin approves in Supabase)
CREATE OR REPLACE FUNCTION public.complete_manufacturer_onboarding(
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_business_name text,
  p_business_address text,
  p_nick_name text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_business_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address,
    user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''),
    'MANUFACTURER', 'PENDING'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address;

  INSERT INTO public.businesses (
    business_name, business_type, status, address, created_by
  ) VALUES (
    trim(p_business_name), 'MANUFACTURER', 'PENDING', NULLIF(trim(p_business_address), ''), v_user_id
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

GRANT EXECUTE ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text) TO authenticated;

-- 3. Complete Distributor Onboarding (invite-only via Manufacturer code; connection PENDING approval)
CREATE OR REPLACE FUNCTION public.complete_distributor_onboarding(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_business_name text,
  p_business_address text,
  p_nick_name text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_mfg_business_id uuid;
  v_dist_business_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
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
    id, first_name, last_name, nick_name, gender, mobile, email, address,
    user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''),
    'DISTRIBUTOR', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address;

  INSERT INTO public.businesses (
    business_name, business_type, status, address, created_by
  ) VALUES (
    trim(p_business_name), 'DISTRIBUTOR', 'ACTIVE', NULLIF(trim(p_business_address), ''), v_user_id
  )
  RETURNING id INTO v_dist_business_id;

  INSERT INTO public.user_businesses (
    user_id, business_id, user_role, access_status
  ) VALUES (
    v_user_id, v_dist_business_id, 'DO', 'ACTIVE'
  );

  INSERT INTO public.manufacturer_distributors (
    manufacturer_business_id, distributor_business_id, status
  ) VALUES (
    v_mfg_business_id, v_dist_business_id, 'PENDING'
  );

  RETURN v_dist_business_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text) TO authenticated;

-- 4. Complete Carpenter Onboarding (invite-only via Distributor code)
CREATE OR REPLACE FUNCTION public.complete_carpenter_onboarding(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_nick_name text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_email text;
  v_dist_business_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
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
    id, first_name, last_name, nick_name, gender, mobile, email, address,
    user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''),
    'CARPENTER', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address;

  INSERT INTO public.distributor_carpenters (
    distributor_business_id, carpenter_user_id, status
  ) VALUES (
    v_dist_business_id, v_user_id, 'ACTIVE'
  )
  ON CONFLICT (distributor_business_id, carpenter_user_id) DO NOTHING;

  RETURN v_dist_business_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text) TO authenticated;

-- 5. Connect Existing Distributor or Carpenter to an Additional Business (Many-to-Many)
CREATE OR REPLACE FUNCTION public.connect_business_by_code(p_invite_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_user_type public.user_type;
  v_target_business_id uuid;
  v_target_business_type public.business_type;
  v_my_dist_id uuid;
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
    SELECT ub.business_id INTO v_my_dist_id
    FROM public.user_businesses ub
    JOIN public.businesses b ON b.id = ub.business_id
    WHERE ub.user_id = v_user_id
      AND ub.access_status = 'ACTIVE'
      AND b.business_type = 'DISTRIBUTOR'
    LIMIT 1;

    IF v_my_dist_id IS NULL THEN
      RAISE EXCEPTION 'Active distributor business not found';
    END IF;

    INSERT INTO public.manufacturer_distributors (
      manufacturer_business_id, distributor_business_id, status
    ) VALUES (
      v_target_business_id, v_my_dist_id, 'PENDING'
    )
    ON CONFLICT (manufacturer_business_id, distributor_business_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSIF v_user_type = 'CARPENTER' AND v_target_business_type = 'DISTRIBUTOR' THEN
    INSERT INTO public.distributor_carpenters (
      distributor_business_id, carpenter_user_id, status
    ) VALUES (
      v_target_business_id, v_user_id, 'ACTIVE'
    )
    ON CONFLICT (distributor_business_id, carpenter_user_id) DO NOTHING;

    RETURN v_target_business_id;

  ELSE
    RAISE EXCEPTION 'Invite code is not compatible with your account role';
  END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.connect_business_by_code(text) TO authenticated;

-- 6. Create Multi-Item Order (supports Carpenter self-order + optional Guest, or Distributor on behalf of Carpenter)
CREATE OR REPLACE FUNCTION public.create_order_with_items(
  p_manufacturer_business_id uuid,
  p_distributor_business_id uuid,
  p_carpenter_user_id uuid,
  p_items jsonb, -- Array of { "product_id": uuid, "quantity": number, "unit_note": text? }
  p_notes text DEFAULT NULL,
  p_guest_name text DEFAULT NULL,
  p_guest_mobile text DEFAULT NULL,
  p_guest_address text DEFAULT NULL,
  p_guest_notes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_caller_id uuid := auth.uid();
  v_caller_type public.user_type;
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

  -- Verify active Manufacturer <-> Distributor connection
  IF NOT EXISTS (
    SELECT 1 FROM public.manufacturer_distributors md
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
      AND md.distributor_business_id = p_distributor_business_id
      AND md.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Manufacturer and Distributor are not actively connected';
  END IF;

  -- Verify caller authorization
  IF v_caller_type = 'CARPENTER' THEN
    IF p_carpenter_user_id <> v_caller_id THEN
      RAISE EXCEPTION 'Carpenters can only place orders for themselves';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.distributor_carpenters dc
      WHERE dc.distributor_business_id = p_distributor_business_id
        AND dc.carpenter_user_id = v_caller_id
        AND dc.status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'Carpenter is not connected to this Distributor';
    END IF;
  ELSIF v_caller_type = 'DISTRIBUTOR' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.user_businesses ub
      WHERE ub.user_id = v_caller_id
        AND ub.business_id = p_distributor_business_id
        AND ub.access_status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'You do not belong to this Distributor business';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.distributor_carpenters dc
      WHERE dc.distributor_business_id = p_distributor_business_id
        AND dc.carpenter_user_id = p_carpenter_user_id
        AND dc.status = 'ACTIVE'
    ) THEN
      RAISE EXCEPTION 'Selected Carpenter is not connected to your Distributor business';
    END IF;
  ELSE
    RAISE EXCEPTION 'Only Carpenters or Distributors can create orders';
  END IF;

  -- Create Order (initial status ORDERED)
  INSERT INTO public.orders (
    manufacturer_business_id,
    distributor_business_id,
    carpenter_user_id,
    placed_by_user_id,
    status,
    notes
  ) VALUES (
    p_manufacturer_business_id,
    p_distributor_business_id,
    p_carpenter_user_id,
    v_caller_id,
    'ORDERED',
    NULLIF(trim(p_notes), '')
  )
  RETURNING id INTO v_order_id;

  -- Insert Order Items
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

  -- Optional Guest record (only when Carpenter provides guest name)
  IF v_caller_type = 'CARPENTER' AND p_guest_name IS NOT NULL AND trim(p_guest_name) <> '' THEN
    INSERT INTO public.guests (name, mobile, address, notes, created_by_carpenter_id)
    VALUES (
      trim(p_guest_name),
      NULLIF(trim(p_guest_mobile), ''),
      NULLIF(trim(p_guest_address), ''),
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

GRANT EXECUTE ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text) TO authenticated;

-- 7. Get Ordering Carpenters for a Distributor (strictly carpenters with >= 1 order)
CREATE OR REPLACE FUNCTION public.get_distributor_ordering_carpenters(p_distributor_business_id uuid)
RETURNS TABLE (
  carpenter_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  mobile text,
  address text,
  order_count bigint,
  last_order_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.user_businesses ub
    WHERE ub.user_id = (select auth.uid())
      AND ub.business_id = p_distributor_business_id
      AND ub.access_status = 'ACTIVE'
  ) THEN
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
    count(o.id) AS order_count,
    max(o.created_at) AS last_order_at
  FROM public.orders o
  JOIN public.profiles p ON p.id = o.carpenter_user_id
  WHERE o.distributor_business_id = p_distributor_business_id
  GROUP BY p.id, p.first_name, p.last_name, p.nick_name, p.mobile, p.address
  ORDER BY max(o.created_at) DESC;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_distributor_ordering_carpenters(uuid) TO authenticated;
