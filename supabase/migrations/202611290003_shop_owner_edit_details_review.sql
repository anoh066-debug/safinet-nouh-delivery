-- مراجعة فقط: السماح لصاحب المحل المعتمد بتعديل بياناته الأساسية بأمان.
-- لا تطبق هذا الملف على Supabase قبل المراجعة والموافقة الصريحة.

create or replace function public.save_shop_owner_details(
  p_shop_id bigint,
  p_shop_name text,
  p_phone text,
  p_activity_type text,
  p_address text
)
returns boolean
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'يجب تسجيل الدخول أولاً.';
  end if;

  if nullif(btrim(coalesce(p_shop_name, '')), '') is null then
    raise exception 'اسم المحل مطلوب.';
  end if;

  if length(btrim(p_shop_name)) > 120
     or length(coalesce(p_phone, '')) > 30
     or length(coalesce(p_activity_type, '')) > 80
     or length(coalesce(p_address, '')) > 300 then
    raise exception 'توجد بيانات أطول من الحد المسموح.';
  end if;

  update public.shops
     set shop_name = btrim(p_shop_name),
         phone = nullif(btrim(coalesce(p_phone, '')), ''),
         activity_type = nullif(btrim(coalesce(p_activity_type, '')), ''),
         address = nullif(btrim(coalesce(p_address, '')), '')
   where id = p_shop_id
     and owner_id = v_uid
     and is_registered = true;

  if not found then
    raise exception 'لا يمكن تعديل هذا المحل: تأكد أنه تابع لحسابك ومعتمد من الإدارة.';
  end if;

  return true;
end;
$$;

revoke all on function public.save_shop_owner_details(bigint, text, text, text, text) from public;
revoke all on function public.save_shop_owner_details(bigint, text, text, text, text) from anon;
grant execute on function public.save_shop_owner_details(bigint, text, text, text, text) to authenticated;
