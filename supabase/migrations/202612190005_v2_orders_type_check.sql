-- v2 Phase 1e: Extend orders check constraint to permit DEALER stock orders (ORD-DL-)

ALTER TABLE public.orders
  DROP CONSTRAINT IF EXISTS chk_orders_type_carpenter;

ALTER TABLE public.orders
  ADD CONSTRAINT chk_orders_type_carpenter CHECK (
    (order_type = 'CARPENTER' AND carpenter_user_id IS NOT NULL)
    OR
    (order_type = 'DEALER' AND carpenter_user_id IS NULL AND dealer_business_id IS NOT NULL)
    OR
    (order_type = 'DISTRIBUTOR' AND carpenter_user_id IS NULL AND dealer_business_id IS NULL)
  );
