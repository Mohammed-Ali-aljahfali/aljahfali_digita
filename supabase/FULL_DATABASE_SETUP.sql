-- ============================================================================

-- Al-Jahfali Digital Solutions — Cloud-Safe One-Click Supabase Database Setup

-- Cleanly upgrades legacy policies, installs strict RLS, AI assistant, Wallets Hub & seeds store.

-- ============================================================================

-- Al-Jahfali Digital: additive, transactional store upgrade.
-- Apply to an isolated Supabase project first. Back up schema AND data before production.
-- Existing products/prices/orders are retained. No catalogue, customers or payment accounts are seeded.
BEGIN;

CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email text, full_name text, phone text, avatar_url text,
  role text DEFAULT 'customer' CHECK (role IN ('customer','admin','moderator')),
  created_at timestamptz DEFAULT now(), updated_at timestamptz DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.products (
  id text PRIMARY KEY, raw_name text, title text NOT NULL, service_key text, service_name text,
  category text, brand_color text, brand_gradient text, brand_label text, icon text,
  is_guaranteed boolean DEFAULT true, warranty_text text, warranty_policy text, duration text,
  stock integer DEFAULT 0, sold integer DEFAULT 0, in_stock boolean DEFAULT true,
  prices jsonb NOT NULL, card_desc text, modal_data jsonb, is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(), updated_at timestamptz DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.store_settings (
  key text PRIMARY KEY, value jsonb NOT NULL, updated_at timestamptz DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.orders (
  id text PRIMARY KEY, user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  customer_name text NOT NULL, customer_phone text NOT NULL, customer_email text,
  items jsonb NOT NULL, total_usd numeric, total_sar numeric, total_yer_sanaa numeric,
  total_yer_aden numeric, payment_method text NOT NULL,
  status text DEFAULT 'pending' CHECK (status IN ('pending','processing','completed','cancelled')),
  delivery_details text, created_at timestamptz DEFAULT now(), updated_at timestamptz DEFAULT now()
);

-- Fail closed if the deployed schema has policies not inspected in this upgrade.
-- An operator must inspect such policies instead of silently retaining an OR-based bypass.
DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT tablename, policyname FROM pg_policies
    WHERE schemaname='public' AND tablename IN ('profiles','products','store_settings','orders')
  LOOP
    RAISE NOTICE 'Dropping legacy policy %.% before installing strict store_* RLS', p.tablename, p.policyname;
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END $$;

ALTER TABLE public.products ADD COLUMN IF NOT EXISTS pricing_mode text NOT NULL DEFAULT 'manual';
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS previous_prices jsonb NOT NULL DEFAULT '{}';
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS duration_days integer;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS activation_type text;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS allow_quantity boolean NOT NULL DEFAULT false;
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS max_quantity integer NOT NULL DEFAULT 1;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS order_status text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_status text NOT NULL DEFAULT 'unverified';
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS delivery_status text NOT NULL DEFAULT 'pending';
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS currency text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS subtotal numeric;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS discount numeric;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS total numeric;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS exchange_rate numeric;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS exchange_rates_snapshot jsonb;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS rate_updated_at timestamptz;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_method_id text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_method_snapshot jsonb;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS coupon_code text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS idempotency_key text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS request_fingerprint text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS inventory_released boolean NOT NULL DEFAULT false;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS expires_at timestamptz;

CREATE TABLE IF NOT EXISTS public.categories (
  id text PRIMARY KEY, name text NOT NULL, description text,
  sort_order integer NOT NULL DEFAULT 0, is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.product_plans (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  product_id text NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  name text NOT NULL, duration text, duration_days integer CHECK (duration_days > 0),
  activation_type text, delivery_method text NOT NULL DEFAULT 'whatsapp', requirements text,
  warranty text, features jsonb NOT NULL DEFAULT '[]', devices jsonb NOT NULL DEFAULT '[]',
  activation_steps jsonb NOT NULL DEFAULT '[]', prices jsonb NOT NULL DEFAULT '{}',
  pricing_mode text NOT NULL DEFAULT 'manual' CHECK (pricing_mode IN ('manual','auto')),
  previous_prices jsonb NOT NULL DEFAULT '{}', stock integer CHECK (stock >= 0),
  in_stock boolean NOT NULL DEFAULT true, allow_quantity boolean NOT NULL DEFAULT false,
  max_quantity integer NOT NULL DEFAULT 1 CHECK (max_quantity BETWEEN 1 AND 100),
  is_active boolean NOT NULL DEFAULT true, sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.payment_methods (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text, name text NOT NULL, logo text,
  type text NOT NULL DEFAULT 'bank_transfer', recipient_name text NOT NULL,
  account_number text NOT NULL, currencies text[] NOT NULL,
  instructions text, is_active boolean NOT NULL DEFAULT true, sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (cardinality(currencies)>0 AND currencies <@ ARRAY['usd','sar','yer_sanaa','yer_aden'])
);
CREATE TABLE IF NOT EXISTS public.coupons (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text,
  code text UNIQUE NOT NULL CHECK (code=upper(trim(code)) AND length(code) BETWEEN 2 AND 40),
  discount_type text NOT NULL CHECK (discount_type IN ('percent','fixed')),
  discount_value numeric NOT NULL CHECK (discount_value>0),
  currency text CHECK (currency IN ('usd','sar','yer_sanaa','yer_aden')),
  min_total numeric NOT NULL DEFAULT 0 CHECK (min_total>=0),
  max_discount numeric CHECK (max_discount>0), starts_at timestamptz, ends_at timestamptz,
  max_uses integer CHECK (max_uses>0), uses_count integer NOT NULL DEFAULT 0 CHECK (uses_count>=0),
  is_active boolean NOT NULL DEFAULT true, created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (discount_type <> 'percent' OR discount_value<=100),
  CHECK (discount_type <> 'fixed' OR currency IS NOT NULL),
  CHECK (ends_at IS NULL OR starts_at IS NULL OR ends_at>starts_at)
);
CREATE TABLE IF NOT EXISTS public.order_items (
  order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  item_no integer NOT NULL, product_id text NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  plan_id text REFERENCES public.product_plans(id) ON DELETE RESTRICT,
  quantity integer NOT NULL CHECK (quantity>0), snapshot jsonb NOT NULL,
  PRIMARY KEY(order_id,item_no)
);
CREATE TABLE IF NOT EXISTS public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  payment_method_id text, currency text NOT NULL, amount numeric NOT NULL CHECK (amount>=0),
  reference text, receipt_path text, status text NOT NULL DEFAULT 'submitted'
    CHECK (status IN ('submitted','verified','rejected','refunded')),
  admin_note text, reviewed_by uuid REFERENCES auth.users(id), reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(), CHECK (nullif(trim(reference),'') IS NOT NULL OR receipt_path IS NOT NULL)
);
CREATE TABLE IF NOT EXISTS public.receipt_uploads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT, path text UNIQUE NOT NULL,
  mime_type text NOT NULL CHECK(mime_type IN ('image/jpeg','image/png','image/webp')),
  size_bytes integer NOT NULL CHECK(size_bytes BETWEEN 1 AND 5242880),
  status text NOT NULL DEFAULT 'reserved' CHECK(status IN ('reserved','uploaded','failed')),
  created_at timestamptz NOT NULL DEFAULT now(), uploaded_at timestamptz
);
CREATE TABLE IF NOT EXISTS public.order_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  from_status text, to_status text NOT NULL, actor_id uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT,
  product_id text NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  plan_id text REFERENCES public.product_plans(id) ON DELETE RESTRICT,
  item_no integer NOT NULL, seat_no integer NOT NULL DEFAULT 1,
  product_title text NOT NULL, plan_name text, starts_at timestamptz NOT NULL, expires_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','expired','cancelled')),
  activation_type text, warranty text, delivery_notes text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(order_id,item_no,seat_no), CHECK(expires_at>starts_at)
);
CREATE TABLE IF NOT EXISTS public.renewals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), subscription_id uuid NOT NULL REFERENCES public.subscriptions(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  status text NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','processing','completed','cancelled')),
  order_id text REFERENCES public.orders(id), note text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL, body text NOT NULL, link text, is_read boolean NOT NULL DEFAULT false,
  dedupe_key text UNIQUE, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  subject text NOT NULL CHECK(length(subject) BETWEEN 3 AND 160),
  message text NOT NULL CHECK(length(message) BETWEEN 5 AND 5000),
  order_id text REFERENCES public.orders(id), status text NOT NULL DEFAULT 'open'
    CHECK(status IN ('open','in_progress','resolved','closed')), admin_reply text,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.product_costs (
  id text PRIMARY KEY DEFAULT gen_random_uuid()::text, product_id text NOT NULL REFERENCES public.products(id) ON DELETE RESTRICT,
  plan_id text REFERENCES public.product_plans(id) ON DELETE RESTRICT,
  cost numeric NOT NULL CHECK(cost>=0), currency text NOT NULL CHECK(currency IN ('usd','sar','yer_sanaa','yer_aden')),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS product_costs_item_unique ON public.product_costs(product_id,coalesce(plan_id,''));
CREATE TABLE IF NOT EXISTS public.order_cost_snapshots (
  order_id text NOT NULL REFERENCES public.orders(id) ON DELETE RESTRICT, item_no integer NOT NULL,
  unit_cost numeric, currency text NOT NULL, source_cost numeric, source_currency text,
  PRIMARY KEY(order_id,item_no)
);
CREATE TABLE IF NOT EXISTS public.store_policies (
  id text PRIMARY KEY, title text NOT NULL, body text NOT NULL,
  published boolean NOT NULL DEFAULT false, updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), actor_id uuid, action text NOT NULL,
  entity_type text NOT NULL, entity_id text, detail jsonb NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.notification_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid REFERENCES auth.users(id),
  event_type text NOT NULL, payload jsonb NOT NULL, consent_required boolean NOT NULL DEFAULT true,
  status text NOT NULL DEFAULT 'queued' CHECK(status IN ('queued','sent','failed','cancelled')),
  dedupe_key text UNIQUE, created_at timestamptz NOT NULL DEFAULT now(), sent_at timestamptz
);
CREATE TABLE IF NOT EXISTS public.store_schema_migrations (
  version text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS store_products_active_category ON public.products(is_active,category);
CREATE INDEX IF NOT EXISTS store_plans_product ON public.product_plans(product_id,is_active);
CREATE INDEX IF NOT EXISTS store_orders_user_created ON public.orders(user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS store_orders_state_created ON public.orders(order_status,created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS store_order_idempotency ON public.orders(user_id,idempotency_key) WHERE idempotency_key IS NOT NULL;
CREATE INDEX IF NOT EXISTS store_items_product ON public.order_items(product_id,order_id);
CREATE INDEX IF NOT EXISTS store_payments_order ON public.payments(order_id,created_at DESC);
CREATE INDEX IF NOT EXISTS store_receipt_uploads_user ON public.receipt_uploads(user_id,created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS store_payment_receipt_unique ON public.payments(receipt_path) WHERE receipt_path IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS store_payment_pending_unique ON public.payments(order_id) WHERE status='submitted';
CREATE INDEX IF NOT EXISTS store_history_order ON public.order_history(order_id,created_at);
CREATE INDEX IF NOT EXISTS store_subscriptions_user_expiry ON public.subscriptions(user_id,expires_at);
CREATE INDEX IF NOT EXISTS store_renewals_user ON public.renewals(user_id,created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS store_renewal_open_unique ON public.renewals(subscription_id) WHERE status IN ('requested','processing');
CREATE INDEX IF NOT EXISTS store_notifications_user ON public.notifications(user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS store_tickets_user ON public.support_tickets(user_id,created_at DESC);
CREATE INDEX IF NOT EXISTS store_audit_created ON public.audit_logs(created_at DESC);

CREATE OR REPLACE FUNCTION public.is_admin() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT EXISTS(SELECT 1 FROM public.profiles WHERE id=(SELECT auth.uid()) AND role='admin');
$$;
CREATE OR REPLACE FUNCTION public.store_require_admin() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF NOT public.is_admin() THEN RAISE EXCEPTION 'ADMIN_REQUIRED' USING ERRCODE='42501'; END IF;
END $$;
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  INSERT INTO public.profiles(id,email,full_name,phone,avatar_url,role)
  VALUES(NEW.id,NEW.email,coalesce(NEW.raw_user_meta_data->>'full_name',NEW.raw_user_meta_data->>'name',split_part(NEW.email,'@',1)),
    NEW.raw_user_meta_data->>'phone',NEW.raw_user_meta_data->>'avatar_url','customer')
  ON CONFLICT(id) DO UPDATE SET email=EXCLUDED.email,updated_at=now();
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created AFTER INSERT OR UPDATE ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

CREATE OR REPLACE FUNCTION public.store_touch_and_audit() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id text;
BEGIN
  IF TG_OP='UPDATE' THEN NEW.updated_at=now(); END IF;
  v_id=coalesce(to_jsonb(NEW)->>'id',to_jsonb(NEW)->>'key',to_jsonb(OLD)->>'id',to_jsonb(OLD)->>'key');
  INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,detail)
  VALUES(auth.uid(),lower(TG_OP),TG_TABLE_NAME,v_id,jsonb_build_object('before',CASE WHEN TG_OP<>'INSERT' THEN to_jsonb(OLD) END,
    'after',CASE WHEN TG_OP<>'DELETE' THEN to_jsonb(NEW) END));
  IF TG_OP='DELETE' THEN RETURN OLD; ELSE RETURN NEW; END IF;
END $$;

-- Revoke broad default grants. RLS plus column privileges prevent self-promotion.
DO $$
DECLARE t text; p record; columns text;
BEGIN
  FOREACH t IN ARRAY ARRAY['profiles','products','store_settings','orders','categories','product_plans','payment_methods','coupons',
    'order_items','payments','receipt_uploads','order_history','subscriptions','renewals','notifications','support_tickets','product_costs',
    'order_cost_snapshots','store_policies','audit_logs','notification_outbox','store_schema_migrations']
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon,authenticated,PUBLIC',t);
    SELECT string_agg(quote_ident(column_name),',') INTO columns FROM information_schema.columns WHERE table_schema='public' AND table_name=t;
    EXECUTE format('REVOKE ALL (%s) ON public.%I FROM anon,authenticated,PUBLIC',columns,t);
    FOR p IN SELECT policyname FROM pg_policies WHERE schemaname='public' AND tablename=t LOOP
      EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, t);
    END LOOP;
  END LOOP;
END $$;

GRANT SELECT ON public.profiles TO authenticated;
GRANT UPDATE(full_name,phone,avatar_url) ON public.profiles TO authenticated;
CREATE POLICY store_profile_read ON public.profiles FOR SELECT TO authenticated USING(id=(SELECT auth.uid()) OR public.is_admin());
CREATE POLICY store_profile_update ON public.profiles FOR UPDATE TO authenticated USING(id=(SELECT auth.uid())) WITH CHECK(id=(SELECT auth.uid()));

GRANT SELECT ON public.products,public.categories,public.product_plans,public.payment_methods,public.store_settings,public.store_policies TO anon,authenticated;
GRANT INSERT,UPDATE ON public.products,public.categories,public.product_plans,public.payment_methods,public.store_settings,public.store_policies TO authenticated;
CREATE POLICY store_product_read ON public.products FOR SELECT TO anon,authenticated USING(is_active OR public.is_admin());
CREATE POLICY store_category_read ON public.categories FOR SELECT TO anon,authenticated USING(is_active OR public.is_admin());
CREATE POLICY store_plan_read ON public.product_plans FOR SELECT TO anon,authenticated USING(public.is_admin() OR (is_active AND EXISTS(SELECT 1 FROM public.products p WHERE p.id=product_id AND p.is_active)));
CREATE POLICY store_method_read ON public.payment_methods FOR SELECT TO anon,authenticated USING(is_active OR public.is_admin());
CREATE POLICY store_settings_read ON public.store_settings FOR SELECT TO anon,authenticated USING(key IN ('exchange_rates','store_profile','auth_options') OR public.is_admin());
CREATE POLICY store_policy_read ON public.store_policies FOR SELECT TO anon,authenticated USING(published OR public.is_admin());
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['products','categories','product_plans','payment_methods','store_settings','store_policies'] LOOP
    EXECUTE format('CREATE POLICY store_admin_insert ON public.%I FOR INSERT TO authenticated WITH CHECK(public.is_admin())',t);
    EXECUTE format('CREATE POLICY store_admin_update ON public.%I FOR UPDATE TO authenticated USING(public.is_admin()) WITH CHECK(public.is_admin())',t);
  END LOOP;
END $$;

GRANT SELECT ON public.coupons,public.product_costs,public.audit_logs,public.notification_outbox,public.order_cost_snapshots TO authenticated;
GRANT INSERT(id,code,discount_type,discount_value,currency,min_total,max_discount,starts_at,ends_at,max_uses,is_active),
  UPDATE(code,discount_type,discount_value,currency,min_total,max_discount,starts_at,ends_at,max_uses,is_active) ON public.coupons TO authenticated;
GRANT INSERT,UPDATE ON public.product_costs TO authenticated;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['coupons','product_costs','audit_logs','notification_outbox','order_cost_snapshots'] LOOP
    EXECUTE format('CREATE POLICY store_admin_read ON public.%I FOR SELECT TO authenticated USING(public.is_admin())',t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['coupons','product_costs'] LOOP
    EXECUTE format('CREATE POLICY store_admin_insert ON public.%I FOR INSERT TO authenticated WITH CHECK(public.is_admin())',t);
    EXECUTE format('CREATE POLICY store_admin_update ON public.%I FOR UPDATE TO authenticated USING(public.is_admin()) WITH CHECK(public.is_admin())',t);
  END LOOP;
END $$;

GRANT SELECT ON public.orders,public.order_items,public.payments,public.order_history,public.subscriptions,public.renewals,public.notifications,public.support_tickets TO authenticated;
GRANT SELECT ON public.receipt_uploads TO authenticated;
GRANT ALL ON public.receipt_uploads TO service_role;
CREATE POLICY store_order_read ON public.orders FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()) OR public.is_admin());
CREATE POLICY store_item_read ON public.order_items FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND (o.user_id=(SELECT auth.uid()) OR public.is_admin())));
CREATE POLICY store_history_read ON public.order_history FOR SELECT TO authenticated USING(EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND (o.user_id=(SELECT auth.uid()) OR public.is_admin())));
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['payments','receipt_uploads','subscriptions','renewals','notifications','support_tickets'] LOOP
    EXECUTE format('CREATE POLICY store_owner_read ON public.%I FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()) OR public.is_admin())',t);
  END LOOP;
END $$;
GRANT UPDATE(is_read) ON public.notifications TO authenticated;
CREATE POLICY store_notification_update ON public.notifications FOR UPDATE TO authenticated USING(user_id=(SELECT auth.uid())) WITH CHECK(user_id=(SELECT auth.uid()));
GRANT INSERT(user_id,subject,message,order_id) ON public.support_tickets TO authenticated;
GRANT UPDATE(status,admin_reply) ON public.support_tickets TO authenticated;
CREATE POLICY store_ticket_insert ON public.support_tickets FOR INSERT TO authenticated WITH CHECK(
  user_id=(SELECT auth.uid()) AND status='open' AND admin_reply IS NULL AND
  (order_id IS NULL OR EXISTS(SELECT 1 FROM public.orders o WHERE o.id=order_id AND o.user_id=(SELECT auth.uid())))
);
CREATE POLICY store_ticket_admin_update ON public.support_tickets FOR UPDATE TO authenticated USING(public.is_admin()) WITH CHECK(public.is_admin());
GRANT UPDATE(status,order_id,note) ON public.renewals TO authenticated;
CREATE POLICY store_renewal_admin_update ON public.renewals FOR UPDATE TO authenticated USING(public.is_admin()) WITH CHECK(public.is_admin());
GRANT UPDATE(status,expires_at,warranty,delivery_notes) ON public.subscriptions TO authenticated;
CREATE POLICY store_subscription_admin_update ON public.subscriptions FOR UPDATE TO authenticated USING(public.is_admin()) WITH CHECK(public.is_admin());

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['products','categories','product_plans','payment_methods','store_settings','store_policies','coupons','product_costs','subscriptions','renewals','support_tickets','profiles'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS store_audit_change ON public.%I',t);
    EXECUTE format('CREATE TRIGGER store_audit_change BEFORE INSERT OR UPDATE OR DELETE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.store_touch_and_audit()',t);
  END LOOP;
END $$;

-- No live exchange-rate API is invented. Existing settings are interpreted without rewriting them.
CREATE OR REPLACE FUNCTION public.store_exchange_rates() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE s public.store_settings; r jsonb; k text; n numeric; precision_value integer;
BEGIN
  SELECT * INTO s FROM public.store_settings WHERE key='exchange_rates';
  IF NOT FOUND THEN RETURN jsonb_build_object('rates',jsonb_build_object('usd',1),'rounding',jsonb_build_object('usd',2,'sar',2,'yer_sanaa',0,'yer_aden',0),'updated_at',NULL); END IF;
  IF jsonb_typeof(s.value->'rates')='object' THEN r=s.value->'rates';
  ELSE
    r=jsonb_build_object('usd',1);
    IF (s.value->>'sanaa') ~ '^[0-9]+([.][0-9]+)?$' THEN r=r||jsonb_build_object('yer_sanaa',(s.value->>'sanaa')::numeric); END IF;
    IF (s.value->>'aden') ~ '^[0-9]+([.][0-9]+)?$' THEN r=r||jsonb_build_object('yer_aden',(s.value->>'aden')::numeric); END IF;
    IF (s.value->>'sar') ~ '^[0-9]+([.][0-9]+)?$' AND (s.value->>'sar')::numeric>0 AND r ? 'yer_sanaa' THEN
      r=r||jsonb_build_object('sar',(r->>'yer_sanaa')::numeric/(s.value->>'sar')::numeric);
    END IF;
  END IF;
  r=r||jsonb_build_object('usd',1);
  FOREACH k IN ARRAY ARRAY['usd','sar','yer_sanaa','yer_aden'] LOOP
    IF r ? k THEN
      IF coalesce(r->>k,'') !~ '^[0-9]+([.][0-9]+)?$' THEN RAISE EXCEPTION 'INVALID_EXCHANGE_RATES'; END IF;
      n=(r->>k)::numeric; IF n<=0 OR n>1000000 THEN RAISE EXCEPTION 'INVALID_EXCHANGE_RATES'; END IF;
    END IF;
    IF s.value->'rounding' ? k THEN
      IF coalesce(s.value->'rounding'->>k,'') !~ '^[0-4]$' THEN RAISE EXCEPTION 'INVALID_ROUNDING'; END IF;
    END IF;
  END LOOP;
  RETURN jsonb_build_object('rates',r,'rounding',jsonb_build_object('usd',2,'sar',2,'yer_sanaa',0,'yer_aden',0)||coalesce(s.value->'rounding','{}'),'updated_at',s.updated_at);
END $$;

CREATE OR REPLACE FUNCTION public.store_price(p_prices jsonb,p_mode text,p_currency text,p_rates jsonb) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE amount numeric; places integer;
BEGIN
  places=coalesce((p_rates->'rounding'->>p_currency)::integer,CASE WHEN p_currency LIKE 'yer_%' THEN 0 ELSE 2 END);
  IF p_mode='auto' THEN
    IF coalesce(p_prices->>'usd','') !~ '^[0-9]+([.][0-9]+)?$' OR NOT(p_rates->'rates' ? p_currency) THEN RAISE EXCEPTION 'PRICE_UNAVAILABLE'; END IF;
    amount=(p_prices->>'usd')::numeric*(p_rates->'rates'->>p_currency)::numeric;
  ELSE
    IF coalesce(p_prices->>p_currency,'') !~ '^[0-9]+([.][0-9]+)?$' THEN RAISE EXCEPTION 'PRICE_UNAVAILABLE'; END IF;
    amount=(p_prices->>p_currency)::numeric;
  END IF;
  IF amount<0 OR amount>1000000000 THEN RAISE EXCEPTION 'PRICE_UNAVAILABLE'; END IF;
  RETURN round(amount,places);
END $$;

CREATE OR REPLACE FUNCTION public.store_quote(p_items jsonb,p_currency text,p_coupon text,p_lock boolean) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE x jsonb; p public.products; plan public.product_plans; c public.coupons; rates jsonb;
  result_items jsonb='[]'; prices jsonb; price numeric; quantity integer; max_qty integer;
  subtotal numeric=0; discount numeric=0; places integer; plan_id text; item_key text; seen text[]='{}';
  plan_name text; duration text; duration_days integer; activation text; warranty text; mode text;
  available boolean; inventory integer; allow_qty boolean;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
  IF p_currency IS NULL OR p_currency NOT IN ('usd','sar','yer_sanaa','yer_aden') THEN RAISE EXCEPTION 'INVALID_CURRENCY'; END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array' OR jsonb_array_length(p_items) NOT BETWEEN 1 AND 50 THEN RAISE EXCEPTION 'INVALID_CART'; END IF;
  rates=public.store_exchange_rates();
  places=coalesce((rates->'rounding'->>p_currency)::integer,2);
  FOR x IN SELECT value FROM jsonb_array_elements(p_items) ORDER BY value->>'product_id',value->>'plan_id' LOOP
    IF coalesce(x->>'quantity','') !~ '^[1-9][0-9]{0,2}$' OR length(coalesce(x->>'product_id','')) NOT BETWEEN 1 AND 160 THEN RAISE EXCEPTION 'INVALID_CART_ITEM'; END IF;
    quantity=(x->>'quantity')::integer; plan_id=nullif(x->>'plan_id','');
    item_key=(x->>'product_id')||'/'||coalesce(plan_id,'');
    IF item_key=ANY(seen) THEN RAISE EXCEPTION 'DUPLICATE_CART_ITEM'; END IF; seen=array_append(seen,item_key);
    IF p_lock THEN SELECT * INTO p FROM public.products WHERE id=x->>'product_id' FOR UPDATE;
    ELSE SELECT * INTO p FROM public.products WHERE id=x->>'product_id'; END IF;
    IF NOT FOUND OR p.is_active IS NOT TRUE OR p.in_stock IS NOT TRUE THEN RAISE EXCEPTION 'PRODUCT_UNAVAILABLE'; END IF;
    IF plan_id IS NOT NULL THEN
      IF p_lock THEN SELECT * INTO plan FROM public.product_plans WHERE id=plan_id AND product_id=p.id FOR UPDATE;
      ELSE SELECT * INTO plan FROM public.product_plans WHERE id=plan_id AND product_id=p.id; END IF;
      IF NOT FOUND OR NOT plan.is_active OR NOT plan.in_stock THEN RAISE EXCEPTION 'PLAN_UNAVAILABLE'; END IF;
      prices=plan.prices; mode=plan.pricing_mode; inventory=plan.stock; allow_qty=plan.allow_quantity; max_qty=plan.max_quantity;
      plan_name=plan.name; duration=plan.duration; duration_days=plan.duration_days; activation=plan.activation_type; warranty=plan.warranty;
    ELSE
      IF EXISTS(SELECT 1 FROM public.product_plans pp WHERE pp.product_id=p.id) THEN RAISE EXCEPTION 'PLAN_REQUIRED'; END IF;
      prices=p.prices; mode=p.pricing_mode; inventory=p.stock; allow_qty=p.allow_quantity; max_qty=p.max_quantity;
      plan_name=coalesce(p.brand_label,p.title); duration=p.duration; duration_days=p.duration_days;
      activation=coalesce(p.activation_type,p.modal_data->>'account_type'); warranty=coalesce(p.warranty_policy,p.warranty_text);
    END IF;
    IF quantity>100 OR quantity>max_qty OR (NOT allow_qty AND quantity<>1) THEN RAISE EXCEPTION 'QUANTITY_NOT_ALLOWED'; END IF;
    IF inventory IS NOT NULL AND inventory<quantity THEN RAISE EXCEPTION 'OUT_OF_STOCK'; END IF;
    price=public.store_price(prices,mode,p_currency,rates); subtotal=subtotal+price*quantity;
    result_items=result_items||jsonb_build_array(jsonb_build_object('product_id',p.id,'plan_id',plan_id,'quantity',quantity,
      'title',p.title,'plan_name',plan_name,'unit_price',price,'line_total',price*quantity,'prices',prices,
      'duration',duration,'duration_days',duration_days,'activation_type',activation,'warranty',warranty));
  END LOOP;
  p_coupon=upper(nullif(trim(p_coupon),''));
  IF p_coupon IS NOT NULL THEN
    IF p_lock THEN SELECT * INTO c FROM public.coupons WHERE code=p_coupon FOR UPDATE;
    ELSE SELECT * INTO c FROM public.coupons WHERE code=p_coupon; END IF;
    IF NOT FOUND OR NOT c.is_active OR (c.starts_at IS NOT NULL AND c.starts_at>now()) OR (c.ends_at IS NOT NULL AND c.ends_at<=now())
      OR (c.max_uses IS NOT NULL AND c.uses_count>=c.max_uses) OR (c.currency IS NOT NULL AND c.currency<>p_currency) OR subtotal<c.min_total THEN
      RAISE EXCEPTION 'COUPON_UNAVAILABLE';
    END IF;
    discount=CASE WHEN c.discount_type='percent' THEN subtotal*c.discount_value/100 ELSE c.discount_value END;
    IF c.max_discount IS NOT NULL THEN discount=least(discount,c.max_discount); END IF;
    discount=least(subtotal,round(discount,places));
  END IF;
  RETURN jsonb_build_object('items',result_items,'subtotal',subtotal,'discount',discount,'total',subtotal-discount,
    'currency',p_currency,'exchange_rate',rates->'rates'->p_currency,'exchange_rates_snapshot',rates,
    'rate_updated_at',rates->'updated_at','coupon_code',p_coupon);
END $$;

CREATE OR REPLACE FUNCTION public.quote_order(p_items jsonb,p_currency text,p_coupon text DEFAULT NULL) RETURNS jsonb
LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$ SELECT public.store_quote(p_items,p_currency,p_coupon,false); $$;

CREATE OR REPLACE FUNCTION public.store_order_event(p_order public.orders,p_from text,p_to text,p_note text DEFAULT '') RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  INSERT INTO public.order_history(order_id,from_status,to_status,actor_id) VALUES(p_order.id,p_from,p_to,auth.uid());
  INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,detail)
    VALUES(auth.uid(),'order_status','orders',p_order.id,jsonb_build_object('from',p_from,'to',p_to,'note',left(p_note,5000)));
  IF p_order.user_id IS NOT NULL THEN
    INSERT INTO public.notifications(user_id,title,body,link) VALUES(p_order.user_id,'تحديث حالة الطلب',
      'تم تحديث حالة طلبك '||p_order.id||'. يمكنك الاطلاع على التفاصيل من حسابك.','account.html#orders');
    INSERT INTO public.notification_outbox(user_id,event_type,payload) VALUES(p_order.user_id,'order.'||p_to,jsonb_build_object('order_id',p_order.id,'status',p_to));
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.create_order(p_request jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE uid uuid=auth.uid(); key text; fingerprint text; existing public.orders; o public.orders; q jsonb;
  pm public.payment_methods; x jsonb; item_no integer=0; costs public.product_costs; unit_cost numeric;
  phone text; name text; expected numeric; currency text; settings jsonb;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
  SELECT ss.value INTO settings FROM public.store_settings ss WHERE ss.key='checkout_control';
  IF settings->>'enabled'='false' THEN RAISE EXCEPTION 'CHECKOUT_DISABLED'; END IF;
  IF jsonb_typeof(p_request) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'INVALID_REQUEST'; END IF;
  key=p_request->>'idempotency_key';
  IF coalesce(key,'') !~ '^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$' THEN RAISE EXCEPTION 'INVALID_IDEMPOTENCY_KEY'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(uid::text,0));
  fingerprint=md5(p_request::text);
  SELECT * INTO existing FROM public.orders WHERE user_id=uid AND idempotency_key=key;
  IF FOUND THEN
    IF existing.request_fingerprint IS DISTINCT FROM fingerprint THEN RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT'; END IF;
    RETURN to_jsonb(existing);
  END IF;
  IF (SELECT count(*) FROM public.orders WHERE user_id=uid AND created_at>now()-interval '1 hour')>=10 THEN RAISE EXCEPTION 'ORDER_RATE_LIMIT'; END IF;
  IF (SELECT count(*) FROM public.orders WHERE user_id=uid AND order_status IN ('awaiting_payment','payment_review'))>=5 THEN RAISE EXCEPTION 'TOO_MANY_PENDING_ORDERS'; END IF;
  name=trim(p_request->>'customer_name'); phone=trim(p_request->>'customer_phone'); currency=p_request->>'currency';
  IF name IS NULL OR length(name) NOT BETWEEN 2 AND 160 OR phone IS NULL OR phone !~ '^\+?[0-9 ()-]{7,25}$' THEN RAISE EXCEPTION 'INVALID_CUSTOMER'; END IF;
  IF coalesce(p_request->>'expected_total','') !~ '^[0-9]+([.][0-9]+)?$' THEN RAISE EXCEPTION 'EXPECTED_TOTAL_REQUIRED'; END IF;
  expected=(p_request->>'expected_total')::numeric;
  SELECT * INTO pm FROM public.payment_methods WHERE id=p_request->>'payment_method_id' AND is_active FOR SHARE;
  IF NOT FOUND OR NOT(currency=ANY(pm.currencies)) THEN RAISE EXCEPTION 'PAYMENT_METHOD_UNAVAILABLE'; END IF;
  q=public.store_quote(p_request->'items',currency,p_request->>'coupon_code',true);
  IF (q->>'total')::numeric<>expected THEN RAISE EXCEPTION 'PRICE_CHANGED'; END IF;
  INSERT INTO public.orders(id,user_id,customer_name,customer_phone,customer_email,items,total_usd,total_sar,total_yer_sanaa,total_yer_aden,
    payment_method,status,order_status,payment_status,delivery_status,currency,subtotal,discount,total,exchange_rate,exchange_rates_snapshot,
    rate_updated_at,payment_method_id,payment_method_snapshot,coupon_code,idempotency_key,request_fingerprint,expires_at)
  VALUES('ORD-'||upper(replace(gen_random_uuid()::text,'-','')),uid,name,phone,(SELECT email FROM auth.users WHERE id=uid),q->'items',
    CASE WHEN currency='usd' THEN expected END,CASE WHEN currency='sar' THEN expected END,
    CASE WHEN currency='yer_sanaa' THEN expected END,CASE WHEN currency='yer_aden' THEN expected END,
    pm.name,'pending','awaiting_payment','awaiting','pending',currency,(q->>'subtotal')::numeric,(q->>'discount')::numeric,expected,
    (q->>'exchange_rate')::numeric,q->'exchange_rates_snapshot',(q->>'rate_updated_at')::timestamptz,pm.id,to_jsonb(pm),q->>'coupon_code',key,fingerprint,now()+interval '24 hours')
  RETURNING * INTO o;
  FOR x IN SELECT value FROM jsonb_array_elements(q->'items') LOOP
    item_no=item_no+1;
    INSERT INTO public.order_items(order_id,item_no,product_id,plan_id,quantity,snapshot)
      VALUES(o.id,item_no,x->>'product_id',x->>'plan_id',(x->>'quantity')::integer,x);
    IF x->>'plan_id' IS NOT NULL THEN
      UPDATE public.product_plans SET stock=stock-(x->>'quantity')::integer WHERE id=x->>'plan_id' AND stock IS NOT NULL;
    ELSE UPDATE public.products SET stock=stock-(x->>'quantity')::integer WHERE id=x->>'product_id' AND stock IS NOT NULL; END IF;
    SELECT * INTO costs FROM public.product_costs WHERE product_id=x->>'product_id' AND plan_id IS NOT DISTINCT FROM x->>'plan_id';
    unit_cost=NULL;
    IF FOUND THEN
      IF costs.currency=currency THEN unit_cost=costs.cost;
      ELSIF q->'exchange_rates_snapshot'->'rates' ? costs.currency AND q->'exchange_rates_snapshot'->'rates' ? currency THEN
        unit_cost=costs.cost*(q->'exchange_rates_snapshot'->'rates'->>currency)::numeric/(q->'exchange_rates_snapshot'->'rates'->>costs.currency)::numeric;
      END IF;
    END IF;
    INSERT INTO public.order_cost_snapshots(order_id,item_no,unit_cost,currency,source_cost,source_currency)
      VALUES(o.id,item_no,unit_cost,currency,costs.cost,costs.currency);
  END LOOP;
  IF o.coupon_code IS NOT NULL THEN UPDATE public.coupons SET uses_count=uses_count+1 WHERE code=o.coupon_code; END IF;
  PERFORM public.store_order_event(o,NULL,'awaiting_payment');
  RETURN to_jsonb(o);
END $$;

-- Private receipts: paths are <authenticated-user-id>/<order-id>/<random-name>.<image-extension>.
-- Supabase Storage performs content type/size checks; SQL rechecks persisted metadata at submission.
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
VALUES('payment-receipts','payment-receipts',false,5242880,ARRAY['image/jpeg','image/png','image/webp'])
ON CONFLICT(id) DO UPDATE SET public=false,file_size_limit=5242880,allowed_mime_types=ARRAY['image/jpeg','image/png','image/webp'];
CREATE OR REPLACE FUNCTION public.store_receipt_access(p_name text,p_upload boolean DEFAULT false) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT auth.uid() IS NOT NULL AND (NOT p_upload AND public.is_admin() OR
    (split_part(p_name,'/',1)=auth.uid()::text AND array_length(string_to_array(p_name,'/'),1)=3
      AND p_name ~ '[.](jpg|jpeg|png|webp)$'
      AND EXISTS(SELECT 1 FROM public.orders o WHERE o.id=split_part(p_name,'/',2) AND o.user_id=auth.uid()
        AND (NOT p_upload OR o.order_status='awaiting_payment'))));
$$;
DO $storage_pol$
BEGIN
  DROP POLICY IF EXISTS store_receipt_read ON storage.objects;
  DROP POLICY IF EXISTS store_receipt_insert ON storage.objects;
  DROP POLICY IF EXISTS store_receipt_read_boundary ON storage.objects;
  DROP POLICY IF EXISTS store_receipt_insert_boundary ON storage.objects;
  DROP POLICY IF EXISTS store_receipt_update_boundary ON storage.objects;
  DROP POLICY IF EXISTS store_receipt_delete_boundary ON storage.objects;
  CREATE POLICY store_receipt_read_boundary ON storage.objects AS RESTRICTIVE FOR SELECT TO public USING(
    bucket_id<>'payment-receipts' OR public.store_receipt_access(name,false)
  );
  CREATE POLICY store_receipt_insert_boundary ON storage.objects AS RESTRICTIVE FOR INSERT TO public WITH CHECK(
    bucket_id<>'payment-receipts'
  );
  CREATE POLICY store_receipt_update_boundary ON storage.objects AS RESTRICTIVE FOR UPDATE TO public USING(bucket_id<>'payment-receipts') WITH CHECK(bucket_id<>'payment-receipts');
  CREATE POLICY store_receipt_delete_boundary ON storage.objects AS RESTRICTIVE FOR DELETE TO public USING(bucket_id<>'payment-receipts');
  CREATE POLICY store_receipt_read ON storage.objects FOR SELECT TO authenticated USING(
    bucket_id='payment-receipts' AND public.store_receipt_access(name,false)
  );
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'Skipped storage.objects RLS policies due to managed role ownership; bucket remains private.';
END $storage_pol$;
-- Receipt INSERT/UPDATE/DELETE are service-only. The edge function validates bytes before upload.

CREATE OR REPLACE FUNCTION public.reserve_receipt_upload(p_order_id text,p_mime_type text,p_size_bytes integer) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE upload public.receipt_uploads; uid uuid=auth.uid(); upload_id uuid=gen_random_uuid(); ext text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('receipt:'||uid::text,0));
  IF NOT EXISTS(SELECT 1 FROM public.orders WHERE id=p_order_id AND user_id=uid AND order_status='awaiting_payment') THEN RAISE EXCEPTION 'ORDER_NOT_PAYABLE'; END IF;
  IF p_mime_type IS NULL OR p_mime_type NOT IN ('image/jpeg','image/png','image/webp') OR p_size_bytes IS NULL OR p_size_bytes NOT BETWEEN 1 AND 5242880 THEN RAISE EXCEPTION 'INVALID_RECEIPT_FILE'; END IF;
  IF (SELECT count(*) FROM public.receipt_uploads WHERE user_id=uid AND created_at>now()-interval '1 hour')>=10 THEN RAISE EXCEPTION 'UPLOAD_RATE_LIMIT'; END IF;
  ext=CASE p_mime_type WHEN 'image/jpeg' THEN 'jpg' WHEN 'image/png' THEN 'png' ELSE 'webp' END;
  INSERT INTO public.receipt_uploads(id,user_id,order_id,path,mime_type,size_bytes)
    VALUES(upload_id,uid,p_order_id,uid::text||'/'||p_order_id||'/'||upload_id::text||'.'||ext,p_mime_type,p_size_bytes) RETURNING * INTO upload;
  RETURN to_jsonb(upload);
END $$;

CREATE OR REPLACE FUNCTION public.submit_payment(p_order_id text,p_reference text,p_receipt_path text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE o public.orders; payment public.payments; metadata jsonb; previous text; upload public.receipt_uploads;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
  SELECT * INTO o FROM public.orders WHERE id=p_order_id AND user_id=auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  p_reference=nullif(trim(p_reference),''); p_receipt_path=nullif(trim(p_receipt_path),'');
  SELECT * INTO payment FROM public.payments WHERE order_id=o.id AND status='submitted';
  IF FOUND AND payment.reference IS NOT DISTINCT FROM p_reference AND payment.receipt_path IS NOT DISTINCT FROM p_receipt_path THEN RETURN to_jsonb(payment); END IF;
  IF o.order_status IS DISTINCT FROM 'awaiting_payment' THEN RAISE EXCEPTION 'PAYMENT_NOT_ALLOWED'; END IF;
  IF p_reference IS NULL AND p_receipt_path IS NULL THEN RAISE EXCEPTION 'PAYMENT_EVIDENCE_REQUIRED'; END IF;
  IF length(p_reference)>160 OR length(p_receipt_path)>400 THEN RAISE EXCEPTION 'INVALID_PAYMENT_EVIDENCE'; END IF;
  IF (SELECT count(*) FROM public.payments WHERE user_id=auth.uid() AND created_at>now()-interval '1 hour')>=10 THEN RAISE EXCEPTION 'PAYMENT_RATE_LIMIT'; END IF;
  IF p_receipt_path IS NOT NULL THEN
    IF split_part(p_receipt_path,'/',1)<>auth.uid()::text OR split_part(p_receipt_path,'/',2)<>o.id OR
      array_length(string_to_array(p_receipt_path,'/'),1)<>3 OR p_receipt_path !~ '[.](jpg|jpeg|png|webp)$' THEN RAISE EXCEPTION 'INVALID_RECEIPT_PATH'; END IF;
    SELECT * INTO upload FROM public.receipt_uploads WHERE path=p_receipt_path AND user_id=auth.uid() AND order_id=o.id AND status='uploaded';
    IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_RECEIPT_FILE'; END IF;
    SELECT s.metadata INTO metadata FROM storage.objects s WHERE bucket_id='payment-receipts' AND name=p_receipt_path;
    IF NOT FOUND OR coalesce(metadata->>'mimetype','')<>upload.mime_type
      OR coalesce(metadata->>'size','') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'INVALID_RECEIPT_FILE'; END IF;
    IF (metadata->>'size')::numeric<>upload.size_bytes THEN RAISE EXCEPTION 'INVALID_RECEIPT_SIZE'; END IF;
  END IF;
  INSERT INTO public.payments(order_id,user_id,payment_method_id,currency,amount,reference,receipt_path)
    VALUES(o.id,o.user_id,o.payment_method_id,o.currency,o.total,p_reference,p_receipt_path) RETURNING * INTO payment;
  previous=o.order_status;
  UPDATE public.orders SET order_status='payment_review',payment_status='review',updated_at=now() WHERE id=o.id RETURNING * INTO o;
  PERFORM public.store_order_event(o,previous,'payment_review');
  RETURN to_jsonb(payment);
END $$;

CREATE OR REPLACE FUNCTION public.admin_review_payment(p_payment_id uuid,p_approved boolean,p_note text DEFAULT '') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE payment public.payments; o public.orders; previous text; target text;
BEGIN
  PERFORM public.store_require_admin();
  -- Lock orders before payments everywhere, avoiding inconsistent lock ordering.
  SELECT * INTO payment FROM public.payments WHERE id=p_payment_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'PAYMENT_NOT_FOUND'; END IF;
  SELECT * INTO o FROM public.orders WHERE id=payment.order_id FOR UPDATE;
  SELECT * INTO payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF p_approved IS NULL OR payment.status IS DISTINCT FROM 'submitted' OR o.order_status IS DISTINCT FROM 'payment_review' THEN RAISE EXCEPTION 'PAYMENT_ALREADY_REVIEWED'; END IF;
  IF NOT p_approved AND length(trim(coalesce(p_note,'')))<3 THEN RAISE EXCEPTION 'REVIEW_REASON_REQUIRED'; END IF;
  UPDATE public.payments SET status=CASE WHEN p_approved THEN 'verified' ELSE 'rejected' END,
    admin_note=left(p_note,5000),reviewed_by=auth.uid(),reviewed_at=now() WHERE id=p_payment_id RETURNING * INTO payment;
  previous=o.order_status; target=CASE WHEN p_approved THEN 'paid' ELSE 'awaiting_payment' END;
  UPDATE public.orders SET order_status=target,payment_status=CASE WHEN p_approved THEN 'verified' ELSE 'rejected' END,
    status=CASE WHEN p_approved THEN 'processing' ELSE 'pending' END,updated_at=now() WHERE id=o.id RETURNING * INTO o;
  PERFORM public.store_order_event(o,previous,target,p_note);
  RETURN to_jsonb(payment);
END $$;

CREATE OR REPLACE FUNCTION public.store_release_inventory(p_order public.orders) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE i public.order_items;
BEGIN
  IF p_order.inventory_released THEN RETURN; END IF;
  FOR i IN SELECT * FROM public.order_items WHERE order_id=p_order.id ORDER BY product_id,plan_id LOOP
    IF i.plan_id IS NULL THEN UPDATE public.products SET stock=stock+i.quantity WHERE id=i.product_id AND stock IS NOT NULL;
    ELSE UPDATE public.product_plans SET stock=stock+i.quantity WHERE id=i.plan_id AND stock IS NOT NULL; END IF;
  END LOOP;
  IF p_order.coupon_code IS NOT NULL THEN UPDATE public.coupons SET uses_count=greatest(uses_count-1,0) WHERE code=p_order.coupon_code; END IF;
  UPDATE public.orders SET inventory_released=true WHERE id=p_order.id;
END $$;

CREATE OR REPLACE FUNCTION public.admin_transition_order(p_order_id text,p_status text,p_note text DEFAULT '') RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE o public.orders; previous text; permitted boolean=false;
BEGIN
  PERFORM public.store_require_admin();
  SELECT * INTO o FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  previous=o.order_status;
  IF previous IS NULL THEN RAISE EXCEPTION 'LEGACY_ORDER_REQUIRES_RECONCILIATION'; END IF;
  IF previous=p_status THEN RETURN to_jsonb(o); END IF;
  permitted=(previous IN ('awaiting_payment','payment_review') AND p_status IN ('rejected','cancelled'))
    OR (previous='paid' AND p_status='preparing') OR (previous='preparing' AND p_status IN ('activating','completed'))
    OR (previous='activating' AND p_status='completed') OR (previous IN ('paid','preparing','activating','completed') AND p_status='refunded');
  IF NOT coalesce(permitted,false) THEN RAISE EXCEPTION 'INVALID_ORDER_TRANSITION'; END IF;
  IF p_status IN ('preparing','activating','completed','refunded') AND o.payment_status IS DISTINCT FROM 'verified' THEN RAISE EXCEPTION 'PAYMENT_NOT_VERIFIED'; END IF;
  IF p_status IN ('rejected','cancelled','refunded') AND length(trim(coalesce(p_note,'')))<3 THEN RAISE EXCEPTION 'STATUS_REASON_REQUIRED'; END IF;
  IF p_status IN ('cancelled','rejected') THEN
    PERFORM public.store_release_inventory(o);
    UPDATE public.payments SET status='rejected',admin_note=left(p_note,5000),reviewed_by=auth.uid(),reviewed_at=now() WHERE order_id=o.id AND status='submitted';
  END IF;
  IF p_status='refunded' THEN
    UPDATE public.payments SET status='refunded' WHERE order_id=o.id AND status='verified';
    UPDATE public.subscriptions SET status='cancelled' WHERE order_id=o.id;
  END IF;
  UPDATE public.orders SET order_status=p_status,
    status=CASE WHEN p_status='completed' THEN 'completed' WHEN p_status IN ('rejected','cancelled','refunded') THEN 'cancelled' ELSE 'processing' END,
    payment_status=CASE WHEN p_status='refunded' THEN 'refunded' WHEN p_status IN ('rejected','cancelled') THEN 'rejected' ELSE payment_status END,
    delivery_status=CASE WHEN p_status='completed' THEN 'delivered' WHEN p_status IN ('rejected','cancelled','refunded') THEN 'cancelled' ELSE p_status END,
    updated_at=now() WHERE id=o.id RETURNING * INTO o;
  PERFORM public.store_order_event(o,previous,p_status,p_note);
  RETURN to_jsonb(o);
END $$;

CREATE OR REPLACE FUNCTION public.cancel_order(p_order_id text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE o public.orders;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order_id AND user_id=auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_NOT_FOUND'; END IF;
  IF o.order_status='cancelled' THEN RETURN to_jsonb(o); END IF;
  IF o.order_status IS DISTINCT FROM 'awaiting_payment' THEN RAISE EXCEPTION 'CANCELLATION_NOT_ALLOWED'; END IF;
  PERFORM public.store_release_inventory(o);
  UPDATE public.orders SET order_status='cancelled',status='cancelled',delivery_status='cancelled',updated_at=now() WHERE id=o.id RETURNING * INTO o;
  PERFORM public.store_order_event(o,'awaiting_payment','cancelled','Customer cancelled');
  RETURN to_jsonb(o);
END $$;

CREATE OR REPLACE FUNCTION public.admin_activate_subscription(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE o public.orders; i public.order_items; s public.subscriptions; starts timestamptz; expires timestamptz; seat integer;
BEGIN
  PERFORM public.store_require_admin();
  SELECT * INTO o FROM public.orders WHERE id=p_data->>'order_id' FOR UPDATE;
  IF NOT FOUND OR o.payment_status IS DISTINCT FROM 'verified' OR o.order_status IS NULL OR o.order_status NOT IN ('paid','preparing','activating','completed') THEN RAISE EXCEPTION 'PAID_ORDER_REQUIRED'; END IF;
  SELECT * INTO i FROM public.order_items WHERE order_id=o.id AND product_id=p_data->>'product_id' AND plan_id IS NOT DISTINCT FROM nullif(p_data->>'plan_id','');
  IF NOT FOUND THEN RAISE EXCEPTION 'ORDER_ITEM_NOT_FOUND'; END IF;
  seat=coalesce((p_data->>'seat_no')::integer,1);
  IF seat NOT BETWEEN 1 AND i.quantity THEN RAISE EXCEPTION 'INVALID_SUBSCRIPTION_QUANTITY'; END IF;
  SELECT * INTO s FROM public.subscriptions WHERE order_id=o.id AND item_no=i.item_no AND seat_no=seat;
  IF FOUND THEN RETURN to_jsonb(s); END IF;
  starts=coalesce((p_data->>'starts_at')::timestamptz,now()); expires=(p_data->>'expires_at')::timestamptz;
  IF expires IS NULL AND i.snapshot->>'duration_days' IS NOT NULL THEN expires=starts+make_interval(days=>(i.snapshot->>'duration_days')::integer); END IF;
  IF expires IS NULL OR expires<=starts THEN RAISE EXCEPTION 'EXPIRY_REQUIRED'; END IF;
  INSERT INTO public.subscriptions(user_id,order_id,product_id,plan_id,item_no,seat_no,product_title,plan_name,starts_at,expires_at,activation_type,warranty,delivery_notes)
    VALUES(o.user_id,o.id,i.product_id,i.plan_id,i.item_no,seat,i.snapshot->>'title',i.snapshot->>'plan_name',starts,expires,
      coalesce(p_data->>'activation_type',i.snapshot->>'activation_type'),coalesce(p_data->>'warranty',i.snapshot->>'warranty'),left(p_data->>'delivery_notes',2000)) RETURNING * INTO s;
  INSERT INTO public.notifications(user_id,title,body,link) VALUES(o.user_id,'تم تفعيل الاشتراك','تم تسجيل تفعيل اشتراكك. راجع تاريخ الانتهاء من حسابك.','account.html#subscriptions');
  INSERT INTO public.notification_outbox(user_id,event_type,payload) VALUES(o.user_id,'subscription.activated',jsonb_build_object('subscription_id',s.id,'order_id',o.id));
  RETURN to_jsonb(s);
END $$;

CREATE OR REPLACE FUNCTION public.request_renewal(p_subscription_id uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE s public.subscriptions; r public.renewals;
BEGIN
  SELECT * INTO s FROM public.subscriptions WHERE id=p_subscription_id AND user_id=auth.uid() FOR UPDATE;
  IF NOT FOUND OR s.status='cancelled' THEN RAISE EXCEPTION 'SUBSCRIPTION_NOT_FOUND'; END IF;
  SELECT * INTO r FROM public.renewals WHERE subscription_id=s.id AND status IN ('requested','processing');
  IF FOUND THEN RETURN to_jsonb(r); END IF;
  INSERT INTO public.renewals(subscription_id,user_id) VALUES(s.id,s.user_id) RETURNING * INTO r;
  INSERT INTO public.notifications(user_id,title,body,link) VALUES(s.user_id,'تم استلام طلب التجديد','طلب التجديد محفوظ، ويحتاج طلب شراء ودفع جديد قبل التمديد.','account.html#subscriptions');
  RETURN to_jsonb(r);
END $$;

-- Renewals are tracked manually, but cannot claim completion against somebody
-- else's purchase, the original purchase, an unrelated item, or unpaid evidence.
CREATE OR REPLACE FUNCTION public.store_validate_renewal() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE s public.subscriptions; o public.orders;
BEGIN
  SELECT * INTO s FROM public.subscriptions WHERE id=NEW.subscription_id;
  IF NOT FOUND OR NEW.user_id IS DISTINCT FROM s.user_id THEN RAISE EXCEPTION 'INVALID_RENEWAL_ORDER'; END IF;
  IF NEW.order_id IS NOT NULL THEN
    SELECT * INTO o FROM public.orders WHERE id=NEW.order_id FOR SHARE;
    IF NOT FOUND OR o.user_id IS DISTINCT FROM s.user_id OR o.id=s.order_id
      OR NOT EXISTS(SELECT 1 FROM public.order_items i WHERE i.order_id=o.id AND i.product_id=s.product_id
        AND i.plan_id IS NOT DISTINCT FROM s.plan_id) THEN RAISE EXCEPTION 'INVALID_RENEWAL_ORDER'; END IF;
  END IF;
  IF NEW.status='completed' AND (NEW.order_id IS NULL OR o.payment_status IS DISTINCT FROM 'verified'
      OR o.order_status IS NULL OR o.order_status NOT IN ('paid','preparing','activating','completed')) THEN
    RAISE EXCEPTION 'RENEWAL_PAYMENT_REQUIRED';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS store_validate_renewal ON public.renewals;
CREATE TRIGGER store_validate_renewal BEFORE INSERT OR UPDATE ON public.renewals
  FOR EACH ROW EXECUTE FUNCTION public.store_validate_renewal();

CREATE OR REPLACE FUNCTION public.admin_set_user_role(p_user_id uuid,p_role text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE p public.profiles;
BEGIN
  PERFORM public.store_require_admin();
  PERFORM pg_advisory_xact_lock(119118221);
  IF p_role IS NULL OR p_role NOT IN ('customer','admin','moderator') THEN RAISE EXCEPTION 'INVALID_ROLE'; END IF;
  SELECT * INTO p FROM public.profiles WHERE id=p_user_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROFILE_NOT_FOUND'; END IF;
  IF p.role='admin' AND p_role<>'admin' AND (SELECT count(*) FROM public.profiles WHERE role='admin')<=1 THEN RAISE EXCEPTION 'LAST_ADMIN_REQUIRED'; END IF;
  UPDATE public.profiles SET role=p_role WHERE id=p_user_id RETURNING * INTO p;
  RETURN to_jsonb(p);
END $$;

CREATE OR REPLACE FUNCTION public.catalog_sales() RETURNS TABLE(product_id text,quantity bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT i.product_id,sum(i.quantity)::bigint FROM public.order_items i JOIN public.orders o ON o.id=i.order_id
  WHERE o.payment_status='verified' AND o.order_status IN ('paid','preparing','activating','completed') GROUP BY i.product_id;
$$;

CREATE OR REPLACE FUNCTION public.admin_financial_report(p_from timestamptz DEFAULT NULL,p_to timestamptz DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
  PERFORM public.store_require_admin();
  SELECT coalesce(jsonb_agg(to_jsonb(t)),'[]') INTO result FROM (
    SELECT o.currency,count(*) AS orders,sum(o.total) AS revenue,
      sum(CASE WHEN c.known_count=c.item_count THEN c.total_cost END) AS known_cost,
      sum(CASE WHEN c.known_count=c.item_count THEN o.total-c.total_cost END) AS profit_on_costed_orders,
      count(*) FILTER(WHERE c.known_count=c.item_count) AS costed_orders
    FROM public.orders o LEFT JOIN LATERAL (
      SELECT count(*) AS item_count,count(cs.unit_cost) AS known_count,sum(cs.unit_cost*i.quantity) AS total_cost
      FROM public.order_items i LEFT JOIN public.order_cost_snapshots cs ON cs.order_id=i.order_id AND cs.item_no=i.item_no WHERE i.order_id=o.id
    ) c ON true
    WHERE o.payment_status='verified' AND (p_from IS NULL OR o.created_at>=p_from) AND (p_to IS NULL OR o.created_at<p_to)
    GROUP BY o.currency
  ) t;
  RETURN result;
END $$;

CREATE OR REPLACE FUNCTION public.admin_run_maintenance() RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE o public.orders; s public.subscriptions; cancelled integer=0; reminded integer=0;
BEGIN
  PERFORM public.store_require_admin();
  FOR o IN SELECT * FROM public.orders WHERE order_status='awaiting_payment' AND expires_at<now() FOR UPDATE SKIP LOCKED LOOP
    PERFORM public.admin_transition_order(o.id,'cancelled','Expired unpaid reservation'); cancelled=cancelled+1;
  END LOOP;
  UPDATE public.subscriptions SET status='expired' WHERE status='active' AND expires_at<=now();
  FOR s IN SELECT * FROM public.subscriptions WHERE status='active' AND expires_at>now() AND expires_at<=now()+interval '7 days' LOOP
    INSERT INTO public.notifications(user_id,title,body,link,dedupe_key)
      VALUES(s.user_id,'اقترب انتهاء اشتراكك',s.product_title||' — راجع تاريخ الانتهاء واطلب التجديد من حسابك.','account.html#subscriptions','expiry:'||s.id||':'||s.expires_at::text)
      ON CONFLICT(dedupe_key) DO NOTHING;
    IF FOUND THEN reminded=reminded+1; END IF;
    INSERT INTO public.notification_outbox(user_id,event_type,payload,dedupe_key)
      VALUES(s.user_id,'subscription.expiring',jsonb_build_object('subscription_id',s.id,'expires_at',s.expires_at),'expiry:'||s.id||':'||s.expires_at::text)
      ON CONFLICT(dedupe_key) DO NOTHING;
  END LOOP;
  RETURN jsonb_build_object('cancelled_orders',cancelled,'expiry_notifications',reminded);
END $$;

CREATE OR REPLACE FUNCTION public.admin_send_notification(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE notification public.notifications; uid uuid; title text; body text; link text;
BEGIN
  PERFORM public.store_require_admin();
  uid=(p_data->>'user_id')::uuid; title=trim(p_data->>'title'); body=trim(p_data->>'body'); link=nullif(trim(p_data->>'link'),'');
  IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=uid) OR title IS NULL OR length(title) NOT BETWEEN 2 AND 160
    OR body IS NULL OR length(body) NOT BETWEEN 2 AND 5000 THEN RAISE EXCEPTION 'INVALID_NOTIFICATION'; END IF;
  IF link IS NOT NULL AND (length(link)>400 OR link !~ '^[a-zA-Z0-9_-]+[.]html([?#][a-zA-Z0-9_=&%#.?/-]*)?$') THEN RAISE EXCEPTION 'INVALID_NOTIFICATION_LINK'; END IF;
  INSERT INTO public.notifications(user_id,title,body,link) VALUES(uid,title,body,link) RETURNING * INTO notification;
  INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,detail)
    VALUES(auth.uid(),'send_notification','notifications',notification.id::text,jsonb_build_object('user_id',uid,'title',title));
  RETURN to_jsonb(notification);
END $$;

-- All callable entry points use an explicit grant. Internal definer functions cannot be invoked through PostgREST.
DO $$
DECLARE f record;
BEGIN
  FOR f IN SELECT p.oid::regprocedure AS signature FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND (p.proname LIKE 'store_%' OR p.proname IN ('is_admin','handle_new_user','quote_order','create_order','submit_payment',
      'admin_review_payment','admin_transition_order','cancel_order','admin_activate_subscription','request_renewal','admin_set_user_role','catalog_sales','admin_financial_report','admin_run_maintenance','admin_send_notification','reserve_receipt_upload'))
  LOOP EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated',f.signature); END LOOP;
END $$;
GRANT EXECUTE ON FUNCTION public.is_admin(),public.catalog_sales(),public.store_receipt_access(text,boolean) TO anon,authenticated;
GRANT EXECUTE ON FUNCTION public.quote_order(jsonb,text,text),public.create_order(jsonb),public.submit_payment(text,text,text),
  public.admin_review_payment(uuid,boolean,text),public.admin_transition_order(text,text,text),public.cancel_order(text),
  public.admin_activate_subscription(jsonb),public.request_renewal(uuid),public.admin_set_user_role(uuid,text),
  public.admin_financial_report(timestamptz,timestamptz),public.admin_run_maintenance(),public.admin_send_notification(jsonb),public.reserve_receipt_upload(text,text,integer) TO authenticated;
INSERT INTO public.store_schema_migrations(version) VALUES('202611250001_secure_store') ON CONFLICT DO NOTHING;
COMMIT;

-- Apply after 202611250001_secure_store.sql. No customer conversation is stored.
BEGIN;

CREATE TABLE IF NOT EXISTS public.assistant_articles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 160),
  body text NOT NULL CHECK (length(trim(body)) BETWEEN 10 AND 12000),
  published boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.assistant_articles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.assistant_articles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.assistant_articles TO anon, authenticated;
GRANT INSERT(title,body,published), UPDATE(title,body,published) ON public.assistant_articles TO authenticated;
DROP POLICY IF EXISTS assistant_article_read ON public.assistant_articles;
CREATE POLICY assistant_article_read ON public.assistant_articles FOR SELECT TO anon, authenticated
  USING (published OR public.is_admin());
DROP POLICY IF EXISTS assistant_article_insert ON public.assistant_articles;
CREATE POLICY assistant_article_insert ON public.assistant_articles FOR INSERT TO authenticated
  WITH CHECK (public.is_admin());
DROP POLICY IF EXISTS assistant_article_update ON public.assistant_articles;
CREATE POLICY assistant_article_update ON public.assistant_articles FOR UPDATE TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());
DROP TRIGGER IF EXISTS assistant_article_audit ON public.assistant_articles;
CREATE TRIGGER assistant_article_audit BEFORE INSERT OR UPDATE ON public.assistant_articles
  FOR EACH ROW EXECUTE FUNCTION public.store_touch_and_audit();

-- Only opaque digests and counters; never messages, tokens, user IDs or raw IPs.
CREATE TABLE IF NOT EXISTS public.assistant_rate_limits (
  bucket text NOT NULL,
  window_seconds integer NOT NULL,
  window_start timestamptz NOT NULL,
  hits integer NOT NULL DEFAULT 1 CHECK (hits > 0),
  PRIMARY KEY (bucket, window_seconds, window_start)
);
CREATE INDEX IF NOT EXISTS assistant_rate_expiry ON public.assistant_rate_limits(window_start);
ALTER TABLE public.assistant_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.assistant_rate_limits FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.assistant_take_rate_limit(p_bucket text,p_limit integer,p_window_seconds integer)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_start timestamptz; v_hits integer;
BEGIN
  IF p_bucket IS NULL OR length(p_bucket) NOT BETWEEN 8 AND 180 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 10000
     OR p_window_seconds IS NULL OR p_window_seconds NOT BETWEEN 1 AND 86400 THEN
    RAISE EXCEPTION 'INVALID_ASSISTANT_LIMIT';
  END IF;
  v_start=to_timestamp(floor(extract(epoch FROM now()) / p_window_seconds)*p_window_seconds);
  DELETE FROM public.assistant_rate_limits WHERE window_start < now()-interval '2 days';
  INSERT INTO public.assistant_rate_limits AS limits(bucket,window_seconds,window_start,hits)
  VALUES(p_bucket,p_window_seconds,v_start,1)
  ON CONFLICT(bucket,window_seconds,window_start) DO UPDATE SET hits=limits.hits+1
    WHERE limits.hits<p_limit
  RETURNING hits INTO v_hits;
  RETURN v_hits IS NOT NULL;
END $$;
REVOKE ALL ON FUNCTION public.assistant_take_rate_limit(text,integer,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.assistant_take_rate_limit(text,integer,integer) TO service_role;

INSERT INTO public.store_schema_migrations(version) VALUES('202611260001_store_assistant') ON CONFLICT DO NOTHING;
COMMIT;

-- Apply after 202611250001_secure_store.sql.
-- Al-Jahfali Unified Yemeni Wallets Hub: merchant pages, multi-branch/currency entries, and privacy-safe analytics.
BEGIN;

CREATE TABLE IF NOT EXISTS public.wallet_pages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  slug text NOT NULL UNIQUE CHECK (
    slug ~ '^[a-z0-9][a-z0-9-]{1,46}[a-z0-9]$'
    AND slug NOT IN ('admin', 'login', 'api', 'system', 'aljahfali', 'demo')
  ),
  title text NOT NULL CHECK (length(trim(title)) BETWEEN 2 AND 80),
  subtitle text NOT NULL DEFAULT '' CHECK (length(subtitle) <= 120),
  beneficiary text NOT NULL DEFAULT '' CHECK (length(beneficiary) <= 80),
  whatsapp text NOT NULL DEFAULT '' CHECK (whatsapp = '' OR whatsapp ~ '^[0-9]{7,18}$'),
  notice text NOT NULL DEFAULT '' CHECK (length(notice) <= 140),
  default_theme text NOT NULL DEFAULT 'light' CHECK (default_theme IN ('light', 'dark')),
  default_layout text NOT NULL DEFAULT 'one' CHECK (default_layout IN ('one', 'two')),
  is_published boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.wallet_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  page_id uuid NOT NULL REFERENCES public.wallet_pages(id) ON DELETE CASCADE,
  wallet_id text NOT NULL CHECK (
    wallet_id IN (
      'jaib', 'floosak', 'jawali', 'kuraimi', 'onecash', 'hasib',
      'cash', 'mahfathati', 'sabacash', 'pyes', 'mfloos', 'mobilemoney',
      'mpay', 'yemenwallet', 'shamilmoney', 'easy', 'banky', 'banktransfer', 'remittance'
    )
  ),
  beneficiary text NOT NULL DEFAULT '' CHECK (length(beneficiary) <= 80),
  is_enabled boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0 CHECK (sort_order BETWEEN 0 AND 100),
  accounts jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (
    jsonb_typeof(accounts) = 'array' AND jsonb_array_length(accounts) <= 10
  ),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS wallet_entries_page_sort_idx ON public.wallet_entries(page_id, sort_order);

CREATE TABLE IF NOT EXISTS public.wallet_page_events (
  id bigserial PRIMARY KEY,
  page_id uuid NOT NULL REFERENCES public.wallet_pages(id) ON DELETE CASCADE,
  event_type text NOT NULL CHECK (event_type IN ('visit', 'copy')),
  wallet_id text CHECK (wallet_id IS NULL OR length(wallet_id) <= 32),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS wallet_page_events_page_idx ON public.wallet_page_events(page_id, event_type, created_at DESC);

-- Enable Row Level Security and lock down raw table privileges
ALTER TABLE public.wallet_pages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_page_events ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.wallet_pages FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.wallet_entries FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.wallet_page_events FROM PUBLIC, anon, authenticated;

-- Owners manage their own wallet_pages; public reads go ONLY via get_public_wallet_page() so user_id is never exposed.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.wallet_pages TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.wallet_entries TO authenticated;
GRANT SELECT ON public.wallet_page_events TO authenticated;

DROP POLICY IF EXISTS wallet_pages_owner_select ON public.wallet_pages;
CREATE POLICY wallet_pages_owner_select ON public.wallet_pages FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS wallet_pages_owner_insert ON public.wallet_pages;
CREATE POLICY wallet_pages_owner_insert ON public.wallet_pages FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS wallet_pages_owner_update ON public.wallet_pages;
CREATE POLICY wallet_pages_owner_update ON public.wallet_pages FOR UPDATE TO authenticated
  USING (user_id = auth.uid() OR public.is_admin())
  WITH CHECK (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS wallet_pages_owner_delete ON public.wallet_pages;
CREATE POLICY wallet_pages_owner_delete ON public.wallet_pages FOR DELETE TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS wallet_entries_owner_all ON public.wallet_entries;
CREATE POLICY wallet_entries_owner_all ON public.wallet_entries FOR ALL TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.wallet_pages wp
      WHERE wp.id = wallet_entries.page_id AND (wp.user_id = auth.uid() OR public.is_admin())
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.wallet_pages wp
      WHERE wp.id = wallet_entries.page_id AND (wp.user_id = auth.uid() OR public.is_admin())
    )
  );

DROP POLICY IF EXISTS wallet_events_owner_select ON public.wallet_page_events;
CREATE POLICY wallet_events_owner_select ON public.wallet_page_events FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.wallet_pages wp
      WHERE wp.id = wallet_page_events.page_id AND (wp.user_id = auth.uid() OR public.is_admin())
    )
  );

-- Atomic owner RPC to replace wallet_entries cleanly in one transaction
CREATE OR REPLACE FUNCTION public.save_wallet_entries(p_page_id uuid, p_entries jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_owner uuid;
  v_elem jsonb;
  v_idx integer := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'AUTHENTICATION_REQUIRED';
  END IF;
  SELECT user_id INTO v_owner FROM public.wallet_pages WHERE id = p_page_id;
  IF v_owner IS NULL OR (v_owner <> auth.uid() AND NOT public.is_admin()) THEN
    RAISE EXCEPTION 'FORBIDDEN';
  END IF;
  IF p_entries IS NULL OR jsonb_typeof(p_entries) <> 'array' OR jsonb_array_length(p_entries) > 24 THEN
    RAISE EXCEPTION 'INVALID_WALLET_ENTRIES';
  END IF;

  DELETE FROM public.wallet_entries WHERE page_id = p_page_id;

  FOR v_elem IN SELECT * FROM jsonb_array_elements(p_entries)
  LOOP
    INSERT INTO public.wallet_entries(page_id, wallet_id, beneficiary, is_enabled, sort_order, accounts)
    VALUES (
      p_page_id,
      coalesce(v_elem->>'wallet_id', 'jawali'),
      left(coalesce(v_elem->>'beneficiary', ''), 80),
      coalesce((v_elem->>'is_enabled')::boolean, true),
      v_idx,
      coalesce(v_elem->'accounts', '[]'::jsonb)
    );
    v_idx := v_idx + 1;
  END LOOP;

  UPDATE public.wallet_pages SET updated_at = now() WHERE id = p_page_id;
  RETURN v_idx;
END $$;

REVOKE ALL ON FUNCTION public.save_wallet_entries(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_wallet_entries(uuid, jsonb) TO authenticated;

-- Public read RPC: exposes ONLY published merchant display fields (never user_id or private metadata)
CREATE OR REPLACE FUNCTION public.get_public_wallet_page(p_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_page public.wallet_pages%ROWTYPE;
  v_entries jsonb;
BEGIN
  IF p_slug IS NULL OR length(trim(p_slug)) < 2 THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_page
  FROM public.wallet_pages
  WHERE slug = lower(trim(p_slug)) AND is_published = true;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', e.id,
        'wallet_id', e.wallet_id,
        'beneficiary', e.beneficiary,
        'is_enabled', e.is_enabled,
        'sort_order', e.sort_order,
        'accounts', e.accounts
      ) ORDER BY e.sort_order ASC
    ),
    '[]'::jsonb
  ) INTO v_entries
  FROM public.wallet_entries e
  WHERE e.page_id = v_page.id AND e.is_enabled = true;

  RETURN jsonb_build_object(
    'id', v_page.id,
    'slug', v_page.slug,
    'title', v_page.title,
    'subtitle', v_page.subtitle,
    'beneficiary', v_page.beneficiary,
    'whatsapp', v_page.whatsapp,
    'notice', v_page.notice,
    'default_theme', v_page.default_theme,
    'default_layout', v_page.default_layout,
    'entries', v_entries
  );
END $$;

REVOKE ALL ON FUNCTION public.get_public_wallet_page(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_wallet_page(text) TO anon, authenticated;

-- Public analytics event recorder (privacy-safe: stores only page_id, event_type, wallet_id)
CREATE OR REPLACE FUNCTION public.record_wallet_event(p_page_id uuid, p_event_type text, p_wallet_id text DEFAULT NULL)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_event_type NOT IN ('visit', 'copy') THEN
    RETURN false;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.wallet_pages WHERE id = p_page_id AND is_published = true) THEN
    RETURN false;
  END IF;
  INSERT INTO public.wallet_page_events(page_id, event_type, wallet_id)
  VALUES (p_page_id, p_event_type, CASE WHEN p_wallet_id IS NULL THEN NULL ELSE left(p_wallet_id, 32) END);
  RETURN true;
END $$;

REVOKE ALL ON FUNCTION public.record_wallet_event(uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_wallet_event(uuid, text, text) TO anon, authenticated;

-- Owner-only aggregated stats RPC
CREATE OR REPLACE FUNCTION public.get_wallet_page_stats(p_page_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_owner uuid;
  v_visits bigint;
  v_copies bigint;
  v_by_wallet jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'AUTHENTICATION_REQUIRED';
  END IF;
  SELECT user_id INTO v_owner FROM public.wallet_pages WHERE id = p_page_id;
  IF v_owner IS NULL OR (v_owner <> auth.uid() AND NOT public.is_admin()) THEN
    RAISE EXCEPTION 'FORBIDDEN';
  END IF;

  SELECT count(*) INTO v_visits
  FROM public.wallet_page_events
  WHERE page_id = p_page_id AND event_type = 'visit';

  SELECT count(*) INTO v_copies
  FROM public.wallet_page_events
  WHERE page_id = p_page_id AND event_type = 'copy';

  SELECT coalesce(jsonb_object_agg(wallet_id, cnt), '{}'::jsonb) INTO v_by_wallet
  FROM (
    SELECT wallet_id, count(*) AS cnt
    FROM public.wallet_page_events
    WHERE page_id = p_page_id AND event_type = 'copy' AND wallet_id IS NOT NULL
    GROUP BY wallet_id
  ) grouped;

  RETURN jsonb_build_object(
    'visits', coalesce(v_visits, 0),
    'copies', coalesce(v_copies, 0),
    'by_wallet', coalesce(v_by_wallet, '{}'::jsonb)
  );
END $$;

REVOKE ALL ON FUNCTION public.get_wallet_page_stats(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_wallet_page_stats(uuid) TO authenticated;

INSERT INTO public.store_schema_migrations(version)
VALUES ('202612030001_wallet_hub')
ON CONFLICT DO NOTHING;

COMMIT;

BEGIN;

INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('ai', 'الذكاء الاصطناعي', 'اشتراكات أدوات الذكاء الاصطناعي والبرمجة', 1, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('design', 'التصميم والمونتاج', 'أدوات التصميم والجرافيك والفيديو', 2, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('media', 'الترفيه والصوتيات', 'منصات البث والموسيقى والمحتوى', 3, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('productivity', 'الإنتاجية والعمل', 'أدوات المكتب والتنظيم والتعلم', 4, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('software', 'أنظمة وبرامج', 'تراخيص ويندوز وأوفيس الأصلية', 5, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('security', 'الحماية وVPN', 'برامج الحماية والشبكات الافتراضية', 6, true) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_jawali', 'محفظة جوالي', 'assets/wallet_icons/jawali.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر محفظة جوالي ثم أرفق رقم العملية وصورة السند.', true, 1) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_kuraimi', 'بنك الكريمي (كريمي جوال / حاسب)', 'assets/wallet_icons/kuraimi.webp', 'bank_transfer', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر كريمي جوال أو خدمة حاسب وتأكد من مطابقة اسم المستفيد.', true, 2) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_jaib', 'محفظة جيب', 'assets/wallet_icons/jaib.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر محفظة جيب ثم أرسل صورة السند للمراجعة.', true, 3) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_floosak', 'محفظة فلوسك', 'assets/wallet_icons/floosak.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر فلوسك وأرفق رقم العملية.', true, 4) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_onecash', 'محفظة ون كاش', 'assets/wallet_icons/onecash.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر ون كاش ثم أرفق السند.', true, 5) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_cash', 'محفظة كاش', 'assets/wallet_icons/cash.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر محفظة كاش وتأكد من الاسم.', true, 6) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_sabacash', 'محفظة سبأ كاش', 'assets/wallet_icons/sabacash.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر سبأ كاش وأرفق رقم العملية.', true, 7) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_pyes', 'محفظة بيس (PYes)', 'assets/wallet_icons/pyes.webp', 'wallet', 'محمد الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل عبر محفظة بيس ثم أرفق السند.', true, 8) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_remit', 'حوالات مالية (النجم / الامتياز / الحزمي)', 'assets/wallet_icons/remittance.svg', 'remittance', 'محمد علي الجحفلي', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'حوّل باسم المستفيد الكامل وأرفق رقم الحوالة وصورة الإشعار.', true, 9) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.store_settings(key, value) VALUES('exchange_rates', '{"sanaa":536,"sar":3.75,"aden":2000}'::jsonb) ON CONFLICT (key) DO NOTHING;

INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_plus','ChatGPT Plus 1 Month Official Subscription','اشتراك شات جي بي تي بلس (ChatGPT Plus) - شهر كامل','chatgpt','شات جي بي تي (ChatGPT & OpenAI)','ai','#10A37F','linear-gradient(135deg, #053b2e 0%, #0c6b53 50%, #10a37f 100%)','ChatGPT Plus','assets/official_icons/openai.svg',true,'ضمان كامل طوال مدة الاشتراك (30 يوم)','ضمان استبدال رسمي وتعويض كامل طوال 30 يوماً في حال حدوث أي توقف أو خلل.','شهر كامل (30 يوم)',50,185,true,'{"usd": 12.0, "sar": 45.9, "yer_sanaa": 6432, "yer_aden": 24000}'::jsonb,'وصول رسمي غير محدود لأقوى نماذج GPT-4o و Canvas مع توليد الصور DALL-E 3 وتحليل الملفات والوضع الصوتي المتقدم.','{"raw_description_ar": "اشتراك شات جي بي تي بلس الرسمي يمنحك وصولاً مميزاً وسريعاً لأحدث نماذج OpenAI العالمية مع أولوية الوصول أثناء أوقات الذروة وتسليم فوري.", "features": ["وصول رسمي وفوري لنماذج GPT-4o و GPT-4 و Canvas المخصصة للبرمجة والكتابة", "توليد وتعديل الصور بدقة فائقة واحترافية عبر DALL-E 3", "تحليل مستندات العمل وملفات PDF وجداول بيانات Excel المتقدمة", "الوضع الصوتي المتقدم Advanced Voice Mode للمحادثات الطبيعية الحية", "إنشاء واستخدام الروبوتات المخصصة Custom GPTs من متجر OpenAI"], "where_to_use": ["متصفح الإنترنت chatgpt.com على أجهزة الكمبيوتر والمحمول", "تطبيق ChatGPT الرسمي على أنظمة الهواتف الذكية iOS و Android", "تطبيق سطح المكتب الرسمي لأنظمة Windows و macOS"], "how_to_use": ["إدخال الأوامر المتقدمة لتحليل البيانات والأبحاث وكتابة الأكواد البرمجية", "رفع المستندات لتلخيصها واستخراج الأفكار الرئيسية منها بدقة", "المحادثة الصوتية التفاعلية المباشرة للاستشارات وترجمة اللغات"], "activation_methods": "حساب رسمي جاهز وخاص بك للتسليم الفوري (بريد | كلمة سر | كود توثيق 2FA)، أو ترقية مباشرة لحسابك الشخصي.", "step_by_step_activation": ["استلم بيانات الحساب (البريد الإلكتروني وكلمة المرور) فور إتمام الطلب.", "افتح موقع chatgpt.com أو التطبيق الرسمي واضغط تسجيل الدخول.", "أدخل البريد الإلكتروني وكلمة المرور، وأدخل كود التحقق 2FA إذا طُلب منك.", "تأكد من ظهور شارة (ChatGPT Plus) أعلى الشاشة وابدأ الاستخدام فوراً.", "يُفضل الدخول للإعدادات وتحديث كلمة المرور لضمان أمان حسابك الشخصي."], "account_type": "حساب رسمي مفعل بالكامل", "delivery_format": "تسليم مباشر عبر واتساب فور تأكيد التحويل.", "support_info": "دعم فني مباشر على مدار الساعة عبر واتساب 782611415 (محمد الجحفلي)."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_pro','ChatGPT Pro High Compute 1 Month','باقة شات جي بي تي برو (ChatGPT Pro) - شهر كامل','chatgpt','شات جي بي تي (ChatGPT & OpenAI)','ai','#0F172A','linear-gradient(135deg, #090d16 0%, #1e293b 50%, #334155 100%)','ChatGPT Pro','assets/official_icons/openai.svg',true,'ضمان رسمي كامل طوال مدة الاشتراك','ضمان استبدال معتمد لحسابات البرو العليا طوال الشهر.','شهر كامل (30 يوم)',15,42,true,'{"usd": 85.0, "sar": 325.0, "yer_sanaa": 45560, "yer_aden": 170000}'::jsonb,'الباقة الأقوى عالمياً للمطورين والباحثين مع وصول غير محدود لنماذج الاستدلال العميق o1 Pro Mode وأبحاث Deep Research.','{"raw_description_ar": "باقة المحترفين العليا من شات جي بي تي توفر 20 ضعف قدرات باقة Plus العادية مع دعم غير محدود لنماذج الاستدلال المعقدة وأبحاث الذكاء الاصطناعي العميقة.", "features": ["وصول غير محدود لأقوى نماذج الاستدلال o1 Pro Mode و GPT-5", "تشغيل أبحاث عميقة غير محدودة (Deep Research) ومعالجة مئات الصفحات", "نافذة سياق عملاقة تصل إلى مليون توكن للأكواد والمشاريع الضخمة", "أولوية معالجة مطلقة وسرعة حسابية استثنائية دون أي انتظار"], "where_to_use": ["chatgpt.com وتطبيقات Windows و Mac و iOS و Android"], "how_to_use": ["حل المعضلات البرمجية والرياضية العميقة وتشغيل أبحاث السوق المؤتمتة"], "activation_methods": "حساب برو رسمي جاهز ومستقل تماماً.", "step_by_step_activation": ["استلم بيانات الدخول للحساب البرو المخصص لك.", "سجل الدخول عبر المنصة الرسمية chatgpt.com.", "استمتع بكامل صلاحيات Pro غير المحدودة."], "account_type": "حساب برو خاص", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني خاص على مدار الساعة."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_team','ChatGPT Business Team Workspace 1 Month','اشتراك شات جي بي تي للفرق والشركات (ChatGPT Team)','chatgpt','شات جي بي تي (ChatGPT & OpenAI)','ai','#0284C7','linear-gradient(135deg, #075985 0%, #0284c7 50%, #38bdf8 100%)','ChatGPT Team','assets/official_icons/openai.svg',true,'ضمان كامل طوال المدة','ضمان رسمي كامل طوال فترة الاشتراك.','شهر كامل (30 يوم)',25,90,true,'{"usd": 15.0, "sar": 57.5, "yer_sanaa": 8040, "yer_aden": 30000}'::jsonb,'مساحة عمل احترافية للشركات وفرق العمل مع سرية تامة للبيانات وعدم تدريب النماذج عليها وحدود رسائل أعلى.','{"raw_description_ar": "مساحة عمل مؤسسية مخصصة للشركات والمصممين والمبرمجين مع ميزات خصوصية متقدمة لضمان أمان ملفاتك وأكوادك البرمجية.", "features": ["عدم استخدام بياناتك أو مستنداتك في تدريب نماذج OpenAI إطلاقاً", "حدود استخدام مضاعفة مقارنة بالحساب العادي", "مشاركة الروبوتات المخصصة GPTs داخل مساحة العمل بأمان", "لوحة إدارة متكاملة لمتابعة صلاحيات الأعضاء"], "where_to_use": ["موقع وتطبيقات ChatGPT"], "how_to_use": ["إدارة مهام الفريق والتعاون على المستندات والتحليلات"], "activation_methods": "دعوة بريد رسمي للانضمام إلى مساحة العمل Workspace أو حساب جاهز.", "step_by_step_activation": ["أرسل بريدك الإلكتروني لإرسال دعوة الانضمام.", "افتح رسالة الدعوة في بريدك واضغط قبول Join Workspace.", "تمتع بكافة مميزات باقة Team فوراً."], "account_type": "مساحة عمل تجارية", "delivery_format": "تسليم عبر البريد الإلكتروني وواتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_go','ChatGPT Go Shared Plan Budget 1 Month','اشتراك شات جي بي تي جو الاقتصادي (ChatGPT Go)','chatgpt','شات جي بي تي (ChatGPT & OpenAI)','ai','#0D9488','linear-gradient(135deg, #115e59 0%, #0d9488 50%, #2dd4bf 100%)','ChatGPT Go','assets/official_icons/openai.svg',true,'ضمان كامل طوال المدة','ضمان استبدال فوري عند حدوث أي عائق.','شهر كامل (30 يوم)',40,310,true,'{"usd": 3.9, "sar": 14.9, "yer_sanaa": 2090, "yer_aden": 7800}'::jsonb,'خيار اقتصادي فائق القوة للطلاب والمبتدئين للاستفادة من مميزات GPT-4o وتلخيص الدروس وحل المسائل بأقل تكلفة.','{"raw_description_ar": "الاشتراك الاقتصادي المثالي للطلاب والباحثين يمنحك تجربة ذكاء اصطناعي حديثة بسعر رمزي جداً ومناسب للجميع.", "features": ["وصول لنماذج GPT-4o السريعة", "حل الواجبات المدرسية والجامعية والمسائل الحسابية", "ترجمة وتلخيص النصوص ومقالات الأبحاث", "توليد الأفكار والمساعدة في كتابة المقالات"], "where_to_use": ["المتصفح وتطبيق الهاتف الرسمي"], "how_to_use": ["طرح الأسئلة ومساعدة المذاكرة والترجمة اليومية"], "activation_methods": "حساب جاهز مفعل مسبقاً للتسليم المباشر.", "step_by_step_activation": ["استلم البريد وكلمة المرور فور الدفع.", "سجل دخولك إلى chatgpt.com.", "ابدأ محادثاتك وأبحاثك فوراً."], "account_type": "حساب مفعل جاهز", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_claude_pro','Claude Pro 3.5 Sonnet 1 Month','اشتراك كلود برو وتوكنات (Claude 3.5 Sonnet Pro)','claude','أنثروبيك كلود (Claude AI)','ai','#D97706','linear-gradient(135deg, #78350f 0%, #b45309 50%, #d97706 100%)','Claude Pro','assets/official_icons/anthropic.svg',true,'ضمان كامل طوال المدة (30 يوم)','ضمان استبدال معتمد طوال الشهر.','شهر كامل (30 يوم)',35,120,true,'{"usd": 13.0, "sar": 49.8, "yer_sanaa": 6968, "yer_aden": 26000}'::jsonb,'النموذج الأفضل عالمياً في البرمجة وكتابة الأكواد واللغة العربية مع ميزة Artifacts التفاعلية وسعة سياق ضخمة.','{"raw_description_ar": "اشتراك رسمي في منصة Claude Pro من Anthropic، النموذج الأقوى عالمياً في صياغة الأكواد البرمجية وتحليل الأوراق الأكاديمية.", "features": ["وصول غير محدود لنموذج Claude 3.5 Sonnet المتفوق عالمياً", "ميزة نافذة العرض التفاعلية المباشرة Artifacts لمعاينة الأكواد والتصاميم", "تحليل مستندات PDF ضخمة وكتابة أكواد نظيفة خالية من الأخطاء", "فهم استثنائي ودقيق جداً لقواعد وبلاغة اللغة العربية"], "where_to_use": ["منصة claude.ai على المتصفح وتطبيقات الهاتف الذكي"], "how_to_use": ["تطوير البرمجيات وكتابة المقالات المتخصصة وتدقيق المستندات"], "activation_methods": "حساب خاص رسمي أو تفعيل مباشر على بريدك الشخصي.", "step_by_step_activation": ["استلم بيانات الحساب فور تأكيد الطلب.", "افتح claude.ai وسجل الدخول مباشرة.", "تأكد من تفعيل باقة Claude Pro واستمتع بكامل القدرات."], "account_type": "حساب برو خاص مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_gemini_advanced','Google Gemini Advanced & Google One 2TB 1 Month','اشتراك جوجل جيميني المتقدم (Gemini Advanced & 2TB)','google','جوجل جيميني (Google Gemini)','ai','#4285F4','linear-gradient(135deg, #1e3a8a 0%, #2563eb 50%, #60a5fa 100%)','Gemini Advanced','assets/official_icons/google.svg',true,'ضمان كامل طوال المدة','ضمان استبدال رسمي معتمد.','شهر كامل (30 يوم)',30,95,true,'{"usd": 8.5, "sar": 32.5, "yer_sanaa": 4556, "yer_aden": 17000}'::jsonb,'نموذج Gemini 1.5 Pro بنافذة سياق مليون توكن مع مساحة تخزين سحابية 2 تيرابايت على Google Drive و Gmail.','{"raw_description_ar": "احصل على أقوى نماذج الذكاء الاصطناعي من جوجل مع باقة Google One التخزينية العملاقة 2TB وتكامل كامل مع تطبيقات Google Workspace.", "features": ["وصول كامل لنموذج Gemini 1.5 Pro و Gemini 2.0 Flash", "مساحة سحابية 2000 جيجابايت (2TB) لـ Google Drive و Photos و Gmail", "معالجة فيديوهات كاملة ومستندات تصل إلى مليون توكن دفعة واحدة", "تكامل مباشر مع Docs و Gmail و Sheets لمساعدتك في العمل اليومي"], "where_to_use": ["موقع gemini.google.com وتطبيقات Google One على Android و iOS"], "how_to_use": ["رفع ملفات الفيديو والملفات الضخمة وتخزين البيانات السحابية بأمان"], "activation_methods": "إضافة وتفعيل رسمي لحسابك في Google أو حساب جاهز.", "step_by_step_activation": ["استلم رابط التفعيل أو بيانات الحساب.", "سجل دخولك واستفد فوراً من سعة التخزين والنموذج المتقدم."], "account_type": "حساب رسمي مفعل مع مساحة 2TB", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_perplexity_pro','Perplexity Pro AI Search 1 Month','اشتراك بيربلكسيتي برو للبحث الذكي (Perplexity Pro)','perplexity','بيربلكسيتي (Perplexity AI)','ai','#20B2AA','linear-gradient(135deg, #004d40 0%, #00897b 50%, #20b2aa 100%)','Perplexity Pro','assets/official_icons/perplexity.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد طوال فترة الاشتراك.','شهر كامل (30 يوم)',25,78,true,'{"usd": 9.5, "sar": 36.4, "yer_sanaa": 5092, "yer_aden": 19000}'::jsonb,'محرك البحث الأذكى عالمياً مع مصادر موثقة، والتبديل بين GPT-4o و Claude 3.5 و Sonar، وبحث عميق غير محدود.','{"raw_description_ar": "بديل جوجل الثوري والأقوى للباحثين والطلاب، يقدم إجابات ذكية فورية مع روابط المصادر الرسمية وتحليل الملفات.", "features": ["أكثر من 300 استعلام يومياً بتقنية Pro Search المعمقة", "حرية اختيار النموذج المفضل (Claude 3.5 Sonnet / GPT-4o)", "رفع وتحليل ملفات PDF والمستندات وجداول البيانات", "توليد الصور التوضيحية وتلخيص صفحات الويب بنقرة واحدة"], "where_to_use": ["موقع perplexity.ai وتطبيقات iOS و Android"], "how_to_use": ["البحث الأكاديمي الموثق وكتابة رسائل الماجستير واستخراج المصادر"], "activation_methods": "حساب برو جاهز أو ترقية بريدك الشخصي.", "step_by_step_activation": ["سجل دخولك بالبيانات المرسلة لك على perplexity.ai.", "ابدأ بالبحث عبر تبويب Pro Search واستمتع بأقوى النتائج."], "account_type": "حساب برو خاص", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_cursor_pro','Cursor Pro AI Code Editor 1 Month','محرر البرمجة الذكي كيرسور برو (Cursor Pro AI)','cursor','كيرسور برو (Cursor AI)','ai','#6366F1','linear-gradient(135deg, #312e81 0%, #4f46e5 50%, #6366f1 100%)','Cursor Pro','assets/official_icons/cursor.svg',true,'ضمان كامل طوال المدة','ضمان استبدال رسمي معتمد.','شهر كامل (30 يوم)',20,65,true,'{"usd": 12.5, "sar": 47.9, "yer_sanaa": 6700, "yer_aden": 25000}'::jsonb,'بيئة البرمجة الأسرع انتشاراً عالمياً مع دعم التعديل متعدد الملفات التلقائي و 500 طلب سريع لنموذج Claude 3.5 Sonnet.','{"raw_description_ar": "محرر الأكواد الأقوى للمبرمجين المبني على VS Code، يفهم مشروعك البرمجي كاملاً وينفذ التعديلات في كافة الملفات بذكاء.", "features": ["500 طلب Fast Premium شهرياً لنماذج Claude 3.5 و GPT-4o", "تعديل وإنشاء ملفات متعددة تلقائياً عبر ميزة Composer", "فهم شامل لكود المشروع والتنقل الذكي وحل الأخطاء البرمجية", "ميزة التكملة التلقائية المتقدمة للأسطر المتتالية Tab-to-Complete"], "where_to_use": ["برنامج Cursor على أنظمة Windows و macOS و Linux"], "how_to_use": ["تطوير التطبيقات والمواقع وكتابة واجهات API وتصحيح الأخطاء"], "activation_methods": "حساب جاهز مفعل باشتراك Pro أو ترقية حسابك.", "step_by_step_activation": ["حمل برنامج Cursor وسجل الدخول بالبيانات المسلمة لك.", "افتح مجلد مشروعك واضغط Ctrl+I لتجربة ميزة Composer الثورية."], "account_type": "حساب برو مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_github_copilot','GitHub Copilot Pro Individual 1 Month','اشتراك جيت هب كوبايلوت (GitHub Copilot Pro)','github','جيت هب كوبايلوت (GitHub Copilot)','ai','#24292F','linear-gradient(135deg, #0d1117 0%, #161b22 50%, #30363d 100%)','GitHub Copilot','assets/official_icons/github.svg',true,'ضمان كامل طوال المدة','ضمان استبدال فوري عند أي مشكلة.','شهر كامل (30 يوم)',30,82,true,'{"usd": 6.5, "sar": 24.9, "yer_sanaa": 3484, "yer_aden": 13000}'::jsonb,'مساعد المطور الذكي الأول في العالم مدمج داخل VS Code و IntelliJ، يكتب الدوال والأكواد ويشرحها تلقائياً.','{"raw_description_ar": "الأداة الرسمية من مايكروسوفت وجيت هب لكتابة الأكواد بالذكاء الاصطناعي مع دعم كامل لمختلف لغات البرمجة.", "features": ["إكمال تلقائي للأكواد والدوال بالكامل داخل محررك البرمجي", "شات تفاعلي مدمج GitHub Copilot Chat لشرح وحل الثغرات", "توليد اختبارات الوحدة Unit Tests بنقرة زر", "دعم VS Code و Visual Studio و JetBrains و Neovim"], "where_to_use": ["محررات VS Code و PyCharm و IntelliJ و WebStorm"], "how_to_use": ["كتابة التعليقات لتحويلها تلقائياً لأكواد برمجية جاهزة"], "activation_methods": "حساب جيت هب رسمي مفعل جاهز للاستخدام.", "step_by_step_activation": ["سجل دخولك في GitHub داخل إضافة VS Code.", "ابدأ البرمجة وستظهر الاقتراحات التلقائية فوراً."], "account_type": "حساب جيت هب رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_deepseek_tokens','DeepSeek R1 Pro Full Access Package','باقة ديب سيك بريميوم (DeepSeek-R1 Full Access)','deepseek','ديب سيك (DeepSeek AI)','ai','#1E40AF','linear-gradient(135deg, #172554 0%, #1e40af 50%, #3b82f6 100%)','DeepSeek R1','assets/official_icons/deepseek.svg',true,'ضمان كامل','ضمان رصيد وتشغيل معتمد.','دائم / بحسب الاستهلاك',45,115,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'النموذج الصيني الثوري في التفكير المنطقي والرياضيات وكتابة الأكواد بتكلفة منخفضة جداً وأداء يضاهي o1.','{"raw_description_ar": "استفد من ثورة DeepSeek-R1 للاستدلال المنطقي وحل المسائل البرمجية والرياضية المعقدة بسرعة وأمان.", "features": ["وصول لنموذج DeepSeek-R1 للتفكير المنطقي العميق", "توليد أكواد عالية الدقة وحل المعادلات الرياضية", "استهلاك اقتصادي جداً مع استجابة فائقة السرعة", "دعم الاستخدام المباشر عبر الويب ومفاتيح API"], "where_to_use": ["موقع deepseek.com وتطبيقات الذكاء الاصطناعي"], "how_to_use": ["تحليل المسائل المعقدة واستخراج الاستنتاجات العلمية المنطقية"], "activation_methods": "حساب رسمي مفعّل برصيد وافر.", "step_by_step_activation": ["سجل دخولك عبر الموقع بالبيانات المرسلة.", "ابدأ تشغيل نموذج DeepSeek-R1 فوراً."], "account_type": "حساب بريميوم رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_midjourney','Midjourney Standard Plan 1 Month','اشتراك ميدجورني لتوليد وتصميم الصور (Midjourney)','midjourney','ميدجورني (Midjourney)','design','#1E293B','linear-gradient(135deg, #020617 0%, #0f172a 50%, #334155 100%)','Midjourney','assets/official_icons/midjourney.svg',true,'ضمان كامل طوال مدة الاشتراك','ضمان استبدال فوري طوال 30 يوماً.','شهر كامل (30 يوم)',20,110,true,'{"usd": 14.0, "sar": 53.6, "yer_sanaa": 7504, "yer_aden": 28000}'::jsonb,'المنصة الأولى عالمياً في صناعة الصور الفنية الواقعية والخيالية والشعارات ثلاثية الأبعاد بدقة استثنائية.','{"raw_description_ar": "اشتراك رسمي في منصة Midjourney يمنحك ساعات توليد سريع Fast GPU غير محدودة لتصميم أروع الصور والشعارات والتصاميم السينمائية.", "features": ["ساعات توليد سريع Fast Generation مع خيار توليد غير محدود Relax Mode", "دعم أحدث الإصدارات V6.1 للتصاميم الواقعية ثلاثية الأبعاد", "حقوق الملكية التجارية الكاملة للصور الناتجة", "إمكانية استخدام واجهة الويب الجديدة midjourney.com بالإضافة للديسكورد"], "where_to_use": ["موقع midjourney.com وسيرفر ديسكورد الرسمي"], "how_to_use": ["كتابة وصف المشهد المطلوب باللغة الإنجليزية لتوليده بدقة سينمائية"], "activation_methods": "حساب مفعل جاهز أو تفعيل على حسابك في ديسكورد.", "step_by_step_activation": ["استلم بيانات الدخول للحساب المفعل.", "ادخل عبر موقع Midjourney أو تطبيق Discord.", "ابدأ بأمر /imagine واصنع تصاميمك المذهلة فوراً."], "account_type": "حساب ستاندرد رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_capcut_pro','CapCut Pro 1 Month Official Plan','اشتراك كاب كات برو للمونتاج (CapCut Pro) - شهر كامل','capcut','كاب كات برو (CapCut Pro)','design','#000000','linear-gradient(135deg, #111827 0%, #1f2937 50%, #374151 100%)','CapCut Pro','assets/official_icons/capcut.svg',true,'ضمان كامل طوال مدة الاشتراك','ضمان استبدال رسمي معتمد طوال الشهر.','شهر كامل (30 يوم)',45,290,true,'{"usd": 4.5, "sar": 17.2, "yer_sanaa": 2412, "yer_aden": 9000}'::jsonb,'فتح كافة فلاتر ومؤثرات Pro الاحترافية، وتصدير الفيديو بجودة 4K 60fps بدون علامة مائية، وأدوات الذكاء الاصطناعي.','{"raw_description_ar": "البرنامج الأفضل عالمياً لصناع المحتوى على تيك توك ويوتيوب وإنستغرام، يمنحك كافة مميزات Pro والفلاتر الحصرية بدون علامة مائية.", "features": ["تصدير بدقة 4K فائقة الوضوح وبمعدل 60 إطار في الثانية", "توليد الترجمة التلقائية التفاعلية Auto Captions باللغة العربية", "عزل الخلفيات الذكي بنقرة زر واحدة بدون شاشة خضراء", "مكتبة مؤثرات صوتية وبصرية وانتقالات حصرية لا محدودة"], "where_to_use": ["تطبيق الهاتف (iPhone & Android) وبرنامج الكمبيوتر (Windows & Mac)"], "how_to_use": ["مونتاج فيديوهات ريلز وتيك توك ويوتيوب وإضافة مؤثرات احترافية"], "activation_methods": "حساب رسمي مفعل جاهز للتسليم الفوري مع كود التفعيل.", "step_by_step_activation": ["افتح تطبيق CapCut على الهاتف أو الكمبيوتر.", "سجل الدخول بالبريد الإلكتروني وكلمة المرور المسلمة لك.", "تأكد من ظهور شعار Pro بجانب اسم الحساب واستمتع بكافة الميزات."], "account_type": "حساب برو رسمي خاص", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_canva_pro','Canva Pro Educational/Pro 1 Year Subscription','اشتراك كانفا برو للتصميم (Canva Pro) - سنة كاملة','canva','كانفا برو (Canva Pro)','design','#00C4CC','linear-gradient(135deg, #007780 0%, #00a4ad 50%, #00c4cc 100%)','Canva Pro','assets/official_icons/canva.svg',true,'ضمان سنة كاملة (12 شهر)','ضمان استبدال وإعادة تفعيل طوال السنة.','سنة كاملة (12 شهر)',60,380,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'وصول غير محدود لأكثر من 100 مليون قالب وصورة وعنصر مدفوع مع إزالة خلفيات الصور والفيديو بنقرة زر واحدة وتغيير المقاسات السحري.','{"raw_description_ar": "الاشتراك الأفضل لرواد الأعمال والمصممين والمسوقين لتصميم المنشورات والعروض التقديمية واللوجوهات والشعارات باحترافية وسرعة مذهلة.", "features": ["إزالة الخلفية السحرية من الصور ومقاطع الفيديو بنقرة واحدة", "تغيير مقاسات التصاميم تلقائياً لتناسب كافة منصات التواصل Magic Switch", "مكتبة عملاقة تحتوي ملايين الخطوط العربية والعالمية الحصرية", "تنزيل التصاميم بأعلى دقة وخلفية شفافة PNG و PDF للطباعة"], "where_to_use": ["موقع canva.com وتطبيقات iPhone و Android وأجهزة الكمبيوتر"], "how_to_use": ["تصميم منشورات السوشيال ميديا والإعلانات والشهادات والبطاقات"], "activation_methods": "دعوة رسمية لتفعيل حسابك الشخصي أو حساب مفعل جاهز.", "step_by_step_activation": ["أرسل بريدك الإلكتروني المسجل في كانفا.", "ستصلك دعوة رسمية للانضمام إلى الفريق التعليمي أو فريق Pro.", "اضغط على قبول الدعوة وسيتحول حسابك فوراً إلى Canva Pro لمدة سنة كاملة."], "account_type": "تفعيل على بريدك الشخصي", "delivery_format": "تسليم فوري عبر واتساب والبريد.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_adobe_creative_cloud','Adobe Creative Cloud All Apps 1 Month Official','حزمة أدوبي الشاملة (Adobe Creative Cloud All Apps)','adobe','أدوبي (Adobe)','design','#FF0000','linear-gradient(135deg, #990000 0%, #cc0000 50%, #ff0000 100%)','Adobe CC','assets/official_icons/adobe.svg',true,'ضمان كامل طوال مدة الاشتراك','ضمان رسمي معتمد طوال المدة.','شهر كامل (30 يوم)',25,130,true,'{"usd": 18.0, "sar": 68.9, "yer_sanaa": 9648, "yer_aden": 36000}'::jsonb,'اشتراك رسمي شامل لأكثر من 20 تطبيقاً: Photoshop و Premiere Pro و Illustrator و After Effects مع 100GB مساحة سحابية والذكاء الاصطناعي Firefly.','{"raw_description_ar": "الحزمة الإبداعية الاحترافية الكاملة من شركة Adobe العالمية للمصممين ومحرري الفيديو وصناع الأفلام الرقمية.", "features": ["وصول وتحديث رسمي لكافة برامج أدوبي (فوتوشوب، إليستريتور، بريمير، أفترإفكتس)", "توليد الصور وتعديل الأبعاد بالذكاء الاصطناعي التوليدي Adobe Firefly", "مساحة تخزين سحابية 100GB لحفظ ومزامنة المشاريع", "دعم الخطوط الاحترافية من Adobe Fonts وقوالب Adobe Stock"], "where_to_use": ["برنامج Adobe Creative Cloud على أجهزة Windows و Mac والآيباد"], "how_to_use": ["تصميم الجرافيك وتعديل الصور ومونتاج الفيديوهات السينمائية"], "activation_methods": "حساب رسمي جاهز أو تفعيل بريدك الإلكتروني.", "step_by_step_activation": ["سجل دخولك في تطبيق Adobe Creative Cloud Desktop بالبيانات المسلمة.", "حمل أي برنامج تريده مباشرة وافتحه بنقرة واحدة."], "account_type": "اشتراك رسمي كامل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_figma_pro','Figma Professional Team Workspace 1 Year','اشتراك فيجما برو لتصميم الواجهات (Figma Professional)','figma','فيجما (Figma)','design','#F24E1E','linear-gradient(135deg, #a22405 0%, #d83b01 50%, #f24e1e 100%)','Figma Pro','assets/official_icons/figma.svg',true,'ضمان سنة كاملة','ضمان رسمي معتمد.','سنة كاملة (12 شهر)',25,74,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'المنصة الأولى عالمياً لتصميم واجهات وتجارب المستخدم UI/UX مع ملفات غير محدودة ومكتبات الفريق وأدوات Dev Mode.','{"raw_description_ar": "الأداة المعيارية لمصممي المواقع والتطبيقات مع ميزات التعاون الحي وحفظ تاريخ الإصدارات بدون حدود.", "features": ["عدد غير محدود من مشاريع وملفات فيجما وفيجام FigJam", "تاريخ إصدارات ومراجعات للمشاريع غير محدود Version History", "مكتبات عناصر وتصاميم مشتركة للفريق Shared Team Libraries", "تفعيل وضع المطورين Dev Mode لفحص الأكواد والقياسات بسهولة"], "where_to_use": ["المتصفح وتطبيق Figma لسطح المكتب"], "how_to_use": ["تصميم واجهات التطبيقات والمواقع ومشاركة النماذج الأولية Prototypes"], "activation_methods": "ترقية حسابك الشخصي أو حساب مفعل جاهز.", "step_by_step_activation": ["أرسل بريدك في فيجما وستصلك دعوة الترقية فوراً.", "اقبل الدعوة واستمتع بكافة قدرات Professional."], "account_type": "حساب فيجما احترافي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_freepik_premium','Freepik Premium Downloads 1 Year','اشتراك فريبك بريميوم للمصممين (Freepik Premium)','freepik','فريبك (Freepik)','design','#1273EB','linear-gradient(135deg, #0b4998 0%, #1273eb 50%, #4da3ff 100%)','Freepik','assets/official_icons/freepik.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد.','سنة كاملة (12 شهر)',35,145,true,'{"usd": 7.5, "sar": 28.7, "yer_sanaa": 4020, "yer_aden": 15000}'::jsonb,'تحميل غير محدود لملفات PSD والملفات المتجهة Vectors والصور عالية الدقة بدون نسب الفضل مع قوالب احترافية.','{"raw_description_ar": "الكنز الأكبر لمصممي الجرافيك والدعاية والإعلان لتحميل آلاف الملحقات والتصاميم المفتوحة الجاهزة.", "features": ["تحميل ملايين ملفات الفيكتور والمتجهات وملفات الفوتوشوب المفتوحة PSD", "ترخيص تجاري كامل لاستخدام التصاميم دون الحاجة لذكر المصدر", "تصفح بدون أي إعلانات وسرعة تحميل قصوى", "وصول حصري لأداة توليد وتعديل الصور بالذكاء الاصطناعي Freepik Pikaso"], "where_to_use": ["موقع freepik.com"], "how_to_use": ["تحميل القوالب والمخطوطات وتصاميم السوشيال ميديا المفتوحة"], "activation_methods": "حساب بريميوم جاهز للاستخدام المباشر.", "step_by_step_activation": ["سجل دخولك بالبريد وكلمة المرور في موقع Freepik.", "حمل أي تصميم مميز تحتاجه فوراً بنقرة زر."], "account_type": "حساب بريميوم مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_runway_gen3','Runway Gen-3 Alpha Video Creator 1 Month','اشتراك رن واي لتوليد الفيديو (Runway Gen-3 Alpha)','runway','رن واي (Runway AI)','design','#111827','linear-gradient(135deg, #030712 0%, #111827 50%, #374151 100%)','Runway Gen-3','assets/official_icons/runway.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد.','شهر كامل (30 يوم)',20,55,true,'{"usd": 15.0, "sar": 57.5, "yer_sanaa": 8040, "yer_aden": 30000}'::jsonb,'توليد مقاطع فيديو سينمائية مذهلة من النصوص والصور بأعلى واقعية باستخدام نموذج Gen-3 Alpha الرائد عالمياً.','{"raw_description_ar": "التقنية الأحدث عالمياً لإنتاج المقاطع المرئية التوليدية للمخرجين وصناع الإعلانات والمحتوى الرقمي.", "features": ["توليد فيديو فائق الواقعية بدقة عالية عبر نموذج Gen-3 Alpha", "التحكم الكامل بحركة الكاميرا والإضاءة والزوايا السينمائية", "تحويل الصور الثابتة إلى مشاهد حركية ديناميكية مبهرة", "أدوات إزالة العناصر وتعديل الخلفيات في الفيديو بالذكاء الاصطناعي"], "where_to_use": ["موقع runwayml.com"], "how_to_use": ["كتابة وصف المشهد السينمائي وتحديد سرعة وحركة الكاميرا"], "activation_methods": "حساب رسمي مفعل بخطة Standard/Pro.", "step_by_step_activation": ["سجل الدخول على منصة Runway بالبيانات المسلمة.", "ابدأ إنتاج مقاطع الفيديو السينمائية فوراً."], "account_type": "حساب بريميوم رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_elevenlabs_pro','ElevenLabs AI Voice Creator 1 Month','اشتراك إليفن لابس للتعليق الصوتي (ElevenLabs AI Voice)','elevenlabs','إليفن لابس (ElevenLabs)','design','#111827','linear-gradient(135deg, #09090b 0%, #18181b 50%, #27272a 100%)','ElevenLabs','assets/official_icons/elevenlabs.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد.','شهر كامل (30 يوم)',25,90,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'توليد تعليق صوتي بشري فائق الواقعية باللغة العربية واللهجات الخليجية واليمنية والعالمية مع استنساخ الأصوات بدقة مذهلة.','{"raw_description_ar": "المنصة الأكثر واقعية على الإطلاق في تحويل النصوص إلى أصوات بشرية تنبض بالحياة والمشاعر لمقاطع الإعلانات واليوتيوب.", "features": ["أصوات بشرية عربية فصيحة وبلهجات متعددة ذات نبرة طبيعية لا مثيل لها", "ميزة استنساخ الصوت Voice Cloning لإنشاء نسختك الصوتية الخاصة", "تعديل طبقة الصوت والسرعة ومستوى المشاعر والانفعالات", "ترخيص تجاري كامل لاستخدام الأصوات في الإعلانات والأفلام الوثائقية"], "where_to_use": ["منصة elevenlabs.io"], "how_to_use": ["لصق النص العربي واختيار الصوت المناسب وتحميل ملف MP3 فوراً"], "activation_methods": "حساب رسمي مفعل باشتراك Starter أو Creator.", "step_by_step_activation": ["سجل دخولك بالبيانات على elevenlabs.io.", "اختر نبرة الصوت والصق نصك واستمع للنتيجة المذهلة."], "account_type": "حساب رسمي مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_suno_ai','Suno AI Music Generator Pro 1 Month','اشتراك سونو لتوليد الموسيقى والألحان (Suno AI Music)','suno','سونو للذكاء الاصطناعي (Suno AI)','design','#E11D48','linear-gradient(135deg, #881337 0%, #be123c 50%, #e11d48 100%)','Suno AI','assets/official_icons/suno.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد.','شهر كامل (30 يوم)',30,68,true,'{"usd": 7.0, "sar": 26.8, "yer_sanaa": 3752, "yer_aden": 14000}'::jsonb,'توليد أناشيد وأغانٍ وألحان كاملة من الكلمات والنصوص باللغة العربية والإنجليزية بجودة استوديو احترافية وحقوق تجارية.','{"raw_description_ar": "المنصة الرائدة في تحويل الكلمات والأشعار إلى مقطوعات موسيقية وأناشيد متكاملة اللحن والغناء بالذكاء الاصطناعي.", "features": ["توليد حتى 500 أغنية أو نشيد شهرياً بجودة صوتية عالية", "حقوق الملكية التجارية الكاملة للأعمال المنتجة", "دعم الأنماط الموسيقية والإنشادية المختلفة واللغة العربية", "إمكانية تمديد المقاطع وتخصيص نمط العزف والإيقاع بدقة"], "where_to_use": ["موقع suno.com وتطبيق الهاتف"], "how_to_use": ["كتابة كلمات القصيدة أو النشيد واختيار النمط الفني"], "activation_methods": "حساب مفعل جاهز بخطة Pro.", "step_by_step_activation": ["سجل الدخول على موقع suno.com.", "اكتب كلماتك واضغط Create للاستماع لإنتاجك فوراً."], "account_type": "حساب برو رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_netflix_premium','Netflix Premium 4K UHD 1 Month','اشتراك نتفلكس بريميوم 4K (Netflix UHD) - شهر كامل','entertainment','نتفلكس (Netflix)','entertainment','#E50914','linear-gradient(135deg, #7f0000 0%, #b30710 50%, #e50914 100%)','Netflix 4K','assets/official_icons/netflix.svg',true,'ضمان كامل طوال مدة الاشتراك (30 يوم)','ضمان استبدال فوري وحل أي توقف طوال الشهر كاملاً.','شهر كامل (30 يوم)',40,450,true,'{"usd": 3.5, "sar": 13.4, "yer_sanaa": 1876, "yer_aden": 7000}'::jsonb,'أعلى باقة بريميوم بجودة 4K Ultra HD وصوت دولبي أتموس، بدون أي إعلانات، مع ملف شخصي خاص بك برقم سري PIN.','{"raw_description_ar": "استمتع بمشاهدة أحدث الأفلام والمسلسلات والوثائقيات العالمية والمسلسلات المعربة بأعلى جودة ممكنة 4K UHD بدون أي إعلانات.", "features": ["مشاهدة بأعلى دقة 4K Ultra HD مع تقنية الألوان HDR و Dolby Vision", "ملف شخصي خاص بك Profile محمي برمز سري PIN لخصوصية تامة", "إمكانية تنزيل الحلقات والأفلام للمشاهدة بدون إنترنت", "يعمل بسلاسة على الشاشات الذكية Smart TV وأجهزة الهاتف واللابتوب"], "where_to_use": ["الشاشات الذكية (سامسونج، إل جي)، الهواتف (Android & iPhone)، والكمبيوتر"], "how_to_use": ["تسجيل الدخول واختيار ملفك المخصص وإدخال رمزك السري"], "activation_methods": "ملف بريميوم خاص بك داخل حساب رسمي مستقر ومضمون طوال الشهر.", "step_by_step_activation": ["استلم إيميل الحساب وكلمة المرور ورقم ملفك والـ PIN.", "افتح تطبيق Netflix وسجل الدخول.", "اختر ملفك الخاص واستمتع بالمشاهدة الممتعة بجودة فائقة."], "account_type": "ملف بريميوم خاص 4K", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني وضمان استبدال فوري عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_youtube_premium','YouTube Premium Individual/Family 1 Month','اشتراك يوتيوب بريميوم (YouTube Premium) - شهر كامل','entertainment','يوتيوب بريميوم (YouTube)','entertainment','#FF0000','linear-gradient(135deg, #880000 0%, #cc0000 50%, #ff0000 100%)','YouTube Premium','assets/official_icons/youtube.svg',true,'ضمان كامل طوال المدة','ضمان رسمي معتمد طوال المدة.','شهر كامل (30 يوم)',70,520,true,'{"usd": 2.5, "sar": 9.6, "yer_sanaa": 1340, "yer_aden": 5000}'::jsonb,'مشاهدة كافة مقاطع يوتيوب بدون أي إعلانات مزعجة، والتشغيل في الخلفية أثناء إغلاق الشاشة، واشتراك مجاني في تطبيق YouTube Music.','{"raw_description_ar": "الترقية الرسمية لحسابك في يوتيوب للاستمتاع بتجربة مشاهدة نقية خالية تماماً من الإعلانات مع إمكانية تشغيل الصوت في الخلفية.", "features": ["حذف كافة الإعلانات قبل وأثناء مقاطع الفيديو نهائياً", "ميزة تشغيل الفيديو والصوت في الخلفية عند قفل الشاشة أو فتح تطبيقات أخرى", "تنزيل مقاطع الفيديو لمشاهدتها في أي وقت دون اتصال بالإنترنت", "وصول مجاني وغير محدود لتطبيق الموسيقى الرسمي YouTube Music"], "where_to_use": ["كافة الأجهزة: الهواتف، الشاشات الذكية، أجهزة الكمبيوتر، والسيارات"], "how_to_use": ["استخدام تطبيق يوتيوب الرسمي كالمعتاد بدون أي إعلانات"], "activation_methods": "تفعيل رسمي ومباشر على بريدك الإلكتروني الشخصي (بدون طلب كلمة السر).", "step_by_step_activation": ["أرسل بريدك الإلكتروني (Gmail) عند الطلب.", "ستصلك رسالة دعوة رسمية من Google إلى بريدك.", "اضغط على قبول الدعوة وسيتحول حسابك فوراً إلى YouTube Premium."], "account_type": "تفعيل رسمي على إيميلك الشخصي", "delivery_format": "تسليم فوري عبر واتساب والبريد.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_spotify_premium','Spotify Premium Individual 1 Month','اشتراك سبوتيفاي بريميوم (Spotify Premium) - شهر كامل','entertainment','سبوتيفاي (Spotify)','entertainment','#1DB954','linear-gradient(135deg, #0d5926 0%, #168a3f 50%, #1db954 100%)','Spotify','assets/official_icons/spotify.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد طوال الشهر.','شهر كامل (30 يوم)',50,340,true,'{"usd": 2.2, "sar": 8.4, "yer_sanaa": 1179, "yer_aden": 4400}'::jsonb,'استماع غير محدود للموسيقى والبودكاست بدون إعلانات، بجودة صوتية نقية فائقة، مع إمكانية التنزيل والاستماع أوفلاين وتخطي لا محدود.','{"raw_description_ar": "الاشتراك الصوتي الأول عالمياً للاستماع لكافة المقاطع الصوتية والبودكاست بدون أي فواصل إعلانية وبأعلى جودة صوتية.", "features": ["استماع نقي بدون أي إعلانات تجارية مزعجة نهائياً", "تخطي الأغاني والمقاطع الصوتية بشكل غير محدود Unlimited Skips", "تنزيل الألبومات والبودكاست للاستماع بدون اتصال بالإنترنت", "أعلى جودة صوتية Very High Quality (320kbps) تفاعلية"], "where_to_use": ["تطبيق Spotify على الهواتف والشاشات والسيارات وسماعات البلوتوث"], "how_to_use": ["تشغيل قوائم التشغيل المفضلة والبودكاست يومياً"], "activation_methods": "ترقية حسابك الشخصي رسمياً أو حساب جاهز.", "step_by_step_activation": ["أرسل بريد حسابك أو استلم الحساب الجاهز المفعل.", "سجل دخولك واستمتع بالموسيقى والبودكاست بلا حدود."], "account_type": "حساب بريميوم رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_discord_nitro','Discord Nitro Full Boost Plan 1 Month','اشتراك ديسكورد نيترو (Discord Nitro) - شهر كامل','discord','ديسكورد (Discord)','entertainment','#5865F2','linear-gradient(135deg, #2b327b 0%, #4752c4 50%, #5865f2 100%)','Discord Nitro','assets/official_icons/discord.svg',true,'ضمان كامل طوال المدة','ضمان رسمي معتمد.','شهر كامل (30 يوم)',35,110,true,'{"usd": 5.5, "sar": 21.0, "yer_sanaa": 2948, "yer_aden": 11000}'::jsonb,'باقة نيترو الكاملة مع 2 سيرفر بوست، وبث ألعاب بدقة 4K 60fps، ورفع ملفات بحجم 500MB، واستخدام الرموز التعبيرية في أي مكان.','{"raw_description_ar": "الاشتراك الأفضل لمحبي الألعاب ومجتمعات التقنية على ديسكورد مع فتح كافة ميزات التخصيص والمظهر والبث.", "features": ["2 ترقيات مجانية للسيرفرات (2 Server Boosts) شهرياً مع خصم 30% للبقية", "مشاركة شاشة وبث بدقة فائقة HD 4K بمعدل 60 إطار في الثانية", "رفع ملفات ومستندات وفيديوهات ضخمة حتى 500 ميجابايت", "تخصيص كامل للملف الشخصي: صور متحركة GIF وبانر مخصص وشارات نادرة"], "where_to_use": ["تطبيق Discord على الكمبيوتر والهاتف والمتصفح"], "how_to_use": ["تفعيل الرابط في حسابك أو استلام كود الهدية الرسمي"], "activation_methods": "رابط تفعيل رسمي مباشر (Gift Link) لحسابك الشخصي.", "step_by_step_activation": ["استلم رابط هدية ديسكورد نيترو عبر واتساب.", "افتح الرابط وأنت مسجل في حسابك واضغط قبول Accept Gift.", "سيتم تفعيل نيترو في حسابك فوراً بكل مميزاته."], "account_type": "رابط تفعيل رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_telegram_premium','Telegram Premium Official 3 Months','اشتراك تيليجرام بريميوم رسمي (Telegram Premium) - 3 أشهر','telegram','تيليجرام (Telegram)','productivity','#229ED9','linear-gradient(135deg, #0f5478 0%, #1773a4 50%, #229ed9 100%)','Telegram Premium','assets/official_icons/telegram.svg',true,'ضمان كامل طوال مدة الاشتراك (3 أشهر)','ضمان رسمي كامل موثق على يوزر حسابك بدون الحاجة لكلمة المرور.','3 أشهر (90 يوم)',55,260,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'تفعيل رسمي على يوزر حسابك: شارة النجمة المضيئة، رفع ملفات حتى 4GB، تحويل الرسائل الصوتية لنصوص، وسرعة تنزيل مضاعفة.','{"raw_description_ar": "الترقية الرسمية المرموقة لتطبيق تيليجرام تمنحك شارة النجمة الزرقاء المضيئة بجانب اسمك، ومضاعفة كافة حدود التطبيق وإلغاء أي إعلانات بالقنوات.", "features": ["شارة النجمة المميزة بجانب اسمك في المحادثات والقنوات", "رفع ومشاركة ملفات عملاقة تصل إلى 4 جيجابايت للملف الواحد", "تحويل التسجيلات الصوتية ومقاطع الفيديو إلى نصوص مكتوبة فوراً", "سرعة تنزيل فائقة غير محدودة للوسائط والملفات والأفلام", "مضاعفة عدد القنوات والمجلدات والمحادثات المثبتة مرتين"], "where_to_use": ["تطبيق Telegram على الهواتف وأجهزة الكمبيوتر والمتصفح"], "how_to_use": ["إرسال اسم المستخدم الخاص بك (Username) فقط لنرسل لك التفعيل كهدية رسمية"], "activation_methods": "إهداء رسمي مباشر عبر منصة Fragment التابعة لتيليجرام إلى اسم مستخدم حسابك (بدون طلب رقم الهاتف أو كلمة السر إطلاقاً).", "step_by_step_activation": ["أرسل اسم المستخدم الخاص بك في تيليجرام (@username).", "نرسل لك اشتراك الترقية الرسمية كهدية مباشرة.", "ستصلك رسالة تهنئة من تيليجرام وتتحول شارة حسابك إلى Premium فوراً."], "account_type": "تفعيل رسمي على حسابك الشخصي", "delivery_format": "تسليم فوري ومباشر على يوزرك.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_notion_ai','Notion Plus & Notion AI 1 Year','اشتراك نوشن الذكي للإنتاجية (Notion AI Pro) - سنة كاملة','notion','نوشن (Notion)','productivity','#000000','linear-gradient(135deg, #18181b 0%, #27272a 50%, #3f3f46 100%)','Notion AI','assets/official_icons/notion.svg',true,'ضمان سنة كاملة','ضمان استبدال معتمد طوال السنة.','سنة كاملة (12 شهر)',30,115,true,'{"usd": 8.0, "sar": 30.7, "yer_sanaa": 4288, "yer_aden": 16000}'::jsonb,'منصة إدارة المشاريع وتنظيم الحياة والأعمال الأولى عالمياً مع المساعد الذكي لكتابة الملاحظات وتلخيص الجداول والمشاريع.','{"raw_description_ar": "الأداة الشاملة للطلاب والشركات لإدارة قواعد البيانات والمهام اليومية وتوثيق المشاريع بالذكاء الاصطناعي التوليدي.", "features": ["وصول كامل للذكاء الاصطناعي المدمج Notion AI لتلخيص وكتابة النصوص", "مساحة تخزين غير محدودة لرفع الملفات والمرفقات", "تاريخ تعديل الصفحات غير محدود واستعادة الإصدارات السابقة", "دعوة حتى 100 ضيف للمشاركة والتعاون على صفحات محددة"], "where_to_use": ["المتصفح وتطبيقات سطح المكتب لنظامي Windows و Mac وتطبيقات الهواتف"], "how_to_use": ["بناء مساحات العمل ولوحات كانبان وقواعد البيانات وجداول المذاكرة"], "activation_methods": "حساب رسمي مفعّل بالكامل أو ترقية مساحة عملك.", "step_by_step_activation": ["سجل دخولك بالبيانات المسلمة لك.", "ابدأ ببناء قوالبك واستخدم الذكاء الاصطناعي لكتابة المحتوى فوراً."], "account_type": "حساب برو مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_duolingo_super','Duolingo Super Family Plan 1 Year','اشتراك دوولينجو لتعلم اللغات (Duolingo Super) - سنة كاملة','duolingo','دوولينجو (Duolingo)','productivity','#58CC02','linear-gradient(135deg, #2d6a01 0%, #3f9502 50%, #58cc02 100%)','Duolingo Super','assets/official_icons/duolingo.svg',true,'ضمان سنة كاملة (12 شهر)','ضمان رسمي معتمد طوال السنة.','سنة كاملة (12 شهر)',40,230,true,'{"usd": 4.5, "sar": 17.2, "yer_sanaa": 2412, "yer_aden": 9000}'::jsonb,'تعلم الإنجليزية واللغات بدون إعلانات، مع قلوب غير محدودة لعدم التوقف عند الخطأ، واختبارات تخطي المستويات بدون قيود.','{"raw_description_ar": "التطبيق الأكثر متعة وفعالية لتعلم اللغات الأجنبية بالكامل مع ميزات Super الحصرية لتسريع التعلم وإتقان المحادثة.", "features": ["قلوب وطاقة غير محدودة Unlimited Hearts للاستمرار في التعلم دون انتظار", "إلغاء كافة الإعلانات الترويجية لتوفير بيئة تعليمية هادئة وسريعة", "مراجعة الأخطاء وتدريبات مخصصة لتثبيت القواعد والمفردات الصعبة", "اختبارات قياس المستوى وتجاوز الدروس السهلة مجاناً"], "where_to_use": ["تطبيق Duolingo على أجهزة iPhone و Android والمتصفح"], "how_to_use": ["الممارسة اليومية للدروس التفاعلية والاستماع للمحادثات"], "activation_methods": "إضافة رسمية على بريد حسابك الشخصي بدون الحاجة لكلمة المرور.", "step_by_step_activation": ["أرسل بريدك الإلكتروني المسجل في دوولينجو.", "ستصلك دعوة رسمية للانضمام إلى خطة Super العائلية.", "اقبل الدعوة واستمتع بقلوب غير محدودة وبدون إعلانات لمدة سنة كاملة."], "account_type": "تفعيل رسمي على حسابك الشخصي", "delivery_format": "تسليم فوري عبر واتساب والبريد.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_tradingview_premium','TradingView Premium Plan 1 Month','اشتراك تريدنج فيو لتحليل الأسواق (TradingView Premium)','tradingview','تريدنج فيو (TradingView)','productivity','#2962FF','linear-gradient(135deg, #1034a6 0%, #1e4bd8 50%, #2962ff 100%)','TradingView','assets/official_icons/tradingview.svg',true,'ضمان كامل طوال المدة','ضمان استبدال معتمد طوال الشهر.','شهر كامل (30 يوم)',25,85,true,'{"usd": 9.5, "sar": 36.4, "yer_sanaa": 5092, "yer_aden": 19000}'::jsonb,'المنصة الأولى لمتداولي العملات الرقمية والأسهم والفوركس مع 25 مؤشر في الرسم البياني الواحد، و8 رسوم بيانية في شاشة واحدة.','{"raw_description_ar": "الاشتراك الاحترافي الأقوى للمتداولين والمحللين الماليين لتحليل حركة الأسواق المالية العالمية بدقة متناهية.", "features": ["إمكانية فتح حتى 8 شاشات ورسوم بيانية في نافذة واحدة متزامنة", "إضافة حتى 25 مؤشراً فنياً لكل شاشة تحليلية", "تنبيهات فورية غير محدودة عبر الرسائل القصيرة والبريد والتطبيق", "بيانات وفواصل زمنية ثانية فائقة الدقة لتحليل حركة السيولة"], "where_to_use": ["موقع tradingview.com وتطبيقات الكمبيوتر والهواتف"], "how_to_use": ["التحليل الفني للعملات الرقمية والذهب والعملات الأجنبية"], "activation_methods": "حساب بريميوم رسمي جاهز للاستخدام الفوري.", "step_by_step_activation": ["سجل دخولك في تريدنج فيو بالبيانات المسلمة.", "افتح الشارت واستمتع بكافة مؤشرات باقة Premium فوراً."], "account_type": "حساب بريميوم رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_win11_pro','Windows 11 Pro OEM/Retail Original License Key','مفتاح تنشيط ويندوز 11 برو أصلي (Windows 11 Pro) - مدى الحياة','microsoft','مايكروسوفت ويندوز (Windows)','microsoft','#0078D4','linear-gradient(135deg, #003e73 0%, #005a9e 50%, #0078d4 100%)','Windows 11','assets/official_icons/windows.svg',true,'ضمان مدى الحياة وتنشيط رسمي دائم','ضمان تنشيط رقمي رسمي دائم يرتبط باللوحة الأم لجهازك مدى الحياة.','مدى الحياة (تنشيط دائم)',100,680,true,'{"usd": 3.0, "sar": 11.5, "yer_sanaa": 1608, "yer_aden": 6000}'::jsonb,'مفتاح رقمي أصلي 100% لتنشيط Windows 11 Pro مدى الحياة مع استلام كافة التحديثات الأمنية الرسمية من سيرفرات مايكروسوفت مباشرة.','{"raw_description_ar": "تخلص من علامة التنشيط المائية المزعجة واحصل على ترقية رسمية كاملة لنظام التشغيل ويندوز 11 برو لتفعيل كافة ميزات الأمان والأداء العالي.", "features": ["تنشيط رقمي أصلي مدى الحياة لجهاز كمبيوتر واحد (يرتبط بالعتاد Hardware)", "يدعم التحديثات الأمنية الرسمية المباشرة من شركة Microsoft دون أي مشاكل", "يدعم اللغتين العربية والإنجليزية وكافة اللغات العالمية بنقرة واحدة", "تفعيل تشفير الأقراص المتقدم BitLocker وميزات الأمان الافتراضية Hyper-V"], "where_to_use": ["أجهزة الكمبيوتر المكتبية (PC) واللابتوب بمختلف الأنواع"], "how_to_use": ["إدخال المفتاح الرقمي المكون من 25 حرفاً في إعدادات النظام لتنشيط ويندوز فوراً"], "activation_methods": "مفتاح ترخيص رقمي أصلي (Retail / OEM Key) مكون من 25 رمزاً.", "step_by_step_activation": ["افتح الإعدادات (Settings) في جهازك ثم اختر (System) ثم (Activation).", "اضغط على تغيير مفتاح المنتج (Change product key).", "أدخل الكود المكون من 25 رمزاً واضغط تنشيط (Activate).", "سيظهر لك فوراً: (Windows is activated with a digital license)."], "account_type": "مفتاح تنشيط رقمي أصلي", "delivery_format": "تسليم فوري ومباشر عبر واتساب فور تأكيد الدفع.", "support_info": "دعم فني خطوة بخطوة حتى تمام التنشيط عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_win10_pro','Windows 10 Pro OEM/Retail Original License Key','مفتاح تنشيط ويندوز 10 برو أصلي (Windows 10 Pro) - مدى الحياة','microsoft','مايكروسوفت ويندوز (Windows)','microsoft','#0078D4','linear-gradient(135deg, #002b54 0%, #004b87 50%, #0078d4 100%)','Windows 10','assets/official_icons/windows.svg',true,'ضمان مدى الحياة وتنشيط رسمي دائم','ضمان تنشيط أصلي معتمد مدى الحياة.','مدى الحياة (تنشيط دائم)',80,540,true,'{"usd": 2.8, "sar": 10.7, "yer_sanaa": 1500, "yer_aden": 5600}'::jsonb,'تنشيط أصلي دائم لنظام ويندوز 10 برو يدعم النواتين 32 و 64 بت مع دعم كامل للتحديثات وحماية أمنية متكاملة مدى الحياة.','{"raw_description_ar": "المفتاح الرقمي المعتمد لتفعيل نظام Windows 10 Pro لجهازك بشكل دائم وقانوني 100% للتخلص من مشاكل التوقف والتهنيج.", "features": ["تنشيط أصلي مدى الحياة لجهاز كمبيوتر أو لابتوب واحد", "استلام التحديثات الأمنية وإصلاحات الاستقرار من مايكروسوفت مباشرة", "دعم كامل للنواة 32-bit و 64-bit باللغة العربية والإنجليزية", "تفعيل كامل لصلاحيات سطح المكتب البعيد Remote Desktop وتشفير BitLocker"], "where_to_use": ["كافة أجهزة الكمبيوتر المكتبية واللابتوب بنظام Windows 10"], "how_to_use": ["إدخال الكود في قائمة التنشيط Activation Settings"], "activation_methods": "مفتاح تنشيط رقمي مكوّن من 25 رمزاً.", "step_by_step_activation": ["ادخل على الإعدادات ثم التحديث والأمان ثم التنشيط.", "اختر تغيير مفتاح المنتج وألصق المفتاح المرسل لك واضغط تنشيط."], "account_type": "مفتاح ترخيص رقمي أصلي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_office_365','Microsoft 365 Pro Enterprise 5 Devices 1TB OneDrive 1 Year','اشتراك مايكروسوفت 365 وسعة 1TB (Office 365) - سنة كاملة','microsoft','مايكروسوفت أوفيس (Office 365)','microsoft','#D83B01','linear-gradient(135deg, #7c1c00 0%, #aa2b01 50%, #d83b01 100%)','Office 365','assets/official_icons/microsoft.svg',true,'ضمان سنة كاملة (12 شهر)','ضمان رسمي معتمد طوال فترة الاشتراك.','سنة كاملة (12 شهر)',45,410,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'تثبيت رسمي لبرامج Word و Excel و PowerPoint على 5 أجهزة مختلفة (كمبيوتر، ماك، آيباد، جوال) مع مساحة سحابية 1000 جيجابايت 1TB OneDrive.','{"raw_description_ar": "الحزمة المكتبية الأهم للطلاب والباحثين والموظفين، تتضمن أحدث إصدارات برامج الأوفيس مع مساحة سحابية ضخمة 1 تيرابايت لحفظ ملفاتك وصورك بأمان فائق.", "features": ["تثبيت رسمي لبرامج Office الأصلية على 5 أجهزة لنفس المستخدم (PC, Mac, Tablet, Phone)", "مساحة تخزين سحابية خاصة بك 1000GB (1TB) على OneDrive مع ميزة المزامنة التلقائية", "أحدث إصدارات وورد وإكسل وبوربوينت مع تحديثات الميزات الجديدة شهرياً", "دعم كامل لقوالب العمل الاحترافية والتدقيق الإملائي باللغة العربية"], "where_to_use": ["أجهزة الكمبيوتر (Windows & Mac) والأجهزة اللوحية والهواتف الذكية"], "how_to_use": ["تسجيل الدخول في موقع portal.office.com وتحميل الحزمة وتثبيتها"], "activation_methods": "حساب مايكروسوفت رسمي خاص بك مع كلمة سر أولية تقوم بتغييرها بنفسك.", "step_by_step_activation": ["ادخل على الرابط الرسمي portal.office.com.", "سجل الدخول بالبريد الإلكتروني وكلمة المرور المسلمة لك.", "قم بتعيين كلمة سر جديدة خاصة بك فور الدخول الأول.", "اضغط على زر (Install Apps) لتحميل حزمة البرامج وتثبيتها على جهازك مباشرة."], "account_type": "حساب مايكروسوفت رسمي خاص", "delivery_format": "تسليم فوري ومباشر عبر واتساب فور تأكيد الدفع.", "support_info": "دعم فني وتثبيت عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_nordvpn','NordVPN Ultimate Security 1 Year','اشتراك نورد في بي إن للأمان (NordVPN) - سنة كاملة','security','نورد في بي إن (NordVPN)','security','#4687FF','linear-gradient(135deg, #1d4ed8 0%, #4687ff 50%, #93c5fd 100%)','NordVPN','assets/official_icons/nordvpn.svg',true,'ضمان كامل طوال السنة','ضمان استبدال رسمي معتمد طوال السنة.','سنة كاملة (12 شهر)',30,160,true,'{"usd": 11.0, "sar": 42.1, "yer_sanaa": 5896, "yer_aden": 22000}'::jsonb,'تصفح آمن ومحمي 100%، وتشفير عسكري لبياناتك، وفتح كافة المواقع والخدمات المحجوبة بأكثر من 6000 سيرفر عالمي فائق السرعة.','{"raw_description_ar": "الخدمة الأقوى عالمياً في حماية الخصوصية وتأمين الاتصال، تدعم تشغيل الألعاب والبث بجودة 4K دون أي بطء أو انقطاع.", "features": ["تشفير عسكري متقدم وحماية من التتبع والمواقع الضارة وباب الثغرات", "سيرفرات فائقة السرعة تدعم بروتوكول NordLynx الثوري للألعاب والبث", "يعمل على أنظمة Windows و Mac و iOS و Android والشاشات وأجهزة الراوتر", "ميزة حماية التهديدات المدمجة Threat Protection لحظر الإعلانات والبرمجيات الخبيثة"], "where_to_use": ["تطبيق NordVPN الرسمي على كافة أجهزتك الذكية"], "how_to_use": ["اختيار الدولة المراد الاتصال بها والضغط على Connect بنقرة زر واحدة"], "activation_methods": "حساب بريميوم رسمي مفعل جاهز للتسليم الفوري.", "step_by_step_activation": ["حمل تطبيق NordVPN الرسمي على جهازك.", "سجل الدخول بالبريد الإلكتروني وكلمة المرور المسلمة لك.", "اختر الدولة واضغط اتصال (Quick Connect) واستمتع بحرية التصفح بأمان."], "account_type": "حساب بريميوم مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_expressvpn','ExpressVPN Ultra Fast 1 Year','اشتراك إكسبريس في بي إن (ExpressVPN) - سنة كاملة','security','إكسبريس في بي إن (ExpressVPN)','security','#DA291C','linear-gradient(135deg, #7c140d 0%, #b21e14 50%, #da291c 100%)','ExpressVPN','assets/official_icons/expressvpn.svg',true,'ضمان سنة كاملة','ضمان استبدال معتمد طوال المدة.','سنة كاملة (12 شهر)',25,140,true,'{"usd": 12.0, "sar": 45.9, "yer_sanaa": 6432, "yer_aden": 24000}'::jsonb,'سيرفرات فائقة السرعة في 105 دولة، تشفير متقدم 256-bit، وبروتوكول Lightway الحصري لتجاوز الحجب الصارم في أصعب البيئات.','{"raw_description_ar": "الخيار الأول لمن يبحث عن أقصى سرعة وثبات في الاتصال وفتح المنصات والبثوث العالمية بدون أي تقطيع.", "features": ["سيرفرات منتشرة في أكثر من 105 دول حول العالم", "بروتوكول Lightway الحصري فائق السرعة والأمان وخفة الوزن", "سياسة صارمة لمنع تسجيل السجلات والأنشطة (No-Logs Policy)", "سهولة الاستخدام بنقرة زر واحدة وتوافق مع كافة الأنظمة"], "where_to_use": ["الهواتف والكمبيوتر والشاشات الذكية"], "how_to_use": ["إدخال كود التنشيط Activation Code في التطبيق"], "activation_methods": "كود تنشيط رسمي أصلي أو حساب مفعل جاهز.", "step_by_step_activation": ["حمل تطبيق ExpressVPN على جهازك.", "ألصق كود التنشيط المسلم لك في خانة Activation Code.", "اتصل فوراً بأي دولة في العالم بسرعات قياسية."], "account_type": "اشتراك بريميوم مفعل", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_protonvpn','ProtonVPN Plus Swiss Privacy 1 Year','اشتراك بروتون في بي إن السويسري (ProtonVPN Plus)','security','بروتون في بي إن (ProtonVPN)','security','#6D4AFF','linear-gradient(135deg, #371b8f 0%, #522ec4 50%, #6d4aff 100%)','ProtonVPN','assets/official_icons/protonvpn.svg',true,'ضمان سنة كاملة','ضمان استبدال معتمد.','سنة كاملة (12 شهر)',20,95,true,'{"usd": 10.0, "sar": 38.3, "yer_sanaa": 5360, "yer_aden": 20000}'::jsonb,'أعلى معايير الخصوصية المشفرة تحت حماية القوانين السويسرية الصارمة مع ميزة التوجيه الآمن Secure Core وسرعات 10Gbps.','{"raw_description_ar": "الشبكة السويسرية الآمنة المصممة خصيصاً للمدافعين عن الخصوصية والمستخدمين الذين يطلبون أقصى درجات السرية والتشفير.", "features": ["خوادم مشفرة تحت الأرض في سويسرا بنظام التوجيه المزدوج Secure Core", "سرعات فائقة تصل إلى 10Gbps مع ميزة VPN Accelerator", "حماية NetShield المتقدمة لمنع الإعلانات وبرمجيات التجسس", "تشفير AES-256 مدعوم بالقوانين السويسرية الأكثر صرامة في العالم"], "where_to_use": ["كافة أنظمة التشغيل Windows و Mac و Linux و iOS و Android"], "how_to_use": ["تسجيل الدخول والاتصال بالخادم السويسري أو أي خادم عالمي"], "activation_methods": "حساب رسمي مفعل باشتراك Plus.", "step_by_step_activation": ["سجل دخولك في تطبيق ProtonVPN بالبيانات المسلمة.", "اختر Secure Core أو أي دولة واتصل بأمان مطلق."], "account_type": "حساب بريميوم رسمي", "delivery_format": "تسليم فوري عبر واتساب.", "support_info": "دعم فني عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_kaspersky','Kaspersky Total Security 1 Device 1 Year','حماية كاسبرسكي توتال سيكيورتي (Kaspersky Total Security)','security','كاسبرسكي (Kaspersky)','security','#00A88E','linear-gradient(135deg, #005c4e 0%, #00a88e 50%, #5eead4 100%)','Kaspersky','assets/official_icons/kaspersky.svg',true,'ضمان رسمي كامل سنة كاملة','ضمان أصلي معتمد من سيرفرات كاسبرسكي الرسمية طوال السنة.','سنة كاملة (12 شهر)',35,140,true,'{"usd": 7.0, "sar": 26.8, "yer_sanaa": 3752, "yer_aden": 14000}'::jsonb,'درع الحماية الشامل ضد الفيروسات وبرامج الفدية والتجسس وحماية المعاملات البنكية ومكافحة الاختراق مع فحص دائم وفوري.','{"raw_description_ar": "البرنامج الأفضل عالمياً لحماية الكمبيوتر والهاتف من كافة التهديدات الرقمية والاختراقات الخبيثة وتأمين بيانات البطاقات والمدفوعات الإلكترونية.", "features": ["مكافحة فيروسات فورية وشاملة تفحص الملفات والروابط المشبوهة في أجزاء من الثانية", "حماية المعاملات والمدفوعات الإلكترونية ومواقع البنوك عبر متصفح Safe Money المشفر", "أداة متقدمة لتنظيف وتسريع الجهاز وحذف الملفات المؤقتة وبقايا البرامج", "جدار ناري ذكي ومكافحة برامج الفدية المشفرة وتأمين كاميرا الويب من التجسس"], "where_to_use": ["الكمبيوتر المكتبي PC واللابتوب والهواتف الذكية"], "how_to_use": ["إدخال كود التفعيل الرقمي المكون من 20 رمزاً في برنامج كاسبرسكي"], "activation_methods": "كود تفعيل رقمي أصلي (Retail Key) يرتبط بحسابك في My Kaspersky.", "step_by_step_activation": ["حمل برنامج كاسبرسكي الرسمي من الموقع الرسمي my.kaspersky.com.", "افتح البرنامج واضغط على خانة إدخال رمز التنشيط (Enter activation code).", "ألصق الكود المكون من 20 رمزاً واضغط تفعيل (Activate).", "سيظهر لك التنشيط بنجاح مع ظهور مدة 365 يوماً حماية كاملة."], "account_type": "مفتاح ترخيص رقمي رسمي", "delivery_format": "تسليم فوري ومباشر عبر واتساب فور تأكيد الدفع.", "support_info": "دعم فني وإرشادات تثبيت عبر واتساب 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;

COMMIT;

NOTIFY pgrst, 'reload schema';

SELECT
  (SELECT count(*) FROM public.products) AS products_count,
  (SELECT count(*) FROM public.categories) AS categories_count,
  (SELECT count(*) FROM public.payment_methods) AS payment_methods_count,
  (SELECT count(*) FROM public.store_schema_migrations) AS migrations_count;
