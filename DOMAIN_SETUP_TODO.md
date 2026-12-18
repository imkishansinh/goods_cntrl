# Custom Domain & Production Launch TODO

Checklist of every place to update once you purchase and connect your custom domain (`goodscntrl.com` for web/marketing and `go.goodscntrl.com` for app deep links).

> **Domain Split**:
> - **Main Website (`goodscntrl.com`)**: Public landing page, marketing, and `/kyc-privacy` (browser-only, never opens the mobile app).
> - **Deep-Link Subdomain (`go.goodscntrl.com`)**: Dedicated to app-opening links (`/invite/*`, `/orders/*`, `/kyc`, `/login-callback`), `/.well-known/*` verification files, and a store fallback page when the app is not installed.

---

## 1. Supabase Dashboard (`GoodsCntrl Project`)
- [ ] **Authentication → URL Configuration**:
  - Update **Site URL** from `goodscntrl://login-callback` to `https://go.goodscntrl.com` (or keep `goodscntrl://login-callback` for mobile-only auth).
  - Add to **Redirect URLs**:
    - `https://go.goodscntrl.com/login-callback`
    - `https://go.goodscntrl.com/**`
    - Keep `goodscntrl://login-callback` and `goodscntrl://**` for native mobile deep links.
- [ ] **Authentication → Providers → Email**:
  - Ensure **Confirm email** is turned **ON** for production.
- [ ] **Project Settings → Authentication → SMTP Settings** (optional, using Zoho Mail):
  - Configure custom SMTP (`smtp.zoho.in` / `smtp.zoho.com`) so confirmation and password-reset emails come from `noreply@<your-domain>` instead of Supabase's default mailer (avoids rate limits).

---

## 2. Flutter App Code
- [ ] **`goods-cntrl-app/lib/core/config/env.dart`**:
  - Update `inviteBaseUrl` default value if needed (currently `https://go.goodscntrl.com/invite`).
  - Keep `kycConsentUrl` on the main website (currently `https://goodscntrl.com/kyc-privacy`).
- [ ] **`goods-cntrl-app/lib/data/services/supabase_auth_service.dart`**:
  - Review `emailRedirectTo` in `signUpWithEmail` (`goodscntrl://login-callback` works for mobile; update to `https://go.goodscntrl.com/login-callback` if you want Universal Links / App Links to handle email confirmation).

---

## 2b. KYC Privacy & Consent Policy Webpage
- [ ] Publish a public webpage at `https://<your-domain>/kyc-privacy` explaining:
  - Why GoodsCntrl collects Aadhaar details (identity verification for Manufacturers).
  - How documents are stored (private encrypted storage, accessible only to the user and connected active Manufacturer(s)).
  - How users can request updates or deletion of their KYC records.

---

## 3. Android App Links (Verified `https://` Deep Links)
- [ ] **`goods-cntrl-app/android/app/src/main/AndroidManifest.xml`**:
  - Confirm `android:host` in the `https` intent-filter matches `go.goodscntrl.com` (currently `go.goodscntrl.com`, `pathPrefix="/invite"`, `"/login-callback"`, `"/orders"`, `"/kyc"`, `"/reward"`).
- [ ] **Host `assetlinks.json`** at `https://go.goodscntrl.com/.well-known/assetlinks.json` (served with `Content-Type: application/json`, no redirects):
  ```json
  [
    {
      "relation": ["delegate_permission/common.handle_all_urls"],
      "target": {
        "namespace": "android_app",
        "package_name": "com.goodscntrl.goods_cntrl",
        "sha256_cert_fingerprints": [
          "<YOUR_PLAY_STORE_SIGNING_SHA256_FINGERPRINT>"
        ]
      }
    }
  ]
  ```
- [ ] Verify with ADB:
  ```bash
  adb shell 'am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://go.goodscntrl.com/invite/GC-TEST01"' com.goodscntrl.goods_cntrl
  ```

---

## 4. iOS Universal Links
- [ ] **`goods-cntrl-app/ios/Runner/Runner.entitlements`** (in Xcode → Signing & Capabilities → **Associated Domains**):
  - Add `applinks:go.goodscntrl.com`.
- [ ] **Host `apple-app-site-association`** (no `.json` extension) at `https://go.goodscntrl.com/.well-known/apple-app-site-association` (served with `Content-Type: application/json`):
  ```json
  {
    "applinks": {
      "apps": [],
      "details": [
        {
          "appIDs": ["<APPLE_TEAM_ID>.com.goodscntrl.goodsCntrl"],
          "paths": ["/invite/*", "/login-callback*", "/orders/*", "/kyc*", "/reward/*"]
        }
      ]
    }
  }
  ```
- [ ] Verify on iOS Simulator:
  ```bash
  xcrun simctl openurl booted https://go.goodscntrl.com/invite/GC-TEST01
  ```

---

## 5. Web Fallback Page & Email Promotions (Recommended)
- [ ] Host a lightweight static page on `https://go.goodscntrl.com/*` that displays the invite/promo details and links to Google Play Store / Apple App Store for users who tap a link before installing **GoodsCntrl**.
- [ ] **Email Marketing Note**: When sending promotional links (`https://go.goodscntrl.com/...`) to customer inboxes, disable third-party click-tracking link wrapping on those URLs so iOS Universal Links and Android App Links open the app directly.
