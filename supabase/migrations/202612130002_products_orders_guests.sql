-- Milestone 1: Products, Multi-Item Orders, Payment Reminders, and Guests

-- 1. Order & Payment Enums
CREATE TYPE public.order_status AS ENUM (
  'ORDERED',
  'PENDING',
  'ACCEPTED',
  'COMPLETED',
  'REJECTED'
);

CREATE TYPE public.payment_status AS ENUM (
  'NOT_APPLICABLE',
  'PENDING',
  'PAID'
);

-- 2. Products Table (Owned by Manufacturer Businesses)
CREATE TABLE public.products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  name text NOT NULL,
  description text,
  sku text,
  unit text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_products_mfg_active ON public.products(manufacturer_business_id, is_active);

CREATE TRIGGER trg_products_updated_at
  BEFORE UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 3. Orders Table
CREATE SEQUENCE public.order_number_seq START 1001;

CREATE OR REPLACE FUNCTION public.generate_order_number()
RETURNS text
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RETURN 'ORD-' || lpad(nextval('public.order_number_seq')::text, 6, '0');
END;
$$;

CREATE TABLE public.orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_number text NOT NULL UNIQUE DEFAULT public.generate_order_number(),
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  distributor_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  placed_by_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  status public.order_status NOT NULL DEFAULT 'ORDERED',
  payment_status public.payment_status NOT NULL DEFAULT 'NOT_APPLICABLE',
  payment_due_date date,
  payment_notes text,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_orders_mfg_status ON public.orders(manufacturer_business_id, status, created_at DESC);
CREATE INDEX idx_orders_dist_status ON public.orders(distributor_business_id, status, created_at DESC);
CREATE INDEX idx_orders_dist_payment_due ON public.orders(distributor_business_id, payment_status, payment_due_date)
  WHERE payment_status = 'PENDING';
CREATE INDEX idx_orders_carpenter ON public.orders(carpenter_user_id, created_at DESC);
CREATE INDEX idx_orders_placed_by ON public.orders(placed_by_user_id);

CREATE TRIGGER trg_orders_updated_at
  BEFORE UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4. Order Items Table
CREATE TABLE public.order_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  quantity numeric(10, 2) NOT NULL CHECK (quantity > 0),
  unit_note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_order_items_order_id ON public.order_items(order_id);
CREATE INDEX idx_order_items_product_id ON public.order_items(product_id);

-- 5. Guests Table (Strictly isolated from Distributors via RLS)
CREATE TABLE public.guests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  mobile text,
  address text,
  notes text,
  created_by_carpenter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_guests_carpenter_id ON public.guests(created_by_carpenter_id);

-- 6. Order <-> Guest Link Table (Separate table so Distributors cannot see guest_id)
CREATE TABLE public.order_guests (
  order_id uuid PRIMARY KEY REFERENCES public.orders(id) ON DELETE CASCADE,
  guest_id uuid NOT NULL REFERENCES public.guests(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_order_guests_guest_id ON public.order_guests(guest_id);
