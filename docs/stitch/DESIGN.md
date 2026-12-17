# GoodsCntrl — Design System (`DESIGN.md`)

> Stitch-ready Material 3 design specification for **GoodsCntrl**, a multi-tenant B2B supply-chain and order-management mobile app connecting **Manufacturers → Distributors → Carpenters**.

---

## 1. Brand Identity & Aesthetic Direction

- **Product Name:** `goodscntrl` (dual-tone wordmark: bold `goods` in On-Surface `#14171F`, `cntrl` in Primary `#005AC1`)
- **Platform:** Mobile (Android & iOS — Flutter Material 3 Expressive)
- **Visual Character:** Clean, high-legibility B2B industrial operations app. Generous whitespace, tonal surface hierarchy, scannable order/product cards, crisp semantic status badges, and thumb-friendly primary actions.
- **Role Differentiation:** Subtle role pill badges in the header (`Manufacturer` in `#4A5D7A`, `Distributor` in `#4A5D7A`, `Carpenter` in `#D96B00`).

---

## 2. Primary Color System — M3 Expressive Cobalt & Amber *(Target Reference)*

| Role | Hex | Usage |
| :--- | :--- | :--- |
| **Primary** | `#005AC1` | Core CTAs, active tabs, primary filled buttons, `cntrl` wordmark accent |
| **On Primary** | `#FFFFFF` | Text & icons on Primary surfaces |
| **Primary Container** | `#D8E2FF` | Highlighted summary cards, selected chips, active navigation indicator, distributor avatars |
| **On Primary Container** | `#001A41` | Text & icons on Primary Container |
| **Secondary** | `#4A5D7A` | Support roles, Manufacturer & Distributor role pills, secondary badges |
| **Secondary Container** | `#DCE2F9` | Tonal action buttons, private guest reference boxes, carpenter avatars |
| **On Secondary Container** | `#182436` | Text & icons on Secondary Container |
| **Tertiary** | `#D96B00` | Promotional highlights, Carpenter role pill, alerts, due-soon indicators |
| **Tertiary Container** | `#FFE0B2` | Warning / KYC nudge banners, promotional highlight cards |
| **On Tertiary Container** | `#3E1C00` | Text & icons on Tertiary Container |
| **Surface / Background** | `#F9F9FC` | Scaffold background & clean card interiors |
| **Surface Container** | `#EDEEF4` | Soft elevated containers, search bar fills, floating bottom nav dock |
| **Surface Container High** | `#E2E5EE` | Secondary elevation, segmented controls, inactive pill tracks |
| **On Surface** | `#14171F` | Primary headlines, bold titles, dark accent CTAs (`Order Materials`) |
| **On Surface Variant** | `#525866` | Subtitles, timestamps, metadata labels, trailing chevrons |
| **Outline Variant** | `#D5DAE4` | Subtle 1px card borders and dividers |

### Semantic Status Badges (`StatusBadge`)
Pill badges (`border-radius: 20px`, `padding: 4px 10px`, 12px SemiBold, 12% tinted background + 40% tinted 1px border):
- **Ordered:** Indigo (`#3F51B5`)
- **Pending / Submitted:** Orange (`#F57C00`)
- **Accepted / Next Month:** Blue (`#1976D2`)
- **Completed / Active / Paid / Verified:** Green (`#2E7D32`)
- **Rejected / Blocked / Overdue:** Red (`#D32F2F`)
- **Next Week / Payment Pending:** Deep Orange (`#E64A19`)
- **This Month:** Amber (`#FF8F00`)
- **Inactive / Not Submitted / Later:** Neutral Slate (`#6B7280`)

---

## 3. Typography (Material 3)

- **Font Family:** Clean geometric/humanist sans-serif (`Inter` or `Roboto` / `Plus Jakarta Sans` for headings).
- **Headline Medium (28px, Bold, `#14171F`):** App brand header on Sign In, main section titles (`Dispatch Hub`, `My Materials`).
- **Title Large (22px, Bold, `#14171F`):** Order numbers on Order Detail (`ORD-2026-0142`), AppBar titles.
- **Title Medium (16px, Bold, `#14171F`):** Card titles, order numbers in lists, user full names.
- **Title Small (14px, SemiBold, `#14171F`):** Section headers inside cards (`Order Parties`, `Aadhaar KYC`).
- **Body Medium (14px, Regular, `#14171F`):** Distributor/Carpenter names, line-item product names, addresses.
- **Body Small (12px, Regular, `#525866`):** SKUs, units, descriptions, secondary metadata.
- **Label Small (11px, Medium, `#525866`):** Timestamps, item counts.

---

## 4. Component Geometry & Layout Rules

- **Screen Padding:** `16px` horizontal padding for lists and cards (`24px` on Sign In).
- **AppBar:** Flat (`elevation: 0`), surface background, left-aligned title, leading circular profile avatar button (on root tabs), trailing notification bell (with unread badge) + refresh/QR icon buttons. Optional role pill badge (`Manufacturer`, `Distributor`, `Carpenter`).
- **Cards:** Flat (`elevation: 0`), `14px`–`16px` border radius, `1px` border in `Outline Variant` (`#D5DAE4`) or tonal `Surface Container` (`#EDEEF4`), `14px`–`16px` inner padding.
- **Buttons:**
  - Primary CTA (`FilledButton`): `48px` min height, `12px` radius (or full pill `999px` in Expressive variant), Primary `#005AC1` fill with white bold text.
  - Secondary CTA (`OutlinedButton`): `48px` min height, `12px` radius, `Outline Variant` border.
  - Tonal CTA (`FilledButton.tonal`): Compact action buttons (`Mark Paid`, `Order`, `Upload Aadhaar KYC`) using `Secondary Container` / `Primary Container`.
- **Inputs (`TextField`):** Filled surface background, `12px` rounded outline border, `14px` padding, leading search/email/lock icons.
- **Filters:**
  - Full-width Material 3 `SegmentedButton` for order type switching (`Distributor Orders` / `Carpenter Orders` or `Carpenter Orders` / `My Orders`).
  - Horizontally scrollable `FilterChip` row (`20px` pill radius) for status or due-date buckets (`All`, `Ordered`, `Pending`, `Accepted`, `Completed`, `Rejected`).
- **Floating Action Button:** Extended pill FAB (`Add Product`, `Order from Manufacturer`, `New Order`) positioned bottom-right above the navigation bar.
- **Bottom Navigation Bar:** Role-specific Material 3 `NavigationBar` (2 or 3 destinations with active tonal pill indicator):
  - **Manufacturer:** Orders · Products · Network
  - **Distributor:** Orders · Payments · Carpenters
  - **Carpenter:** Catalog · Orders
