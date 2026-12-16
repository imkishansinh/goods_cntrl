# Custom Domain & Production Launch TODO

Checklist of every place to update once you purchase and connect your custom domain (e.g., `goodsctrl.com`).

---

## 1. Supabase Dashboard (`GoodsCntrl Project`)
- [ ] **Authentication → URL Configuration**:
  - Update **Site URL** from `goodsctrl://login-callback` to `https://<your-domain>` (or keep `goodsctrl://login-callback` for mobile-only auth).
  - Add to **Redirect URLs**:
    - `https://<your-domain>/login-callback`
    - `https://<your-domain>/**`
    - Keep `goodsctrl://login-callback` and `goodsctrl://**` for native mobile deep links.
- [ ] **Authentication → Providers → Email**:
  - Ensure **Confirm email** is turned **ON** for production.
- [ ] **Project Settings → Authentication → SMTP Settings** (optional, using Zoho Mail):
  - Configure custom SMTP (`smtp.zoho.in` / `smtp.zoho.com`) so confirmation and password-reset emails come from `noreply@<your-domain>` instead of Supabase's default mailer (avoids rate limits).

---

## 2. Flutter App Code
- [ ] **`goods-cntrl-app/lib/core/config/env.dart`**:
  - Update `inviteBaseUrl` default value to `https://<your-domain>/invite` (currently `https://goodsctrl.com/invite`).
  - Update `kycConsentUrl` default value to `https://<your-domain>/kyc-privacy` (currently `https://goodsctrl.com/kyc-privacy`).
- [ ] **`goods-cntrl-app/lib/data/services/supabase_auth_service.dart`**:
  - Review `emailRedirectTo` in `signUpWithEmail` (`goodsctrl://login-callback` works for mobile; update to `https://<your-domain>/login-callback` if you want Universal Links / App Links to handle email confirmation).

---

## 2b. KYC Privacy & Consent Policy Webpage
- [ ] Publish a public webpage at `https://<your-domain>/kyc-privacy` explaining:
  - Why GoodsCntrl collects Aadhaar details (identity verification for Manufacturers).
  - How documents are stored (private encrypted storage, accessible only to the user and connected active Manufacturer(s)).
  - How users can request updates or deletion of their KYC records.

---

## 3. Android App Links (Verified `https://` Deep Links)
- [ ] **`goods-cntrl-app/android/app/src/main/AndroidManifest.xml`**:
  - Confirm `android:host` in the `https` intent-filter matches `<your-domain>` (currently `goodsctrl.com`, `pathPrefix="/invite"`).
  - Optionally add `<data android:scheme="https" android:host="<your-domain>" android:pathPrefix="/login-callback"/>`.
- [ ] **Host `assetlinks.json`** at `https://<your-domain>/.well-known/assetlinks.json` (served with `Content-Type: application/json`, no redirects):
  ```json
  [
    {
      "relation": ["delegate_permission/common.handle_all_urls"],
      "target": {
        "namespace": "android_app",
        "package_name": "com.goodsctrl.goods_cntrl",
        "sha256_cert_fingerprints": [
          "<YOUR_PLAY_STORE_SIGNING_SHA256_FINGERPRINT>"
        ]
      }
    }
  ]
  ```
- [ ] Verify with ADB:
  ```bash
  adb shell 'am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d "https://<your-domain>/invite/GC-TEST01"' com.goodsctrl.goods_cntrl
  ```

---

## 4. iOS Universal Links
- [ ] **`goods-cntrl-app/ios/Runner/Runner.entitlements`** (in Xcode → Signing & Capabilities → **Associated Domains**):
  - Add `applinks:<your-domain>`.
- [ ] **Host `apple-app-site-association`** (no `.json` extension) at `https://<your-domain>/.well-known/apple-app-site-association` (served with `Content-Type: application/json`):
  ```json
  {
    "applinks": {
      "apps": [],
      "details": [
        {
          "appIDs": ["<APPLE_TEAM_ID>.com.goodsctrl.goodsCntrl"],
          "paths": ["/invite/*", "/login-callback*"]
        }
      ]
    }
  }
  ```
- [ ] Verify on iOS Simulator:
  ```bash
  xcrun simctl openurl booted https://<your-domain>/invite/GC-TEST01
  ```

---

## 5. Web Fallback Page (Recommended)
- [ ] Host a lightweight static page at `https://<your-domain>/invite/*` that displays the invite code and links to Google Play Store / Apple App Store for users who tap an invite link before installing **GoodsCntrl**.
