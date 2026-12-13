-- Milestone 1: Row-Level Security (RLS) Helper Functions & Policies

-- 1. Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.businesses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_businesses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.manufacturer_distributors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.distributor_carpenters ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.guests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_guests ENABLE ROW LEVEL SECURITY;

-- 2. SECURITY DEFINER helper functions (non-recursive, pinned search_path)
CREATE OR REPLACE FUNCTION public.my_active_business_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ub.business_id
  FROM public.user_businesses ub
  JOIN public.businesses b ON b.id = ub.business_id
  WHERE ub.user_id = (select auth.uid())
    AND ub.access_status = 'ACTIVE'
    AND b.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.my_active_business_ids_by_type(p_type public.business_type)
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ub.business_id
  FROM public.user_businesses ub
  JOIN public.businesses b ON b.id = ub.business_id
  WHERE ub.user_id = (select auth.uid())
    AND ub.access_status = 'ACTIVE'
    AND b.status = 'ACTIVE'
    AND b.business_type = p_type;
$$;

CREATE OR REPLACE FUNCTION public.my_owned_business_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ub.business_id
  FROM public.user_businesses ub
  JOIN public.businesses b ON b.id = ub.business_id
  WHERE ub.user_id = (select auth.uid())
    AND ub.access_status = 'ACTIVE'
    AND ub.user_role IN ('MO', 'DO')
    AND b.status = 'ACTIVE';
$$;

-- Manufacturers visible to the current user (own, connected as distributor, or via carpenter's distributors)
CREATE OR REPLACE FUNCTION public.my_visible_manufacturer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  -- Own manufacturer businesses
  SELECT id FROM public.my_active_business_ids_by_type('MANUFACTURER') AS id
  UNION
  -- Connected manufacturers for my distributor businesses
  SELECT md.manufacturer_business_id
  FROM public.manufacturer_distributors md
  WHERE md.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    AND md.status = 'ACTIVE'
  UNION
  -- Connected manufacturers via my carpenter -> distributor connections
  SELECT md.manufacturer_business_id
  FROM public.distributor_carpenters dc
  JOIN public.manufacturer_distributors md
    ON md.distributor_business_id = dc.distributor_business_id
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE'
    AND md.status = 'ACTIVE';
$$;

-- Checks if current user is an active Manufacturer connected to target_user_id
CREATE OR REPLACE FUNCTION public.is_manufacturer_of_user(target_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    -- Target is member of a distributor connected to my manufacturer (including PENDING distributors)
    SELECT 1
    FROM public.user_businesses ub
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = ub.business_id
    WHERE ub.user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is a carpenter connected to a distributor of my manufacturer
    SELECT 1
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md ON md.distributor_business_id = dc.distributor_business_id
    WHERE dc.carpenter_user_id = target_user_id
      AND md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  )
  OR EXISTS (
    -- Target is a colleague in the same manufacturer business
    SELECT 1
    FROM public.user_businesses ub
    WHERE ub.user_id = target_user_id
      AND ub.business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  );
$$;

-- Checks if current user is an active Distributor connected to target_carpenter_id
CREATE OR REPLACE FUNCTION public.is_distributor_of_carpenter(target_carpenter_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.distributor_carpenters dc
    WHERE dc.carpenter_user_id = target_carpenter_id
      AND dc.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  )
  OR EXISTS (
    SELECT 1
    FROM public.orders o
    WHERE o.carpenter_user_id = target_carpenter_id
      AND o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  );
$$;

-- Checks if current user is an active Manufacturer for a given order
CREATE OR REPLACE FUNCTION public.is_manufacturer_of_order(p_order_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.orders o
    WHERE o.id = p_order_id
      AND o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  );
$$;

-- Checks if current user is an active Manufacturer for any order linked to a guest
CREATE OR REPLACE FUNCTION public.is_manufacturer_of_guest(p_guest_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.order_guests og
    JOIN public.orders o ON o.id = og.order_id
    WHERE og.guest_id = p_guest_id
      AND o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
  );
$$;

-- 3. PROFILES Policies
CREATE POLICY "Users can read own profile"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (id = (select auth.uid()));

CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (id = (select auth.uid()))
  WITH CHECK (id = (select auth.uid()));

CREATE POLICY "Manufacturers can read connected users profiles"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (public.is_manufacturer_of_user(id));

CREATE POLICY "Manufacturers can update connected users profiles"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (public.is_manufacturer_of_user(id))
  WITH CHECK (public.is_manufacturer_of_user(id));

CREATE POLICY "Distributors can read connected carpenters profiles"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (public.is_distributor_of_carpenter(id));

-- 4. BUSINESSES Policies
CREATE POLICY "Users can read their own businesses"
  ON public.businesses FOR SELECT
  TO authenticated
  USING (
    id IN (
      SELECT ub.business_id FROM public.user_businesses ub
      WHERE ub.user_id = (select auth.uid())
    )
  );

CREATE POLICY "Users can read connected businesses"
  ON public.businesses FOR SELECT
  TO authenticated
  USING (
    -- Manufacturers can see connected distributors (including PENDING)
    id IN (
      SELECT md.distributor_business_id
      FROM public.manufacturer_distributors md
      WHERE md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    )
    OR
    -- Distributors can see connected manufacturers (including PENDING)
    id IN (
      SELECT md.manufacturer_business_id
      FROM public.manufacturer_distributors md
      WHERE md.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    )
    OR
    -- Carpenters can see connected distributors and their active manufacturers
    id IN (
      SELECT dc.distributor_business_id
      FROM public.distributor_carpenters dc
      WHERE dc.carpenter_user_id = (select auth.uid())
        AND dc.status = 'ACTIVE'
    )
    OR
    id IN (SELECT public.my_visible_manufacturer_ids())
  );

CREATE POLICY "Business owners can update own business"
  ON public.businesses FOR UPDATE
  TO authenticated
  USING (id IN (SELECT public.my_owned_business_ids()))
  WITH CHECK (id IN (SELECT public.my_owned_business_ids()));

-- 5. USER_BUSINESSES Policies
CREATE POLICY "Users can read own memberships"
  ON public.user_businesses FOR SELECT
  TO authenticated
  USING (user_id = (select auth.uid()));

CREATE POLICY "Manufacturers can read connected distributor memberships"
  ON public.user_businesses FOR SELECT
  TO authenticated
  USING (
    business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR business_id IN (
      SELECT md.distributor_business_id
      FROM public.manufacturer_distributors md
      WHERE md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    )
  );

-- 6. MANUFACTURER_DISTRIBUTORS Policies
CREATE POLICY "Manufacturers and Distributors can read their connections"
  ON public.manufacturer_distributors FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (
      SELECT dc.distributor_business_id
      FROM public.distributor_carpenters dc
      WHERE dc.carpenter_user_id = (select auth.uid())
        AND dc.status = 'ACTIVE'
    )
  );

CREATE POLICY "Manufacturers can approve or update distributor connections"
  ON public.manufacturer_distributors FOR UPDATE
  TO authenticated
  USING (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')))
  WITH CHECK (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')));

-- 7. DISTRIBUTOR_CARPENTERS Policies
CREATE POLICY "Carpenters and Distributors and Manufacturers can read carpenter connections"
  ON public.distributor_carpenters FOR SELECT
  TO authenticated
  USING (
    carpenter_user_id = (select auth.uid())
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (
      SELECT md.distributor_business_id
      FROM public.manufacturer_distributors md
      WHERE md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    )
  );

-- 8. PRODUCTS Policies
CREATE POLICY "Connected users can read products"
  ON public.products FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR (
      is_active = true
      AND manufacturer_business_id IN (SELECT public.my_visible_manufacturer_ids())
    )
  );

CREATE POLICY "Manufacturers can insert own products"
  ON public.products FOR INSERT
  TO authenticated
  WITH CHECK (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')));

CREATE POLICY "Manufacturers can update own products"
  ON public.products FOR UPDATE
  TO authenticated
  USING (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')))
  WITH CHECK (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')));

CREATE POLICY "Manufacturers can delete own products"
  ON public.products FOR DELETE
  TO authenticated
  USING (manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER')));

-- 9. ORDERS Policies
CREATE POLICY "Participants can read relevant orders"
  ON public.orders FOR SELECT
  TO authenticated
  USING (
    carpenter_user_id = (select auth.uid())
    OR manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
  );

CREATE POLICY "Distributors can update orders for their business"
  ON public.orders FOR UPDATE
  TO authenticated
  USING (distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR')))
  WITH CHECK (distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR')));

-- 10. ORDER_ITEMS Policies
CREATE POLICY "Participants can read order items"
  ON public.order_items FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = order_id
        AND (
          o.carpenter_user_id = (select auth.uid())
          OR o.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
          OR o.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
        )
    )
  );

-- 11. GUESTS & ORDER_GUESTS Policies (STRICT PRIVACY: ZERO ACCESS FOR DISTRIBUTORS)
CREATE POLICY "Carpenters and Manufacturers can read guests"
  ON public.guests FOR SELECT
  TO authenticated
  USING (
    created_by_carpenter_id = (select auth.uid())
    OR public.is_manufacturer_of_guest(id)
  );

CREATE POLICY "Carpenters can insert own guests"
  ON public.guests FOR INSERT
  TO authenticated
  WITH CHECK (created_by_carpenter_id = (select auth.uid()));

CREATE POLICY "Carpenters and Manufacturers can read order_guests"
  ON public.order_guests FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.orders o
      WHERE o.id = order_id
        AND o.carpenter_user_id = (select auth.uid())
    )
    OR public.is_manufacturer_of_order(order_id)
  );
