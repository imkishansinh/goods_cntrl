-- v2 Phase 1b: Schema Extensions, Dealer Hierarchy Tables, Order Offer Configs & Visiting Card Storage

-- 1. User Profile Date Columns
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS birth_date date,
  ADD COLUMN IF NOT EXISTS anniversary_date date;

-- 2. Product Finishing Code & Laminate Specification Constraints
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS finishing_code text;

CREATE INDEX IF NOT EXISTS idx_products_finishing_code
  ON public.products(finishing_code)
  WHERE finishing_code IS NOT NULL;

ALTER TABLE public.products
  ADD CONSTRAINT chk_products_v2_dimension
  CHECK (dimension IS NULL OR dimension IN ('8×4', '8x4')) NOT VALID;

ALTER TABLE public.products
  ADD CONSTRAINT chk_products_v2_thickness
  CHECK (thickness IS NULL OR thickness IN ('1.25 mm', '1.5 mm')) NOT VALID;

-- 3. Business Metadata Columns (Short Code, GSTIN, GPS Location, Visiting Card Photos)
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS short_code text,
  ADD COLUMN IF NOT EXISTS gst_number text,
  ADD COLUMN IF NOT EXISTS latitude double precision,
  ADD COLUMN IF NOT EXISTS longitude double precision,
  ADD COLUMN IF NOT EXISTS location_captured_at timestamptz,
  ADD COLUMN IF NOT EXISTS visiting_card_front_path text,
  ADD COLUMN IF NOT EXISTS visiting_card_back_path text;

ALTER TABLE public.businesses
  ADD CONSTRAINT chk_businesses_short_code
  CHECK (short_code IS NULL OR short_code ~ '^[A-Z0-9]{3,5}$');

ALTER TABLE public.businesses
  ADD CONSTRAINT chk_businesses_gst_number
  CHECK (gst_number IS NULL OR gst_number ~ '^[A-Z0-9]{15}$');

ALTER TABLE public.businesses
  ADD CONSTRAINT chk_businesses_latitude
  CHECK (latitude IS NULL OR (latitude >= -90 AND latitude <= 90));

ALTER TABLE public.businesses
  ADD CONSTRAINT chk_businesses_longitude
  CHECK (longitude IS NULL OR (longitude >= -180 AND longitude <= 180));

CREATE INDEX IF NOT EXISTS idx_businesses_short_code
  ON public.businesses(short_code)
  WHERE short_code IS NOT NULL;

-- 4. Private Storage Bucket for Marketing / Visiting ID Cards
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'business-cards',
  'business-cards',
  false,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- 5. Distributor <-> Dealer Connections (Many-to-Many; Distributor approves Dealer)
CREATE TABLE public.distributor_dealers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  distributor_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  dealer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  status public.access_status NOT NULL DEFAULT 'PENDING',
  invited_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  approved_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (distributor_business_id, dealer_business_id),
  CHECK (distributor_business_id <> dealer_business_id)
);

CREATE INDEX idx_dist_deal_dist_status
  ON public.distributor_dealers(distributor_business_id, status);
CREATE INDEX idx_dist_deal_deal_status
  ON public.distributor_dealers(dealer_business_id, status);
CREATE INDEX idx_dist_deal_invited_by
  ON public.distributor_dealers(invited_by);
CREATE INDEX idx_dist_deal_approved_by
  ON public.distributor_dealers(approved_by);

CREATE TRIGGER trg_distributor_dealers_updated_at
  BEFORE UPDATE ON public.distributor_dealers
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.distributor_dealers ENABLE ROW LEVEL SECURITY;

-- 6. Dealer <-> Carpenter Connections (Many-to-Many)
CREATE TABLE public.dealer_carpenters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dealer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status public.access_status NOT NULL DEFAULT 'ACTIVE',
  invited_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (dealer_business_id, carpenter_user_id)
);

CREATE INDEX idx_deal_carp_deal_status
  ON public.dealer_carpenters(dealer_business_id, status);
CREATE INDEX idx_deal_carp_carp_status
  ON public.dealer_carpenters(carpenter_user_id, status);
CREATE INDEX idx_deal_carp_invited_by
  ON public.dealer_carpenters(invited_by);

CREATE TRIGGER trg_dealer_carpenters_updated_at
  BEFORE UPDATE ON public.dealer_carpenters
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.dealer_carpenters ENABLE ROW LEVEL SECURITY;

-- 7. Orders Table Extensions for Dealer Tier (ORD-DL- and Dealer-routed ORD-C-)
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS dealer_business_id uuid REFERENCES public.businesses(id) ON DELETE RESTRICT;

CREATE INDEX idx_orders_dealer_type_status
  ON public.orders(dealer_business_id, order_type, status, created_at DESC);

CREATE INDEX idx_orders_dealer_payment_due
  ON public.orders(dealer_business_id, payment_status, payment_due_date)
  WHERE payment_status = 'PENDING';

CREATE OR REPLACE FUNCTION public.generate_order_number_for_type(p_order_type public.order_type)
RETURNS text
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_prefix text;
BEGIN
  v_prefix := CASE p_order_type
    WHEN 'DISTRIBUTOR'::public.order_type THEN 'ORD-D-'
    WHEN 'DEALER'::public.order_type THEN 'ORD-DL-'
    ELSE 'ORD-C-'
  END;
  RETURN v_prefix || lpad(nextval('public.order_number_seq')::text, 6, '0');
END;
$$;

-- 8. Manufacturer Order Offer Discount Configuration Tables
CREATE TABLE public.manufacturer_order_offers (
  manufacturer_business_id uuid PRIMARY KEY REFERENCES public.businesses(id) ON DELETE CASCADE,
  is_enabled boolean NOT NULL DEFAULT false,
  min_bill_amount numeric(12, 2) NOT NULL DEFAULT 0 CHECK (min_bill_amount >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_manufacturer_order_offers_updated_at
  BEFORE UPDATE ON public.manufacturer_order_offers
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.manufacturer_order_offers ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.manufacturer_order_offer_slabs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manufacturer_business_id uuid NOT NULL REFERENCES public.manufacturer_order_offers(manufacturer_business_id) ON DELETE CASCADE,
  pay_within_days integer NOT NULL CHECK (pay_within_days > 0),
  discount_percent numeric(5, 2) NOT NULL CHECK (discount_percent > 0 AND discount_percent <= 100),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (manufacturer_business_id, pay_within_days)
);

CREATE INDEX idx_mfg_order_offer_slabs_mfg_days
  ON public.manufacturer_order_offer_slabs(manufacturer_business_id, pay_within_days ASC);

ALTER TABLE public.manufacturer_order_offer_slabs ENABLE ROW LEVEL SECURITY;

-- 9. Explicit Authenticated Role Table Grants (RLS controls row visibility)
GRANT SELECT, UPDATE ON public.distributor_dealers TO authenticated;
GRANT SELECT ON public.dealer_carpenters TO authenticated;
GRANT SELECT ON public.manufacturer_order_offers TO authenticated;
GRANT SELECT ON public.manufacturer_order_offer_slabs TO authenticated;
