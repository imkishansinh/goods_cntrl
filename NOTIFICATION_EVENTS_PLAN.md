# Notification Events & Production Polish Plan (v1.1 Phase C)

This document captures the next phase of work now that the **GoodsCntrl** notification foundation (Supabase schema + Realtime + In-App Notification Center + Preferences + `pg_net` trigger + `send-push-notification` FCM HTTP v1 Edge Function + Flutter `PushNotificationService`) is live and verified end-to-end on Android.

---

## 1. Proposed Business Event Notification Matrix

Every event below can be wired cleanly using the existing SQL helpers:
- `public.enqueue_notification(p_recipient_user_id, p_event_type, p_title, p_body, p_category, p_data, p_deep_link, p_business_id)`
- `public.enqueue_business_notification(p_business_id, p_roles, p_event_type, p_title, p_body, p_category, p_data, p_deep_link, p_exclude_user_id)`

| Category | Event Type | Trigger Source | Recipients | Deep Link |
| :--- | :--- | :--- | :--- | :--- |
| **`orders`** | `order.created` | `AFTER INSERT` on `public.orders` (or inside `create_order_with_items` / `create_distributor_order_with_items`) | Manufacturer (`MO`, `MA`) for Distributor orders; Distributor (`DO`, `DA`) + Manufacturer (`MO`, `MA`) for Carpenter orders (excluding actor) | `/orders/<order_id>` |
| **`orders`** | `order.status_changed` | `AFTER UPDATE OF status` on `public.orders` | Downstream/upstream stakeholders (Distributor `DO`/`DA`, Carpenter if carpenter order, excluding actor) | `/orders/<order_id>` |
| **`payments`** | `payment.marked_paid` | `AFTER UPDATE OF payment_status` on `public.orders` | Manufacturer (`MO`, `MA`) or Distributor (`DO`, `DA`) depending on order type (excluding actor) | `/orders/<order_id>` |
| **`network`** | `network.distributor_requested` | `AFTER INSERT` on `public.manufacturer_distributors` (`status = 'PENDING'`) | Manufacturer Owners (`MO`) | `/manufacturer/network` |
| **`network`** | `network.distributor_approved` / `rejected` | `AFTER UPDATE OF status` on `public.manufacturer_distributors` | Distributor Owners (`DO`) | `/distributor/orders` |
| **`network`** | `network.carpenter_joined` | `AFTER INSERT` on `public.distributor_carpenters` | Distributor Owners (`DO`) | `/distributor/carpenters` |
| **`kyc`** | `kyc.submitted` | `AFTER INSERT OR UPDATE` on `public.user_kyc` (`status = 'SUBMITTED'`) | Connected active Manufacturer Owners (`MO`) | `/manufacturer/network` |
| **`kyc`** | `kyc.verified` / `kyc.rejected` | `AFTER UPDATE OF status` on `public.user_kyc` | Submitting Distributor or Carpenter | `/kyc` |
| **`account`** | `account.manufacturer_approved` | `AFTER UPDATE OF status` on `public.businesses` (`PENDING → ACTIVE`) | Manufacturer Owner (`MO`) | `/manufacturer/orders` |

---

## 2. Category-Level User Preferences (UI Enhancement)

`public.notification_preferences.category_preferences` (`jsonb`) is already stored and enforced by the `send-push-notification` Edge Function.
- Add optional per-category switches in `ProfileTabView` (**Orders**, **Payments**, **Network**, **KYC**) so users can mute noisy categories without turning off all push notifications.

---

## 3. Security & Production Hardening Checklist

- [ ] **Webhook Shared Secret**:
  1. Generate a random secret string and store it in Supabase Vault under `name = 'notification_webhook_secret'` (`SELECT vault.create_secret('<random>', 'notification_webhook_secret');`).
  2. Add the same value as `NOTIFICATION_WEBHOOK_SECRET` in [Supabase Edge Function Secrets](https://supabase.com/dashboard/project/nynefqorxwmismjulxra/functions/secrets).
  3. The existing `trg_notifications_dispatch_push` trigger and `send-push-notification` Edge Function automatically start signing & verifying `x-webhook-secret` with zero code changes!
- [ ] **iOS Physical Device Push (when Apple Developer account is ready)**:
  1. Open `goods-cntrl-app/ios/Runner.xcworkspace` in Xcode → add `GoogleService-Info.plist` to the `Runner` target.
  2. Enable **Push Notifications** and **Background Modes → Remote notifications** capabilities.
  3. Upload Apple **APNs Auth Key (`.p8`)** to Firebase Console → `goodscntrl-app` → Project Settings → Cloud Messaging.
- [ ] **Supabase Auth Security**:
  - Enable **Leaked Password Protection** in Supabase Dashboard → Authentication → Settings (flagged by Supabase Security Advisor).
- [ ] **Custom Domain (`go.goodscntrl.com` & `goodscntrl.com`)**:
  - Complete remaining production items in [DOMAIN_SETUP_TODO.md](DOMAIN_SETUP_TODO.md).

---

## 4. Future Channels (Multi-Channel Ready)

Because all events write to `public.notifications` and log to `public.notification_deliveries` (`channel`: `PUSH`, `IN_APP`, `EMAIL`, `SMS`, `WHATSAPP`), adding **Email** (Zoho SMTP / Resend) or **WhatsApp Business API** later only requires adding a channel handler in `send-push-notification` — zero changes to SQL triggers or Flutter.
