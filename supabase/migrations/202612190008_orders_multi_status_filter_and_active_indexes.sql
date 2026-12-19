-- Multi-status order filtering + partial indexes on active (non-completed) orders
-- Supports shared client status filter groups:
--   Active    = ORDERED, PENDING, ACCEPTED
--   Pending   = ORDERED, PENDING
--   Completed = COMPLETED
--   Rejected  = REJECTED

-- 1. Partial Indexes for Active Orders (keeps default Orders tab <1ms as completed history grows)
CREATE INDEX IF NOT EXISTS idx_orders_mfg_type_active_created
  ON public.orders (manufacturer_business_id, order_type, created_at DESC)
  WHERE status IN ('ORDERED', 'PENDING', 'ACCEPTED');

CREATE INDEX IF NOT EXISTS idx_orders_dist_type_active_created
  ON public.orders (distributor_business_id, order_type, created_at DESC)
  WHERE status IN ('ORDERED', 'PENDING', 'ACCEPTED');

CREATE INDEX IF NOT EXISTS idx_orders_dealer_type_active_created
  ON public.orders (dealer_business_id, order_type, created_at DESC)
  WHERE status IN ('ORDERED', 'PENDING', 'ACCEPTED');

CREATE INDEX IF NOT EXISTS idx_orders_carp_active_created
  ON public.orders (carpenter_user_id, created_at DESC)
  WHERE status IN ('ORDERED', 'PENDING', 'ACCEPTED');

-- 2. Extend get_orders_page with optional p_statuses array parameter
DROP FUNCTION IF EXISTS public.get_orders_page(
  text, uuid, public.order_type, public.order_status, uuid, boolean, boolean, boolean, integer, integer
);

CREATE OR REPLACE FUNCTION public.get_orders_page(
  p_role text,
  p_business_id uuid DEFAULT NULL,
  p_order_type public.order_type DEFAULT NULL,
  p_status public.order_status DEFAULT NULL,
  p_statuses public.order_status[] DEFAULT NULL,
  p_carpenter_user_id uuid DEFAULT NULL,
  p_direct_carpenter_only boolean DEFAULT false,
  p_actionable_receivables_only boolean DEFAULT false,
  p_pending_payments_only boolean DEFAULT false,
  p_page integer DEFAULT 0,
  p_page_size integer DEFAULT 20
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_role text := upper(coalesce(p_role, ''));
  v_limit integer := greatest(1, least(coalesce(p_page_size, 20), 100)) + 1;
  v_offset integer := greatest(0, coalesce(p_page, 0)) * greatest(1, least(coalesce(p_page_size, 20), 100));
  v_include_guest boolean := false;
  v_authorized boolean := false;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF v_role = 'CARPENTER' THEN
    v_authorized := true;
    v_include_guest := true;
  ELSIF v_role IN ('MANUFACTURER', 'DISTRIBUTOR', 'DEALER') THEN
    IF p_business_id IS NULL THEN
      RAISE EXCEPTION 'Business ID is required for role %', v_role USING ERRCODE = '22023';
    END IF;

    SELECT EXISTS (
      SELECT 1
      FROM public.user_businesses ub
      JOIN public.businesses b ON b.id = ub.business_id
      WHERE ub.user_id = v_uid
        AND ub.business_id = p_business_id
        AND ub.access_status = 'ACTIVE'
        AND b.status = 'ACTIVE'
        AND b.business_type::text = v_role
    ) INTO v_authorized;

    IF v_role = 'MANUFACTURER' AND (p_order_type IS NULL OR p_order_type = 'CARPENTER') THEN
      v_include_guest := true;
    END IF;
  ELSE
    RAISE EXCEPTION 'Invalid role: %', p_role USING ERRCODE = '22023';
  END IF;

  IF NOT v_authorized THEN
    RAISE EXCEPTION 'Not authorized to read orders for this business' USING ERRCODE = '42501';
  END IF;

  WITH paged_orders AS (
    SELECT o.*
    FROM public.orders o
    WHERE (
      (v_role = 'MANUFACTURER' AND o.manufacturer_business_id = p_business_id)
      OR (v_role = 'DISTRIBUTOR' AND o.distributor_business_id = p_business_id)
      OR (v_role = 'DEALER' AND o.dealer_business_id = p_business_id)
      OR (v_role = 'CARPENTER' AND o.carpenter_user_id = v_uid)
    )
    AND (p_order_type IS NULL OR o.order_type = p_order_type)
    AND (p_status IS NULL OR o.status = p_status)
    AND (
      p_statuses IS NULL
      OR array_length(p_statuses, 1) IS NULL
      OR o.status = ANY(p_statuses)
    )
    AND (
      v_role <> 'MANUFACTURER'
      OR p_carpenter_user_id IS NULL
      OR o.carpenter_user_id = p_carpenter_user_id
    )
    AND (
      NOT p_direct_carpenter_only
      OR o.dealer_business_id IS NULL
    )
    AND (
      NOT p_actionable_receivables_only
      OR (
        (o.order_type = 'CARPENTER' AND o.dealer_business_id IS NULL)
        OR o.order_type = 'DEALER'
      )
    )
    AND (
      NOT p_pending_payments_only
      OR o.payment_status = 'PENDING'
    )
    ORDER BY
      CASE WHEN p_pending_payments_only THEN o.payment_due_date END ASC NULLS LAST,
      o.created_at DESC
    LIMIT v_limit
    OFFSET v_offset
  ),
  hydrated AS (
    SELECT
      o.id,
      o.payment_due_date,
      o.created_at,
      jsonb_build_object(
        'id', o.id,
        'order_number', o.order_number,
        'order_type', o.order_type,
        'manufacturer_business_id', o.manufacturer_business_id,
        'distributor_business_id', o.distributor_business_id,
        'dealer_business_id', o.dealer_business_id,
        'carpenter_user_id', o.carpenter_user_id,
        'placed_by_user_id', o.placed_by_user_id,
        'status', o.status,
        'payment_status', o.payment_status,
        'payment_due_date', o.payment_due_date,
        'payment_notes', o.payment_notes,
        'notes', o.notes,
        'created_at', o.created_at,
        'manufacturer', CASE
          WHEN mfg.id IS NOT NULL THEN jsonb_build_object('business_name', mfg.business_name)
          ELSE NULL
        END,
        'distributor', CASE
          WHEN dist.id IS NOT NULL THEN jsonb_build_object('business_name', dist.business_name)
          ELSE NULL
        END,
        'dealer', CASE
          WHEN dlr.id IS NOT NULL THEN jsonb_build_object('business_name', dlr.business_name)
          ELSE NULL
        END,
        'carpenter', CASE
          WHEN carp.id IS NOT NULL THEN jsonb_build_object(
            'first_name', carp.first_name,
            'last_name', carp.last_name,
            'mobile', carp.mobile
          )
          ELSE NULL
        END,
        'order_items', COALESCE(items.items_json, '[]'::jsonb),
        'order_guests', CASE
          WHEN v_include_guest AND o.order_type = 'CARPENTER' THEN guest_data.guest_json
          ELSE NULL
        END
      ) AS row_json
    FROM paged_orders o
    LEFT JOIN public.businesses mfg ON mfg.id = o.manufacturer_business_id
    LEFT JOIN public.businesses dist ON dist.id = o.distributor_business_id
    LEFT JOIN public.businesses dlr ON dlr.id = o.dealer_business_id
    LEFT JOIN public.profiles carp ON carp.id = o.carpenter_user_id
    LEFT JOIN LATERAL (
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', oi.id,
          'order_id', oi.order_id,
          'product_id', oi.product_id,
          'quantity', oi.quantity,
          'unit_note', oi.unit_note,
          'products', CASE
            WHEN p.id IS NOT NULL THEN jsonb_build_object(
              'name', p.name,
              'unit', p.unit,
              'sku', p.sku,
              'finishing_code', p.finishing_code,
              'dimension', p.dimension,
              'thickness', p.thickness
            )
            ELSE NULL
          END
        )
        ORDER BY oi.created_at ASC
      ) AS items_json
      FROM public.order_items oi
      LEFT JOIN public.products p ON p.id = oi.product_id
      WHERE oi.order_id = o.id
    ) items ON true
    LEFT JOIN LATERAL (
      SELECT jsonb_build_object(
        'guests', jsonb_build_object(
          'id', g.id,
          'name', g.name,
          'mobile', g.mobile,
          'address', g.address,
          'pincode', g.pincode,
          'notes', g.notes
        )
      ) AS guest_json
      FROM public.order_guests og
      JOIN public.guests g ON g.id = og.guest_id
      WHERE v_include_guest
        AND o.order_type = 'CARPENTER'
        AND og.order_id = o.id
      LIMIT 1
    ) guest_data ON true
  )
  SELECT COALESCE(
    jsonb_agg(
      h.row_json
      ORDER BY
        CASE WHEN p_pending_payments_only THEN h.payment_due_date END ASC NULLS LAST,
        h.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM hydrated h;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_orders_page(
  text, uuid, public.order_type, public.order_status, public.order_status[], uuid, boolean, boolean, boolean, integer, integer
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.get_orders_page(
  text, uuid, public.order_type, public.order_status, public.order_status[], uuid, boolean, boolean, boolean, integer, integer
) TO authenticated;
