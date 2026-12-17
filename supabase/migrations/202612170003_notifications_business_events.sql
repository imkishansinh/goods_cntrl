-- v1.1 Phase C: Business Event Notification Triggers
-- Note: Per initial v1.1 release scope, accountant roles (MA, DA) are excluded
-- from business notifications; only Manufacturer Owners (MO), Distributor Owners (DO),
-- and Carpenters are notified.

-- 1. Orders: order.created
CREATE OR REPLACE FUNCTION public.trg_fn_notify_order_created()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.placed_by_user_id, (SELECT auth.uid()));
  v_distributor_name text;
  v_carpenter_name text;
  v_deep_link text := '/orders/' || NEW.id::text;
  v_data jsonb := jsonb_build_object(
    'order_id', NEW.id,
    'order_number', NEW.order_number,
    'order_type', NEW.order_type::text,
    'status', NEW.status::text
  );
BEGIN
  SELECT b.business_name
    INTO v_distributor_name
  FROM public.businesses b
  WHERE b.id = NEW.distributor_business_id;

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
  ELSIF NEW.order_type = 'CARPENTER' THEN
    IF NEW.carpenter_user_id IS NOT NULL THEN
      SELECT NULLIF(trim(COALESCE(p.first_name, '') || ' ' || COALESCE(p.last_name, '')), '')
        INTO v_carpenter_name
      FROM public.profiles p
      WHERE p.id = NEW.carpenter_user_id;
    END IF;

    -- Notify Distributor Owners (DO)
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

    -- Notify Manufacturer Owners (MO)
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

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_notify_created ON public.orders;
CREATE TRIGGER trg_orders_notify_created
  AFTER INSERT ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_notify_order_created();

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
  -- Notify Manufacturer Owners (MO), excluding actor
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

  -- Notify Distributor Owners (DO), excluding actor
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

  -- Notify Carpenter (for carpenter orders), excluding actor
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
      NEW.distributor_business_id
    );
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_notify_status_changed ON public.orders;
CREATE TRIGGER trg_orders_notify_status_changed
  AFTER UPDATE OF status ON public.orders
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION public.trg_fn_notify_order_status_changed();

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
    -- Notify Manufacturer Owners (MO), excluding actor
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

    -- Notify Distributor Owners (DO), excluding actor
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
  ELSIF NEW.order_type = 'CARPENTER' THEN
    -- Notify Distributor Owners (DO), excluding actor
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

    -- Notify Carpenter, excluding actor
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
        NEW.distributor_business_id
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_notify_payment_paid ON public.orders;
CREATE TRIGGER trg_orders_notify_payment_paid
  AFTER UPDATE OF payment_status ON public.orders
  FOR EACH ROW
  WHEN (OLD.payment_status IS DISTINCT FROM NEW.payment_status AND NEW.payment_status = 'PAID')
  EXECUTE FUNCTION public.trg_fn_notify_payment_marked_paid();

-- 4. Network: network.distributor_requested
CREATE OR REPLACE FUNCTION public.trg_fn_notify_distributor_requested()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.invited_by, (SELECT auth.uid()));
  v_distributor_name text;
BEGIN
  SELECT b.business_name
    INTO v_distributor_name
  FROM public.businesses b
  WHERE b.id = NEW.distributor_business_id;

  PERFORM public.enqueue_business_notification(
    NEW.manufacturer_business_id,
    ARRAY['MO']::public.business_role[],
    'network.distributor_requested',
    'New Distributor Request',
    format(
      '%s requested to connect to your network.',
      COALESCE(NULLIF(trim(v_distributor_name), ''), 'A distributor')
    ),
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'manufacturer_business_id', NEW.manufacturer_business_id,
      'distributor_business_id', NEW.distributor_business_id,
      'status', NEW.status::text
    ),
    '/manufacturer/network',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_mfg_dist_notify_requested ON public.manufacturer_distributors;
CREATE TRIGGER trg_mfg_dist_notify_requested
  AFTER INSERT ON public.manufacturer_distributors
  FOR EACH ROW
  WHEN (NEW.status = 'PENDING')
  EXECUTE FUNCTION public.trg_fn_notify_distributor_requested();

-- 5. Network: network.distributor_approved / network.distributor_rejected
CREATE OR REPLACE FUNCTION public.trg_fn_notify_distributor_status_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.approved_by, (SELECT auth.uid()));
  v_manufacturer_name text;
  v_event_type text;
  v_title text;
  v_body text;
BEGIN
  SELECT b.business_name
    INTO v_manufacturer_name
  FROM public.businesses b
  WHERE b.id = NEW.manufacturer_business_id;

  IF NEW.status = 'ACTIVE' THEN
    v_event_type := 'network.distributor_approved';
    v_title := 'Connection Approved';
    v_body := format(
      '%s approved your connection request.',
      COALESCE(NULLIF(trim(v_manufacturer_name), ''), 'A manufacturer')
    );
  ELSE
    v_event_type := 'network.distributor_rejected';
    IF OLD.status = 'PENDING' THEN
      v_title := 'Connection Request Declined';
      v_body := format(
        '%s declined your connection request.',
        COALESCE(NULLIF(trim(v_manufacturer_name), ''), 'A manufacturer')
      );
    ELSE
      v_title := 'Connection Updated';
      v_body := format(
        'Your connection with %s is now %s.',
        COALESCE(NULLIF(trim(v_manufacturer_name), ''), 'a manufacturer'),
        lower(NEW.status::text)
      );
    END IF;
  END IF;

  PERFORM public.enqueue_business_notification(
    NEW.distributor_business_id,
    ARRAY['DO']::public.business_role[],
    v_event_type,
    v_title,
    v_body,
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'manufacturer_business_id', NEW.manufacturer_business_id,
      'distributor_business_id', NEW.distributor_business_id,
      'old_status', OLD.status::text,
      'new_status', NEW.status::text
    ),
    '/distributor/orders',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_mfg_dist_notify_status_changed ON public.manufacturer_distributors;
CREATE TRIGGER trg_mfg_dist_notify_status_changed
  AFTER UPDATE OF status ON public.manufacturer_distributors
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status AND NEW.status IN ('ACTIVE', 'BLOCKED', 'INACTIVE'))
  EXECUTE FUNCTION public.trg_fn_notify_distributor_status_changed();

-- 6. Network: network.carpenter_joined
CREATE OR REPLACE FUNCTION public.trg_fn_notify_carpenter_joined()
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
    NEW.distributor_business_id,
    ARRAY['DO']::public.business_role[],
    'network.carpenter_joined',
    'New Carpenter Joined',
    format(
      '%s joined your carpenter network.',
      COALESCE(v_carpenter_name, 'A carpenter')
    ),
    'network',
    jsonb_build_object(
      'connection_id', NEW.id,
      'distributor_business_id', NEW.distributor_business_id,
      'carpenter_user_id', NEW.carpenter_user_id
    ),
    '/distributor/carpenters',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dist_carp_notify_joined ON public.distributor_carpenters;
CREATE TRIGGER trg_dist_carp_notify_joined
  AFTER INSERT ON public.distributor_carpenters
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_notify_carpenter_joined();

-- 7. KYC: kyc.submitted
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

  -- Find all connected active Manufacturers for either a Distributor user or a Carpenter user
  FOR v_mfg IN
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.user_businesses ub
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = ub.business_id
     AND md.status = 'ACTIVE'
    WHERE ub.user_id = NEW.user_id
      AND ub.access_status = 'ACTIVE'
    UNION
    SELECT DISTINCT md.manufacturer_business_id
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dc.distributor_business_id
     AND md.status = 'ACTIVE'
    WHERE dc.carpenter_user_id = NEW.user_id
      AND dc.status = 'ACTIVE'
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

DROP TRIGGER IF EXISTS trg_user_kyc_notify_submitted ON public.user_kyc;
DROP TRIGGER IF EXISTS trg_user_kyc_notify_submitted_insert ON public.user_kyc;
CREATE TRIGGER trg_user_kyc_notify_submitted_insert
  AFTER INSERT ON public.user_kyc
  FOR EACH ROW
  WHEN (NEW.status = 'SUBMITTED')
  EXECUTE FUNCTION public.trg_fn_notify_kyc_submitted();

DROP TRIGGER IF EXISTS trg_user_kyc_notify_submitted_update ON public.user_kyc;
CREATE TRIGGER trg_user_kyc_notify_submitted_update
  AFTER UPDATE ON public.user_kyc
  FOR EACH ROW
  WHEN (
    NEW.status = 'SUBMITTED'
    AND (
      OLD.status IS DISTINCT FROM NEW.status
      OR OLD.submitted_at IS DISTINCT FROM NEW.submitted_at
    )
  )
  EXECUTE FUNCTION public.trg_fn_notify_kyc_submitted();

-- 8. KYC: kyc.verified / kyc.rejected
CREATE OR REPLACE FUNCTION public.trg_fn_notify_kyc_reviewed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := COALESCE(NEW.reviewed_by, (SELECT auth.uid()));
  v_event_type text;
  v_title text;
  v_body text;
BEGIN
  IF v_actor_id IS NOT NULL AND NEW.user_id = v_actor_id THEN
    RETURN NEW;
  END IF;

  IF NEW.status = 'VERIFIED' THEN
    v_event_type := 'kyc.verified';
    v_title := 'KYC Verified';
    v_body := 'Your Aadhaar KYC has been verified. You now have full access.';
  ELSE
    v_event_type := 'kyc.rejected';
    v_title := 'KYC Rejected';
    IF NULLIF(trim(COALESCE(NEW.rejection_reason, '')), '') IS NOT NULL THEN
      v_body := format('Your Aadhaar KYC was rejected: %s', trim(NEW.rejection_reason));
    ELSE
      v_body := 'Your Aadhaar KYC was rejected. Please review and resubmit.';
    END IF;
  END IF;

  PERFORM public.enqueue_notification(
    NEW.user_id,
    v_event_type,
    v_title,
    v_body,
    'kyc',
    jsonb_build_object(
      'kyc_user_id', NEW.user_id,
      'status', NEW.status::text,
      'rejection_reason', NEW.rejection_reason
    ),
    '/kyc',
    NULL
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_user_kyc_notify_reviewed ON public.user_kyc;
CREATE TRIGGER trg_user_kyc_notify_reviewed
  AFTER UPDATE OF status ON public.user_kyc
  FOR EACH ROW
  WHEN (OLD.status IS DISTINCT FROM NEW.status AND NEW.status IN ('VERIFIED', 'REJECTED'))
  EXECUTE FUNCTION public.trg_fn_notify_kyc_reviewed();

-- 9. Account: account.manufacturer_approved
CREATE OR REPLACE FUNCTION public.trg_fn_notify_manufacturer_approved()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
BEGIN
  PERFORM public.enqueue_business_notification(
    NEW.id,
    ARRAY['MO']::public.business_role[],
    'account.manufacturer_approved',
    'Business Account Approved',
    format(
      '%s is now active on GoodsCntrl. You can start managing products and orders.',
      NEW.business_name
    ),
    'account',
    jsonb_build_object(
      'business_id', NEW.id,
      'business_name', NEW.business_name,
      'status', NEW.status::text
    ),
    '/manufacturer/orders',
    v_actor_id
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_businesses_notify_manufacturer_approved ON public.businesses;
CREATE TRIGGER trg_businesses_notify_manufacturer_approved
  AFTER UPDATE OF status ON public.businesses
  FOR EACH ROW
  WHEN (
    OLD.status = 'PENDING'
    AND NEW.status = 'ACTIVE'
    AND NEW.business_type = 'MANUFACTURER'
  )
  EXECUTE FUNCTION public.trg_fn_notify_manufacturer_approved();

-- Harden trigger function execution privileges
REVOKE ALL ON FUNCTION public.trg_fn_notify_order_created() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_order_status_changed() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_payment_marked_paid() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_distributor_requested() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_distributor_status_changed() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_carpenter_joined() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_kyc_submitted() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_kyc_reviewed() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.trg_fn_notify_manufacturer_approved() FROM PUBLIC, anon, authenticated;
