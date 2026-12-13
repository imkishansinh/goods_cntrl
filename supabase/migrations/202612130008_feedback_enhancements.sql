-- Feedback Enhancements:
-- 1. Optional profile photo storage bucket & RLS
-- 2. Pincode columns on profiles, businesses, guests
-- 3. Product PDF reference URL column
-- 4. Updated onboarding, order, and listing RPCs
-- 5. Server-side search_distributor_carpenters RPC for Distributor order placement

-- 1. Additive Schema Columns
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS pincode text;
ALTER TABLE public.businesses ADD COLUMN IF NOT EXISTS pincode text;
ALTER TABLE public.guests ADD COLUMN IF NOT EXISTS pincode text;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS pdf_url text;

-- 2. Profile Photos Storage Bucket & RLS
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'profile-photos',
  'profile-photos',
  true,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "profile_photos_public_read" ON storage.objects;
CREATE POLICY "profile_photos_public_read"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'profile-photos');

DROP POLICY IF EXISTS "profile_photos_user_insert" ON storage.objects;
CREATE POLICY "profile_photos_user_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'profile-photos'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

DROP POLICY IF EXISTS "profile_photos_user_update" ON storage.objects;
CREATE POLICY "profile_photos_user_update"
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'profile-photos'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  )
  WITH CHECK (
    bucket_id = 'profile-photos'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

DROP POLICY IF EXISTS "profile_photos_user_delete" ON storage.objects;
CREATE POLICY "profile_photos_user_delete"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'profile-photos'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- 3. Updated Onboarding RPCs (with pincode & optional photo_url)
DROP FUNCTION IF EXISTS public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text);

CREATE OR REPLACE FUNCTION public.complete_manufacturer_onboarding(
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_business_name text,
  p_business_address text,
  p_nick_name text DEFAULT NULL,
  p_pincode text DEFAULT NULL,
  p_business_pincode text DEFAULT NULL,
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
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_user_id;

  INSERT INTO public.profiles (
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    NULLIF(trim(p_photo_url), ''), 'MANUFACTURER', 'PENDING'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.businesses (
    business_name, business_type, status, address, pincode, created_by
  ) VALUES (
    trim(p_business_name), 'MANUFACTURER', 'PENDING',
    NULLIF(trim(p_business_address), ''), NULLIF(trim(p_business_pincode), ''), v_user_id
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

REVOKE ALL ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text, text, text, text) TO authenticated;

DROP FUNCTION IF EXISTS public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text);

CREATE OR REPLACE FUNCTION public.complete_distributor_onboarding(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_business_name text,
  p_business_address text,
  p_nick_name text DEFAULT NULL,
  p_pincode text DEFAULT NULL,
  p_business_pincode text DEFAULT NULL,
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
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    NULLIF(trim(p_photo_url), ''), 'DISTRIBUTOR', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.businesses (
    business_name, business_type, status, address, pincode, created_by
  ) VALUES (
    trim(p_business_name), 'DISTRIBUTOR', 'ACTIVE',
    NULLIF(trim(p_business_address), ''), NULLIF(trim(p_business_pincode), ''), v_user_id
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

REVOKE ALL ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text, text, text, text) TO authenticated;

DROP FUNCTION IF EXISTS public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text);

CREATE OR REPLACE FUNCTION public.complete_carpenter_onboarding(
  p_invite_code text,
  p_first_name text,
  p_last_name text,
  p_gender public.gender_type,
  p_mobile text,
  p_address text,
  p_nick_name text DEFAULT NULL,
  p_pincode text DEFAULT NULL,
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
    id, first_name, last_name, nick_name, gender, mobile, email, address, pincode,
    photo_url, user_type, user_status
  ) VALUES (
    v_user_id, trim(p_first_name), trim(p_last_name), NULLIF(trim(p_nick_name), ''),
    p_gender, trim(p_mobile), v_email, NULLIF(trim(p_address), ''), NULLIF(trim(p_pincode), ''),
    NULLIF(trim(p_photo_url), ''), 'CARPENTER', 'ACTIVE'
  )
  ON CONFLICT (id) DO UPDATE SET
    first_name = EXCLUDED.first_name,
    last_name = EXCLUDED.last_name,
    nick_name = EXCLUDED.nick_name,
    gender = EXCLUDED.gender,
    mobile = EXCLUDED.mobile,
    address = EXCLUDED.address,
    pincode = EXCLUDED.pincode,
    photo_url = COALESCE(EXCLUDED.photo_url, public.profiles.photo_url);

  INSERT INTO public.distributor_carpenters (
    distributor_business_id, carpenter_user_id, status
  ) VALUES (
    v_dist_business_id, v_user_id, 'ACTIVE'
  )
  ON CONFLICT (distributor_business_id, carpenter_user_id) DO NOTHING;

  RETURN v_dist_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text, text, text) TO authenticated;

-- 4. Updated create_order_with_items (adds p_guest_pincode)
DROP FUNCTION IF EXISTS public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text);

CREATE OR REPLACE FUNCTION public.create_order_with_items(
  p_manufacturer_business_id uuid,
  p_distributor_business_id uuid,
  p_carpenter_user_id uuid,
  p_items jsonb,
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

  IF NOT EXISTS (
    SELECT 1 FROM public.manufacturer_distributors md
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
      AND md.distributor_business_id = p_distributor_business_id
      AND md.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Manufacturer and Distributor are not actively connected';
  END IF;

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

  IF v_caller_type = 'CARPENTER' AND p_guest_name IS NOT NULL AND trim(p_guest_name) <> '' THEN
    INSERT INTO public.guests (name, mobile, address, pincode, notes, created_by_carpenter_id)
    VALUES (
      trim(p_guest_name),
      NULLIF(trim(p_guest_mobile), ''),
      NULLIF(trim(p_guest_address), ''),
      NULLIF(trim(p_guest_pincode), ''),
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

REVOKE ALL ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text, text) TO authenticated;

-- 5. Updated get_distributor_ordering_carpenters (adds pincode, photo_url)
DROP FUNCTION IF EXISTS public.get_distributor_ordering_carpenters(uuid, int, int);

CREATE OR REPLACE FUNCTION public.get_distributor_ordering_carpenters(
  p_distributor_business_id uuid,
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
    p.pincode,
    p.photo_url,
    count(o.id) AS order_count,
    max(o.created_at) AS last_order_at
  FROM public.orders o
  JOIN public.profiles p ON p.id = o.carpenter_user_id
  WHERE o.distributor_business_id = p_distributor_business_id
  GROUP BY p.id, p.first_name, p.last_name, p.nick_name, p.mobile, p.address, p.pincode, p.photo_url
  ORDER BY max(o.created_at) DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

REVOKE ALL ON FUNCTION public.get_distributor_ordering_carpenters(uuid, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_distributor_ordering_carpenters(uuid, int, int) TO authenticated;

-- 6. Updated get_manufacturer_network_members (adds pincode, photo_url, business_pincode)
DROP FUNCTION IF EXISTS public.get_manufacturer_network_members(uuid, boolean, boolean, text, int, int);

CREATE OR REPLACE FUNCTION public.get_manufacturer_network_members(
  p_manufacturer_business_id uuid,
  p_include_distributors boolean DEFAULT true,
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
  photo_url text,
  user_type public.user_type,
  user_status public.user_status,
  profile_created_at timestamptz,
  business_id uuid,
  business_name text,
  business_type public.business_type,
  business_status public.business_status,
  business_unique_code text,
  business_address text,
  business_pincode text,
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
      p.photo_url,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      b.id AS business_id,
      b.business_name,
      b.business_type,
      b.status AS business_status,
      b.business_unique_code,
      b.address AS business_address,
      b.pincode AS business_pincode,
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
  carp_members AS (
    SELECT DISTINCT ON (p.id)
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.pincode,
      p.photo_url,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      NULL::uuid AS business_id,
      NULL::text AS business_name,
      NULL::public.business_type AS business_type,
      NULL::public.business_status AS business_status,
      NULL::text AS business_unique_code,
      NULL::text AS business_address,
      NULL::text AS business_pincode,
      NULL::uuid AS connection_id,
      NULL::public.access_status AS connection_status
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dc.distributor_business_id
    JOIN public.profiles p ON p.id = dc.carpenter_user_id
    WHERE p_include_carpenters = true
      AND md.manufacturer_business_id = p_manufacturer_business_id
      AND p.user_type = 'CARPENTER'
  ),
  combined AS (
    SELECT * FROM dist_members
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
  ORDER BY
    (c.connection_status = 'PENDING') DESC NULLS LAST,
    c.profile_created_at DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

REVOKE ALL ON FUNCTION public.get_manufacturer_network_members(uuid, boolean, boolean, text, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manufacturer_network_members(uuid, boolean, boolean, text, int, int) TO authenticated;

-- 7. New RPC: search_distributor_carpenters (scalable server-side search for Order on Behalf of Carpenter)
CREATE OR REPLACE FUNCTION public.search_distributor_carpenters(
  p_distributor_business_id uuid,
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
    p.gender,
    p.mobile,
    p.email,
    p.address,
    p.pincode,
    p.user_type,
    p.user_status,
    p.photo_url,
    p.created_at
  FROM public.distributor_carpenters dc
  JOIN public.profiles p ON p.id = dc.carpenter_user_id
  WHERE dc.distributor_business_id = p_distributor_business_id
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

REVOKE ALL ON FUNCTION public.search_distributor_carpenters(uuid, text, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.search_distributor_carpenters(uuid, text, int) TO authenticated;
