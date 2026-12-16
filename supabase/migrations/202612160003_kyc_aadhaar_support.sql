-- KYC & Aadhaar Verification: Manufacturer policy, user_kyc table, private storage, RPCs, and server-side gating

-- 1. KYC Enums
CREATE TYPE public.kyc_policy AS ENUM (
  'DISABLED',
  'OPTIONAL',
  'MANDATORY'
);

CREATE TYPE public.kyc_document_type AS ENUM (
  'AADHAAR_IMAGE',
  'AADHAAR_PDF'
);

CREATE TYPE public.kyc_status AS ENUM (
  'SUBMITTED',
  'VERIFIED',
  'REJECTED'
);

-- 2. Add kyc_policy to businesses (applies to Manufacturer businesses; defaults to OPTIONAL)
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS kyc_policy public.kyc_policy NOT NULL DEFAULT 'OPTIONAL';

-- 3. User KYC Table (1:1 per user)
CREATE TABLE public.user_kyc (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  aadhaar_number text NOT NULL CHECK (aadhaar_number ~ '^[0-9]{12}$'),
  document_type public.kyc_document_type NOT NULL,
  front_storage_path text,
  back_storage_path text,
  pdf_storage_path text,
  consent_accepted_at timestamptz NOT NULL DEFAULT now(),
  status public.kyc_status NOT NULL DEFAULT 'SUBMITTED',
  rejection_reason text,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (
    (document_type = 'AADHAAR_IMAGE'
      AND front_storage_path IS NOT NULL
      AND back_storage_path IS NOT NULL)
    OR
    (document_type = 'AADHAAR_PDF'
      AND pdf_storage_path IS NOT NULL)
  )
);

CREATE INDEX idx_user_kyc_status ON public.user_kyc(status);
CREATE INDEX idx_user_kyc_reviewed_by ON public.user_kyc(reviewed_by);

CREATE TRIGGER trg_user_kyc_updated_at
  BEFORE UPDATE ON public.user_kyc
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4. RLS on public.user_kyc
ALTER TABLE public.user_kyc ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can read own KYC"
  ON public.user_kyc FOR SELECT
  TO authenticated
  USING (user_id = (select auth.uid()));

CREATE POLICY "Users can submit own KYC"
  ON public.user_kyc FOR INSERT
  TO authenticated
  WITH CHECK (
    user_id = (select auth.uid())
    AND status = 'SUBMITTED'
    AND reviewed_by IS NULL
    AND reviewed_at IS NULL
  );

CREATE POLICY "Users can resubmit own KYC"
  ON public.user_kyc FOR UPDATE
  TO authenticated
  USING (user_id = (select auth.uid()))
  WITH CHECK (
    user_id = (select auth.uid())
    AND status = 'SUBMITTED'
    AND reviewed_by IS NULL
    AND reviewed_at IS NULL
  );

CREATE POLICY "Manufacturers can read connected users KYC"
  ON public.user_kyc FOR SELECT
  TO authenticated
  USING (public.is_manufacturer_of_user(user_id));

CREATE POLICY "Manufacturers can review connected users KYC"
  ON public.user_kyc FOR UPDATE
  TO authenticated
  USING (public.is_manufacturer_of_user(user_id))
  WITH CHECK (public.is_manufacturer_of_user(user_id));

-- 5. Private Storage Bucket for KYC Documents (strictly private; accessed via signed URLs)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'kyc-documents',
  'kyc-documents',
  false,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf'];

CREATE POLICY "Users can read own KYC documents"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "Users can upload own KYC documents"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "Users can update own KYC documents"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  )
  WITH CHECK (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "Users can delete own KYC documents"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] = (select auth.uid())::text
  );

CREATE POLICY "Manufacturers can read connected users KYC documents"
  ON storage.objects FOR SELECT
  TO authenticated
  USING (
    bucket_id = 'kyc-documents'
    AND (storage.foldername(name))[1] ~ '^[0-9a-fA-F-]{36}$'
    AND public.is_manufacturer_of_user(((storage.foldername(name))[1])::uuid)
  );

-- 6. Update validate_invite_code to also return effective_kyc_policy
DROP FUNCTION IF EXISTS public.validate_invite_code(text);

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
      ELSE COALESCE(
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
    END AS effective_kyc_policy
  FROM public.businesses b
  WHERE upper(b.business_unique_code) = upper(trim(p_code))
    AND b.status = 'ACTIVE'
  LIMIT 1;
END;
$$;

GRANT EXECUTE ON FUNCTION public.validate_invite_code(text) TO anon, authenticated;

-- 7. Helper RPC: get_my_kyc_context()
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

  IF v_user_type = 'DISTRIBUTOR' THEN
    SELECT
      CASE
        WHEN bool_or(m.kyc_policy = 'MANDATORY') THEN 'MANDATORY'::public.kyc_policy
        WHEN bool_or(m.kyc_policy = 'OPTIONAL') THEN 'OPTIONAL'::public.kyc_policy
        ELSE 'DISABLED'::public.kyc_policy
      END
    INTO v_policy
    FROM public.manufacturer_distributors md
    JOIN public.businesses m ON m.id = md.manufacturer_business_id
    WHERE md.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
      AND md.status = 'ACTIVE'
      AND m.status = 'ACTIVE';
  ELSIF v_user_type = 'CARPENTER' THEN
    SELECT
      CASE
        WHEN bool_or(m.kyc_policy = 'MANDATORY') THEN 'MANDATORY'::public.kyc_policy
        WHEN bool_or(m.kyc_policy = 'OPTIONAL') THEN 'OPTIONAL'::public.kyc_policy
        ELSE 'DISABLED'::public.kyc_policy
      END
    INTO v_policy
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = dc.distributor_business_id
    JOIN public.businesses m ON m.id = md.manufacturer_business_id
    WHERE dc.carpenter_user_id = v_uid
      AND dc.status = 'ACTIVE'
      AND md.status = 'ACTIVE'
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

REVOKE ALL ON FUNCTION public.get_my_kyc_context() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_my_kyc_context() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_my_kyc_context() TO authenticated;

-- 8. Enforce MANDATORY KYC (manual VERIFIED required) in create_order_with_items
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
  v_mfg_kyc_policy public.kyc_policy;
  v_caller_kyc_status public.kyc_status;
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

  -- Enforce Manufacturer MANDATORY KYC policy (requires manual VERIFIED status)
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
