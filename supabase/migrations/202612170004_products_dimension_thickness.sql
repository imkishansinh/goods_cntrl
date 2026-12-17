-- Add optional product specification columns: dimension and thickness
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS dimension text,
  ADD COLUMN IF NOT EXISTS thickness text;
