-- v2 Phase 1a: Enum Additions for DEALER role, business type, business roles, and order type

ALTER TYPE public.user_type ADD VALUE IF NOT EXISTS 'DEALER';
ALTER TYPE public.business_type ADD VALUE IF NOT EXISTS 'DEALER';
ALTER TYPE public.business_role ADD VALUE IF NOT EXISTS 'DLO';
ALTER TYPE public.business_role ADD VALUE IF NOT EXISTS 'DLA';
ALTER TYPE public.order_type ADD VALUE IF NOT EXISTS 'DEALER';
