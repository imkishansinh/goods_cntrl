-- Separate Carpenter Orders (ORD-C-, actionable by Distributor) and Distributor Orders (ORD-D-, actionable by Manufacturer)

-- 1. Order Type Enum
CREATE TYPE public.order_type AS ENUM (
  'CARPENTER',
  'DISTRIBUTOR'
);

-- 2. Update public.orders schema
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS order_type public.order_type NOT NULL DEFAULT 'CARPENTER';

ALTER TABLE public.orders
  ALTER COLUMN carpenter_user_id DROP NOT NULL;

ALTER TABLE public.orders
  ADD CONSTRAINT chk_orders_type_carpenter CHECK (
    (order_type = 'CARPENTER' AND carpenter_user_id IS NOT NULL)
    OR
    (order_type = 'DISTRIBUTOR' AND carpenter_user_id IS NULL)
  );

CREATE INDEX idx_orders_mfg_type_status
  ON public.orders(manufacturer_business_id, order_type, status, created_at DESC);

CREATE INDEX idx_orders_dist_type_status
  ON public.orders(distributor_business_id, order_type, status, created_at DESC);

-- 3. Order Number Generator with ORD-C- / ORD-D- prefix pattern
CREATE OR REPLACE FUNCTION public.generate_order_number_for_type(p_order_type public.order_type)
RETURNS text
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_prefix text;
BEGIN
  v_prefix := CASE p_order_type
    WHEN 'DISTRIBUTOR'::public.order_type THEN 'ORD-D-'
    ELSE 'ORD-C-'
  END;
  RETURN v_prefix || lpad(nextval('public.order_number_seq')::text, 6, '0');
END;
$$;

-- Backfill existing legacy ORD-XXXXXX carpenter orders to ORD-C-XXXXXX
UPDATE public.orders
SET order_number = regexp_replace(order_number, '^ORD-([0-9]+)$', 'ORD-C-\1')
WHERE order_type = 'CARPENTER'
  AND order_number ~ '^ORD-[0-9]+$';

-- 4. Update RLS Policies on public.orders
--    - Carpenter orders: actionable (UPDATE) by Distributor ONLY
--    - Distributor orders: actionable (UPDATE) by Manufacturer ONLY
DROP POLICY IF EXISTS "Distributors can update orders for their business" ON public.orders;

CREATE POLICY "Distributors can update carpenter orders for their business"
  ON public.orders FOR UPDATE
  TO authenticated
  USING (
    order_type = 'CARPENTER'
    AND distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  WITH CHECK (
    order_type = 'CARPENTER'
    AND distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  );

CREATE POLICY "Manufacturers can update distributor orders for their business"
  ON public.orders FOR UPDATE
  TO authenticated
  USING (
    order_type = 'DISTRIBUTOR'
    AND manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  WITH CHECK (
    order_type = 'DISTRIBUTOR'
    AND manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  );

-- 5. Update create_order_with_items to explicitly create CARPENTER orders with ORD-C- prefix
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
    RAISE EXCEPTION 'Only Carpenters or Distributors can create carpenter orders';
  END IF;

  INSERT INTO public.orders (
    order_number,
    order_type,
    manufacturer_business_id,
    distributor_business_id,
    carpenter_user_id,
    placed_by_user_id,
    status,
    notes
  ) VALUES (
    public.generate_order_number_for_type('CARPENTER'::public.order_type),
    'CARPENTER'::public.order_type,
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

-- 6. New RPC: create_distributor_order_with_items (Distributor -> Manufacturer, ORD-D- prefix, actionable by Manufacturer)
CREATE OR REPLACE FUNCTION public.create_distributor_order_with_items(
  p_manufacturer_business_id uuid,
  p_distributor_business_id uuid,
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

  IF v_caller_type <> 'DISTRIBUTOR' THEN
    RAISE EXCEPTION 'Only Distributors can create distributor order requests';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_businesses ub
    WHERE ub.user_id = v_caller_id
      AND ub.business_id = p_distributor_business_id
      AND ub.access_status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'You do not belong to this Distributor business';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.manufacturer_distributors md
    WHERE md.manufacturer_business_id = p_manufacturer_business_id
      AND md.distributor_business_id = p_distributor_business_id
      AND md.status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Manufacturer and Distributor are not actively connected';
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
    carpenter_user_id,
    placed_by_user_id,
    status,
    notes
  ) VALUES (
    public.generate_order_number_for_type('DISTRIBUTOR'::public.order_type),
    'DISTRIBUTOR'::public.order_type,
    p_manufacturer_business_id,
    p_distributor_business_id,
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

REVOKE ALL ON FUNCTION public.create_distributor_order_with_items(uuid, uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_distributor_order_with_items(uuid, uuid, jsonb, text) TO authenticated;
