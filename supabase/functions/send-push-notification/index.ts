// Supabase Edge Function: send-push-notification
// Triggered by a Database Webhook on INSERT into public.notifications.
// Dispatches push notifications via Firebase Cloud Messaging (FCM HTTP v1 API)
// to all active devices registered in public.user_devices for recipient_user_id.
//
// Required Edge Function Secrets (set before deploying in Phase B):
// - FIREBASE_SERVICE_ACCOUNT_JSON : Stringified Firebase service account JSON
// - NOTIFICATION_WEBHOOK_SECRET   : Shared secret matched against x-webhook-secret header

import { createClient } from 'npm:@supabase/supabase-js@2'
import { JWT } from 'npm:google-auth-library@9'

interface NotificationRecord {
  id: string
  recipient_user_id: string
  business_id: string | null
  category: string
  event_type: string
  title: string
  body: string
  data: Record<string, unknown>
  deep_link: string | null
}

interface WebhookPayload {
  type: 'INSERT' | 'UPDATE' | 'DELETE'
  table: string
  schema: string
  record: NotificationRecord
}

interface ServiceAccount {
  project_id: string
  client_email: string
  private_key: string
}

const supabaseUrl = Deno.env.get('SUPABASE_URL')!
const supabaseServiceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
const webhookSecret = Deno.env.get('NOTIFICATION_WEBHOOK_SECRET') ?? ''

const supabase = createClient(supabaseUrl, supabaseServiceRoleKey)

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const jwtClient = new JWT({
    email: sa.client_email,
    key: sa.private_key,
    scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
  })
  const tokens = await jwtClient.authorize()
  if (!tokens.access_token) {
    throw new Error('Failed to mint Google OAuth2 access token for FCM')
  }
  return tokens.access_token
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 })
  }

  // Verify shared webhook secret when configured
  if (webhookSecret) {
    const incoming = req.headers.get('x-webhook-secret') ?? ''
    if (incoming !== webhookSecret) {
      return new Response(JSON.stringify({ error: 'Unauthorized webhook' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      })
    }
  }

  const saRaw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')
  if (!saRaw) {
    return new Response(
      JSON.stringify({
        skipped: true,
        reason: 'FIREBASE_SERVICE_ACCOUNT_JSON secret not configured yet',
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    )
  }

  const payload = (await req.json()) as WebhookPayload
  if (payload.type !== 'INSERT' || !payload.record?.id) {
    return new Response(JSON.stringify({ ignored: true }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  }

  const notification = payload.record

  // 1. Check user's push preferences
  const { data: prefs } = await supabase
    .from('notification_preferences')
    .select('push_enabled, category_preferences')
    .eq('user_id', notification.recipient_user_id)
    .maybeSingle()

  const categoryPrefs =
    (prefs?.category_preferences as Record<string, boolean> | null) ?? {}
  const pushAllowed =
    (prefs?.push_enabled ?? true) &&
    categoryPrefs[notification.category] !== false

  if (!pushAllowed) {
    await supabase.from('notification_deliveries').insert({
      notification_id: notification.id,
      channel: 'PUSH',
      status: 'SKIPPED',
      error_message: 'Disabled by user notification preferences',
    })
    return new Response(JSON.stringify({ skipped: true }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  }

  // 2. Fetch active devices
  const { data: devices, error: devicesError } = await supabase
    .from('user_devices')
    .select('id, fcm_token, platform')
    .eq('user_id', notification.recipient_user_id)
    .eq('is_active', true)

  if (devicesError || !devices || devices.length === 0) {
    return new Response(
      JSON.stringify({ sent: 0, reason: 'No active registered devices' }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    )
  }

  // 3. Mint FCM v1 OAuth2 token
  const serviceAccount = JSON.parse(saRaw) as ServiceAccount
  const accessToken = await getFcmAccessToken(serviceAccount)

  // Compute current unread count for iOS badge
  const { count: unreadCount } = await supabase
    .from('notifications')
    .select('id', { count: 'exact', head: true })
    .eq('recipient_user_id', notification.recipient_user_id)
    .eq('is_read', false)

  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`

  // 4. Fan out to every active device
  const results = await Promise.allSettled(
    devices.map(async (device) => {
      const response = await fetch(fcmUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${accessToken}`,
        },
        body: JSON.stringify({
          message: {
            token: device.fcm_token,
            notification: {
              title: notification.title,
              body: notification.body,
            },
            data: {
              notification_id: notification.id,
              event_type: notification.event_type,
              category: notification.category,
              deep_link: notification.deep_link ?? '',
              payload_json: JSON.stringify(notification.data ?? {}),
            },
            android: {
              priority: 'HIGH',
              notification: {
                channel_id: 'goods_cntrl_general',
                sound: 'default',
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: 'default',
                  badge: unreadCount ?? 1,
                  'mutable-content': 1,
                },
              },
            },
          },
        }),
      })

      const resBody = await response.json()
      if (response.ok) {
        await supabase.from('notification_deliveries').insert({
          notification_id: notification.id,
          channel: 'PUSH',
          device_id: device.id,
          status: 'SENT',
          provider_message_id: resBody.name ?? null,
        })
        return { deviceId: device.id, status: 'SENT' }
      }

      const errorCode =
        resBody?.error?.details?.[0]?.errorCode ??
        resBody?.error?.status ??
        String(response.status)
      const errorMessage = resBody?.error?.message ?? 'FCM send failed'

      await supabase.from('notification_deliveries').insert({
        notification_id: notification.id,
        channel: 'PUSH',
        device_id: device.id,
        status: 'FAILED',
        error_code: errorCode,
        error_message: errorMessage,
      })

      // Automatically deactivate stale/unregistered tokens
      if (errorCode === 'UNREGISTERED' || errorCode === 'INVALID_ARGUMENT') {
        await supabase
          .from('user_devices')
          .update({ is_active: false })
          .eq('id', device.id)
      }

      return { deviceId: device.id, status: 'FAILED', errorCode }
    }),
  )

  return new Response(JSON.stringify({ results }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  })
})
