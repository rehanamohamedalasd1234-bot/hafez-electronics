-- المرحلة الأمنية: مالك أساسي + موافقة على تشغيل الأنشطة
DO $$ BEGIN
  CREATE TYPE public.business_status AS ENUM ('pending', 'approved', 'rejected', 'suspended');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

ALTER TABLE public.businesses ADD COLUMN IF NOT EXISTS status public.business_status NOT NULL DEFAULT 'pending';
ALTER TABLE public.businesses ADD COLUMN IF NOT EXISTS rejection_reason text NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_platform_owner(p_user_id uuid default auth.uid())
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT EXISTS (SELECT 1 FROM public.platform_admins WHERE user_id = p_user_id); $$;
REVOKE ALL ON FUNCTION public.is_platform_owner(uuid) FROM public;
GRANT EXECUTE ON FUNCTION public.is_platform_owner(uuid) TO authenticated;

DROP POLICY IF EXISTS "platform owner can read all businesses" ON public.businesses;
CREATE POLICY "platform owner can read all businesses" ON public.businesses FOR SELECT TO authenticated
USING (public.is_platform_owner());
DROP POLICY IF EXISTS "platform owner can manage businesses" ON public.businesses;
CREATE POLICY "platform owner can manage businesses" ON public.businesses FOR UPDATE TO authenticated
USING (public.is_platform_owner()) WITH CHECK (public.is_platform_owner());

DROP POLICY IF EXISTS "platform owner can read all members" ON public.business_members;
CREATE POLICY "platform owner can read all members" ON public.business_members FOR SELECT TO authenticated
USING (public.is_platform_owner());
DROP POLICY IF EXISTS "platform owner can manage all members" ON public.business_members;
CREATE POLICY "platform owner can manage all members" ON public.business_members FOR ALL TO authenticated
USING (public.is_platform_owner()) WITH CHECK (public.is_platform_owner());

DROP POLICY IF EXISTS "platform owner can read own row" ON public.platform_admins;
CREATE POLICY "platform owner can read own row" ON public.platform_admins FOR SELECT TO authenticated
USING (user_id = auth.uid());

-- النشاط الجديد لا يعمل حتى يوافق المالك الأساسي.
CREATE OR REPLACE FUNCTION public.create_my_business(p_name text, p_slug text, p_business_type text default 'other')
RETURNS public.businesses LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_business public.businesses;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'not_authenticated'; END IF;
  IF trim(p_name) = '' OR trim(p_slug) = '' THEN RAISE EXCEPTION 'name_and_slug_required'; END IF;
  INSERT INTO public.businesses(name, slug, business_type, owner_id, status)
  VALUES (trim(p_name), lower(trim(p_slug)), coalesce(nullif(trim(p_business_type), ''), 'other'), auth.uid(),
    CASE WHEN public.is_platform_owner() THEN 'approved'::public.business_status ELSE 'pending'::public.business_status END)
  RETURNING * INTO v_business;
  INSERT INTO public.business_members(business_id, user_id, role) VALUES (v_business.id, auth.uid(), 'owner');
  RETURN v_business;
END;
$$;
GRANT EXECUTE ON FUNCTION public.create_my_business(text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_business_status(p_business_id uuid, p_status public.business_status, p_reason text default '')
RETURNS public.businesses LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_business public.businesses;
BEGIN
  IF NOT public.is_platform_owner() THEN RAISE EXCEPTION 'platform_owner_required'; END IF;
  UPDATE public.businesses SET status = p_status, rejection_reason = coalesce(p_reason, ''), updated_at = now()
  WHERE id = p_business_id RETURNING * INTO v_business;
  IF v_business.id IS NULL THEN RAISE EXCEPTION 'business_not_found'; END IF;
  RETURN v_business;
END;
$$;
GRANT EXECUTE ON FUNCTION public.set_business_status(uuid, public.business_status, text) TO authenticated;

-- لا يرى متجر الزائر منتجات نشاط غير معتمد.
CREATE OR REPLACE FUNCTION public.get_public_products(p_business_slug text default null)
RETURNS TABLE(id bigint, name text, category text, barcode text, price numeric, cost numeric, stock integer, spec text, image_url text, video_url text, business_id uuid)
LANGUAGE sql SECURITY DEFINER SET search_path = public
AS $$
  SELECT p.id, p.name, p.category, p.barcode, p.price, p.cost, p.stock, p.spec, p.image_url, p.video_url, p.business_id
  FROM public.products p JOIN public.businesses b ON b.id = p.business_id
  WHERE b.status = 'approved' AND ((p_business_slug IS NOT NULL AND b.slug = lower(trim(p_business_slug))) OR (p_business_slug IS NULL AND b.id = (SELECT id FROM public.businesses WHERE status = 'approved' ORDER BY created_at, id LIMIT 1)))
  ORDER BY p.id;
$$;
GRANT EXECUTE ON FUNCTION public.get_public_products(text) TO anon, authenticated;

-- كل سياسات البيانات تتطلب نشاطاً معتمداً.
DROP POLICY IF EXISTS "members can read their products" ON public.products;
CREATE POLICY "approved members can read their products" ON public.products FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.business_members m JOIN public.businesses b ON b.id = m.business_id WHERE m.business_id = products.business_id AND m.user_id = auth.uid() AND b.status = 'approved'));
DROP POLICY IF EXISTS "members can manage their products" ON public.products;
CREATE POLICY "approved members can manage their products" ON public.products FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.business_members m JOIN public.businesses b ON b.id = m.business_id WHERE m.business_id = products.business_id AND m.user_id = auth.uid() AND b.status = 'approved'))
WITH CHECK (EXISTS (SELECT 1 FROM public.business_members m JOIN public.businesses b ON b.id = m.business_id WHERE m.business_id = products.business_id AND m.user_id = auth.uid() AND b.status = 'approved'));

-- مفتاح المالك الأساسي: أدخل UUID مستخدم المالك بعد إنشاء حسابه.
-- INSERT INTO public.platform_admins(user_id) VALUES ('USER_UUID_HERE') ON CONFLICT DO NOTHING;
