-- Reward Program: Enums, Config, Product Points, QR Lots, QR Codes, Claims, Balances, and Redemptions

-- 1. Enums
CREATE TYPE public.reward_qr_status AS ENUM (
  'ACTIVE',
  'REVOKED'
);

CREATE TYPE public.reward_claim_status AS ENUM (
  'PENDING',
  'APPROVED',
  'REJECTED'
);

CREATE TYPE public.reward_redemption_status AS ENUM (
  'PENDING',
  'APPROVED',
  'PAID',
  'REJECTED'
);

-- 2. Add default reward_points to products
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS reward_points integer NOT NULL DEFAULT 0
  CHECK (reward_points >= 0);

-- 3. Manufacturer Reward Program Configuration (Admin-gated)
-- Manufacturers cannot see or enable this feature until admin_allowed = true (set via DB/admin).
CREATE TABLE public.reward_program_configs (
  manufacturer_business_id uuid PRIMARY KEY REFERENCES public.businesses(id) ON DELETE CASCADE,
  admin_allowed boolean NOT NULL DEFAULT false,
  is_enabled boolean NOT NULL DEFAULT false,
  auto_approve_claims boolean NOT NULL DEFAULT true,
  min_redeem_points integer NOT NULL DEFAULT 100 CHECK (min_redeem_points >= 1),
  max_redeem_points integer NOT NULL DEFAULT 10000 CHECK (max_redeem_points >= min_redeem_points),
  rupees_per_point numeric(10, 4) NOT NULL DEFAULT 1.0000 CHECK (rupees_per_point > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_reward_program_configs_updated_at
  BEFORE UPDATE ON public.reward_program_configs
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4. QR Code Lots (Trackable batches per product)
CREATE TABLE public.reward_qr_lots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lot_code text NOT NULL UNIQUE,
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  points integer NOT NULL CHECK (points > 0),
  quantity integer NOT NULL CHECK (quantity BETWEEN 1 AND 5000),
  expires_at timestamptz,
  status public.reward_qr_status NOT NULL DEFAULT 'ACTIVE',
  notes text,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_reward_qr_lots_mfg_created
  ON public.reward_qr_lots(manufacturer_business_id, created_at DESC);
CREATE INDEX idx_reward_qr_lots_product
  ON public.reward_qr_lots(product_id);

CREATE TRIGGER trg_reward_qr_lots_updated_at
  BEFORE UPDATE ON public.reward_qr_lots
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 5. Individual QR Codes
CREATE TABLE public.reward_qr_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  lot_id uuid NOT NULL REFERENCES public.reward_qr_lots(id) ON DELETE CASCADE,
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  token text NOT NULL UNIQUE,
  status public.reward_qr_status NOT NULL DEFAULT 'ACTIVE',
  claimed_by_carpenter_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  claimed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_reward_qr_codes_lot_created
  ON public.reward_qr_codes(lot_id, created_at ASC);
CREATE INDEX idx_reward_qr_codes_mfg_status
  ON public.reward_qr_codes(manufacturer_business_id, status);

CREATE TRIGGER trg_reward_qr_codes_updated_at
  BEFORE UPDATE ON public.reward_qr_codes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 6. Reward Claims (Created when a Carpenter scans a QR code)
CREATE TABLE public.reward_claims (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  qr_code_id uuid NOT NULL UNIQUE REFERENCES public.reward_qr_codes(id) ON DELETE RESTRICT,
  lot_id uuid NOT NULL REFERENCES public.reward_qr_lots(id) ON DELETE RESTRICT,
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  points integer NOT NULL CHECK (points > 0),
  status public.reward_claim_status NOT NULL DEFAULT 'APPROVED',
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_reward_claims_mfg_created
  ON public.reward_claims(manufacturer_business_id, created_at DESC);
CREATE INDEX idx_reward_claims_mfg_carpenter
  ON public.reward_claims(manufacturer_business_id, carpenter_user_id, created_at DESC);
CREATE INDEX idx_reward_claims_carpenter_created
  ON public.reward_claims(carpenter_user_id, created_at DESC);

CREATE TRIGGER trg_reward_claims_updated_at
  BEFORE UPDATE ON public.reward_claims
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 7. Carpenter Reward Balances (Per-Manufacturer wallet)
CREATE TABLE public.carpenter_reward_balances (
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  available_points integer NOT NULL DEFAULT 0 CHECK (available_points >= 0),
  lifetime_earned_points integer NOT NULL DEFAULT 0 CHECK (lifetime_earned_points >= 0),
  lifetime_redeemed_points integer NOT NULL DEFAULT 0 CHECK (lifetime_redeemed_points >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (carpenter_user_id, manufacturer_business_id)
);

CREATE INDEX idx_carpenter_reward_balances_mfg
  ON public.carpenter_reward_balances(manufacturer_business_id);

CREATE TRIGGER trg_carpenter_reward_balances_updated_at
  BEFORE UPDATE ON public.carpenter_reward_balances
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 8. Reward Redemption Requests (Carpenter redeeming accumulated points for INR)
CREATE TABLE public.reward_redemptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  points integer NOT NULL CHECK (points > 0),
  rupees_amount numeric(12, 2) NOT NULL CHECK (rupees_amount > 0),
  status public.reward_redemption_status NOT NULL DEFAULT 'PENDING',
  notes text,
  reviewed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_reward_redemptions_mfg_created
  ON public.reward_redemptions(manufacturer_business_id, created_at DESC);
CREATE INDEX idx_reward_redemptions_carpenter_created
  ON public.reward_redemptions(carpenter_user_id, created_at DESC);

CREATE TRIGGER trg_reward_redemptions_updated_at
  BEFORE UPDATE ON public.reward_redemptions
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
