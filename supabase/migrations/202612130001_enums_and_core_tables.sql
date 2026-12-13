-- Milestone 1: Enums and Core Multi-Tenant Tables for GoodsCntrl

-- 1. Enums
CREATE TYPE public.user_type AS ENUM (
  'ADMIN',
  'MANUFACTURER',
  'DISTRIBUTOR',
  'CARPENTER'
);

CREATE TYPE public.user_status AS ENUM (
  'PENDING',
  'ACTIVE',
  'BLOCKED'
);

CREATE TYPE public.gender_type AS ENUM (
  'MALE',
  'FEMALE',
  'OTHER'
);

CREATE TYPE public.business_type AS ENUM (
  'MANUFACTURER',
  'DISTRIBUTOR'
);

CREATE TYPE public.business_status AS ENUM (
  'PENDING',
  'ACTIVE',
  'INACTIVE',
  'BLOCKED'
);

CREATE TYPE public.business_role AS ENUM (
  'MO', -- Manufacturer Owner
  'MA', -- Manufacturer Accountant
  'DO', -- Distributor Owner
  'DA'  -- Distributor Accountant
);

CREATE TYPE public.access_status AS ENUM (
  'PENDING',
  'ACTIVE',
  'INACTIVE',
  'BLOCKED'
);

-- 2. Utility Trigger Functions
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_business_code()
RETURNS text
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result text := 'GC-';
  i int;
BEGIN
  FOR i IN 1..6 LOOP
    result := result || substr(chars, floor(random() * length(chars) + 1)::int, 1);
  END LOOP;
  RETURN result;
END;
$$;

-- 3. Profiles Table (1:1 with auth.users)
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  first_name text NOT NULL,
  last_name text NOT NULL,
  nick_name text,
  gender public.gender_type NOT NULL DEFAULT 'MALE',
  mobile text NOT NULL,
  email text,
  address text,
  is_mobile_verify boolean NOT NULL DEFAULT false,
  is_email_verify boolean NOT NULL DEFAULT false,
  user_type public.user_type NOT NULL,
  user_status public.user_status NOT NULL DEFAULT 'PENDING',
  photo_url text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_profiles_user_type ON public.profiles(user_type);
CREATE INDEX idx_profiles_user_status ON public.profiles(user_status);
CREATE INDEX idx_profiles_mobile ON public.profiles(mobile);

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4. Businesses Table
CREATE TABLE public.businesses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  business_name text NOT NULL,
  business_type public.business_type NOT NULL,
  status public.business_status NOT NULL DEFAULT 'PENDING',
  business_unique_code text NOT NULL UNIQUE DEFAULT public.generate_business_code(),
  address text,
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_businesses_type_status ON public.businesses(business_type, status);
CREATE INDEX idx_businesses_created_by ON public.businesses(created_by);

CREATE TRIGGER trg_businesses_updated_at
  BEFORE UPDATE ON public.businesses
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 5. User-Business Memberships
CREATE TABLE public.user_businesses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  user_role public.business_role NOT NULL,
  access_status public.access_status NOT NULL DEFAULT 'PENDING',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, business_id)
);

CREATE INDEX idx_user_businesses_user_id ON public.user_businesses(user_id);
CREATE INDEX idx_user_businesses_business_id ON public.user_businesses(business_id);

CREATE TRIGGER trg_user_businesses_updated_at
  BEFORE UPDATE ON public.user_businesses
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 6. Manufacturer <-> Distributor Connections (Many-to-Many)
CREATE TABLE public.manufacturer_distributors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manufacturer_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  distributor_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  status public.access_status NOT NULL DEFAULT 'PENDING',
  invited_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  approved_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (manufacturer_business_id, distributor_business_id),
  CHECK (manufacturer_business_id <> distributor_business_id)
);

CREATE INDEX idx_mfg_dist_mfg_id ON public.manufacturer_distributors(manufacturer_business_id, status);
CREATE INDEX idx_mfg_dist_dist_id ON public.manufacturer_distributors(distributor_business_id, status);

CREATE TRIGGER trg_manufacturer_distributors_updated_at
  BEFORE UPDATE ON public.manufacturer_distributors
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 7. Distributor <-> Carpenter Connections (Many-to-Many)
CREATE TABLE public.distributor_carpenters (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  distributor_business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  carpenter_user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  status public.access_status NOT NULL DEFAULT 'ACTIVE',
  invited_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (distributor_business_id, carpenter_user_id)
);

CREATE INDEX idx_dist_carp_dist_id ON public.distributor_carpenters(distributor_business_id, status);
CREATE INDEX idx_dist_carp_carp_id ON public.distributor_carpenters(carpenter_user_id, status);

CREATE TRIGGER trg_distributor_carpenters_updated_at
  BEFORE UPDATE ON public.distributor_carpenters
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
