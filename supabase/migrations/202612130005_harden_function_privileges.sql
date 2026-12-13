-- Harden EXECUTE privileges on SECURITY DEFINER functions (revoke default PUBLIC/anon access)

REVOKE ALL ON FUNCTION public.my_active_business_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_active_business_ids_by_type(public.business_type) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_owned_business_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.my_visible_manufacturer_ids() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_manufacturer_of_user(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_distributor_of_carpenter(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_manufacturer_of_order(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_manufacturer_of_guest(uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.my_active_business_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_active_business_ids_by_type(public.business_type) TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_owned_business_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_visible_manufacturer_ids() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_manufacturer_of_user(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_distributor_of_carpenter(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_manufacturer_of_order(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_manufacturer_of_guest(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.connect_business_by_code(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_distributor_ordering_carpenters(uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.complete_manufacturer_onboarding(text, text, public.gender_type, text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_distributor_onboarding(text, text, text, public.gender_type, text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_carpenter_onboarding(text, text, text, public.gender_type, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.connect_business_by_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_order_with_items(uuid, uuid, uuid, jsonb, text, text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_distributor_ordering_carpenters(uuid) TO authenticated;
