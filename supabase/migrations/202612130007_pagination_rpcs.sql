-- Add pagination (p_limit, p_offset) to get_distributor_ordering_carpenters
-- and add get_manufacturer_network_members for server-side filtered & paginated network search.

DROP FUNCTION IF EXISTS public.get_distributor_ordering_carpenters(uuid);

CREATE OR REPLACE FUNCTION public.get_distributor_ordering_carpenters(
  p_distributor_business_id uuid,
  p_limit int DEFAULT 20,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  carpenter_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  mobile text,
  address text,
  order_count bigint,
  last_order_at timestamptz
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.user_businesses ub
    WHERE ub.user_id = (select auth.uid())
      AND ub.business_id = p_distributor_business_id
      AND ub.access_status = 'ACTIVE'
  ) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  SELECT
    p.id,
    p.first_name,
    p.last_name,
    p.nick_name,
    p.mobile,
    p.address,
    count(o.id) AS order_count,
    max(o.created_at) AS last_order_at
  FROM public.orders o
  JOIN public.profiles p ON p.id = o.carpenter_user_id
  WHERE o.distributor_business_id = p_distributor_business_id
  GROUP BY p.id, p.first_name, p.last_name, p.nick_name, p.mobile, p.address
  ORDER BY max(o.created_at) DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

REVOKE ALL ON FUNCTION public.get_distributor_ordering_carpenters(uuid, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_distributor_ordering_carpenters(uuid, int, int) TO authenticated;

-- Server-side filtered & paginated Manufacturer Network query (supports search across first_name, last_name, business_name, mobile)
CREATE OR REPLACE FUNCTION public.get_manufacturer_network_members(
  p_manufacturer_business_id uuid,
  p_include_distributors boolean DEFAULT true,
  p_include_carpenters boolean DEFAULT true,
  p_search text DEFAULT NULL,
  p_limit int DEFAULT 20,
  p_offset int DEFAULT 0
)
RETURNS TABLE (
  user_id uuid,
  first_name text,
  last_name text,
  nick_name text,
  gender public.gender_type,
  mobile text,
  email text,
  address text,
  user_type public.user_type,
  user_status public.user_status,
  profile_created_at timestamptz,
  business_id uuid,
  business_name text,
  business_type public.business_type,
  business_status public.business_status,
  business_unique_code text,
  business_address text,
  connection_id uuid,
  connection_status public.access_status
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_search text := NULLIF(trim(p_search), '');
BEGIN
  IF NOT (p_manufacturer_business_id IN (SELECT public.my_active_business_ids_by_type('MANUFACTURER'))) THEN
    RAISE EXCEPTION 'Access denied';
  END IF;

  RETURN QUERY
  WITH dist_members AS (
    SELECT
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      b.id AS business_id,
      b.business_name,
      b.business_type,
      b.status AS business_status,
      b.business_unique_code,
      b.address AS business_address,
      md.id AS connection_id,
      md.status AS connection_status
    FROM public.manufacturer_distributors md
    JOIN public.businesses b ON b.id = md.distributor_business_id
    JOIN public.user_businesses ub ON ub.business_id = b.id
    JOIN public.profiles p ON p.id = ub.user_id
    WHERE p_include_distributors = true
      AND md.manufacturer_business_id = p_manufacturer_business_id
      AND p.user_type = 'DISTRIBUTOR'
  ),
  carp_members AS (
    SELECT DISTINCT ON (p.id)
      p.id AS user_id,
      p.first_name,
      p.last_name,
      p.nick_name,
      p.gender,
      p.mobile,
      p.email,
      p.address,
      p.user_type,
      p.user_status,
      p.created_at AS profile_created_at,
      NULL::uuid AS business_id,
      NULL::text AS business_name,
      NULL::public.business_type AS business_type,
      NULL::public.business_status AS business_status,
      NULL::text AS business_unique_code,
      NULL::text AS business_address,
      NULL::uuid AS connection_id,
      NULL::public.access_status AS connection_status
    FROM public.distributor_carpenters dc
    JOIN public.manufacturer_distributors md
      ON md.distributor_business_id = dc.distributor_business_id
    JOIN public.profiles p ON p.id = dc.carpenter_user_id
    WHERE p_include_carpenters = true
      AND md.manufacturer_business_id = p_manufacturer_business_id
      AND p.user_type = 'CARPENTER'
  ),
  combined AS (
    SELECT * FROM dist_members
    UNION ALL
    SELECT * FROM carp_members
  )
  SELECT c.*
  FROM combined c
  WHERE v_search IS NULL
     OR c.first_name ILIKE '%' || v_search || '%'
     OR c.last_name ILIKE '%' || v_search || '%'
     OR (c.first_name || ' ' || c.last_name) ILIKE '%' || v_search || '%'
     OR c.mobile ILIKE '%' || v_search || '%'
     OR COALESCE(c.business_name, '') ILIKE '%' || v_search || '%'
  ORDER BY
    (c.connection_status = 'PENDING') DESC NULLS LAST,
    c.profile_created_at DESC
  LIMIT GREATEST(1, LEAST(p_limit, 100))
  OFFSET GREATEST(0, p_offset);
END;
$$;

REVOKE ALL ON FUNCTION public.get_manufacturer_network_members(uuid, boolean, boolean, text, int, int) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_manufacturer_network_members(uuid, boolean, boolean, text, int, int) TO authenticated;
