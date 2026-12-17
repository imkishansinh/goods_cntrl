# GoodsCntrl — Core App Screen Specifications (12 Screens)

These 12 screens represent the core end-to-end flow of **GoodsCntrl** extracted directly from `goods-cntrl-app/lib/`. Use each section as a Stitch `generate_screen` brief paired with `docs/stitch/DESIGN.md`.

---

## Flow 1: Auth & Onboarding

### Screen 1 — Sign In (`sign_in_page.dart`)
- **Viewport:** Mobile (`390×844`)
- **Layout:** Centered vertical form with `24px` padding on clean `#F9F9FC` background.
- **Top Branding:** Rounded inventory icon (`56px`, Primary `#005AC1`), bold dual-tone `goodscntrl` title, subtitle `"Sign in to manage your supply chain & orders"`.
- **Optional Banner:** Tonal `Primary Container` (`#D8E2FF`) invite card: QR icon + `"Invite code detected: GC-8F3K2A"` + close button.
- **Form Fields:**
  - `Email` input with mail prefix icon (`rajesh@sharmaply.in`)
  - `Password` input with lock prefix icon and visibility toggle suffix
- **Actions:**
  - Full-width Primary `FilledButton`: `"Sign In"`
  - Full-width `OutlinedButton`: `"Create New Account"`

### Screen 2 — Onboarding: Role & Business Setup (`onboarding_flow.dart`)
- **Viewport:** Mobile (`390×844`)
- **AppBar:** `"Setup Your Account"` with trailing logout icon.
- **Header:** `"Step 1 of 3 — How are you joining GoodsCntrl?"`
- **Card 1 (Join with Invite Code — Distributor / Carpenter):**
  - QR icon + title `"Join with an Invite Code (Distributor / Carpenter)"`
  - Subtitle explaining Distributors join via Manufacturer code and Carpenters join via Distributor code.
  - `Business Invite Code` text input (`e.g. GC-8F3K2A`) with inline QR scan icon button.
  - Full-width Primary `FilledButton`: `"Validate & Continue"`
- **Divider:** `"OR"`
- **Card 2 (Register as Manufacturer):**
  - Factory/storefront icon + title `"Register a New Manufacturer Business"`
  - Subtitle `"Create your catalog, invite distributors, and manage incoming orders."`
  - Full-width `OutlinedButton`: `"Continue as Manufacturer"`

---

## Flow 2: Manufacturer Shell (Bottom Nav: `Orders` · `Products` · `Network`)

### Screen 3 — Manufacturer: Orders Tab (`manufacturer_orders_tab.dart`)
- **AppBar:** Leading user avatar (`RP`), title `"Orders"`, role pill `"Manufacturer"` (`#4A5D7A`), trailing Notification Bell (with unread dot) + Refresh icon.
- **Top Controls:**
  - Full-width 2-segment `SegmentedButton`: **`Distributor Orders`** (selected) | `Carpenter Orders`
  - Horizontal `FilterChip` bar: **`All`** (selected), `Ordered`, `Pending`, `Accepted`, `Completed`, `Rejected`
- **Order Cards List:**
  - **Card 1:** `ORD-2026-0142` + Indigo `Ordered` badge. `Distributor: Patel Hardware & Ply`. Divider. Line items: `LaminateX Premium 1mm` (`24 Sheets`), `Marine Plywood 18mm` (`12 Sheets`). Action buttons row: Outlined `Reject`, Outlined `Mark Pending`, Primary Filled `Accept`. Footer: `17 Dec 2026, 10:45 AM` + chevron.
  - **Card 2:** `ORD-2026-0139` + Blue `Accepted` badge. `Distributor: Metro Timber Mart`. Line items: `Teak Veneer 4mm` (`15 Sheets`). Tonal/Primary button: `Complete Order` with check-circle icon. Footer timestamp + chevron.
- **Bottom Navigation Bar:** **`Orders`** (active), `Products`, `Network`.

### Screen 4 — Manufacturer: Products Tab (`manufacturer_products_tab.dart`)
- **AppBar:** Leading user avatar, title `"Products"`, role pill `"Manufacturer"`.
- **Product Cards List:**
  - **Card 1:** `LaminateX Premium 1mm` · Subtitle: `SKU: LMX-101 • Unit: Sheets • Matte finish decorative laminate` · Trailing PDF icon + chevron.
  - **Card 2:** `Marine Plywood 18mm BWP` · Subtitle: `SKU: MPW-18 • Unit: Sheets • Boiling water proof ISI 710 grade` · Trailing PDF icon + chevron.
  - **Card 3:** `HDHMR Moisture Board 16mm` · Subtitle: `SKU: HDH-16 • Unit: Sheets • High-density green core board` · Trailing chevron.
  - **Card 4:** `Glossy Acrylic Sheet 1.5mm` · Subtitle: `SKU: ACR-15 • Unit: Sheets` · Trailing `Archived` chip + chevron.
- **Floating Action Button:** Extended FAB `+ Add Product`.
- **Bottom Navigation Bar:** `Orders`, **`Products`** (active), `Network`.

### Screen 5 — Manufacturer: Network Tab (`manufacturer_network_tab.dart`)
- **AppBar:** Leading user avatar, title `"Network"`, trailing Refresh icon + QR Code Invite icon.
- **Sticky Search & Filter Header:**
  - Search input: `"Search name, business, or mobile..."`
  - Checkboxes row: `[x] Distributor` `[x] Carpenter` · right-aligned `"18 shown"`
- **Network Member Cards:**
  - **Card 1:** Initials avatar `PH` (Primary Container), **Patel Hardware & Ply**, `+91 98250 11223`, pill badge `Distributor` (teal/primary), trailing tonal Call icon button.
  - **Card 2:** Initials avatar `MK` (Secondary Container), **Mahesh Kumar**, `+91 98791 44556`, pill badges `Carpenter` + `Pending` (orange), trailing tonal Call icon button.
  - **Card 3:** Initials avatar `MT` (Primary Container), **Metro Timber Mart**, `+91 99090 77881`, pill badge `Distributor`, trailing tonal Call icon button.
- **Bottom Navigation Bar:** `Orders`, `Products`, **`Network`** (active).

---

## Flow 3: Distributor Shell (Bottom Nav: `Orders` · `Payments` · `Carpenters`)

### Screen 6 — Distributor: Orders Tab (`distributor_orders_tab.dart`)
- **AppBar:** Leading user avatar (`PH`), title `"Orders"`, role pill `"Distributor"` (`#4A5D7A`), trailing Notification Bell + Refresh icon.
- **Top Banner:** Compact `Tertiary Container` (`#FFE0B2`) KYC nudge banner: badge icon + `"Complete Aadhaar KYC to unlock full network trust"` + `"Verify"` text button.
- **Top Controls:**
  - Full-width `SegmentedButton`: **`Carpenter Orders`** (selected) | `My Orders`
  - Horizontal `FilterChip` bar: **`All`**, `Ordered`, `Pending`, `Accepted`, `Completed`, `Rejected`
- **Order Cards:**
  - **Card 1:** `ORD-2026-0145` + Indigo `Ordered` badge. `Carpenter: Suresh Vishwakarma`. Items: `Marine Plywood 18mm` (`8 Sheets`), `Edge Banding Tape 2mm` (`4 Rolls`). Private `Secondary Container` guest box: `Guest / Customer Reference: Mr. Arvind Shah • +91 98240 55112`. Action buttons: `Reject`, `Accept`.
  - **Card 2:** `ORD-2026-0141` + Green `Completed` badge. `Carpenter: Ramesh Panchal` · `Payment Pending` orange badge.
- **Floating Action Button:** Extended FAB `Order for Carpenter` (cart-plus icon).
- **Bottom Navigation Bar:** **`Orders`** (active), `Payments`, `Carpenters`.

### Screen 7 — Distributor: Payments / Reminders Tab (`distributor_payments_tab.dart`)
- **AppBar:** Leading user avatar, title `"Reminders"`, trailing Refresh icon.
- **Horizontal `FilterChip` Bar:** **`All Pending`** (selected), `Overdue`, `Next Week`, `This Month`, `Next Month`.
- **Payment Reminder Cards:**
  - **Card 1:** `ORD-2026-0128 • Ramesh Panchal` + Red `Overdue` badge. `Due Date: 12 Dec 2026` · `Mobile: +91 98790 22334` · `Notes: Pending ₹45,000`. Right-aligned tonal button: `✓ Mark Paid`.
  - **Card 2:** `ORD-2026-0136 • Suresh Vishwakarma` + Deep Orange `Next Week` badge. `Due Date: 22 Dec 2026` · `Mobile: +91 98251 88990` · `Notes: Balance ₹18,500`. Right-aligned tonal button: `✓ Mark Paid`.
  - **Card 3:** `ORD-2026-0140 • Deepak Mistri` + Amber `This Month` badge. `Due Date: 29 Dec 2026` · `Notes: Pending ₹12,000`. Right-aligned tonal button: `✓ Mark Paid`.
- **Bottom Navigation Bar:** `Orders`, **`Payments`** (active), `Carpenters`.

### Screen 8 — Distributor: Carpenters Tab (`distributor_carpenters_tab.dart`)
- **AppBar:** Leading user avatar, title `"Carpenters"`, trailing Refresh icon + Invite Carpenter QR icon.
- **Carpenter List Cards:**
  - **Card 1:** Avatar `SV`, **Suresh Vishwakarma**, `+91 98251 88990 • 14 order(s)`, `Last order: 16 Dec 2026`.
  - **Card 2:** Avatar `RP`, **Ramesh Panchal**, `+91 98790 22334 • 9 order(s)`, `Last order: 14 Dec 2026`.
  - **Card 3:** Avatar `DM`, **Deepak Mistri**, `+91 98980 66778 • 5 order(s)`, `Last order: 10 Dec 2026`.
- **Bottom Navigation Bar:** `Orders`, `Payments`, **`Carpenters`** (active).

---

## Flow 4: Carpenter Shell (Bottom Nav: `Catalog` · `Orders`)

### Screen 9 — Carpenter: Catalog Tab (`carpenter_catalog_tab.dart`)
- **AppBar:** Leading user avatar (`SV`), title `"Products"`, role pill `"Carpenter"` (`#D96B00`), trailing Notification Bell.
- **Search Bar:** Rounded filled input `"Search products by name or SKU..."` with search icon.
- **Product Cards List:**
  - **Card 1:** `LaminateX Premium 1mm` · Subtitle: `Sharma Ply Industries • Unit: Sheets • Matte finish decorative laminate` · Trailing PDF icon + tonal `Order` button.
  - **Card 2:** `Marine Plywood 18mm BWP` · Subtitle: `Sharma Ply Industries • Unit: Sheets • Boiling water proof ISI 710` · Trailing PDF icon + tonal `Order` button.
  - **Card 3:** `HDHMR Moisture Board 16mm` · Subtitle: `Apex Wood Panels • Unit: Sheets • High-density green core` · Trailing tonal `Order` button.
- **Floating Action Button:** Extended FAB `New Order` (cart-plus icon).
- **Bottom Navigation Bar:** **`Catalog`** (active), `Orders`.

### Screen 10 — Carpenter: Orders Tab (`carpenter_orders_tab.dart`)
- **AppBar:** Leading user avatar, title `"Orders"`, role pill `"Carpenter"` (`#D96B00`), trailing Refresh icon.
- **Horizontal `FilterChip` Bar:** **`All`** (selected), `Ordered`, `Pending`, `Accepted`, `Completed`, `Rejected`.
- **Order Cards:**
  - **Card 1:** `ORD-2026-0145` + Blue `Accepted` badge. `Distributor: Patel Hardware & Ply` · `Manufacturer: Sharma Ply Industries`. Divider. Items: `Marine Plywood 18mm` (`8 Sheets`), `Edge Banding Tape 2mm` (`4 Rolls`). Footer: `17 Dec 2026, 09:20 AM` + chevron.
  - **Card 2:** `ORD-2026-0133` + Green `Completed` badge. `Distributor: Patel Hardware & Ply`. Items: `LaminateX Premium 1mm` (`10 Sheets`). Footer timestamp + chevron.
- **Bottom Navigation Bar:** `Catalog`, **`Orders`** (active).

---

## Flow 5: Shared Screens

### Screen 11 — Shared: Order Detail (`order_detail_page.dart`)
- **AppBar:** Back arrow, title `"ORD-2026-0145"`, trailing Refresh icon.
- **Card 1 (Order Summary Header):** Bold `ORD-2026-0145` + Blue `Accepted` badge. Row with `Carpenter Order` pill + `"Created 17 Dec 2026, 09:20 AM"`.
- **Card 2 (Order Parties):** Section title `"Order Parties"`. Rows: `Manufacturer: Sharma Ply Industries`, `Distributor: Patel Hardware & Ply`, `Carpenter: Suresh Vishwakarma (+91 98251 88990)` with trailing tonal Call button.
- **Card 3 (Order Items):** Section title `"Items (2)"`. Line items with product name, SKU, and right-aligned quantity badge (`8 Sheets`, `4 Rolls`).
- **Card 4 (Guest / Customer Reference):** Tonal container with customer name `Mr. Arvind Shah`, mobile, and site address.
- **Bottom Action Card / Bar:** Primary full-width `FilledButton.icon`: `Complete Order`.

### Screen 12 — Shared: Profile & Business QR (`profile_tab_view.dart`)
- **AppBar:** Back arrow, title `"Profile"`, trailing Notification Bell.
- **Card 1 (User Profile):** Large circular avatar (`60px`) with camera edit badge, bold name `Rajesh Patel`, primary role label `Distributor`, mobile `+91 98250 11223`, email `rajesh@patelhardware.in`, and business address.
- **Card 2 (Business & Invite QR):** Storefront icon, **Patel Hardware & Ply**, `Code: GC-8F3K2A`, trailing QR Code icon button (`Show Invite QR`).
- **Card 3 (Aadhaar KYC Status):** Verified-user icon, title `"Aadhaar KYC"`, Green `Verified` badge (or Orange `Submitted`), masked Aadhaar `XXXX-XXXX-4821`, and optional tonal button `"Update Aadhaar KYC"`.
- **Card 4 (Connected Businesses & Actions):** List tile `"Connect Another Business"` + destructive outlined `"Sign Out"` button at bottom.
