-- v1.1 Phase A: Notification Foundation (Tables, RLS, Realtime, RPCs & Event Producer Helpers)

-- 1. Enable pg_net for Database Webhooks -> Edge Function push delivery
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

-- 2. Enums
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'notification_platform' AND typnamespace = 'public'::regnamespace) THEN
    CREATE TYPE public.notification_platform AS ENUM ('ANDROID', 'IOS', 'WEB');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'notification_channel' AND typnamespace = 'public'::regnamespace) THEN
    CREATE TYPE public.notification_channel AS ENUM ('PUSH', 'IN_APP', 'EMAIL', 'SMS', 'WHATSAPP');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'notification_delivery_status' AND typnamespace = 'public'::regnamespace) THEN
    CREATE TYPE public.notification_delivery_status AS ENUM ('PENDING', 'SENT', 'FAILED', 'SKIPPED');
  END IF;
END
$$;

-- 3. Multi-Device Push Token Registry
CREATE TABLE IF NOT EXISTS public.user_devices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  fcm_token text NOT NULL UNIQUE,
  platform public.notification_platform NOT NULL,
  device_name text,
  app_version text,
  is_active boolean NOT NULL DEFAULT true,
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_user_devices_user_active
  ON public.user_devices (user_id)
  WHERE is_active = true;

CREATE TRIGGER trg_user_devices_updated_at
  BEFORE UPDATE ON public.user_devices
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.user_devices ENABLE ROW LEVEL SECURITY;

CREATE POLICY user_devices_select_own
  ON public.user_devices
  FOR SELECT
  TO authenticated
  USING ((select auth.uid()) = user_id);

CREATE POLICY user_devices_delete_own
  ON public.user_devices
  FOR DELETE
  TO authenticated
  USING ((select auth.uid()) = user_id);

-- 4. Per-User Notification Preferences
CREATE TABLE IF NOT EXISTS public.notification_preferences (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  push_enabled boolean NOT NULL DEFAULT true,
  in_app_enabled boolean NOT NULL DEFAULT true,
  category_preferences jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_notification_preferences_updated_at
  BEFORE UPDATE ON public.notification_preferences
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.notification_preferences ENABLE ROW LEVEL SECURITY;

CREATE POLICY notification_preferences_select_own
  ON public.notification_preferences
  FOR SELECT
  TO authenticated
  USING ((select auth.uid()) = user_id);

CREATE POLICY notification_preferences_insert_own
  ON public.notification_preferences
  FOR INSERT
  TO authenticated
  WITH CHECK ((select auth.uid()) = user_id);

CREATE POLICY notification_preferences_update_own
  ON public.notification_preferences
  FOR UPDATE
  TO authenticated
  USING ((select auth.uid()) = user_id)
  WITH CHECK ((select auth.uid()) = user_id);

-- 5. Canonical Notifications Table (In-App Inbox & Push Outbox)
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  business_id uuid REFERENCES public.businesses(id) ON DELETE SET NULL,
  category text NOT NULL DEFAULT 'general',
  event_type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  data jsonb NOT NULL DEFAULT '{}'::jsonb,
  deep_link text,
  is_read boolean NOT NULL DEFAULT false,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notifications_recipient_created
  ON public.notifications (recipient_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_notifications_recipient_unread
  ON public.notifications (recipient_user_id)
  WHERE is_read = false;

CREATE INDEX IF NOT EXISTS idx_notifications_business_id
  ON public.notifications (business_id)
  WHERE business_id IS NOT NULL;

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- Clients may only read their own notifications; inserts/read-updates go through hardened RPCs.
CREATE POLICY notifications_select_own
  ON public.notifications
  FOR SELECT
  TO authenticated
  USING ((select auth.uid()) = recipient_user_id);

-- Enable Realtime postgres_changes for live inbox & unread badge updates
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'notifications'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
  END IF;
END
$$;

-- 6. Delivery Audit Log (Service-role / Admin observability; ready for Push, Email, WhatsApp, SMS)
CREATE TABLE IF NOT EXISTS public.notification_deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  channel public.notification_channel NOT NULL,
  device_id uuid REFERENCES public.user_devices(id) ON DELETE SET NULL,
  status public.notification_delivery_status NOT NULL DEFAULT 'PENDING',
  provider_message_id text,
  error_code text,
  error_message text,
  attempt_count integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_notification_id
  ON public.notification_deliveries (notification_id);

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_device_id
  ON public.notification_deliveries (device_id)
  WHERE device_id IS NOT NULL;

CREATE TRIGGER trg_notification_deliveries_updated_at
  BEFORE UPDATE ON public.notification_deliveries
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.notification_deliveries ENABLE ROW LEVEL SECURITY;

-- 7. Internal Event Producer Helpers (called by future DB triggers/RPCs or service_role)
CREATE OR REPLACE FUNCTION public.enqueue_notification(
  p_recipient_user_id uuid,
  p_event_type text,
  p_title text,
  p_body text,
  p_category text DEFAULT 'general',
  p_data jsonb DEFAULT '{}'::jsonb,
  p_deep_link text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_in_app_enabled boolean := true;
  v_notification_id uuid;
BEGIN
  -- Respect user's in_app_enabled preference if a row exists
  SELECT COALESCE(np.in_app_enabled, true)
    INTO v_in_app_enabled
  FROM public.notification_preferences np
  WHERE np.user_id = p_recipient_user_id;

  IF NOT COALESCE(v_in_app_enabled, true) THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.notifications (
    recipient_user_id,
    business_id,
    category,
    event_type,
    title,
    body,
    data,
    deep_link
  )
  VALUES (
    p_recipient_user_id,
    p_business_id,
    COALESCE(NULLIF(trim(p_category), ''), 'general'),
    trim(p_event_type),
    trim(p_title),
    trim(p_body),
    COALESCE(p_data, '{}'::jsonb),
    NULLIF(trim(COALESCE(p_deep_link, '')), '')
  )
  RETURNING id INTO v_notification_id;

  RETURN v_notification_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.enqueue_business_notification(
  p_business_id uuid,
  p_roles public.business_role[],
  p_event_type text,
  p_title text,
  p_body text,
  p_category text DEFAULT 'general',
  p_data jsonb DEFAULT '{}'::jsonb,
  p_deep_link text DEFAULT NULL,
  p_exclude_user_id uuid DEFAULT NULL
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_member record;
  v_count integer := 0;
  v_id uuid;
BEGIN
  FOR v_member IN
    SELECT DISTINCT ub.user_id
    FROM public.user_businesses ub
    WHERE ub.business_id = p_business_id
      AND ub.access_status = 'ACTIVE'
      AND (p_roles IS NULL OR ub.user_role = ANY(p_roles))
      AND (p_exclude_user_id IS NULL OR ub.user_id <> p_exclude_user_id)
  LOOP
    v_id := public.enqueue_notification(
      v_member.user_id,
      p_event_type,
      p_title,
      p_body,
      p_category,
      p_data,
      p_deep_link,
      p_business_id
    );
    IF v_id IS NOT NULL THEN
      v_count := v_count + 1;
    END IF;
  END LOOP;

  RETURN v_count;
END;
$$;

-- 8. Authenticated Client RPCs

CREATE OR REPLACE FUNCTION public.register_device_token(
  p_fcm_token text,
  p_platform public.notification_platform,
  p_device_name text DEFAULT NULL,
  p_app_version text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_token text := trim(COALESCE(p_fcm_token, ''));
  v_device_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF v_token = '' THEN
    RAISE EXCEPTION 'FCM token is required';
  END IF;

  INSERT INTO public.user_devices (
    user_id,
    fcm_token,
    platform,
    device_name,
    app_version,
    is_active,
    last_seen_at
  )
  VALUES (
    v_user_id,
    v_token,
    p_platform,
    NULLIF(trim(COALESCE(p_device_name, '')), ''),
    NULLIF(trim(COALESCE(p_app_version, '')), ''),
    true,
    now()
  )
  ON CONFLICT (fcm_token) DO UPDATE
    SET user_id = EXCLUDED.user_id,
        platform = EXCLUDED.platform,
        device_name = COALESCE(EXCLUDED.device_name, public.user_devices.device_name),
        app_version = COALESCE(EXCLUDED.app_version, public.user_devices.app_version),
        is_active = true,
        last_seen_at = now(),
        updated_at = now()
  RETURNING id INTO v_device_id;

  RETURN v_device_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.unregister_device_token(
  p_fcm_token text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_token text := trim(COALESCE(p_fcm_token, ''));
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;
  IF v_token = '' THEN
    RETURN false;
  END IF;

  UPDATE public.user_devices
  SET is_active = false,
      updated_at = now()
  WHERE fcm_token = v_token
    AND user_id = v_user_id;

  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_notifications_page(
  p_limit integer DEFAULT 20,
  p_offset integer DEFAULT 0
)
RETURNS SETOF public.notifications
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT n.*
  FROM public.notifications n
  WHERE n.recipient_user_id = (select auth.uid())
  ORDER BY n.created_at DESC, n.id DESC
  LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 20), 50))
  OFFSET GREATEST(0, COALESCE(p_offset, 0));
$$;

CREATE OR REPLACE FUNCTION public.get_unread_notification_count()
RETURNS integer
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT COUNT(*)::integer
  FROM public.notifications n
  WHERE n.recipient_user_id = (select auth.uid())
    AND n.is_read = false;
$$;

CREATE OR REPLACE FUNCTION public.mark_notification_read(
  p_notification_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.notifications
  SET is_read = true,
      read_at = COALESCE(read_at, now())
  WHERE id = p_notification_id
    AND recipient_user_id = v_user_id;

  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_updated integer := 0;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  UPDATE public.notifications
  SET is_read = true,
      read_at = COALESCE(read_at, now())
  WHERE recipient_user_id = v_user_id
    AND is_read = false;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_notification_preferences()
RETURNS public.notification_preferences
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_row public.notification_preferences;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  INSERT INTO public.notification_preferences (user_id)
  VALUES (v_user_id)
  ON CONFLICT (user_id) DO NOTHING;

  SELECT *
    INTO v_row
  FROM public.notification_preferences
  WHERE user_id = v_user_id;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.update_notification_preferences(
  p_push_enabled boolean DEFAULT NULL,
  p_in_app_enabled boolean DEFAULT NULL,
  p_category_preferences jsonb DEFAULT NULL
)
RETURNS public.notification_preferences
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_row public.notification_preferences;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  INSERT INTO public.notification_preferences (
    user_id,
    push_enabled,
    in_app_enabled,
    category_preferences
  )
  VALUES (
    v_user_id,
    COALESCE(p_push_enabled, true),
    COALESCE(p_in_app_enabled, true),
    COALESCE(p_category_preferences, '{}'::jsonb)
  )
  ON CONFLICT (user_id) DO UPDATE
    SET push_enabled = COALESCE(p_push_enabled, public.notification_preferences.push_enabled),
        in_app_enabled = COALESCE(p_in_app_enabled, public.notification_preferences.in_app_enabled),
        category_preferences = COALESCE(p_category_preferences, public.notification_preferences.category_preferences),
        updated_at = now()
  RETURNING * INTO v_row;

  RETURN v_row;
END;
$$;

CREATE OR REPLACE FUNCTION public.send_test_notification(
  p_title text DEFAULT 'GoodsCntrl Test Notification',
  p_body text DEFAULT 'Your notification pipeline is active and receiving live updates.',
  p_deep_link text DEFAULT '/kyc'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid := auth.uid();
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  RETURN public.enqueue_notification(
    v_user_id,
    'system.test',
    COALESCE(NULLIF(trim(p_title), ''), 'GoodsCntrl Test Notification'),
    COALESCE(NULLIF(trim(p_body), ''), 'Your notification pipeline is active and receiving live updates.'),
    'system',
    jsonb_build_object('source', 'self_test'),
    p_deep_link,
    NULL
  );
END;
$$;

-- 9. Harden Function Privileges
REVOKE ALL ON FUNCTION public.enqueue_notification(uuid, text, text, text, text, jsonb, text, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enqueue_notification(uuid, text, text, text, text, jsonb, text, uuid) TO service_role;

REVOKE ALL ON FUNCTION public.enqueue_business_notification(uuid, public.business_role[], text, text, text, text, jsonb, text, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enqueue_business_notification(uuid, public.business_role[], text, text, text, text, jsonb, text, uuid) TO service_role;

REVOKE ALL ON FUNCTION public.register_device_token(text, public.notification_platform, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device_token(text, public.notification_platform, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.unregister_device_token(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unregister_device_token(text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_notifications_page(integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_notifications_page(integer, integer) TO authenticated;

REVOKE ALL ON FUNCTION public.get_unread_notification_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_unread_notification_count() TO authenticated;

REVOKE ALL ON FUNCTION public.mark_notification_read(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_notification_read(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.mark_all_notifications_read() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_all_notifications_read() TO authenticated;

REVOKE ALL ON FUNCTION public.get_notification_preferences() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_notification_preferences() TO authenticated;

REVOKE ALL ON FUNCTION public.update_notification_preferences(boolean, boolean, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_notification_preferences(boolean, boolean, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.send_test_notification(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_test_notification(text, text, text) TO authenticated;
