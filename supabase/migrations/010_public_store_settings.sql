-- إتاحة إعدادات المتجر المعتمد للزوار حسب الرابط دون كشف جدول الأنشطة.
CREATE OR REPLACE FUNCTION public.get_public_store(p_business_slug text)
RETURNS TABLE(business_id uuid, business_name text, store_name text, store_tagline text, phone text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT b.id, b.name, s.store_name, s.store_tagline, s.phone
  FROM public.businesses b
  JOIN public.store_settings s ON s.business_id = b.id
  WHERE b.slug = lower(trim(p_business_slug))
    AND b.status = 'approved'
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_public_store(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_store(text) TO anon, authenticated;
