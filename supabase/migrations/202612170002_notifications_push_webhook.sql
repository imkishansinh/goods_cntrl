-- v1.1 Phase B: Database Webhook Trigger (pg_net) -> Edge Function `send-push-notification`

CREATE OR REPLACE FUNCTION public.dispatch_notification_push_webhook()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_secret text;
  v_headers jsonb;
BEGIN
  -- Optional shared webhook secret stored in Supabase Vault under name 'notification_webhook_secret'
  SELECT decrypted_secret
    INTO v_secret
  FROM vault.decrypted_secrets
  WHERE name = 'notification_webhook_secret'
  LIMIT 1;

  v_headers := jsonb_build_object(
    'Content-Type', 'application/json'
  );

  IF v_secret IS NOT NULL AND v_secret <> '' THEN
    v_headers := v_headers || jsonb_build_object('x-webhook-secret', v_secret);
  END IF;

  PERFORM net.http_post(
    url := 'https://nynefqorxwmismjulxra.supabase.co/functions/v1/send-push-notification',
    headers := v_headers,
    body := jsonb_build_object(
      'type', TG_OP,
      'table', TG_TABLE_NAME,
      'schema', TG_TABLE_SCHEMA,
      'record', to_jsonb(NEW)
    ),
    timeout_milliseconds := 5000
  );

  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    -- Never fail the parent transaction if async webhook dispatch errors
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notifications_dispatch_push ON public.notifications;

CREATE TRIGGER trg_notifications_dispatch_push
  AFTER INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public.dispatch_notification_push_webhook();

REVOKE ALL ON FUNCTION public.dispatch_notification_push_webhook() FROM PUBLIC, anon, authenticated;
