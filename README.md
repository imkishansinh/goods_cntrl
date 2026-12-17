# GoodsCntrl (GoodsCntrl.com)

Multi-tenant B2B supply-chain and order-management platform connecting **Manufacturers → Distributors → Carpenters**.

## Repository Structure

```text
goods_cntrl/
├── goods-cntrl-app/      # Flutter mobile app (Android & iOS)
├── web/                  # Future web application placeholder
├── supabase/             # PostgreSQL schema, RLS policies & RPC migrations
└── DOMAIN_SETUP_TODO.md  # Production custom domain & deep-link checklist
```

## Running the Flutter App

```bash
cd goods-cntrl-app
flutter pub get
flutter run
```

## Tech Stack
- **Mobile**: Flutter (Material 3), `flutter_bloc`, `go_router`, `flow_builder`, `get_it`, `supabase_flutter`
- **Backend**: Supabase (PostgreSQL, Auth, Row-Level Security, RPCs)
- **Navigation Pattern**: Feature-scoped `Navigator → Launcher → Route → Flow`
