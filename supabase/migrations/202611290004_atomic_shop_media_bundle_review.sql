-- Review-only migration: save shop images and products as one database transaction.
-- Uploaded Storage files are created before this RPC; they are never deleted here.
-- Applying this file to Supabase requires separate, explicit approval.

CREATE OR REPLACE FUNCTION public.save_shop_registration_bundle(
  p_shop_id bigint,
  p_storefront_path text,
  p_product_paths text[],
  p_products jsonb
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_count integer;
BEGIN
  -- Both existing RPCs enforce the same owner + approved-shop checks.
  -- If either operation fails, PostgreSQL rolls back both metadata and product writes.
  PERFORM public.save_shop_registration_images(
    p_shop_id,
    p_storefront_path,
    p_product_paths
  );

  v_count := public.save_shop_products(p_shop_id, p_products);

  RETURN v_count;
END;
$function$;

REVOKE ALL ON FUNCTION public.save_shop_registration_bundle(bigint, text, text[], jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.save_shop_registration_bundle(bigint, text, text[], jsonb) FROM anon;
GRANT EXECUTE ON FUNCTION public.save_shop_registration_bundle(bigint, text, text[], jsonb) TO authenticated;
