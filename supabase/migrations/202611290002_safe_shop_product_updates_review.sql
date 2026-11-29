-- Review-only migration: allow an approved shop owner to update their own products
-- without deleting/recreating rows. Existing product IDs remain stable for carts/orders.
-- Products omitted from the payload are intentionally left untouched.
-- Do not apply this migration to Supabase until it has been reviewed and approved.

CREATE OR REPLACE FUNCTION public.save_shop_products(p_shop_id bigint, p_products jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_count integer := 0;
  v_item jsonb;
  v_name text;
  v_description text;
  v_price numeric;
  v_image text;
  v_product_id bigint;
  v_updated integer;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'يلزم تسجيل جلسة آمنة';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.shops s
    WHERE s.id = p_shop_id
      AND s.owner_id = v_uid
      AND s.is_registered = true
  ) THEN
    RAISE EXCEPTION 'غير مسموح بتعديل منتجات هذا المحل';
  END IF;

  IF p_products IS NULL
     OR jsonb_typeof(p_products) <> 'array'
     OR jsonb_array_length(p_products) > 100 THEN
    RAISE EXCEPTION 'قائمة المنتجات غير صحيحة (الحد الأقصى 100)';
  END IF;

  FOR v_item IN SELECT value FROM jsonb_array_elements(p_products) LOOP
    v_name := trim(coalesce(v_item->>'name', ''));
    v_description := nullif(trim(coalesce(v_item->>'description', '')), '');
    v_image := nullif(trim(coalesce(v_item->>'image_path', '')), '');

    BEGIN
      v_price := (v_item->>'price')::numeric;
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'سعر أحد المنتجات غير صحيح';
    END;

    IF length(v_name) < 2
       OR length(v_name) > 120
       OR length(coalesce(v_description, '')) > 500
       OR v_price IS NULL
       OR v_price < 0
       OR v_price > 1000000
       OR v_image IS NULL
       OR split_part(v_image, '/', 1) <> p_shop_id::text THEN
      RAISE EXCEPTION 'تأكد من اسم وسعر وصورة كل منتج';
    END IF;

    IF nullif(trim(coalesce(v_item->>'id', '')), '') IS NOT NULL THEN
      BEGIN
        v_product_id := (v_item->>'id')::bigint;
      EXCEPTION WHEN others THEN
        RAISE EXCEPTION 'رقم أحد المنتجات غير صحيح';
      END;

      UPDATE public.products
      SET name = v_name,
          description = v_description,
          price = v_price,
          image_path = v_image,
          is_available = true
      WHERE id = v_product_id
        AND shop_id = p_shop_id;

      GET DIAGNOSTICS v_updated = ROW_COUNT;
      IF v_updated <> 1 THEN
        RAISE EXCEPTION 'المنتج غير موجود ضمن هذا المحل';
      END IF;
    ELSE
      INSERT INTO public.products(shop_id, name, description, price, image_path, is_available)
      VALUES (p_shop_id, v_name, v_description, v_price, v_image, true);
    END IF;

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$function$;

CREATE OR REPLACE FUNCTION public.save_shop_registration_images(
  p_shop_id bigint,
  p_storefront_path text,
  p_product_paths text[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_path text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'يلزم تسجيل الدخول';
  END IF;

  IF p_storefront_path IS NULL
     OR split_part(p_storefront_path, '/', 1) <> p_shop_id::text
     OR coalesce(array_length(p_product_paths, 1), 0) > 100 THEN
    RAISE EXCEPTION 'مسارات الصور غير صحيحة (الحد الأقصى 100 منتج)';
  END IF;

  FOREACH v_path IN ARRAY coalesce(p_product_paths, ARRAY[]::text[]) LOOP
    IF split_part(v_path, '/', 1) <> p_shop_id::text THEN
      RAISE EXCEPTION 'مسار إحدى صور المنتجات غير صحيح';
    END IF;
  END LOOP;

  UPDATE public.shops
  SET storefront_image_path = p_storefront_path,
      product_image_paths = coalesce(p_product_paths, ARRAY[]::text[])
  WHERE id = p_shop_id
    AND owner_id = v_uid
    AND is_registered = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'لا يمكن حفظ الصور لهذا المحل';
  END IF;
END;
$function$;

-- Restrict RPC execution to authenticated sessions; ownership is checked above.
REVOKE ALL ON FUNCTION public.save_shop_products(bigint, jsonb) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.save_shop_products(bigint, jsonb) FROM anon;
GRANT EXECUTE ON FUNCTION public.save_shop_products(bigint, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.save_shop_registration_images(bigint, text, text[]) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.save_shop_registration_images(bigint, text, text[]) FROM anon;
GRANT EXECUTE ON FUNCTION public.save_shop_registration_images(bigint, text, text[]) TO authenticated;
