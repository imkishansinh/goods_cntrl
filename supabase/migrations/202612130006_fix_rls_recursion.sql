-- Fix RLS infinite recursion between manufacturer_distributors, distributor_carpenters, businesses, and user_businesses
-- by using SECURITY DEFINER helper functions for cross-table lookups.

CREATE OR REPLACE FUNCTION public.my_all_business_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT ub.business_id
  FROM public.user_businesses ub
  WHERE ub.user_id = (select auth.uid());
$$;

CREATE OR REPLACE FUNCTION public.my_carpenter_distributor_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT dc.distributor_business_id
  FROM public.distributor_carpenters dc
  WHERE dc.carpenter_user_id = (select auth.uid())
    AND dc.status = 'ACTIVE';
$$;

CREATE OR REPLACE FUNCTION public.my_manufacturer_distributor_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT md.distributor_business_id
  FROM public.manufacturer_distributors md
  WHERE md.manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'));
$$;

CREATE OR REPLACE FUNCTION public.my_distributor_manufacturer_ids()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT md.manufacturer_business_id
  FROM public.manufacturer_distributors md
  WHERE md.distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'));
$$;

REVOKE ALL ON FUNCTION public.my_all_business_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_carpenter_distributor_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_manufacturer_distributor_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_distributor_manufacturer_ids() FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.my_all_business_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_carpenter_distributor_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_manufacturer_distributor_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_distributor_manufacturer_ids() TO authenticated;

-- Recreate affected policies without cross-table RLS recursion
DROP POLICY IF EXISTS "Users can read their own businesses" ON public.businesses;
CREATE POLICY "Users can read their own businesses"
  ON public.businesses FOR SELECT
  TO authenticated
  USING (id IN (SELECT public.my_all_business_ids()));

DROP POLICY IF EXISTS "Users can read connected businesses" ON public.businesses;
CREATE POLICY "Users can read connected businesses"
  ON public.businesses FOR SELECT
  TO authenticated
  USING (
    id IN (SELECT public.my_manufacturer_distributor_ids())
    OR id IN (SELECT public.my_distributor_manufacturer_ids())
    OR id IN (SELECT public.my_carpenter_distributor_ids())
    OR id IN (SELECT public.my_visible_manufacturer_ids())
  );

DROP POLICY IF EXISTS "Manufacturers can read connected distributor memberships" ON public.user_businesses;
CREATE POLICY "Manufacturers can read connected distributor memberships"
  ON public.user_businesses FOR SELECT
  TO authenticated
  USING (
    business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR business_id IN (SELECT public.my_manufacturer_distributor_ids())
  );

DROP POLICY IF EXISTS "Manufacturers and Distributors can read their connections" ON public.manufacturer_distributors;
CREATE POLICY "Manufacturers and Distributors can read their connections"
  ON public.manufacturer_distributors FOR SELECT
  TO authenticated
  USING (
    manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (SELECT public.my_carpenter_distributor_ids())
  );

DROP POLICY IF EXISTS "Carpenters and Distributors and Manufacturers can read carpenter connections" ON public.distributor_carpenters;
CREATE POLICY "Carpenters and Distributors and Manufacturers can read carpenter connections"
  ON public.distributor_carpenters FOR SELECT
  TO authenticated
  USING (
    carpenter_user_id = (select auth.uid())
    OR distributor_business_id IN (SELECT public.my_active_business_ids_by_type('DISTRIBUTOR'))
    OR distributor_business_id IN (SELECT public.my_manufacturer_distributor_ids())
  );
