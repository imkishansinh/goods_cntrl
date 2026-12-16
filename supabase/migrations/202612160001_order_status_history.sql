-- Order History Timeline: table, RLS, automatic status-change trigger, backfill, and secure RPC

-- 1. Order Status History Table
CREATE TABLE public.order_status_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  from_status public.order_status,
  to_status public.order_status NOT NULL,
  changed_by_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_order_status_history_order_id
  ON public.order_status_history(order_id, created_at ASC);

CREATE INDEX idx_order_status_history_changed_by
  ON public.order_status_history(changed_by_user_id);

-- 2. Enable RLS (read-only for order participants; writes happen strictly via SECURITY DEFINER trigger)
ALTER TABLE public.order_status_history ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Participants can read order status history"
  ON public.order_status_history FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = order_id
        AND (
          o.carpenter_user_id = (select auth.uid())
          OR o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
          OR o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
        )
    )
  );

-- 3. Automatic Trigger Function on public.orders
CREATE OR REPLACE FUNCTION public.log_order_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_actor_id := COALESCE(auth.uid(), NEW.placed_by_user_id);
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      changed_by_user_id,
      created_at
    ) VALUES (
      NEW.id,
      NULL,
      NEW.status,
      v_actor_id,
      NEW.created_at
    );
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' AND OLD.status IS DISTINCT FROM NEW.status THEN
    v_actor_id := auth.uid();
    INSERT INTO public.order_status_history (
      order_id,
      from_status,
      to_status,
      changed_by_user_id,
      created_at
    ) VALUES (
      NEW.id,
      OLD.status,
      NEW.status,
      v_actor_id,
      now()
    );
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_log_status_insert
  AFTER INSERT ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.log_order_status_change();

CREATE TRIGGER trg_orders_log_status_update
  AFTER UPDATE OF status ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.log_order_status_change();

-- 4. Backfill existing orders
INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  changed_by_user_id,
  created_at
)
SELECT
  o.id,
  NULL,
  'ORDERED'::public.order_status,
  o.placed_by_user_id,
  o.created_at
FROM public.orders o
WHERE NOT EXISTS (
  SELECT 1 FROM public.order_status_history h
  WHERE h.order_id = o.id
);

INSERT INTO public.order_status_history (
  order_id,
  from_status,
  to_status,
  changed_by_user_id,
  created_at
)
SELECT
  o.id,
  'ORDERED'::public.order_status,
  o.status,
  NULL,
  GREATEST(o.updated_at, o.created_at + interval '1 millisecond')
FROM public.orders o
WHERE o.status <> 'ORDERED'::public.order_status
  AND NOT EXISTS (
    SELECT 1 FROM public.order_status_history h
    WHERE h.order_id = o.id
      AND h.to_status = o.status
  );

-- 5. Secure RPC to fetch order timeline with actor display name & role
--    (Avoids weakening profiles RLS while allowing all participants to see who changed status)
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

REVOKE ALL ON FUNCTION public.get_order_status_history(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_order_status_history(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_order_status_history(uuid) TO authenticated;
