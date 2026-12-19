-- v2 Phase 1d: Notification Event Triggers for Dealer Tier & 4-Tier Order Lifecycle

-- 1. Orders: order.created (Distributor, Dealer, and Carpenter orders)
CREATE OR REPLACE FUNCTION public.trg_fn_notify_order_created()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.placed_by_user_id, (SELECT auth.uid()));
  v_distributor_name text;
  v_dealer_name text;
  v_carpenter_name text;
  v_deep_link text := '/orders/' || NEW.id::text;
  v_data jsonb := jsonb_build_object(
    'order_id', NEW.id,
    'order_number', NEW.order_number,
    'order_type', NEW.order_type::text,
    'status', NEW.status::text
  );
BEGIN
  SELECT b.business_name INTO v_distributor_name
  FROM public.businesses b
  WHERE b.id = NEW.distributor_business_id;

  IF NEW.dealer_business_id IS NOT NULL THEN
    SELECT b.business_name INTO v_dealer_name
    FROM public.businesses b
    WHERE b.id = NEW.dealer_business_id;
  END IF;

  IF NEW.order_type = 'DISTRIBUTOR' THEN
    PERFORM public.enqueue_business_notification(
      NEW.manufacturer_business_id,
      ARRAY['MO']::public.business_role[],
      'order.created',
      'New Distributor Order',
      format(
        'Order %s placed by %s.',
        NEW.order_number,
        COALESCE(NULLIF(trim(v_distributor_name), ''), 'a distributor')
      ),
      'orders',
      v_data,
      v_deep_link,
      v_actor_id
    );

  ELSIF NEW.order_type = 'DEALER' THEN
    -- Notify Distributor Owners (DO) who fulfill Dealer orders
    PERFORM public.enqueue_business_notification(
      NEW.distributor_business_id,
      ARRAY['DO']::public.business_role[],
      'order.created',
      'New Dealer Order',
      format(
        'Order %s placed by %s.',
        NEW.order_number,
        COALESCE(NULLIF(trim(v_dealer_name), ''), 'a dealer')
      ),
      'orders',
      v_data,
      v_deep_link,
      v_actor_id
    );

    -- Notify Manufacturer Owners (MO) for visibility
    PERFORM public.enqueue_business_notification(
      NEW.manufacturer_business_id,
      ARRAY['MO']::public.business_role[],
      'order.created',
      'New Dealer Order',
      format(
        'Order %s placed by %s via %s.',
        NEW.order_number,
        COALESCE(NULLIF(trim(v_dealer_name), ''), 'a dealer'),
        COALESCE(NULLIF(trim(v_distributor_name), ''), 'a distributor')
      ),
      'orders',
      v_data,
      v_deep_link,
      v_actor_id
    );

  ELSIF NEW.order_type = 'CARPENTER' THEN
    IF NEW.carpenter_user_id IS NOT NULL THEN
      SELECT NULLIF(trim(COALESCE(p.first_name, '') || ' ' || COALESCE(p.last_name, '')), '')
        INTO v_carpenter_name
      FROM public.profiles p
      WHERE p.id = NEW.carpenter_user_id;
    END IF;

    IF NEW.dealer_business_id IS NOT NULL THEN
      -- Notify Dealer Owners (DLO) who fulfill this Carpenter order
      PERFORM public.enqueue_business_notification(
        NEW.dealer_business_id,
        ARRAY['DLO']::public.business_role[],
        'order.created',
        'New Carpenter Order',
        format(
          'Order %s placed by %s.',
          NEW.order_number,
          COALESCE(v_carpenter_name, 'a carpenter')
        ),
        'orders',
        v_data,
        v_deep_link,
        v_actor_id
      );

      -- Notify upstream Distributor Owners (DO)
      PERFORM public.enqueue_business_notification(
        NEW.distributor_business_id,
        ARRAY['DO']::public.business_role[],
        'order.created',
        'New Carpenter Order',
        format(
          'Order %s placed via dealer %s.',
          NEW.order_number,
          COALESCE(NULLIF(trim(v_dealer_name), ''), 'a dealer')
        ),
        'orders',
        v_data,
        v_deep_link,
        v_actor_id
      );

      -- Notify Manufacturer Owners (MO)
      PERFORM public.enqueue_business_notification(
        NEW.manufacturer_business_id,
        ARRAY['MO']::public.business_role[],
        'order.created',
        'New Carpenter Order',
        format(
          'Order %s placed via %s (%s).',
          NEW.order_number,
          COALESCE(NULLIF(trim(v_dealer_name), ''), 'a dealer'),
          COALESCE(NULLIF(trim(v_distributor_name), ''), 'a distributor')
        ),
        'orders',
        v_data,
        v_deep_link,
        v_actor_id
      );
    ELSE
      -- Direct Carpenter -> Distributor order
      PERFORM public.enqueue_business_notification(
        NEW.distributor_business_id,
        ARRAY['DO']::public.business_role[],
        'order.created',
        'New Carpenter Order',
        format(
          'Order %s placed by %s.',
          NEW.order_number,
          COALESCE(v_carpenter_name, 'a carpenter')
        ),
        'orders',
        v_data,
        v_deep_link,
        v_actor_id
      );

      PERFORM public.enqueue_business_notification(
        NEW.manufacturer_business_id,
        ARRAY['MO']::public.business_role[],
        'order.created',
        'New Carpenter Order',
        format(
          'Order %s placed via %s.',
          NEW.order_number,
          COALESCE(NULLIF(trim(v_distributor_name), ''), 'a distributor')
        ),
        'orders',
        v_data,
        v_deep_link,
        v_actor_id
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- 2. Orders: order.status_changed
CREATE OR REPLACE FUNCTION public.trg_fn_notify_order_status_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_status_label text := initcap(NEW.status::text);
  v_title text := format('Order %s %s', NEW.order_number, v_status_label);
  v_body text := format('Order %s status changed to %s.', NEW.order_number, v_status_label);
  v_deep_link text := '/orders/' || NEW.id::text;
  v_data jsonb := jsonb_build_object(
    'order_id', NEW.id,
    'order_number', NEW.order_number,
    'order_type', NEW.order_type::text,
    'old_status', OLD.status::text,
    'new_status', NEW.status::text
  );
BEGIN
  PERFORM public.enqueue_business_notification(
    NEW.manufacturer_business_id,
    ARRAY['MO']::public.business_role[],
    'order.status_changed',
    v_title,
    v_body,
    'orders',
    v_data,
    v_deep_link,
    v_actor_id
  );

  PERFORM public.enqueue_business_notification(
    NEW.distributor_business_id,
    ARRAY['DO']::public.business_role[],
    'order.status_changed',
    v_title,
    v_body,
    'orders',
    v_data,
    v_deep_link,
    v_actor_id
  );

  IF NEW.dealer_business_id IS NOT NULL THEN
    PERFORM public.enqueue_business_notification(
      NEW.dealer_business_id,
      ARRAY['DLO']::public.business_role[],
      'order.status_changed',
      v_title,
      v_body,
      'orders',
      v_data,
      v_deep_link,
      v_actor_id
    );
  END IF;

  IF NEW.order_type = 'CARPENTER'
     AND NEW.carpenter_user_id IS NOT NULL
     AND (v_actor_id IS NULL OR NEW.carpenter_user_id <> v_actor_id)
  THEN
    PERFORM public.enqueue_notification(
      NEW.carpenter_user_id,
      'order.status_changed',
      v_title,
      v_body,
      'orders',
      v_data,
      v_deep_link,
      COALESCE(NEW.dealer_business_id, NEW.distributor_business_id)
    );
  END IF;

  RETURN NEW;
END;
$$;

-- 3. Payments: payment.marked_paid
CREATE OR REPLACE FUNCTION public.trg_fn_notify_payment_marked_paid()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_title text := format('Payment Recorded for %s', NEW.order_number);
  v_body text := format('Payment for order %s has been marked as paid.', NEW.order_number);
  v_deep_link text := '/orders/' || NEW.id::text;
  v_data jsonb := jsonb_build_object(
    'order_id', NEW.id,
    'order_number', NEW.order_number,
    'order_type', NEW.order_type::text,
    'payment_status', NEW.payment_status::text
  );
BEGIN
  IF NEW.order_type = 'DISTRIBUTOR' THEN
    PERFORM public.enqueue_business_notification(
      NEW.manufacturer_business_id,
      ARRAY['MO']::public.business_role[],
      'payment.marked_paid',
      v_title,
      v_body,
      'payments',
      v_data,
      v_deep_link,
      v_actor_id
    );

    PERFORM public.enqueue_business_notification(
      NEW.distributor_business_id,
      ARRAY['DO']::public.business_role[],
      'payment.marked_paid',
      v_title,
      v_body,
      'payments',
      v_data,
      v_deep_link,
      v_actor_id
    );

  ELSIF NEW.order_type = 'DEALER' AND NEW.dealer_business_id IS NOT NULL THEN
    PERFORM public.enqueue_business_notification(
      NEW.distributor_business_id,
      ARRAY['DO']::public.business_role[],
      'payment.marked_paid',
      v_title,
      v_body,
      'payments',
      v_data,
      v_deep_link,
      v_actor_id
    );

    PERFORM public.enqueue_business_notification(
      NEW.dealer_business_id,
      ARRAY['DLO']::public.business_role[],
      'payment.marked_paid',
      v_title,
      v_body,
      'payments',
      v_data,
      v_deep_link,
      v_actor_id
    );

  ELSIF NEW.order_type = 'CARPENTER' THEN
    IF NEW.dealer_business_id IS NOT NULL THEN
      PERFORM public.enqueue_business_notification(
        NEW.dealer_business_id,
        ARRAY['DLO']::public.business_role[],
        'payment.marked_paid',
        v_title,
        v_body,
        'payments',
        v_data,
        v_deep_link,
        v_actor_id
      );
    ELSE
      PERFORM public.enqueue_business_notification(
        NEW.distributor_business_id,
        ARRAY['DO']::public.business_role[],
        'payment.marked_paid',
        v_title,
        v_body,
        'payments',
        v_data,
        v_deep_link,
        v_actor_id
      );
    END IF;

    IF NEW.carpenter_user_id IS NOT NULL
       AND (v_actor_id IS NULL OR NEW.carpenter_user_id <> v_actor_id)
    THEN
      PERFORM public.enqueue_notification(
        NEW.carpenter_user_id,
        'payment.marked_paid',
        v_title,
        v_body,
        'payments',
        v_data,
        v_deep_link,
        COALESCE(NEW.dealer_business_id, NEW.distributor_business_id)
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- 4. Network: Dealer -> Distributor connection requested & status updated
CREATE OR REPLACE FUNCTION public.trg_fn_notify_dealer_requested()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.invited_by, (SELECT auth.uid()));
  v_dealer_name text;
BEGIN
  SELECT b.business_name INTO v_dealer_name
  FROM public.businesses b
  WHERE b.id = NEW.dealer_business_id;

  PERFORM public.enqueue_business_notification(
    NEW.distributor_business_id,
    ARRAY['DO']::public.business_role[],
    'network.dealer_requested',
    'New Dealer Request',
    format(
      '%s requested to join your dealer network.',
      COALESCE(NULLIF(trim(v_dealer_name), ''), 'A dealer')
    ),
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'distributor_business_id', NEW.distributor_business_id,
      'dealer_business_id', NEW.dealer_business_id,
      'status', NEW.status::text
    ),
    '/distributor/carpenters',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_dist_deal_notify_requested
  AFTER INSERT ON public.distributor_dealers
  FOR EACH ROW
  WHEN (NEW.status = 'PENDING')
  EXECUTE FUNCTION public.trg_fn_notify_dealer_requested();

CREATE OR REPLACE FUNCTION public.trg_fn_notify_dealer_status_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.approved_by, (SELECT auth.uid()));
  v_distributor_name text;
  v_event_type text;
  v_title text;
  v_body text;
BEGIN
  SELECT b.business_name INTO v_distributor_name
  FROM public.businesses b
  WHERE b.id = NEW.distributor_business_id;

  IF NEW.status = 'ACTIVE' THEN
    v_event_type := 'network.dealer_approved';
    v_title := 'Dealer Connection Approved';
    v_body := format(
      '%s approved your dealer connection request.',
      COALESCE(NULLIF(trim(v_distributor_name), ''), 'A distributor')
    );
  ELSE
    v_event_type := 'network.dealer_rejected';
    IF OLD.status = 'PENDING' THEN
      v_title := 'Dealer Connection Declined';
      v_body := format(
        '%s declined your dealer connection request.',
        COALESCE(NULLIF(trim(v_distributor_name), ''), 'A distributor')
      );
    ELSE
      v_title := 'Dealer Connection Updated';
      v_body := format(
        'Your connection with %s is now %s.',
        COALESCE(NULLIF(trim(v_distributor_name), ''), 'a distributor'),
        lower(NEW.status::text)
      );
    END IF;
  END IF;

  PERFORM public.enqueue_business_notification(
    NEW.dealer_business_id,
    ARRAY['DLO']::public.business_role[],
    v_event_type,
    v_title,
    v_body,
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'distributor_business_id', NEW.distributor_business_id,
      'dealer_business_id', NEW.dealer_business_id,
      'old_status', OLD.status::text,
      'new_status', NEW.status::text
    ),
    '/dealer/orders',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_dist_deal_notify_status_changed
  AFTER UPDATE OF status ON public.distributor_dealers
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status AND NEW.status IN ('ACTIVE', 'BLOCKED', 'INACTIVE'))
  EXECUTE FUNCTION public.trg_fn_notify_dealer_status_changed();

-- 5. Network: Carpenter joined Dealer
CREATE OR REPLACE FUNCTION public.trg_fn_notify_dealer_carpenter_joined()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.invited_by, (SELECT auth.uid()));
  v_carpenter_name text;
BEGIN
  SELECT NULLIF(trim(COALESCE(p.first_name, '') || ' ' || COALESCE(p.last_name, '')), '')
    INTO v_carpenter_name
  FROM public.profiles p
  WHERE p.id = NEW.carpenter_user_id;

  PERFORM public.enqueue_business_notification(
    NEW.dealer_business_id,
    ARRAY['DLO']::public.business_role[],
    'network.carpenter_joined',
    'New Carpenter Joined',
    format(
      '%s joined your carpenter network.',
      COALESCE(v_carpenter_name, 'A carpenter')
    ),
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'dealer_business_id', NEW.dealer_business_id,
      'carpenter_user_id', NEW.carpenter_user_id
    ),
    '/dealer/carpenters',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_deal_carp_notify_joined
  AFTER INSERT ON public.dealer_carpenters
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_notify_dealer_carpenter_joined();

-- 6. KYC: kyc.submitted (include Dealers and Dealer-connected Carpenters)
CREATE OR REPLACE FUNCTION public.trg_fn_notify_kyc_submitted()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_submitter_name text;
  v_mfg record;
BEGIN
  SELECT NULLIF(trim(COALESCE(p.first_name, '') || ' ' || COALESCE(p.last_name, '')), '')
    INTO v_submitter_name
  FROM public.profiles p
  WHERE p.id = NEW.user_id;

  FOR v_mfg IN
    -- Distributor user -> Manufacturer
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.user_businesses ub
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = ub.business_id
     AND md.status = 'ACTIVE'
    WHERE ub.user_id = NEW.user_id
      AND ub.access_status = 'ACTIVE'
    UNION
    -- Dealer user -> Distributor -> Manufacturer
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.user_businesses ub
    JOIN public.distributor_dealers dd
      ON dd.dealer_business_id = ub.business_id
     AND dd.status = 'ACTIVE'
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dd.distributor_business_id
     AND md.status = 'ACTIVE'
    WHERE ub.user_id = NEW.user_id
      AND ub.access_status = 'ACTIVE'
    UNION
    -- Direct Carpenter -> Distributor -> Manufacturer
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dc.distributor_business_id
     AND md.status = 'ACTIVE'
    WHERE dc.carpenter_user_id = NEW.user_id
      AND dc.status = 'ACTIVE'
    UNION
    -- Dealer Carpenter -> Dealer -> Distributor -> Manufacturer
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.dealer_carpenters dlc
    JOIN public.distributor_dealers dd
      ON dd.dealer_business_id = dlc.dealer_business_id
     AND dd.status = 'ACTIVE'
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dd.distributor_business_id
     AND md.status = 'ACTIVE'
    WHERE dlc.carpenter_user_id = NEW.user_id
      AND dlc.status = 'ACTIVE'
  LOOP
    PERFORM public.enqueue_business_notification(
      v_mfg.manufacturer_business_id,
      ARRAY['MO']::public.business_role[],
      'kyc.submitted',
      'KYC Submitted for Review',
      format(
        '%s submitted Aadhaar KYC for verification.',
        COALESCE(v_submitter_name, 'A partner')
      ),
      'kyc',
      jsonb_build_object(
        'kyc_user_id', NEW.user_id,
        'status', NEW.status::text
      ),
      '/manufacturer/network',
      NEW.user_id
    );
  END LOOP;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.trg_fn_notify_dealer_requested() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_dealer_status_changed() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_dealer_carpenter_joined() FROM PUBLIC, anon, authenticated;
