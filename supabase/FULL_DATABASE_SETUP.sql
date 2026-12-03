-- ============================================================================

-- Al-Jahfali Digital Solutions â€” Cloud-Safe One-Click Supabase Database Setup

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
    INSERT INTO public.notifications(user_id,title,body,link) VALUES(p_order.user_id,'ØªØ­Ø¯ÙŠØ« Ø­Ø§Ù„Ø© Ø§Ù„Ø·Ù„Ø¨',
      'ØªÙ… ØªØ­Ø¯ÙŠØ« Ø­Ø§Ù„Ø© Ø·Ù„Ø¨Ùƒ '||p_order.id||'. ÙŠÙ…ÙƒÙ†Ùƒ Ø§Ù„Ø§Ø·Ù„Ø§Ø¹ Ø¹Ù„Ù‰ Ø§Ù„ØªÙØ§ØµÙŠÙ„ Ù…Ù† Ø­Ø³Ø§Ø¨Ùƒ.','account.html#orders');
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
  INSERT INTO public.notifications(user_id,title,body,link) VALUES(o.user_id,'ØªÙ… ØªÙØ¹ÙŠÙ„ Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ','ØªÙ… ØªØ³Ø¬ÙŠÙ„ ØªÙØ¹ÙŠÙ„ Ø§Ø´ØªØ±Ø§ÙƒÙƒ. Ø±Ø§Ø¬Ø¹ ØªØ§Ø±ÙŠØ® Ø§Ù„Ø§Ù†ØªÙ‡Ø§Ø¡ Ù…Ù† Ø­Ø³Ø§Ø¨Ùƒ.','account.html#subscriptions');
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
  INSERT INTO public.notifications(user_id,title,body,link) VALUES(s.user_id,'ØªÙ… Ø§Ø³ØªÙ„Ø§Ù… Ø·Ù„Ø¨ Ø§Ù„ØªØ¬Ø¯ÙŠØ¯','Ø·Ù„Ø¨ Ø§Ù„ØªØ¬Ø¯ÙŠØ¯ Ù…Ø­ÙÙˆØ¸ØŒ ÙˆÙŠØ­ØªØ§Ø¬ Ø·Ù„Ø¨ Ø´Ø±Ø§Ø¡ ÙˆØ¯ÙØ¹ Ø¬Ø¯ÙŠØ¯ Ù‚Ø¨Ù„ Ø§Ù„ØªÙ…Ø¯ÙŠØ¯.','account.html#subscriptions');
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
      VALUES(s.user_id,'Ø§Ù‚ØªØ±Ø¨ Ø§Ù†ØªÙ‡Ø§Ø¡ Ø§Ø´ØªØ±Ø§ÙƒÙƒ',s.product_title||' â€” Ø±Ø§Ø¬Ø¹ ØªØ§Ø±ÙŠØ® Ø§Ù„Ø§Ù†ØªÙ‡Ø§Ø¡ ÙˆØ§Ø·Ù„Ø¨ Ø§Ù„ØªØ¬Ø¯ÙŠØ¯ Ù…Ù† Ø­Ø³Ø§Ø¨Ùƒ.','account.html#subscriptions','expiry:'||s.id||':'||s.expires_at::text)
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

INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('ai', 'Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ', 'Ø§Ø´ØªØ±Ø§ÙƒØ§Øª Ø£Ø¯ÙˆØ§Øª Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ ÙˆØ§Ù„Ø¨Ø±Ù…Ø¬Ø©', 1, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('design', 'Ø§Ù„ØªØµÙ…ÙŠÙ… ÙˆØ§Ù„Ù…ÙˆÙ†ØªØ§Ø¬', 'Ø£Ø¯ÙˆØ§Øª Ø§Ù„ØªØµÙ…ÙŠÙ… ÙˆØ§Ù„Ø¬Ø±Ø§ÙÙŠÙƒ ÙˆØ§Ù„ÙÙŠØ¯ÙŠÙˆ', 2, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('media', 'Ø§Ù„ØªØ±ÙÙŠÙ‡ ÙˆØ§Ù„ØµÙˆØªÙŠØ§Øª', 'Ù…Ù†ØµØ§Øª Ø§Ù„Ø¨Ø« ÙˆØ§Ù„Ù…ÙˆØ³ÙŠÙ‚Ù‰ ÙˆØ§Ù„Ù…Ø­ØªÙˆÙ‰', 3, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('productivity', 'Ø§Ù„Ø¥Ù†ØªØ§Ø¬ÙŠØ© ÙˆØ§Ù„Ø¹Ù…Ù„', 'Ø£Ø¯ÙˆØ§Øª Ø§Ù„Ù…ÙƒØªØ¨ ÙˆØ§Ù„ØªÙ†Ø¸ÙŠÙ… ÙˆØ§Ù„ØªØ¹Ù„Ù…', 4, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('software', 'Ø£Ù†Ø¸Ù…Ø© ÙˆØ¨Ø±Ø§Ù…Ø¬', 'ØªØ±Ø§Ø®ÙŠØµ ÙˆÙŠÙ†Ø¯ÙˆØ² ÙˆØ£ÙˆÙÙŠØ³ Ø§Ù„Ø£ØµÙ„ÙŠØ©', 5, true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.categories(id, name, description, sort_order, is_active) VALUES('security', 'Ø§Ù„Ø­Ù…Ø§ÙŠØ© ÙˆVPN', 'Ø¨Ø±Ø§Ù…Ø¬ Ø§Ù„Ø­Ù…Ø§ÙŠØ© ÙˆØ§Ù„Ø´Ø¨ÙƒØ§Øª Ø§Ù„Ø§ÙØªØ±Ø§Ø¶ÙŠØ©', 6, true) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_jawali', 'Ù…Ø­ÙØ¸Ø© Ø¬ÙˆØ§Ù„ÙŠ', 'assets/wallet_icons/jawali.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± Ù…Ø­ÙØ¸Ø© Ø¬ÙˆØ§Ù„ÙŠ Ø«Ù… Ø£Ø±ÙÙ‚ Ø±Ù‚Ù… Ø§Ù„Ø¹Ù…Ù„ÙŠØ© ÙˆØµÙˆØ±Ø© Ø§Ù„Ø³Ù†Ø¯.', true, 1) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_kuraimi', 'Ø¨Ù†Ùƒ Ø§Ù„ÙƒØ±ÙŠÙ…ÙŠ (ÙƒØ±ÙŠÙ…ÙŠ Ø¬ÙˆØ§Ù„ / Ø­Ø§Ø³Ø¨)', 'assets/wallet_icons/kuraimi.webp', 'bank_transfer', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± ÙƒØ±ÙŠÙ…ÙŠ Ø¬ÙˆØ§Ù„ Ø£Ùˆ Ø®Ø¯Ù…Ø© Ø­Ø§Ø³Ø¨ ÙˆØªØ£ÙƒØ¯ Ù…Ù† Ù…Ø·Ø§Ø¨Ù‚Ø© Ø§Ø³Ù… Ø§Ù„Ù…Ø³ØªÙÙŠØ¯.', true, 2) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_jaib', 'Ù…Ø­ÙØ¸Ø© Ø¬ÙŠØ¨', 'assets/wallet_icons/jaib.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± Ù…Ø­ÙØ¸Ø© Ø¬ÙŠØ¨ Ø«Ù… Ø£Ø±Ø³Ù„ ØµÙˆØ±Ø© Ø§Ù„Ø³Ù†Ø¯ Ù„Ù„Ù…Ø±Ø§Ø¬Ø¹Ø©.', true, 3) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_floosak', 'Ù…Ø­ÙØ¸Ø© ÙÙ„ÙˆØ³Ùƒ', 'assets/wallet_icons/floosak.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± ÙÙ„ÙˆØ³Ùƒ ÙˆØ£Ø±ÙÙ‚ Ø±Ù‚Ù… Ø§Ù„Ø¹Ù…Ù„ÙŠØ©.', true, 4) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_onecash', 'Ù…Ø­ÙØ¸Ø© ÙˆÙ† ÙƒØ§Ø´', 'assets/wallet_icons/onecash.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± ÙˆÙ† ÙƒØ§Ø´ Ø«Ù… Ø£Ø±ÙÙ‚ Ø§Ù„Ø³Ù†Ø¯.', true, 5) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_cash', 'Ù…Ø­ÙØ¸Ø© ÙƒØ§Ø´', 'assets/wallet_icons/cash.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± Ù…Ø­ÙØ¸Ø© ÙƒØ§Ø´ ÙˆØªØ£ÙƒØ¯ Ù…Ù† Ø§Ù„Ø§Ø³Ù….', true, 6) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_sabacash', 'Ù…Ø­ÙØ¸Ø© Ø³Ø¨Ø£ ÙƒØ§Ø´', 'assets/wallet_icons/sabacash.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± Ø³Ø¨Ø£ ÙƒØ§Ø´ ÙˆØ£Ø±ÙÙ‚ Ø±Ù‚Ù… Ø§Ù„Ø¹Ù…Ù„ÙŠØ©.', true, 7) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_pyes', 'Ù…Ø­ÙØ¸Ø© Ø¨ÙŠØ³ (PYes)', 'assets/wallet_icons/pyes.webp', 'wallet', 'Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¹Ø¨Ø± Ù…Ø­ÙØ¸Ø© Ø¨ÙŠØ³ Ø«Ù… Ø£Ø±ÙÙ‚ Ø§Ù„Ø³Ù†Ø¯.', true, 8) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payment_methods(id, name, logo, type, recipient_name, account_number, currencies, instructions, is_active, sort_order) VALUES('pm_remit', 'Ø­ÙˆØ§Ù„Ø§Øª Ù…Ø§Ù„ÙŠØ© (Ø§Ù„Ù†Ø¬Ù… / Ø§Ù„Ø§Ù…ØªÙŠØ§Ø² / Ø§Ù„Ø­Ø²Ù…ÙŠ)', 'assets/wallet_icons/remittance.svg', 'remittance', 'Ù…Ø­Ù…Ø¯ Ø¹Ù„ÙŠ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ', '782611415', ARRAY['yer_sanaa','yer_aden','sar','usd'], 'Ø­ÙˆÙ‘Ù„ Ø¨Ø§Ø³Ù… Ø§Ù„Ù…Ø³ØªÙÙŠØ¯ Ø§Ù„ÙƒØ§Ù…Ù„ ÙˆØ£Ø±ÙÙ‚ Ø±Ù‚Ù… Ø§Ù„Ø­ÙˆØ§Ù„Ø© ÙˆØµÙˆØ±Ø© Ø§Ù„Ø¥Ø´Ø¹Ø§Ø±.', true, 9) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.store_settings(key, value) VALUES('exchange_rates', '{"sanaa":536,"sar":3.75,"aden":2000}'::jsonb) ON CONFLICT (key) DO NOTHING;

INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_plus','ChatGPT Plus 1 Month Official Subscription','Ø§Ø´ØªØ±Ø§Ùƒ Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ Ø¨Ù„Ø³ (ChatGPT Plus) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','chatgpt','Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ (ChatGPT & OpenAI)','ai','#10A37F','linear-gradient(135deg, #053b2e 0%, #0c6b53 50%, #10a37f 100%)','ChatGPT Plus','assets/official_icons/openai.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ (30 ÙŠÙˆÙ…)','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ø±Ø³Ù…ÙŠ ÙˆØªØ¹ÙˆÙŠØ¶ ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ 30 ÙŠÙˆÙ…Ø§Ù‹ ÙÙŠ Ø­Ø§Ù„ Ø­Ø¯ÙˆØ« Ø£ÙŠ ØªÙˆÙ‚Ù Ø£Ùˆ Ø®Ù„Ù„.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',50,185,true,'{"usd": 12.0, "sar": 45.9, "yer_sanaa": 6432, "yer_aden": 24000}'::jsonb,'ÙˆØµÙˆÙ„ Ø±Ø³Ù…ÙŠ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ø£Ù‚ÙˆÙ‰ Ù†Ù…Ø§Ø°Ø¬ GPT-4o Ùˆ Canvas Ù…Ø¹ ØªÙˆÙ„ÙŠØ¯ Ø§Ù„ØµÙˆØ± DALL-E 3 ÙˆØªØ­Ù„ÙŠÙ„ Ø§Ù„Ù…Ù„ÙØ§Øª ÙˆØ§Ù„ÙˆØ¶Ø¹ Ø§Ù„ØµÙˆØªÙŠ Ø§Ù„Ù…ØªÙ‚Ø¯Ù….','{"raw_description_ar": "Ø§Ø´ØªØ±Ø§Ùƒ Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ Ø¨Ù„Ø³ Ø§Ù„Ø±Ø³Ù…ÙŠ ÙŠÙ…Ù†Ø­Ùƒ ÙˆØµÙˆÙ„Ø§Ù‹ Ù…Ù…ÙŠØ²Ø§Ù‹ ÙˆØ³Ø±ÙŠØ¹Ø§Ù‹ Ù„Ø£Ø­Ø¯Ø« Ù†Ù…Ø§Ø°Ø¬ OpenAI Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ù…Ø¹ Ø£ÙˆÙ„ÙˆÙŠØ© Ø§Ù„ÙˆØµÙˆÙ„ Ø£Ø«Ù†Ø§Ø¡ Ø£ÙˆÙ‚Ø§Øª Ø§Ù„Ø°Ø±ÙˆØ© ÙˆØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ.", "features": ["ÙˆØµÙˆÙ„ Ø±Ø³Ù…ÙŠ ÙˆÙÙˆØ±ÙŠ Ù„Ù†Ù…Ø§Ø°Ø¬ GPT-4o Ùˆ GPT-4 Ùˆ Canvas Ø§Ù„Ù…Ø®ØµØµØ© Ù„Ù„Ø¨Ø±Ù…Ø¬Ø© ÙˆØ§Ù„ÙƒØªØ§Ø¨Ø©", "ØªÙˆÙ„ÙŠØ¯ ÙˆØªØ¹Ø¯ÙŠÙ„ Ø§Ù„ØµÙˆØ± Ø¨Ø¯Ù‚Ø© ÙØ§Ø¦Ù‚Ø© ÙˆØ§Ø­ØªØ±Ø§ÙÙŠØ© Ø¹Ø¨Ø± DALL-E 3", "ØªØ­Ù„ÙŠÙ„ Ù…Ø³ØªÙ†Ø¯Ø§Øª Ø§Ù„Ø¹Ù…Ù„ ÙˆÙ…Ù„ÙØ§Øª PDF ÙˆØ¬Ø¯Ø§ÙˆÙ„ Ø¨ÙŠØ§Ù†Ø§Øª Excel Ø§Ù„Ù…ØªÙ‚Ø¯Ù…Ø©", "Ø§Ù„ÙˆØ¶Ø¹ Ø§Ù„ØµÙˆØªÙŠ Ø§Ù„Ù…ØªÙ‚Ø¯Ù… Advanced Voice Mode Ù„Ù„Ù…Ø­Ø§Ø¯Ø«Ø§Øª Ø§Ù„Ø·Ø¨ÙŠØ¹ÙŠØ© Ø§Ù„Ø­ÙŠØ©", "Ø¥Ù†Ø´Ø§Ø¡ ÙˆØ§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ø±ÙˆØ¨ÙˆØªØ§Øª Ø§Ù„Ù…Ø®ØµØµØ© Custom GPTs Ù…Ù† Ù…ØªØ¬Ø± OpenAI"], "where_to_use": ["Ù…ØªØµÙØ­ Ø§Ù„Ø¥Ù†ØªØ±Ù†Øª chatgpt.com Ø¹Ù„Ù‰ Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ù…Ø­Ù…ÙˆÙ„", "ØªØ·Ø¨ÙŠÙ‚ ChatGPT Ø§Ù„Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ Ø£Ù†Ø¸Ù…Ø© Ø§Ù„Ù‡ÙˆØ§ØªÙ Ø§Ù„Ø°ÙƒÙŠØ© iOS Ùˆ Android", "ØªØ·Ø¨ÙŠÙ‚ Ø³Ø·Ø­ Ø§Ù„Ù…ÙƒØªØ¨ Ø§Ù„Ø±Ø³Ù…ÙŠ Ù„Ø£Ù†Ø¸Ù…Ø© Windows Ùˆ macOS"], "how_to_use": ["Ø¥Ø¯Ø®Ø§Ù„ Ø§Ù„Ø£ÙˆØ§Ù…Ø± Ø§Ù„Ù…ØªÙ‚Ø¯Ù…Ø© Ù„ØªØ­Ù„ÙŠÙ„ Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª ÙˆØ§Ù„Ø£Ø¨Ø­Ø§Ø« ÙˆÙƒØªØ§Ø¨Ø© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ©", "Ø±ÙØ¹ Ø§Ù„Ù…Ø³ØªÙ†Ø¯Ø§Øª Ù„ØªÙ„Ø®ÙŠØµÙ‡Ø§ ÙˆØ§Ø³ØªØ®Ø±Ø§Ø¬ Ø§Ù„Ø£ÙÙƒØ§Ø± Ø§Ù„Ø±Ø¦ÙŠØ³ÙŠØ© Ù…Ù†Ù‡Ø§ Ø¨Ø¯Ù‚Ø©", "Ø§Ù„Ù…Ø­Ø§Ø¯Ø«Ø© Ø§Ù„ØµÙˆØªÙŠØ© Ø§Ù„ØªÙØ§Ø¹Ù„ÙŠØ© Ø§Ù„Ù…Ø¨Ø§Ø´Ø±Ø© Ù„Ù„Ø§Ø³ØªØ´Ø§Ø±Ø§Øª ÙˆØªØ±Ø¬Ù…Ø© Ø§Ù„Ù„ØºØ§Øª"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ø¬Ø§Ù‡Ø² ÙˆØ®Ø§Øµ Ø¨Ùƒ Ù„Ù„ØªØ³Ù„ÙŠÙ… Ø§Ù„ÙÙˆØ±ÙŠ (Ø¨Ø±ÙŠØ¯ | ÙƒÙ„Ù…Ø© Ø³Ø± | ÙƒÙˆØ¯ ØªÙˆØ«ÙŠÙ‚ 2FA)ØŒ Ø£Ùˆ ØªØ±Ù‚ÙŠØ© Ù…Ø¨Ø§Ø´Ø±Ø© Ù„Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø­Ø³Ø§Ø¨ (Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ±) ÙÙˆØ± Ø¥ØªÙ…Ø§Ù… Ø§Ù„Ø·Ù„Ø¨.", "Ø§ÙØªØ­ Ù…ÙˆÙ‚Ø¹ chatgpt.com Ø£Ùˆ Ø§Ù„ØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ø±Ø³Ù…ÙŠ ÙˆØ§Ø¶ØºØ· ØªØ³Ø¬ÙŠÙ„ Ø§Ù„Ø¯Ø®ÙˆÙ„.", "Ø£Ø¯Ø®Ù„ Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ±ØŒ ÙˆØ£Ø¯Ø®Ù„ ÙƒÙˆØ¯ Ø§Ù„ØªØ­Ù‚Ù‚ 2FA Ø¥Ø°Ø§ Ø·ÙÙ„Ø¨ Ù…Ù†Ùƒ.", "ØªØ£ÙƒØ¯ Ù…Ù† Ø¸Ù‡ÙˆØ± Ø´Ø§Ø±Ø© (ChatGPT Plus) Ø£Ø¹Ù„Ù‰ Ø§Ù„Ø´Ø§Ø´Ø© ÙˆØ§Ø¨Ø¯Ø£ Ø§Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… ÙÙˆØ±Ø§Ù‹.", "ÙŠÙÙØ¶Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ù„Ù„Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª ÙˆØªØ­Ø¯ÙŠØ« ÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± Ù„Ø¶Ù…Ø§Ù† Ø£Ù…Ø§Ù† Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ."], "account_type": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¨Ø§Ù„ÙƒØ§Ù…Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… Ù…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙÙˆØ± ØªØ£ÙƒÙŠØ¯ Ø§Ù„ØªØ­ÙˆÙŠÙ„.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ù…Ø¨Ø§Ø´Ø± Ø¹Ù„Ù‰ Ù…Ø¯Ø§Ø± Ø§Ù„Ø³Ø§Ø¹Ø© Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415 (Ù…Ø­Ù…Ø¯ Ø§Ù„Ø¬Ø­ÙÙ„ÙŠ)."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_pro','ChatGPT Pro High Compute 1 Month','Ø¨Ø§Ù‚Ø© Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ Ø¨Ø±Ùˆ (ChatGPT Pro) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','chatgpt','Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ (ChatGPT & OpenAI)','ai','#0F172A','linear-gradient(135deg, #090d16 0%, #1e293b 50%, #334155 100%)','ChatGPT Pro','assets/official_icons/openai.svg',true,'Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ù„Ø­Ø³Ø§Ø¨Ø§Øª Ø§Ù„Ø¨Ø±Ùˆ Ø§Ù„Ø¹Ù„ÙŠØ§ Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',15,42,true,'{"usd": 85.0, "sar": 325.0, "yer_sanaa": 45560, "yer_aden": 170000}'::jsonb,'Ø§Ù„Ø¨Ø§Ù‚Ø© Ø§Ù„Ø£Ù‚ÙˆÙ‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„Ù„Ù…Ø·ÙˆØ±ÙŠÙ† ÙˆØ§Ù„Ø¨Ø§Ø­Ø«ÙŠÙ† Ù…Ø¹ ÙˆØµÙˆÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ù†Ù…Ø§Ø°Ø¬ Ø§Ù„Ø§Ø³ØªØ¯Ù„Ø§Ù„ Ø§Ù„Ø¹Ù…ÙŠÙ‚ o1 Pro Mode ÙˆØ£Ø¨Ø­Ø§Ø« Deep Research.','{"raw_description_ar": "Ø¨Ø§Ù‚Ø© Ø§Ù„Ù…Ø­ØªØ±ÙÙŠÙ† Ø§Ù„Ø¹Ù„ÙŠØ§ Ù…Ù† Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ ØªÙˆÙØ± 20 Ø¶Ø¹Ù Ù‚Ø¯Ø±Ø§Øª Ø¨Ø§Ù‚Ø© Plus Ø§Ù„Ø¹Ø§Ø¯ÙŠØ© Ù…Ø¹ Ø¯Ø¹Ù… ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ù†Ù…Ø§Ø°Ø¬ Ø§Ù„Ø§Ø³ØªØ¯Ù„Ø§Ù„ Ø§Ù„Ù…Ø¹Ù‚Ø¯Ø© ÙˆØ£Ø¨Ø­Ø§Ø« Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ø§Ù„Ø¹Ù…ÙŠÙ‚Ø©.", "features": ["ÙˆØµÙˆÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ø£Ù‚ÙˆÙ‰ Ù†Ù…Ø§Ø°Ø¬ Ø§Ù„Ø§Ø³ØªØ¯Ù„Ø§Ù„ o1 Pro Mode Ùˆ GPT-5", "ØªØ´ØºÙŠÙ„ Ø£Ø¨Ø­Ø§Ø« Ø¹Ù…ÙŠÙ‚Ø© ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© (Deep Research) ÙˆÙ…Ø¹Ø§Ù„Ø¬Ø© Ù…Ø¦Ø§Øª Ø§Ù„ØµÙØ­Ø§Øª", "Ù†Ø§ÙØ°Ø© Ø³ÙŠØ§Ù‚ Ø¹Ù…Ù„Ø§Ù‚Ø© ØªØµÙ„ Ø¥Ù„Ù‰ Ù…Ù„ÙŠÙˆÙ† ØªÙˆÙƒÙ† Ù„Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆØ§Ù„Ù…Ø´Ø§Ø±ÙŠØ¹ Ø§Ù„Ø¶Ø®Ù…Ø©", "Ø£ÙˆÙ„ÙˆÙŠØ© Ù…Ø¹Ø§Ù„Ø¬Ø© Ù…Ø·Ù„Ù‚Ø© ÙˆØ³Ø±Ø¹Ø© Ø­Ø³Ø§Ø¨ÙŠØ© Ø§Ø³ØªØ«Ù†Ø§Ø¦ÙŠØ© Ø¯ÙˆÙ† Ø£ÙŠ Ø§Ù†ØªØ¸Ø§Ø±"], "where_to_use": ["chatgpt.com ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Windows Ùˆ Mac Ùˆ iOS Ùˆ Android"], "how_to_use": ["Ø­Ù„ Ø§Ù„Ù…Ø¹Ø¶Ù„Ø§Øª Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ© ÙˆØ§Ù„Ø±ÙŠØ§Ø¶ÙŠØ© Ø§Ù„Ø¹Ù…ÙŠÙ‚Ø© ÙˆØªØ´ØºÙŠÙ„ Ø£Ø¨Ø­Ø§Ø« Ø§Ù„Ø³ÙˆÙ‚ Ø§Ù„Ù…Ø¤ØªÙ…ØªØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø±Ø³Ù…ÙŠ Ø¬Ø§Ù‡Ø² ÙˆÙ…Ø³ØªÙ‚Ù„ ØªÙ…Ø§Ù…Ø§Ù‹.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø¯Ø®ÙˆÙ„ Ù„Ù„Ø­Ø³Ø§Ø¨ Ø§Ù„Ø¨Ø±Ùˆ Ø§Ù„Ù…Ø®ØµØµ Ù„Ùƒ.", "Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¹Ø¨Ø± Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© chatgpt.com.", "Ø§Ø³ØªÙ…ØªØ¹ Ø¨ÙƒØ§Ù…Ù„ ØµÙ„Ø§Ø­ÙŠØ§Øª Pro ØºÙŠØ± Ø§Ù„Ù…Ø­Ø¯ÙˆØ¯Ø©."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø®Ø§Øµ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø®Ø§Øµ Ø¹Ù„Ù‰ Ù…Ø¯Ø§Ø± Ø§Ù„Ø³Ø§Ø¹Ø©."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_team','ChatGPT Business Team Workspace 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ Ù„Ù„ÙØ±Ù‚ ÙˆØ§Ù„Ø´Ø±ÙƒØ§Øª (ChatGPT Team)','chatgpt','Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ (ChatGPT & OpenAI)','ai','#0284C7','linear-gradient(135deg, #075985 0%, #0284c7 50%, #38bdf8 100%)','ChatGPT Team','assets/official_icons/openai.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ ÙØªØ±Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',25,90,true,'{"usd": 15.0, "sar": 57.5, "yer_sanaa": 8040, "yer_aden": 30000}'::jsonb,'Ù…Ø³Ø§Ø­Ø© Ø¹Ù…Ù„ Ø§Ø­ØªØ±Ø§ÙÙŠØ© Ù„Ù„Ø´Ø±ÙƒØ§Øª ÙˆÙØ±Ù‚ Ø§Ù„Ø¹Ù…Ù„ Ù…Ø¹ Ø³Ø±ÙŠØ© ØªØ§Ù…Ø© Ù„Ù„Ø¨ÙŠØ§Ù†Ø§Øª ÙˆØ¹Ø¯Ù… ØªØ¯Ø±ÙŠØ¨ Ø§Ù„Ù†Ù…Ø§Ø°Ø¬ Ø¹Ù„ÙŠÙ‡Ø§ ÙˆØ­Ø¯ÙˆØ¯ Ø±Ø³Ø§Ø¦Ù„ Ø£Ø¹Ù„Ù‰.','{"raw_description_ar": "Ù…Ø³Ø§Ø­Ø© Ø¹Ù…Ù„ Ù…Ø¤Ø³Ø³ÙŠØ© Ù…Ø®ØµØµØ© Ù„Ù„Ø´Ø±ÙƒØ§Øª ÙˆØ§Ù„Ù…ØµÙ…Ù…ÙŠÙ† ÙˆØ§Ù„Ù…Ø¨Ø±Ù…Ø¬ÙŠÙ† Ù…Ø¹ Ù…ÙŠØ²Ø§Øª Ø®ØµÙˆØµÙŠØ© Ù…ØªÙ‚Ø¯Ù…Ø© Ù„Ø¶Ù…Ø§Ù† Ø£Ù…Ø§Ù† Ù…Ù„ÙØ§ØªÙƒ ÙˆØ£ÙƒÙˆØ§Ø¯Ùƒ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ©.", "features": ["Ø¹Ø¯Ù… Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø¨ÙŠØ§Ù†Ø§ØªÙƒ Ø£Ùˆ Ù…Ø³ØªÙ†Ø¯Ø§ØªÙƒ ÙÙŠ ØªØ¯Ø±ÙŠØ¨ Ù†Ù…Ø§Ø°Ø¬ OpenAI Ø¥Ø·Ù„Ø§Ù‚Ø§Ù‹", "Ø­Ø¯ÙˆØ¯ Ø§Ø³ØªØ®Ø¯Ø§Ù… Ù…Ø¶Ø§Ø¹ÙØ© Ù…Ù‚Ø§Ø±Ù†Ø© Ø¨Ø§Ù„Ø­Ø³Ø§Ø¨ Ø§Ù„Ø¹Ø§Ø¯ÙŠ", "Ù…Ø´Ø§Ø±ÙƒØ© Ø§Ù„Ø±ÙˆØ¨ÙˆØªØ§Øª Ø§Ù„Ù…Ø®ØµØµØ© GPTs Ø¯Ø§Ø®Ù„ Ù…Ø³Ø§Ø­Ø© Ø§Ù„Ø¹Ù…Ù„ Ø¨Ø£Ù…Ø§Ù†", "Ù„ÙˆØ­Ø© Ø¥Ø¯Ø§Ø±Ø© Ù…ØªÙƒØ§Ù…Ù„Ø© Ù„Ù…ØªØ§Ø¨Ø¹Ø© ØµÙ„Ø§Ø­ÙŠØ§Øª Ø§Ù„Ø£Ø¹Ø¶Ø§Ø¡"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª ChatGPT"], "how_to_use": ["Ø¥Ø¯Ø§Ø±Ø© Ù…Ù‡Ø§Ù… Ø§Ù„ÙØ±ÙŠÙ‚ ÙˆØ§Ù„ØªØ¹Ø§ÙˆÙ† Ø¹Ù„Ù‰ Ø§Ù„Ù…Ø³ØªÙ†Ø¯Ø§Øª ÙˆØ§Ù„ØªØ­Ù„ÙŠÙ„Ø§Øª"], "activation_methods": "Ø¯Ø¹ÙˆØ© Ø¨Ø±ÙŠØ¯ Ø±Ø³Ù…ÙŠ Ù„Ù„Ø§Ù†Ø¶Ù…Ø§Ù… Ø¥Ù„Ù‰ Ù…Ø³Ø§Ø­Ø© Ø§Ù„Ø¹Ù…Ù„ Workspace Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ Ù„Ø¥Ø±Ø³Ø§Ù„ Ø¯Ø¹ÙˆØ© Ø§Ù„Ø§Ù†Ø¶Ù…Ø§Ù….", "Ø§ÙØªØ­ Ø±Ø³Ø§Ù„Ø© Ø§Ù„Ø¯Ø¹ÙˆØ© ÙÙŠ Ø¨Ø±ÙŠØ¯Ùƒ ÙˆØ§Ø¶ØºØ· Ù‚Ø¨ÙˆÙ„ Join Workspace.", "ØªÙ…ØªØ¹ Ø¨ÙƒØ§ÙØ© Ù…Ù…ÙŠØ²Ø§Øª Ø¨Ø§Ù‚Ø© Team ÙÙˆØ±Ø§Ù‹."], "account_type": "Ù…Ø³Ø§Ø­Ø© Ø¹Ù…Ù„ ØªØ¬Ø§Ø±ÙŠØ©", "delivery_format": "ØªØ³Ù„ÙŠÙ… Ø¹Ø¨Ø± Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_chatgpt_go','ChatGPT Go Shared Plan Budget 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ Ø¬Ùˆ Ø§Ù„Ø§Ù‚ØªØµØ§Ø¯ÙŠ (ChatGPT Go)','chatgpt','Ø´Ø§Øª Ø¬ÙŠ Ø¨ÙŠ ØªÙŠ (ChatGPT & OpenAI)','ai','#0D9488','linear-gradient(135deg, #115e59 0%, #0d9488 50%, #2dd4bf 100%)','ChatGPT Go','assets/official_icons/openai.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙÙˆØ±ÙŠ Ø¹Ù†Ø¯ Ø­Ø¯ÙˆØ« Ø£ÙŠ Ø¹Ø§Ø¦Ù‚.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',40,310,true,'{"usd": 3.9, "sar": 14.9, "yer_sanaa": 2090, "yer_aden": 7800}'::jsonb,'Ø®ÙŠØ§Ø± Ø§Ù‚ØªØµØ§Ø¯ÙŠ ÙØ§Ø¦Ù‚ Ø§Ù„Ù‚ÙˆØ© Ù„Ù„Ø·Ù„Ø§Ø¨ ÙˆØ§Ù„Ù…Ø¨ØªØ¯Ø¦ÙŠÙ† Ù„Ù„Ø§Ø³ØªÙØ§Ø¯Ø© Ù…Ù† Ù…Ù…ÙŠØ²Ø§Øª GPT-4o ÙˆØªÙ„Ø®ÙŠØµ Ø§Ù„Ø¯Ø±ÙˆØ³ ÙˆØ­Ù„ Ø§Ù„Ù…Ø³Ø§Ø¦Ù„ Ø¨Ø£Ù‚Ù„ ØªÙƒÙ„ÙØ©.','{"raw_description_ar": "Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„Ø§Ù‚ØªØµØ§Ø¯ÙŠ Ø§Ù„Ù…Ø«Ø§Ù„ÙŠ Ù„Ù„Ø·Ù„Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø§Ø­Ø«ÙŠÙ† ÙŠÙ…Ù†Ø­Ùƒ ØªØ¬Ø±Ø¨Ø© Ø°ÙƒØ§Ø¡ Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ø­Ø¯ÙŠØ«Ø© Ø¨Ø³Ø¹Ø± Ø±Ù…Ø²ÙŠ Ø¬Ø¯Ø§Ù‹ ÙˆÙ…Ù†Ø§Ø³Ø¨ Ù„Ù„Ø¬Ù…ÙŠØ¹.", "features": ["ÙˆØµÙˆÙ„ Ù„Ù†Ù…Ø§Ø°Ø¬ GPT-4o Ø§Ù„Ø³Ø±ÙŠØ¹Ø©", "Ø­Ù„ Ø§Ù„ÙˆØ§Ø¬Ø¨Ø§Øª Ø§Ù„Ù…Ø¯Ø±Ø³ÙŠØ© ÙˆØ§Ù„Ø¬Ø§Ù…Ø¹ÙŠØ© ÙˆØ§Ù„Ù…Ø³Ø§Ø¦Ù„ Ø§Ù„Ø­Ø³Ø§Ø¨ÙŠØ©", "ØªØ±Ø¬Ù…Ø© ÙˆØªÙ„Ø®ÙŠØµ Ø§Ù„Ù†ØµÙˆØµ ÙˆÙ…Ù‚Ø§Ù„Ø§Øª Ø§Ù„Ø£Ø¨Ø­Ø§Ø«", "ØªÙˆÙ„ÙŠØ¯ Ø§Ù„Ø£ÙÙƒØ§Ø± ÙˆØ§Ù„Ù…Ø³Ø§Ø¹Ø¯Ø© ÙÙŠ ÙƒØªØ§Ø¨Ø© Ø§Ù„Ù…Ù‚Ø§Ù„Ø§Øª"], "where_to_use": ["Ø§Ù„Ù…ØªØµÙØ­ ÙˆØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ù‡Ø§ØªÙ Ø§Ù„Ø±Ø³Ù…ÙŠ"], "how_to_use": ["Ø·Ø±Ø­ Ø§Ù„Ø£Ø³Ø¦Ù„Ø© ÙˆÙ…Ø³Ø§Ø¹Ø¯Ø© Ø§Ù„Ù…Ø°Ø§ÙƒØ±Ø© ÙˆØ§Ù„ØªØ±Ø¬Ù…Ø© Ø§Ù„ÙŠÙˆÙ…ÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¬Ø§Ù‡Ø² Ù…ÙØ¹Ù„ Ù…Ø³Ø¨Ù‚Ø§Ù‹ Ù„Ù„ØªØ³Ù„ÙŠÙ… Ø§Ù„Ù…Ø¨Ø§Ø´Ø±.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø§Ù„Ø¨Ø±ÙŠØ¯ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± ÙÙˆØ± Ø§Ù„Ø¯ÙØ¹.", "Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¥Ù„Ù‰ chatgpt.com.", "Ø§Ø¨Ø¯Ø£ Ù…Ø­Ø§Ø¯Ø«Ø§ØªÙƒ ÙˆØ£Ø¨Ø­Ø§Ø«Ùƒ ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø²", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_claude_pro','Claude Pro 3.5 Sonnet 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ ÙƒÙ„ÙˆØ¯ Ø¨Ø±Ùˆ ÙˆØªÙˆÙƒÙ†Ø§Øª (Claude 3.5 Sonnet Pro)','claude','Ø£Ù†Ø«Ø±ÙˆØ¨ÙŠÙƒ ÙƒÙ„ÙˆØ¯ (Claude AI)','ai','#D97706','linear-gradient(135deg, #78350f 0%, #b45309 50%, #d97706 100%)','Claude Pro','assets/official_icons/anthropic.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø© (30 ÙŠÙˆÙ…)','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',35,120,true,'{"usd": 13.0, "sar": 49.8, "yer_sanaa": 6968, "yer_aden": 26000}'::jsonb,'Ø§Ù„Ù†Ù…ÙˆØ°Ø¬ Ø§Ù„Ø£ÙØ¶Ù„ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ ÙÙŠ Ø§Ù„Ø¨Ø±Ù…Ø¬Ø© ÙˆÙƒØªØ§Ø¨Ø© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆØ§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© Ù…Ø¹ Ù…ÙŠØ²Ø© Artifacts Ø§Ù„ØªÙØ§Ø¹Ù„ÙŠØ© ÙˆØ³Ø¹Ø© Ø³ÙŠØ§Ù‚ Ø¶Ø®Ù…Ø©.','{"raw_description_ar": "Ø§Ø´ØªØ±Ø§Ùƒ Ø±Ø³Ù…ÙŠ ÙÙŠ Ù…Ù†ØµØ© Claude Pro Ù…Ù† AnthropicØŒ Ø§Ù„Ù†Ù…ÙˆØ°Ø¬ Ø§Ù„Ø£Ù‚ÙˆÙ‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ ÙÙŠ ØµÙŠØ§ØºØ© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ© ÙˆØªØ­Ù„ÙŠÙ„ Ø§Ù„Ø£ÙˆØ±Ø§Ù‚ Ø§Ù„Ø£ÙƒØ§Ø¯ÙŠÙ…ÙŠØ©.", "features": ["ÙˆØµÙˆÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ù†Ù…ÙˆØ°Ø¬ Claude 3.5 Sonnet Ø§Ù„Ù…ØªÙÙˆÙ‚ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹", "Ù…ÙŠØ²Ø© Ù†Ø§ÙØ°Ø© Ø§Ù„Ø¹Ø±Ø¶ Ø§Ù„ØªÙØ§Ø¹Ù„ÙŠØ© Ø§Ù„Ù…Ø¨Ø§Ø´Ø±Ø© Artifacts Ù„Ù…Ø¹Ø§ÙŠÙ†Ø© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆØ§Ù„ØªØµØ§Ù…ÙŠÙ…", "ØªØ­Ù„ÙŠÙ„ Ù…Ø³ØªÙ†Ø¯Ø§Øª PDF Ø¶Ø®Ù…Ø© ÙˆÙƒØªØ§Ø¨Ø© Ø£ÙƒÙˆØ§Ø¯ Ù†Ø¸ÙŠÙØ© Ø®Ø§Ù„ÙŠØ© Ù…Ù† Ø§Ù„Ø£Ø®Ø·Ø§Ø¡", "ÙÙ‡Ù… Ø§Ø³ØªØ«Ù†Ø§Ø¦ÙŠ ÙˆØ¯Ù‚ÙŠÙ‚ Ø¬Ø¯Ø§Ù‹ Ù„Ù‚ÙˆØ§Ø¹Ø¯ ÙˆØ¨Ù„Ø§ØºØ© Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ©"], "where_to_use": ["Ù…Ù†ØµØ© claude.ai Ø¹Ù„Ù‰ Ø§Ù„Ù…ØªØµÙØ­ ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø§Ù„Ù‡Ø§ØªÙ Ø§Ù„Ø°ÙƒÙŠ"], "how_to_use": ["ØªØ·ÙˆÙŠØ± Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ§Øª ÙˆÙƒØªØ§Ø¨Ø© Ø§Ù„Ù…Ù‚Ø§Ù„Ø§Øª Ø§Ù„Ù…ØªØ®ØµØµØ© ÙˆØªØ¯Ù‚ÙŠÙ‚ Ø§Ù„Ù…Ø³ØªÙ†Ø¯Ø§Øª"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø®Ø§Øµ Ø±Ø³Ù…ÙŠ Ø£Ùˆ ØªÙØ¹ÙŠÙ„ Ù…Ø¨Ø§Ø´Ø± Ø¹Ù„Ù‰ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø­Ø³Ø§Ø¨ ÙÙˆØ± ØªØ£ÙƒÙŠØ¯ Ø§Ù„Ø·Ù„Ø¨.", "Ø§ÙØªØ­ claude.ai ÙˆØ³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ù…Ø¨Ø§Ø´Ø±Ø©.", "ØªØ£ÙƒØ¯ Ù…Ù† ØªÙØ¹ÙŠÙ„ Ø¨Ø§Ù‚Ø© Claude Pro ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨ÙƒØ§Ù…Ù„ Ø§Ù„Ù‚Ø¯Ø±Ø§Øª."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø®Ø§Øµ Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_gemini_advanced','Google Gemini Advanced & Google One 2TB 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø¬ÙˆØ¬Ù„ Ø¬ÙŠÙ…ÙŠÙ†ÙŠ Ø§Ù„Ù…ØªÙ‚Ø¯Ù… (Gemini Advanced & 2TB)','google','Ø¬ÙˆØ¬Ù„ Ø¬ÙŠÙ…ÙŠÙ†ÙŠ (Google Gemini)','ai','#4285F4','linear-gradient(135deg, #1e3a8a 0%, #2563eb 50%, #60a5fa 100%)','Gemini Advanced','assets/official_icons/google.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',30,95,true,'{"usd": 8.5, "sar": 32.5, "yer_sanaa": 4556, "yer_aden": 17000}'::jsonb,'Ù†Ù…ÙˆØ°Ø¬ Gemini 1.5 Pro Ø¨Ù†Ø§ÙØ°Ø© Ø³ÙŠØ§Ù‚ Ù…Ù„ÙŠÙˆÙ† ØªÙˆÙƒÙ† Ù…Ø¹ Ù…Ø³Ø§Ø­Ø© ØªØ®Ø²ÙŠÙ† Ø³Ø­Ø§Ø¨ÙŠØ© 2 ØªÙŠØ±Ø§Ø¨Ø§ÙŠØª Ø¹Ù„Ù‰ Google Drive Ùˆ Gmail.','{"raw_description_ar": "Ø§Ø­ØµÙ„ Ø¹Ù„Ù‰ Ø£Ù‚ÙˆÙ‰ Ù†Ù…Ø§Ø°Ø¬ Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ù…Ù† Ø¬ÙˆØ¬Ù„ Ù…Ø¹ Ø¨Ø§Ù‚Ø© Google One Ø§Ù„ØªØ®Ø²ÙŠÙ†ÙŠØ© Ø§Ù„Ø¹Ù…Ù„Ø§Ù‚Ø© 2TB ÙˆØªÙƒØ§Ù…Ù„ ÙƒØ§Ù…Ù„ Ù…Ø¹ ØªØ·Ø¨ÙŠÙ‚Ø§Øª Google Workspace.", "features": ["ÙˆØµÙˆÙ„ ÙƒØ§Ù…Ù„ Ù„Ù†Ù…ÙˆØ°Ø¬ Gemini 1.5 Pro Ùˆ Gemini 2.0 Flash", "Ù…Ø³Ø§Ø­Ø© Ø³Ø­Ø§Ø¨ÙŠØ© 2000 Ø¬ÙŠØ¬Ø§Ø¨Ø§ÙŠØª (2TB) Ù„Ù€ Google Drive Ùˆ Photos Ùˆ Gmail", "Ù…Ø¹Ø§Ù„Ø¬Ø© ÙÙŠØ¯ÙŠÙˆÙ‡Ø§Øª ÙƒØ§Ù…Ù„Ø© ÙˆÙ…Ø³ØªÙ†Ø¯Ø§Øª ØªØµÙ„ Ø¥Ù„Ù‰ Ù…Ù„ÙŠÙˆÙ† ØªÙˆÙƒÙ† Ø¯ÙØ¹Ø© ÙˆØ§Ø­Ø¯Ø©", "ØªÙƒØ§Ù…Ù„ Ù…Ø¨Ø§Ø´Ø± Ù…Ø¹ Docs Ùˆ Gmail Ùˆ Sheets Ù„Ù…Ø³Ø§Ø¹Ø¯ØªÙƒ ÙÙŠ Ø§Ù„Ø¹Ù…Ù„ Ø§Ù„ÙŠÙˆÙ…ÙŠ"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ gemini.google.com ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Google One Ø¹Ù„Ù‰ Android Ùˆ iOS"], "how_to_use": ["Ø±ÙØ¹ Ù…Ù„ÙØ§Øª Ø§Ù„ÙÙŠØ¯ÙŠÙˆ ÙˆØ§Ù„Ù…Ù„ÙØ§Øª Ø§Ù„Ø¶Ø®Ù…Ø© ÙˆØªØ®Ø²ÙŠÙ† Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø³Ø­Ø§Ø¨ÙŠØ© Ø¨Ø£Ù…Ø§Ù†"], "activation_methods": "Ø¥Ø¶Ø§ÙØ© ÙˆØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ù„Ø­Ø³Ø§Ø¨Ùƒ ÙÙŠ Google Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø±Ø§Ø¨Ø· Ø§Ù„ØªÙØ¹ÙŠÙ„ Ø£Ùˆ Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø­Ø³Ø§Ø¨.", "Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙˆØ§Ø³ØªÙØ¯ ÙÙˆØ±Ø§Ù‹ Ù…Ù† Ø³Ø¹Ø© Ø§Ù„ØªØ®Ø²ÙŠÙ† ÙˆØ§Ù„Ù†Ù…ÙˆØ°Ø¬ Ø§Ù„Ù…ØªÙ‚Ø¯Ù…."], "account_type": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ù…Ø¹ Ù…Ø³Ø§Ø­Ø© 2TB", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_perplexity_pro','Perplexity Pro AI Search 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø¨ÙŠØ±Ø¨Ù„ÙƒØ³ÙŠØªÙŠ Ø¨Ø±Ùˆ Ù„Ù„Ø¨Ø­Ø« Ø§Ù„Ø°ÙƒÙŠ (Perplexity Pro)','perplexity','Ø¨ÙŠØ±Ø¨Ù„ÙƒØ³ÙŠØªÙŠ (Perplexity AI)','ai','#20B2AA','linear-gradient(135deg, #004d40 0%, #00897b 50%, #20b2aa 100%)','Perplexity Pro','assets/official_icons/perplexity.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ ÙØªØ±Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',25,78,true,'{"usd": 9.5, "sar": 36.4, "yer_sanaa": 5092, "yer_aden": 19000}'::jsonb,'Ù…Ø­Ø±Ùƒ Ø§Ù„Ø¨Ø­Ø« Ø§Ù„Ø£Ø°ÙƒÙ‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù…Ø¹ Ù…ØµØ§Ø¯Ø± Ù…ÙˆØ«Ù‚Ø©ØŒ ÙˆØ§Ù„ØªØ¨Ø¯ÙŠÙ„ Ø¨ÙŠÙ† GPT-4o Ùˆ Claude 3.5 Ùˆ SonarØŒ ÙˆØ¨Ø­Ø« Ø¹Ù…ÙŠÙ‚ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯.','{"raw_description_ar": "Ø¨Ø¯ÙŠÙ„ Ø¬ÙˆØ¬Ù„ Ø§Ù„Ø«ÙˆØ±ÙŠ ÙˆØ§Ù„Ø£Ù‚ÙˆÙ‰ Ù„Ù„Ø¨Ø§Ø­Ø«ÙŠÙ† ÙˆØ§Ù„Ø·Ù„Ø§Ø¨ØŒ ÙŠÙ‚Ø¯Ù… Ø¥Ø¬Ø§Ø¨Ø§Øª Ø°ÙƒÙŠØ© ÙÙˆØ±ÙŠØ© Ù…Ø¹ Ø±ÙˆØ§Ø¨Ø· Ø§Ù„Ù…ØµØ§Ø¯Ø± Ø§Ù„Ø±Ø³Ù…ÙŠØ© ÙˆØªØ­Ù„ÙŠÙ„ Ø§Ù„Ù…Ù„ÙØ§Øª.", "features": ["Ø£ÙƒØ«Ø± Ù…Ù† 300 Ø§Ø³ØªØ¹Ù„Ø§Ù… ÙŠÙˆÙ…ÙŠØ§Ù‹ Ø¨ØªÙ‚Ù†ÙŠØ© Pro Search Ø§Ù„Ù…Ø¹Ù…Ù‚Ø©", "Ø­Ø±ÙŠØ© Ø§Ø®ØªÙŠØ§Ø± Ø§Ù„Ù†Ù…ÙˆØ°Ø¬ Ø§Ù„Ù…ÙØ¶Ù„ (Claude 3.5 Sonnet / GPT-4o)", "Ø±ÙØ¹ ÙˆØªØ­Ù„ÙŠÙ„ Ù…Ù„ÙØ§Øª PDF ÙˆØ§Ù„Ù…Ø³ØªÙ†Ø¯Ø§Øª ÙˆØ¬Ø¯Ø§ÙˆÙ„ Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª", "ØªÙˆÙ„ÙŠØ¯ Ø§Ù„ØµÙˆØ± Ø§Ù„ØªÙˆØ¶ÙŠØ­ÙŠØ© ÙˆØªÙ„Ø®ÙŠØµ ØµÙØ­Ø§Øª Ø§Ù„ÙˆÙŠØ¨ Ø¨Ù†Ù‚Ø±Ø© ÙˆØ§Ø­Ø¯Ø©"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ perplexity.ai ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª iOS Ùˆ Android"], "how_to_use": ["Ø§Ù„Ø¨Ø­Ø« Ø§Ù„Ø£ÙƒØ§Ø¯ÙŠÙ…ÙŠ Ø§Ù„Ù…ÙˆØ«Ù‚ ÙˆÙƒØªØ§Ø¨Ø© Ø±Ø³Ø§Ø¦Ù„ Ø§Ù„Ù…Ø§Ø¬Ø³ØªÙŠØ± ÙˆØ§Ø³ØªØ®Ø±Ø§Ø¬ Ø§Ù„Ù…ØµØ§Ø¯Ø±"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø¬Ø§Ù‡Ø² Ø£Ùˆ ØªØ±Ù‚ÙŠØ© Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø±Ø³Ù„Ø© Ù„Ùƒ Ø¹Ù„Ù‰ perplexity.ai.", "Ø§Ø¨Ø¯Ø£ Ø¨Ø§Ù„Ø¨Ø­Ø« Ø¹Ø¨Ø± ØªØ¨ÙˆÙŠØ¨ Pro Search ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨Ø£Ù‚ÙˆÙ‰ Ø§Ù„Ù†ØªØ§Ø¦Ø¬."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø®Ø§Øµ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_cursor_pro','Cursor Pro AI Code Editor 1 Month','Ù…Ø­Ø±Ø± Ø§Ù„Ø¨Ø±Ù…Ø¬Ø© Ø§Ù„Ø°ÙƒÙŠ ÙƒÙŠØ±Ø³ÙˆØ± Ø¨Ø±Ùˆ (Cursor Pro AI)','cursor','ÙƒÙŠØ±Ø³ÙˆØ± Ø¨Ø±Ùˆ (Cursor AI)','ai','#6366F1','linear-gradient(135deg, #312e81 0%, #4f46e5 50%, #6366f1 100%)','Cursor Pro','assets/official_icons/cursor.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',20,65,true,'{"usd": 12.5, "sar": 47.9, "yer_sanaa": 6700, "yer_aden": 25000}'::jsonb,'Ø¨ÙŠØ¦Ø© Ø§Ù„Ø¨Ø±Ù…Ø¬Ø© Ø§Ù„Ø£Ø³Ø±Ø¹ Ø§Ù†ØªØ´Ø§Ø±Ø§Ù‹ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù…Ø¹ Ø¯Ø¹Ù… Ø§Ù„ØªØ¹Ø¯ÙŠÙ„ Ù…ØªØ¹Ø¯Ø¯ Ø§Ù„Ù…Ù„ÙØ§Øª Ø§Ù„ØªÙ„Ù‚Ø§Ø¦ÙŠ Ùˆ 500 Ø·Ù„Ø¨ Ø³Ø±ÙŠØ¹ Ù„Ù†Ù…ÙˆØ°Ø¬ Claude 3.5 Sonnet.','{"raw_description_ar": "Ù…Ø­Ø±Ø± Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ Ø§Ù„Ø£Ù‚ÙˆÙ‰ Ù„Ù„Ù…Ø¨Ø±Ù…Ø¬ÙŠÙ† Ø§Ù„Ù…Ø¨Ù†ÙŠ Ø¹Ù„Ù‰ VS CodeØŒ ÙŠÙÙ‡Ù… Ù…Ø´Ø±ÙˆØ¹Ùƒ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠ ÙƒØ§Ù…Ù„Ø§Ù‹ ÙˆÙŠÙ†ÙØ° Ø§Ù„ØªØ¹Ø¯ÙŠÙ„Ø§Øª ÙÙŠ ÙƒØ§ÙØ© Ø§Ù„Ù…Ù„ÙØ§Øª Ø¨Ø°ÙƒØ§Ø¡.", "features": ["500 Ø·Ù„Ø¨ Fast Premium Ø´Ù‡Ø±ÙŠØ§Ù‹ Ù„Ù†Ù…Ø§Ø°Ø¬ Claude 3.5 Ùˆ GPT-4o", "ØªØ¹Ø¯ÙŠÙ„ ÙˆØ¥Ù†Ø´Ø§Ø¡ Ù…Ù„ÙØ§Øª Ù…ØªØ¹Ø¯Ø¯Ø© ØªÙ„Ù‚Ø§Ø¦ÙŠØ§Ù‹ Ø¹Ø¨Ø± Ù…ÙŠØ²Ø© Composer", "ÙÙ‡Ù… Ø´Ø§Ù…Ù„ Ù„ÙƒÙˆØ¯ Ø§Ù„Ù…Ø´Ø±ÙˆØ¹ ÙˆØ§Ù„ØªÙ†Ù‚Ù„ Ø§Ù„Ø°ÙƒÙŠ ÙˆØ­Ù„ Ø§Ù„Ø£Ø®Ø·Ø§Ø¡ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ©", "Ù…ÙŠØ²Ø© Ø§Ù„ØªÙƒÙ…Ù„Ø© Ø§Ù„ØªÙ„Ù‚Ø§Ø¦ÙŠØ© Ø§Ù„Ù…ØªÙ‚Ø¯Ù…Ø© Ù„Ù„Ø£Ø³Ø·Ø± Ø§Ù„Ù…ØªØªØ§Ù„ÙŠØ© Tab-to-Complete"], "where_to_use": ["Ø¨Ø±Ù†Ø§Ù…Ø¬ Cursor Ø¹Ù„Ù‰ Ø£Ù†Ø¸Ù…Ø© Windows Ùˆ macOS Ùˆ Linux"], "how_to_use": ["ØªØ·ÙˆÙŠØ± Ø§Ù„ØªØ·Ø¨ÙŠÙ‚Ø§Øª ÙˆØ§Ù„Ù…ÙˆØ§Ù‚Ø¹ ÙˆÙƒØªØ§Ø¨Ø© ÙˆØ§Ø¬Ù‡Ø§Øª API ÙˆØªØµØ­ÙŠØ­ Ø§Ù„Ø£Ø®Ø·Ø§Ø¡"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¬Ø§Ù‡Ø² Ù…ÙØ¹Ù„ Ø¨Ø§Ø´ØªØ±Ø§Ùƒ Pro Ø£Ùˆ ØªØ±Ù‚ÙŠØ© Ø­Ø³Ø§Ø¨Ùƒ.", "step_by_step_activation": ["Ø­Ù…Ù„ Ø¨Ø±Ù†Ø§Ù…Ø¬ Cursor ÙˆØ³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø© Ù„Ùƒ.", "Ø§ÙØªØ­ Ù…Ø¬Ù„Ø¯ Ù…Ø´Ø±ÙˆØ¹Ùƒ ÙˆØ§Ø¶ØºØ· Ctrl+I Ù„ØªØ¬Ø±Ø¨Ø© Ù…ÙŠØ²Ø© Composer Ø§Ù„Ø«ÙˆØ±ÙŠØ©."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_github_copilot','GitHub Copilot Pro Individual 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø¬ÙŠØª Ù‡Ø¨ ÙƒÙˆØ¨Ø§ÙŠÙ„ÙˆØª (GitHub Copilot Pro)','github','Ø¬ÙŠØª Ù‡Ø¨ ÙƒÙˆØ¨Ø§ÙŠÙ„ÙˆØª (GitHub Copilot)','ai','#24292F','linear-gradient(135deg, #0d1117 0%, #161b22 50%, #30363d 100%)','GitHub Copilot','assets/official_icons/github.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙÙˆØ±ÙŠ Ø¹Ù†Ø¯ Ø£ÙŠ Ù…Ø´ÙƒÙ„Ø©.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',30,82,true,'{"usd": 6.5, "sar": 24.9, "yer_sanaa": 3484, "yer_aden": 13000}'::jsonb,'Ù…Ø³Ø§Ø¹Ø¯ Ø§Ù„Ù…Ø·ÙˆØ± Ø§Ù„Ø°ÙƒÙŠ Ø§Ù„Ø£ÙˆÙ„ ÙÙŠ Ø§Ù„Ø¹Ø§Ù„Ù… Ù…Ø¯Ù…Ø¬ Ø¯Ø§Ø®Ù„ VS Code Ùˆ IntelliJØŒ ÙŠÙƒØªØ¨ Ø§Ù„Ø¯ÙˆØ§Ù„ ÙˆØ§Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆÙŠØ´Ø±Ø­Ù‡Ø§ ØªÙ„Ù‚Ø§Ø¦ÙŠØ§Ù‹.','{"raw_description_ar": "Ø§Ù„Ø£Ø¯Ø§Ø© Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ù…Ù† Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª ÙˆØ¬ÙŠØª Ù‡Ø¨ Ù„ÙƒØªØ§Ø¨Ø© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ù…Ø¹ Ø¯Ø¹Ù… ÙƒØ§Ù…Ù„ Ù„Ù…Ø®ØªÙ„Ù Ù„ØºØ§Øª Ø§Ù„Ø¨Ø±Ù…Ø¬Ø©.", "features": ["Ø¥ÙƒÙ…Ø§Ù„ ØªÙ„Ù‚Ø§Ø¦ÙŠ Ù„Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆØ§Ù„Ø¯ÙˆØ§Ù„ Ø¨Ø§Ù„ÙƒØ§Ù…Ù„ Ø¯Ø§Ø®Ù„ Ù…Ø­Ø±Ø±Ùƒ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠ", "Ø´Ø§Øª ØªÙØ§Ø¹Ù„ÙŠ Ù…Ø¯Ù…Ø¬ GitHub Copilot Chat Ù„Ø´Ø±Ø­ ÙˆØ­Ù„ Ø§Ù„Ø«ØºØ±Ø§Øª", "ØªÙˆÙ„ÙŠØ¯ Ø§Ø®ØªØ¨Ø§Ø±Ø§Øª Ø§Ù„ÙˆØ­Ø¯Ø© Unit Tests Ø¨Ù†Ù‚Ø±Ø© Ø²Ø±", "Ø¯Ø¹Ù… VS Code Ùˆ Visual Studio Ùˆ JetBrains Ùˆ Neovim"], "where_to_use": ["Ù…Ø­Ø±Ø±Ø§Øª VS Code Ùˆ PyCharm Ùˆ IntelliJ Ùˆ WebStorm"], "how_to_use": ["ÙƒØªØ§Ø¨Ø© Ø§Ù„ØªØ¹Ù„ÙŠÙ‚Ø§Øª Ù„ØªØ­ÙˆÙŠÙ„Ù‡Ø§ ØªÙ„Ù‚Ø§Ø¦ÙŠØ§Ù‹ Ù„Ø£ÙƒÙˆØ§Ø¯ Ø¨Ø±Ù…Ø¬ÙŠØ© Ø¬Ø§Ù‡Ø²Ø©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¬ÙŠØª Ù‡Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø² Ù„Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù….", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙÙŠ GitHub Ø¯Ø§Ø®Ù„ Ø¥Ø¶Ø§ÙØ© VS Code.", "Ø§Ø¨Ø¯Ø£ Ø§Ù„Ø¨Ø±Ù…Ø¬Ø© ÙˆØ³ØªØ¸Ù‡Ø± Ø§Ù„Ø§Ù‚ØªØ±Ø§Ø­Ø§Øª Ø§Ù„ØªÙ„Ù‚Ø§Ø¦ÙŠØ© ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¬ÙŠØª Ù‡Ø¨ Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_deepseek_tokens','DeepSeek R1 Pro Full Access Package','Ø¨Ø§Ù‚Ø© Ø¯ÙŠØ¨ Ø³ÙŠÙƒ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… (DeepSeek-R1 Full Access)','deepseek','Ø¯ÙŠØ¨ Ø³ÙŠÙƒ (DeepSeek AI)','ai','#1E40AF','linear-gradient(135deg, #172554 0%, #1e40af 50%, #3b82f6 100%)','DeepSeek R1','assets/official_icons/deepseek.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„','Ø¶Ù…Ø§Ù† Ø±ØµÙŠØ¯ ÙˆØªØ´ØºÙŠÙ„ Ù…Ø¹ØªÙ…Ø¯.','Ø¯Ø§Ø¦Ù… / Ø¨Ø­Ø³Ø¨ Ø§Ù„Ø§Ø³ØªÙ‡Ù„Ø§Ùƒ',45,115,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'Ø§Ù„Ù†Ù…ÙˆØ°Ø¬ Ø§Ù„ØµÙŠÙ†ÙŠ Ø§Ù„Ø«ÙˆØ±ÙŠ ÙÙŠ Ø§Ù„ØªÙÙƒÙŠØ± Ø§Ù„Ù…Ù†Ø·Ù‚ÙŠ ÙˆØ§Ù„Ø±ÙŠØ§Ø¶ÙŠØ§Øª ÙˆÙƒØªØ§Ø¨Ø© Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ Ø¨ØªÙƒÙ„ÙØ© Ù…Ù†Ø®ÙØ¶Ø© Ø¬Ø¯Ø§Ù‹ ÙˆØ£Ø¯Ø§Ø¡ ÙŠØ¶Ø§Ù‡ÙŠ o1.','{"raw_description_ar": "Ø§Ø³ØªÙØ¯ Ù…Ù† Ø«ÙˆØ±Ø© DeepSeek-R1 Ù„Ù„Ø§Ø³ØªØ¯Ù„Ø§Ù„ Ø§Ù„Ù…Ù†Ø·Ù‚ÙŠ ÙˆØ­Ù„ Ø§Ù„Ù…Ø³Ø§Ø¦Ù„ Ø§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ© ÙˆØ§Ù„Ø±ÙŠØ§Ø¶ÙŠØ© Ø§Ù„Ù…Ø¹Ù‚Ø¯Ø© Ø¨Ø³Ø±Ø¹Ø© ÙˆØ£Ù…Ø§Ù†.", "features": ["ÙˆØµÙˆÙ„ Ù„Ù†Ù…ÙˆØ°Ø¬ DeepSeek-R1 Ù„Ù„ØªÙÙƒÙŠØ± Ø§Ù„Ù…Ù†Ø·Ù‚ÙŠ Ø§Ù„Ø¹Ù…ÙŠÙ‚", "ØªÙˆÙ„ÙŠØ¯ Ø£ÙƒÙˆØ§Ø¯ Ø¹Ø§Ù„ÙŠØ© Ø§Ù„Ø¯Ù‚Ø© ÙˆØ­Ù„ Ø§Ù„Ù…Ø¹Ø§Ø¯Ù„Ø§Øª Ø§Ù„Ø±ÙŠØ§Ø¶ÙŠØ©", "Ø§Ø³ØªÙ‡Ù„Ø§Ùƒ Ø§Ù‚ØªØµØ§Ø¯ÙŠ Ø¬Ø¯Ø§Ù‹ Ù…Ø¹ Ø§Ø³ØªØ¬Ø§Ø¨Ø© ÙØ§Ø¦Ù‚Ø© Ø§Ù„Ø³Ø±Ø¹Ø©", "Ø¯Ø¹Ù… Ø§Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ù…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± Ø§Ù„ÙˆÙŠØ¨ ÙˆÙ…ÙØ§ØªÙŠØ­ API"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ deepseek.com ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ"], "how_to_use": ["ØªØ­Ù„ÙŠÙ„ Ø§Ù„Ù…Ø³Ø§Ø¦Ù„ Ø§Ù„Ù…Ø¹Ù‚Ø¯Ø© ÙˆØ§Ø³ØªØ®Ø±Ø§Ø¬ Ø§Ù„Ø§Ø³ØªÙ†ØªØ§Ø¬Ø§Øª Ø§Ù„Ø¹Ù„Ù…ÙŠØ© Ø§Ù„Ù…Ù†Ø·Ù‚ÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù‘Ù„ Ø¨Ø±ØµÙŠØ¯ ÙˆØ§ÙØ±.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¹Ø¨Ø± Ø§Ù„Ù…ÙˆÙ‚Ø¹ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø±Ø³Ù„Ø©.", "Ø§Ø¨Ø¯Ø£ ØªØ´ØºÙŠÙ„ Ù†Ù…ÙˆØ°Ø¬ DeepSeek-R1 ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_midjourney','Midjourney Standard Plan 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ù…ÙŠØ¯Ø¬ÙˆØ±Ù†ÙŠ Ù„ØªÙˆÙ„ÙŠØ¯ ÙˆØªØµÙ…ÙŠÙ… Ø§Ù„ØµÙˆØ± (Midjourney)','midjourney','Ù…ÙŠØ¯Ø¬ÙˆØ±Ù†ÙŠ (Midjourney)','design','#1E293B','linear-gradient(135deg, #020617 0%, #0f172a 50%, #334155 100%)','Midjourney','assets/official_icons/midjourney.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙÙˆØ±ÙŠ Ø·ÙˆØ§Ù„ 30 ÙŠÙˆÙ…Ø§Ù‹.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',20,110,true,'{"usd": 14.0, "sar": 53.6, "yer_sanaa": 7504, "yer_aden": 28000}'::jsonb,'Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø£ÙˆÙ„Ù‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ ÙÙŠ ØµÙ†Ø§Ø¹Ø© Ø§Ù„ØµÙˆØ± Ø§Ù„ÙÙ†ÙŠØ© Ø§Ù„ÙˆØ§Ù‚Ø¹ÙŠØ© ÙˆØ§Ù„Ø®ÙŠØ§Ù„ÙŠØ© ÙˆØ§Ù„Ø´Ø¹Ø§Ø±Ø§Øª Ø«Ù„Ø§Ø«ÙŠØ© Ø§Ù„Ø£Ø¨Ø¹Ø§Ø¯ Ø¨Ø¯Ù‚Ø© Ø§Ø³ØªØ«Ù†Ø§Ø¦ÙŠØ©.','{"raw_description_ar": "Ø§Ø´ØªØ±Ø§Ùƒ Ø±Ø³Ù…ÙŠ ÙÙŠ Ù…Ù†ØµØ© Midjourney ÙŠÙ…Ù†Ø­Ùƒ Ø³Ø§Ø¹Ø§Øª ØªÙˆÙ„ÙŠØ¯ Ø³Ø±ÙŠØ¹ Fast GPU ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Ù„ØªØµÙ…ÙŠÙ… Ø£Ø±ÙˆØ¹ Ø§Ù„ØµÙˆØ± ÙˆØ§Ù„Ø´Ø¹Ø§Ø±Ø§Øª ÙˆØ§Ù„ØªØµØ§Ù…ÙŠÙ… Ø§Ù„Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ©.", "features": ["Ø³Ø§Ø¹Ø§Øª ØªÙˆÙ„ÙŠØ¯ Ø³Ø±ÙŠØ¹ Fast Generation Ù…Ø¹ Ø®ÙŠØ§Ø± ØªÙˆÙ„ÙŠØ¯ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Relax Mode", "Ø¯Ø¹Ù… Ø£Ø­Ø¯Ø« Ø§Ù„Ø¥ØµØ¯Ø§Ø±Ø§Øª V6.1 Ù„Ù„ØªØµØ§Ù…ÙŠÙ… Ø§Ù„ÙˆØ§Ù‚Ø¹ÙŠØ© Ø«Ù„Ø§Ø«ÙŠØ© Ø§Ù„Ø£Ø¨Ø¹Ø§Ø¯", "Ø­Ù‚ÙˆÙ‚ Ø§Ù„Ù…Ù„ÙƒÙŠØ© Ø§Ù„ØªØ¬Ø§Ø±ÙŠØ© Ø§Ù„ÙƒØ§Ù…Ù„Ø© Ù„Ù„ØµÙˆØ± Ø§Ù„Ù†Ø§ØªØ¬Ø©", "Ø¥Ù…ÙƒØ§Ù†ÙŠØ© Ø§Ø³ØªØ®Ø¯Ø§Ù… ÙˆØ§Ø¬Ù‡Ø© Ø§Ù„ÙˆÙŠØ¨ Ø§Ù„Ø¬Ø¯ÙŠØ¯Ø© midjourney.com Ø¨Ø§Ù„Ø¥Ø¶Ø§ÙØ© Ù„Ù„Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ midjourney.com ÙˆØ³ÙŠØ±ÙØ± Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯ Ø§Ù„Ø±Ø³Ù…ÙŠ"], "how_to_use": ["ÙƒØªØ§Ø¨Ø© ÙˆØµÙ Ø§Ù„Ù…Ø´Ù‡Ø¯ Ø§Ù„Ù…Ø·Ù„ÙˆØ¨ Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¥Ù†Ø¬Ù„ÙŠØ²ÙŠØ© Ù„ØªÙˆÙ„ÙŠØ¯Ù‡ Ø¨Ø¯Ù‚Ø© Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø² Ø£Ùˆ ØªÙØ¹ÙŠÙ„ Ø¹Ù„Ù‰ Ø­Ø³Ø§Ø¨Ùƒ ÙÙŠ Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø¯Ø®ÙˆÙ„ Ù„Ù„Ø­Ø³Ø§Ø¨ Ø§Ù„Ù…ÙØ¹Ù„.", "Ø§Ø¯Ø®Ù„ Ø¹Ø¨Ø± Ù…ÙˆÙ‚Ø¹ Midjourney Ø£Ùˆ ØªØ·Ø¨ÙŠÙ‚ Discord.", "Ø§Ø¨Ø¯Ø£ Ø¨Ø£Ù…Ø± /imagine ÙˆØ§ØµÙ†Ø¹ ØªØµØ§Ù…ÙŠÙ…Ùƒ Ø§Ù„Ù…Ø°Ù‡Ù„Ø© ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø³ØªØ§Ù†Ø¯Ø±Ø¯ Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_capcut_pro','CapCut Pro 1 Month Official Plan','Ø§Ø´ØªØ±Ø§Ùƒ ÙƒØ§Ø¨ ÙƒØ§Øª Ø¨Ø±Ùˆ Ù„Ù„Ù…ÙˆÙ†ØªØ§Ø¬ (CapCut Pro) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','capcut','ÙƒØ§Ø¨ ÙƒØ§Øª Ø¨Ø±Ùˆ (CapCut Pro)','design','#000000','linear-gradient(135deg, #111827 0%, #1f2937 50%, #374151 100%)','CapCut Pro','assets/official_icons/capcut.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',45,290,true,'{"usd": 4.5, "sar": 17.2, "yer_sanaa": 2412, "yer_aden": 9000}'::jsonb,'ÙØªØ­ ÙƒØ§ÙØ© ÙÙ„Ø§ØªØ± ÙˆÙ…Ø¤Ø«Ø±Ø§Øª Pro Ø§Ù„Ø§Ø­ØªØ±Ø§ÙÙŠØ©ØŒ ÙˆØªØµØ¯ÙŠØ± Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ø¨Ø¬ÙˆØ¯Ø© 4K 60fps Ø¨Ø¯ÙˆÙ† Ø¹Ù„Ø§Ù…Ø© Ù…Ø§Ø¦ÙŠØ©ØŒ ÙˆØ£Ø¯ÙˆØ§Øª Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ.','{"raw_description_ar": "Ø§Ù„Ø¨Ø±Ù†Ø§Ù…Ø¬ Ø§Ù„Ø£ÙØ¶Ù„ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„ØµÙ†Ø§Ø¹ Ø§Ù„Ù…Ø­ØªÙˆÙ‰ Ø¹Ù„Ù‰ ØªÙŠÙƒ ØªÙˆÙƒ ÙˆÙŠÙˆØªÙŠÙˆØ¨ ÙˆØ¥Ù†Ø³ØªØºØ±Ø§Ù…ØŒ ÙŠÙ…Ù†Ø­Ùƒ ÙƒØ§ÙØ© Ù…Ù…ÙŠØ²Ø§Øª Pro ÙˆØ§Ù„ÙÙ„Ø§ØªØ± Ø§Ù„Ø­ØµØ±ÙŠØ© Ø¨Ø¯ÙˆÙ† Ø¹Ù„Ø§Ù…Ø© Ù…Ø§Ø¦ÙŠØ©.", "features": ["ØªØµØ¯ÙŠØ± Ø¨Ø¯Ù‚Ø© 4K ÙØ§Ø¦Ù‚Ø© Ø§Ù„ÙˆØ¶ÙˆØ­ ÙˆØ¨Ù…Ø¹Ø¯Ù„ 60 Ø¥Ø·Ø§Ø± ÙÙŠ Ø§Ù„Ø«Ø§Ù†ÙŠØ©", "ØªÙˆÙ„ÙŠØ¯ Ø§Ù„ØªØ±Ø¬Ù…Ø© Ø§Ù„ØªÙ„Ù‚Ø§Ø¦ÙŠØ© Ø§Ù„ØªÙØ§Ø¹Ù„ÙŠØ© Auto Captions Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ©", "Ø¹Ø²Ù„ Ø§Ù„Ø®Ù„ÙÙŠØ§Øª Ø§Ù„Ø°ÙƒÙŠ Ø¨Ù†Ù‚Ø±Ø© Ø²Ø± ÙˆØ§Ø­Ø¯Ø© Ø¨Ø¯ÙˆÙ† Ø´Ø§Ø´Ø© Ø®Ø¶Ø±Ø§Ø¡", "Ù…ÙƒØªØ¨Ø© Ù…Ø¤Ø«Ø±Ø§Øª ØµÙˆØªÙŠØ© ÙˆØ¨ØµØ±ÙŠØ© ÙˆØ§Ù†ØªÙ‚Ø§Ù„Ø§Øª Ø­ØµØ±ÙŠØ© Ù„Ø§ Ù…Ø­Ø¯ÙˆØ¯Ø©"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ù‡Ø§ØªÙ (iPhone & Android) ÙˆØ¨Ø±Ù†Ø§Ù…Ø¬ Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± (Windows & Mac)"], "how_to_use": ["Ù…ÙˆÙ†ØªØ§Ø¬ ÙÙŠØ¯ÙŠÙˆÙ‡Ø§Øª Ø±ÙŠÙ„Ø² ÙˆØªÙŠÙƒ ØªÙˆÙƒ ÙˆÙŠÙˆØªÙŠÙˆØ¨ ÙˆØ¥Ø¶Ø§ÙØ© Ù…Ø¤Ø«Ø±Ø§Øª Ø§Ø­ØªØ±Ø§ÙÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø² Ù„Ù„ØªØ³Ù„ÙŠÙ… Ø§Ù„ÙÙˆØ±ÙŠ Ù…Ø¹ ÙƒÙˆØ¯ Ø§Ù„ØªÙØ¹ÙŠÙ„.", "step_by_step_activation": ["Ø§ÙØªØ­ ØªØ·Ø¨ÙŠÙ‚ CapCut Ø¹Ù„Ù‰ Ø§Ù„Ù‡Ø§ØªÙ Ø£Ùˆ Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ±.", "Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¨Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± Ø§Ù„Ù…Ø³Ù„Ù…Ø© Ù„Ùƒ.", "ØªØ£ÙƒØ¯ Ù…Ù† Ø¸Ù‡ÙˆØ± Ø´Ø¹Ø§Ø± Pro Ø¨Ø¬Ø§Ù†Ø¨ Ø§Ø³Ù… Ø§Ù„Ø­Ø³Ø§Ø¨ ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨ÙƒØ§ÙØ© Ø§Ù„Ù…ÙŠØ²Ø§Øª."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø±Ø³Ù…ÙŠ Ø®Ø§Øµ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_canva_pro','Canva Pro Educational/Pro 1 Year Subscription','Ø§Ø´ØªØ±Ø§Ùƒ ÙƒØ§Ù†ÙØ§ Ø¨Ø±Ùˆ Ù„Ù„ØªØµÙ…ÙŠÙ… (Canva Pro) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','canva','ÙƒØ§Ù†ÙØ§ Ø¨Ø±Ùˆ (Canva Pro)','design','#00C4CC','linear-gradient(135deg, #007780 0%, #00a4ad 50%, #00c4cc 100%)','Canva Pro','assets/official_icons/canva.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙˆØ¥Ø¹Ø§Ø¯Ø© ØªÙØ¹ÙŠÙ„ Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',60,380,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'ÙˆØµÙˆÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ø£ÙƒØ«Ø± Ù…Ù† 100 Ù…Ù„ÙŠÙˆÙ† Ù‚Ø§Ù„Ø¨ ÙˆØµÙˆØ±Ø© ÙˆØ¹Ù†ØµØ± Ù…Ø¯ÙÙˆØ¹ Ù…Ø¹ Ø¥Ø²Ø§Ù„Ø© Ø®Ù„ÙÙŠØ§Øª Ø§Ù„ØµÙˆØ± ÙˆØ§Ù„ÙÙŠØ¯ÙŠÙˆ Ø¨Ù†Ù‚Ø±Ø© Ø²Ø± ÙˆØ§Ø­Ø¯Ø© ÙˆØªØºÙŠÙŠØ± Ø§Ù„Ù…Ù‚Ø§Ø³Ø§Øª Ø§Ù„Ø³Ø­Ø±ÙŠ.','{"raw_description_ar": "Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„Ø£ÙØ¶Ù„ Ù„Ø±ÙˆØ§Ø¯ Ø§Ù„Ø£Ø¹Ù…Ø§Ù„ ÙˆØ§Ù„Ù…ØµÙ…Ù…ÙŠÙ† ÙˆØ§Ù„Ù…Ø³ÙˆÙ‚ÙŠÙ† Ù„ØªØµÙ…ÙŠÙ… Ø§Ù„Ù…Ù†Ø´ÙˆØ±Ø§Øª ÙˆØ§Ù„Ø¹Ø±ÙˆØ¶ Ø§Ù„ØªÙ‚Ø¯ÙŠÙ…ÙŠØ© ÙˆØ§Ù„Ù„ÙˆØ¬ÙˆÙ‡Ø§Øª ÙˆØ§Ù„Ø´Ø¹Ø§Ø±Ø§Øª Ø¨Ø§Ø­ØªØ±Ø§ÙÙŠØ© ÙˆØ³Ø±Ø¹Ø© Ù…Ø°Ù‡Ù„Ø©.", "features": ["Ø¥Ø²Ø§Ù„Ø© Ø§Ù„Ø®Ù„ÙÙŠØ© Ø§Ù„Ø³Ø­Ø±ÙŠØ© Ù…Ù† Ø§Ù„ØµÙˆØ± ÙˆÙ…Ù‚Ø§Ø·Ø¹ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ø¨Ù†Ù‚Ø±Ø© ÙˆØ§Ø­Ø¯Ø©", "ØªØºÙŠÙŠØ± Ù…Ù‚Ø§Ø³Ø§Øª Ø§Ù„ØªØµØ§Ù…ÙŠÙ… ØªÙ„Ù‚Ø§Ø¦ÙŠØ§Ù‹ Ù„ØªÙ†Ø§Ø³Ø¨ ÙƒØ§ÙØ© Ù…Ù†ØµØ§Øª Ø§Ù„ØªÙˆØ§ØµÙ„ Magic Switch", "Ù…ÙƒØªØ¨Ø© Ø¹Ù…Ù„Ø§Ù‚Ø© ØªØ­ØªÙˆÙŠ Ù…Ù„Ø§ÙŠÙŠÙ† Ø§Ù„Ø®Ø·ÙˆØ· Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© ÙˆØ§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ø§Ù„Ø­ØµØ±ÙŠØ©", "ØªÙ†Ø²ÙŠÙ„ Ø§Ù„ØªØµØ§Ù…ÙŠÙ… Ø¨Ø£Ø¹Ù„Ù‰ Ø¯Ù‚Ø© ÙˆØ®Ù„ÙÙŠØ© Ø´ÙØ§ÙØ© PNG Ùˆ PDF Ù„Ù„Ø·Ø¨Ø§Ø¹Ø©"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ canva.com ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª iPhone Ùˆ Android ÙˆØ£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ±"], "how_to_use": ["ØªØµÙ…ÙŠÙ… Ù…Ù†Ø´ÙˆØ±Ø§Øª Ø§Ù„Ø³ÙˆØ´ÙŠØ§Ù„ Ù…ÙŠØ¯ÙŠØ§ ÙˆØ§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ§Ù„Ø´Ù‡Ø§Ø¯Ø§Øª ÙˆØ§Ù„Ø¨Ø·Ø§Ù‚Ø§Øª"], "activation_methods": "Ø¯Ø¹ÙˆØ© Ø±Ø³Ù…ÙŠØ© Ù„ØªÙØ¹ÙŠÙ„ Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ Ø§Ù„Ù…Ø³Ø¬Ù„ ÙÙŠ ÙƒØ§Ù†ÙØ§.", "Ø³ØªØµÙ„Ùƒ Ø¯Ø¹ÙˆØ© Ø±Ø³Ù…ÙŠØ© Ù„Ù„Ø§Ù†Ø¶Ù…Ø§Ù… Ø¥Ù„Ù‰ Ø§Ù„ÙØ±ÙŠÙ‚ Ø§Ù„ØªØ¹Ù„ÙŠÙ…ÙŠ Ø£Ùˆ ÙØ±ÙŠÙ‚ Pro.", "Ø§Ø¶ØºØ· Ø¹Ù„Ù‰ Ù‚Ø¨ÙˆÙ„ Ø§Ù„Ø¯Ø¹ÙˆØ© ÙˆØ³ÙŠØªØ­ÙˆÙ„ Ø­Ø³Ø§Ø¨Ùƒ ÙÙˆØ±Ø§Ù‹ Ø¥Ù„Ù‰ Canva Pro Ù„Ù…Ø¯Ø© Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©."], "account_type": "ØªÙØ¹ÙŠÙ„ Ø¹Ù„Ù‰ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø±ÙŠØ¯.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_adobe_creative_cloud','Adobe Creative Cloud All Apps 1 Month Official','Ø­Ø²Ù…Ø© Ø£Ø¯ÙˆØ¨ÙŠ Ø§Ù„Ø´Ø§Ù…Ù„Ø© (Adobe Creative Cloud All Apps)','adobe','Ø£Ø¯ÙˆØ¨ÙŠ (Adobe)','design','#FF0000','linear-gradient(135deg, #990000 0%, #cc0000 50%, #ff0000 100%)','Adobe CC','assets/official_icons/adobe.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',25,130,true,'{"usd": 18.0, "sar": 68.9, "yer_sanaa": 9648, "yer_aden": 36000}'::jsonb,'Ø§Ø´ØªØ±Ø§Ùƒ Ø±Ø³Ù…ÙŠ Ø´Ø§Ù…Ù„ Ù„Ø£ÙƒØ«Ø± Ù…Ù† 20 ØªØ·Ø¨ÙŠÙ‚Ø§Ù‹: Photoshop Ùˆ Premiere Pro Ùˆ Illustrator Ùˆ After Effects Ù…Ø¹ 100GB Ù…Ø³Ø§Ø­Ø© Ø³Ø­Ø§Ø¨ÙŠØ© ÙˆØ§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Firefly.','{"raw_description_ar": "Ø§Ù„Ø­Ø²Ù…Ø© Ø§Ù„Ø¥Ø¨Ø¯Ø§Ø¹ÙŠØ© Ø§Ù„Ø§Ø­ØªØ±Ø§ÙÙŠØ© Ø§Ù„ÙƒØ§Ù…Ù„Ø© Ù…Ù† Ø´Ø±ÙƒØ© Adobe Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ù„Ù„Ù…ØµÙ…Ù…ÙŠÙ† ÙˆÙ…Ø­Ø±Ø±ÙŠ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ ÙˆØµÙ†Ø§Ø¹ Ø§Ù„Ø£ÙÙ„Ø§Ù… Ø§Ù„Ø±Ù‚Ù…ÙŠØ©.", "features": ["ÙˆØµÙˆÙ„ ÙˆØªØ­Ø¯ÙŠØ« Ø±Ø³Ù…ÙŠ Ù„ÙƒØ§ÙØ© Ø¨Ø±Ø§Ù…Ø¬ Ø£Ø¯ÙˆØ¨ÙŠ (ÙÙˆØªÙˆØ´ÙˆØ¨ØŒ Ø¥Ù„ÙŠØ³ØªØ±ÙŠØªÙˆØ±ØŒ Ø¨Ø±ÙŠÙ…ÙŠØ±ØŒ Ø£ÙØªØ±Ø¥ÙÙƒØªØ³)", "ØªÙˆÙ„ÙŠØ¯ Ø§Ù„ØµÙˆØ± ÙˆØªØ¹Ø¯ÙŠÙ„ Ø§Ù„Ø£Ø¨Ø¹Ø§Ø¯ Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ø§Ù„ØªÙˆÙ„ÙŠØ¯ÙŠ Adobe Firefly", "Ù…Ø³Ø§Ø­Ø© ØªØ®Ø²ÙŠÙ† Ø³Ø­Ø§Ø¨ÙŠØ© 100GB Ù„Ø­ÙØ¸ ÙˆÙ…Ø²Ø§Ù…Ù†Ø© Ø§Ù„Ù…Ø´Ø§Ø±ÙŠØ¹", "Ø¯Ø¹Ù… Ø§Ù„Ø®Ø·ÙˆØ· Ø§Ù„Ø§Ø­ØªØ±Ø§ÙÙŠØ© Ù…Ù† Adobe Fonts ÙˆÙ‚ÙˆØ§Ù„Ø¨ Adobe Stock"], "where_to_use": ["Ø¨Ø±Ù†Ø§Ù…Ø¬ Adobe Creative Cloud Ø¹Ù„Ù‰ Ø£Ø¬Ù‡Ø²Ø© Windows Ùˆ Mac ÙˆØ§Ù„Ø¢ÙŠØ¨Ø§Ø¯"], "how_to_use": ["ØªØµÙ…ÙŠÙ… Ø§Ù„Ø¬Ø±Ø§ÙÙŠÙƒ ÙˆØªØ¹Ø¯ÙŠÙ„ Ø§Ù„ØµÙˆØ± ÙˆÙ…ÙˆÙ†ØªØ§Ø¬ Ø§Ù„ÙÙŠØ¯ÙŠÙˆÙ‡Ø§Øª Ø§Ù„Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ø¬Ø§Ù‡Ø² Ø£Ùˆ ØªÙØ¹ÙŠÙ„ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙÙŠ ØªØ·Ø¨ÙŠÙ‚ Adobe Creative Cloud Desktop Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø©.", "Ø­Ù…Ù„ Ø£ÙŠ Ø¨Ø±Ù†Ø§Ù…Ø¬ ØªØ±ÙŠØ¯Ù‡ Ù…Ø¨Ø§Ø´Ø±Ø© ÙˆØ§ÙØªØ­Ù‡ Ø¨Ù†Ù‚Ø±Ø© ÙˆØ§Ø­Ø¯Ø©."], "account_type": "Ø§Ø´ØªØ±Ø§Ùƒ Ø±Ø³Ù…ÙŠ ÙƒØ§Ù…Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_figma_pro','Figma Professional Team Workspace 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ ÙÙŠØ¬Ù…Ø§ Ø¨Ø±Ùˆ Ù„ØªØµÙ…ÙŠÙ… Ø§Ù„ÙˆØ§Ø¬Ù‡Ø§Øª (Figma Professional)','figma','ÙÙŠØ¬Ù…Ø§ (Figma)','design','#F24E1E','linear-gradient(135deg, #a22405 0%, #d83b01 50%, #f24e1e 100%)','Figma Pro','assets/official_icons/figma.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',25,74,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø£ÙˆÙ„Ù‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„ØªØµÙ…ÙŠÙ… ÙˆØ§Ø¬Ù‡Ø§Øª ÙˆØªØ¬Ø§Ø±Ø¨ Ø§Ù„Ù…Ø³ØªØ®Ø¯Ù… UI/UX Ù…Ø¹ Ù…Ù„ÙØ§Øª ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© ÙˆÙ…ÙƒØªØ¨Ø§Øª Ø§Ù„ÙØ±ÙŠÙ‚ ÙˆØ£Ø¯ÙˆØ§Øª Dev Mode.','{"raw_description_ar": "Ø§Ù„Ø£Ø¯Ø§Ø© Ø§Ù„Ù…Ø¹ÙŠØ§Ø±ÙŠØ© Ù„Ù…ØµÙ…Ù…ÙŠ Ø§Ù„Ù…ÙˆØ§Ù‚Ø¹ ÙˆØ§Ù„ØªØ·Ø¨ÙŠÙ‚Ø§Øª Ù…Ø¹ Ù…ÙŠØ²Ø§Øª Ø§Ù„ØªØ¹Ø§ÙˆÙ† Ø§Ù„Ø­ÙŠ ÙˆØ­ÙØ¸ ØªØ§Ø±ÙŠØ® Ø§Ù„Ø¥ØµØ¯Ø§Ø±Ø§Øª Ø¨Ø¯ÙˆÙ† Ø­Ø¯ÙˆØ¯.", "features": ["Ø¹Ø¯Ø¯ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù…Ù† Ù…Ø´Ø§Ø±ÙŠØ¹ ÙˆÙ…Ù„ÙØ§Øª ÙÙŠØ¬Ù…Ø§ ÙˆÙÙŠØ¬Ø§Ù… FigJam", "ØªØ§Ø±ÙŠØ® Ø¥ØµØ¯Ø§Ø±Ø§Øª ÙˆÙ…Ø±Ø§Ø¬Ø¹Ø§Øª Ù„Ù„Ù…Ø´Ø§Ø±ÙŠØ¹ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Version History", "Ù…ÙƒØªØ¨Ø§Øª Ø¹Ù†Ø§ØµØ± ÙˆØªØµØ§Ù…ÙŠÙ… Ù…Ø´ØªØ±ÙƒØ© Ù„Ù„ÙØ±ÙŠÙ‚ Shared Team Libraries", "ØªÙØ¹ÙŠÙ„ ÙˆØ¶Ø¹ Ø§Ù„Ù…Ø·ÙˆØ±ÙŠÙ† Dev Mode Ù„ÙØ­Øµ Ø§Ù„Ø£ÙƒÙˆØ§Ø¯ ÙˆØ§Ù„Ù‚ÙŠØ§Ø³Ø§Øª Ø¨Ø³Ù‡ÙˆÙ„Ø©"], "where_to_use": ["Ø§Ù„Ù…ØªØµÙØ­ ÙˆØªØ·Ø¨ÙŠÙ‚ Figma Ù„Ø³Ø·Ø­ Ø§Ù„Ù…ÙƒØªØ¨"], "how_to_use": ["ØªØµÙ…ÙŠÙ… ÙˆØ§Ø¬Ù‡Ø§Øª Ø§Ù„ØªØ·Ø¨ÙŠÙ‚Ø§Øª ÙˆØ§Ù„Ù…ÙˆØ§Ù‚Ø¹ ÙˆÙ…Ø´Ø§Ø±ÙƒØ© Ø§Ù„Ù†Ù…Ø§Ø°Ø¬ Ø§Ù„Ø£ÙˆÙ„ÙŠØ© Prototypes"], "activation_methods": "ØªØ±Ù‚ÙŠØ© Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯Ùƒ ÙÙŠ ÙÙŠØ¬Ù…Ø§ ÙˆØ³ØªØµÙ„Ùƒ Ø¯Ø¹ÙˆØ© Ø§Ù„ØªØ±Ù‚ÙŠØ© ÙÙˆØ±Ø§Ù‹.", "Ø§Ù‚Ø¨Ù„ Ø§Ù„Ø¯Ø¹ÙˆØ© ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨ÙƒØ§ÙØ© Ù‚Ø¯Ø±Ø§Øª Professional."], "account_type": "Ø­Ø³Ø§Ø¨ ÙÙŠØ¬Ù…Ø§ Ø§Ø­ØªØ±Ø§ÙÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_freepik_premium','Freepik Premium Downloads 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ ÙØ±ÙŠØ¨Ùƒ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ù„Ù„Ù…ØµÙ…Ù…ÙŠÙ† (Freepik Premium)','freepik','ÙØ±ÙŠØ¨Ùƒ (Freepik)','design','#1273EB','linear-gradient(135deg, #0b4998 0%, #1273eb 50%, #4da3ff 100%)','Freepik','assets/official_icons/freepik.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',35,145,true,'{"usd": 7.5, "sar": 28.7, "yer_sanaa": 4020, "yer_aden": 15000}'::jsonb,'ØªØ­Ù…ÙŠÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ù…Ù„ÙØ§Øª PSD ÙˆØ§Ù„Ù…Ù„ÙØ§Øª Ø§Ù„Ù…ØªØ¬Ù‡Ø© Vectors ÙˆØ§Ù„ØµÙˆØ± Ø¹Ø§Ù„ÙŠØ© Ø§Ù„Ø¯Ù‚Ø© Ø¨Ø¯ÙˆÙ† Ù†Ø³Ø¨ Ø§Ù„ÙØ¶Ù„ Ù…Ø¹ Ù‚ÙˆØ§Ù„Ø¨ Ø§Ø­ØªØ±Ø§ÙÙŠØ©.','{"raw_description_ar": "Ø§Ù„ÙƒÙ†Ø² Ø§Ù„Ø£ÙƒØ¨Ø± Ù„Ù…ØµÙ…Ù…ÙŠ Ø§Ù„Ø¬Ø±Ø§ÙÙŠÙƒ ÙˆØ§Ù„Ø¯Ø¹Ø§ÙŠØ© ÙˆØ§Ù„Ø¥Ø¹Ù„Ø§Ù† Ù„ØªØ­Ù…ÙŠÙ„ Ø¢Ù„Ø§Ù Ø§Ù„Ù…Ù„Ø­Ù‚Ø§Øª ÙˆØ§Ù„ØªØµØ§Ù…ÙŠÙ… Ø§Ù„Ù…ÙØªÙˆØ­Ø© Ø§Ù„Ø¬Ø§Ù‡Ø²Ø©.", "features": ["ØªØ­Ù…ÙŠÙ„ Ù…Ù„Ø§ÙŠÙŠÙ† Ù…Ù„ÙØ§Øª Ø§Ù„ÙÙŠÙƒØªÙˆØ± ÙˆØ§Ù„Ù…ØªØ¬Ù‡Ø§Øª ÙˆÙ…Ù„ÙØ§Øª Ø§Ù„ÙÙˆØªÙˆØ´ÙˆØ¨ Ø§Ù„Ù…ÙØªÙˆØ­Ø© PSD", "ØªØ±Ø®ÙŠØµ ØªØ¬Ø§Ø±ÙŠ ÙƒØ§Ù…Ù„ Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„ØªØµØ§Ù…ÙŠÙ… Ø¯ÙˆÙ† Ø§Ù„Ø­Ø§Ø¬Ø© Ù„Ø°ÙƒØ± Ø§Ù„Ù…ØµØ¯Ø±", "ØªØµÙØ­ Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ³Ø±Ø¹Ø© ØªØ­Ù…ÙŠÙ„ Ù‚ØµÙˆÙ‰", "ÙˆØµÙˆÙ„ Ø­ØµØ±ÙŠ Ù„Ø£Ø¯Ø§Ø© ØªÙˆÙ„ÙŠØ¯ ÙˆØªØ¹Ø¯ÙŠÙ„ Ø§Ù„ØµÙˆØ± Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Freepik Pikaso"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ freepik.com"], "how_to_use": ["ØªØ­Ù…ÙŠÙ„ Ø§Ù„Ù‚ÙˆØ§Ù„Ø¨ ÙˆØ§Ù„Ù…Ø®Ø·ÙˆØ·Ø§Øª ÙˆØªØµØ§Ù…ÙŠÙ… Ø§Ù„Ø³ÙˆØ´ÙŠØ§Ù„ Ù…ÙŠØ¯ÙŠØ§ Ø§Ù„Ù…ÙØªÙˆØ­Ø©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø¬Ø§Ù‡Ø² Ù„Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ù…Ø¨Ø§Ø´Ø±.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¨Ø§Ù„Ø¨Ø±ÙŠØ¯ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± ÙÙŠ Ù…ÙˆÙ‚Ø¹ Freepik.", "Ø­Ù…Ù„ Ø£ÙŠ ØªØµÙ…ÙŠÙ… Ù…Ù…ÙŠØ² ØªØ­ØªØ§Ø¬Ù‡ ÙÙˆØ±Ø§Ù‹ Ø¨Ù†Ù‚Ø±Ø© Ø²Ø±."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_runway_gen3','Runway Gen-3 Alpha Video Creator 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø±Ù† ÙˆØ§ÙŠ Ù„ØªÙˆÙ„ÙŠØ¯ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ (Runway Gen-3 Alpha)','runway','Ø±Ù† ÙˆØ§ÙŠ (Runway AI)','design','#111827','linear-gradient(135deg, #030712 0%, #111827 50%, #374151 100%)','Runway Gen-3','assets/official_icons/runway.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',20,55,true,'{"usd": 15.0, "sar": 57.5, "yer_sanaa": 8040, "yer_aden": 30000}'::jsonb,'ØªÙˆÙ„ÙŠØ¯ Ù…Ù‚Ø§Ø·Ø¹ ÙÙŠØ¯ÙŠÙˆ Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ© Ù…Ø°Ù‡Ù„Ø© Ù…Ù† Ø§Ù„Ù†ØµÙˆØµ ÙˆØ§Ù„ØµÙˆØ± Ø¨Ø£Ø¹Ù„Ù‰ ÙˆØ§Ù‚Ø¹ÙŠØ© Ø¨Ø§Ø³ØªØ®Ø¯Ø§Ù… Ù†Ù…ÙˆØ°Ø¬ Gen-3 Alpha Ø§Ù„Ø±Ø§Ø¦Ø¯ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹.','{"raw_description_ar": "Ø§Ù„ØªÙ‚Ù†ÙŠØ© Ø§Ù„Ø£Ø­Ø¯Ø« Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„Ø¥Ù†ØªØ§Ø¬ Ø§Ù„Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„Ù…Ø±Ø¦ÙŠØ© Ø§Ù„ØªÙˆÙ„ÙŠØ¯ÙŠØ© Ù„Ù„Ù…Ø®Ø±Ø¬ÙŠÙ† ÙˆØµÙ†Ø§Ø¹ Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ§Ù„Ù…Ø­ØªÙˆÙ‰ Ø§Ù„Ø±Ù‚Ù…ÙŠ.", "features": ["ØªÙˆÙ„ÙŠØ¯ ÙÙŠØ¯ÙŠÙˆ ÙØ§Ø¦Ù‚ Ø§Ù„ÙˆØ§Ù‚Ø¹ÙŠØ© Ø¨Ø¯Ù‚Ø© Ø¹Ø§Ù„ÙŠØ© Ø¹Ø¨Ø± Ù†Ù…ÙˆØ°Ø¬ Gen-3 Alpha", "Ø§Ù„ØªØ­ÙƒÙ… Ø§Ù„ÙƒØ§Ù…Ù„ Ø¨Ø­Ø±ÙƒØ© Ø§Ù„ÙƒØ§Ù…ÙŠØ±Ø§ ÙˆØ§Ù„Ø¥Ø¶Ø§Ø¡Ø© ÙˆØ§Ù„Ø²ÙˆØ§ÙŠØ§ Ø§Ù„Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ©", "ØªØ­ÙˆÙŠÙ„ Ø§Ù„ØµÙˆØ± Ø§Ù„Ø«Ø§Ø¨ØªØ© Ø¥Ù„Ù‰ Ù…Ø´Ø§Ù‡Ø¯ Ø­Ø±ÙƒÙŠØ© Ø¯ÙŠÙ†Ø§Ù…ÙŠÙƒÙŠØ© Ù…Ø¨Ù‡Ø±Ø©", "Ø£Ø¯ÙˆØ§Øª Ø¥Ø²Ø§Ù„Ø© Ø§Ù„Ø¹Ù†Ø§ØµØ± ÙˆØªØ¹Ø¯ÙŠÙ„ Ø§Ù„Ø®Ù„ÙÙŠØ§Øª ÙÙŠ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ runwayml.com"], "how_to_use": ["ÙƒØªØ§Ø¨Ø© ÙˆØµÙ Ø§Ù„Ù…Ø´Ù‡Ø¯ Ø§Ù„Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠ ÙˆØªØ­Ø¯ÙŠØ¯ Ø³Ø±Ø¹Ø© ÙˆØ­Ø±ÙƒØ© Ø§Ù„ÙƒØ§Ù…ÙŠØ±Ø§"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¨Ø®Ø·Ø© Standard/Pro.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¹Ù„Ù‰ Ù…Ù†ØµØ© Runway Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø©.", "Ø§Ø¨Ø¯Ø£ Ø¥Ù†ØªØ§Ø¬ Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ø§Ù„Ø³ÙŠÙ†Ù…Ø§Ø¦ÙŠØ© ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_elevenlabs_pro','ElevenLabs AI Voice Creator 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø¥Ù„ÙŠÙÙ† Ù„Ø§Ø¨Ø³ Ù„Ù„ØªØ¹Ù„ÙŠÙ‚ Ø§Ù„ØµÙˆØªÙŠ (ElevenLabs AI Voice)','elevenlabs','Ø¥Ù„ÙŠÙÙ† Ù„Ø§Ø¨Ø³ (ElevenLabs)','design','#111827','linear-gradient(135deg, #09090b 0%, #18181b 50%, #27272a 100%)','ElevenLabs','assets/official_icons/elevenlabs.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',25,90,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'ØªÙˆÙ„ÙŠØ¯ ØªØ¹Ù„ÙŠÙ‚ ØµÙˆØªÙŠ Ø¨Ø´Ø±ÙŠ ÙØ§Ø¦Ù‚ Ø§Ù„ÙˆØ§Ù‚Ø¹ÙŠØ© Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© ÙˆØ§Ù„Ù„Ù‡Ø¬Ø§Øª Ø§Ù„Ø®Ù„ÙŠØ¬ÙŠØ© ÙˆØ§Ù„ÙŠÙ…Ù†ÙŠØ© ÙˆØ§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ù…Ø¹ Ø§Ø³ØªÙ†Ø³Ø§Ø® Ø§Ù„Ø£ØµÙˆØ§Øª Ø¨Ø¯Ù‚Ø© Ù…Ø°Ù‡Ù„Ø©.','{"raw_description_ar": "Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø£ÙƒØ«Ø± ÙˆØ§Ù‚Ø¹ÙŠØ© Ø¹Ù„Ù‰ Ø§Ù„Ø¥Ø·Ù„Ø§Ù‚ ÙÙŠ ØªØ­ÙˆÙŠÙ„ Ø§Ù„Ù†ØµÙˆØµ Ø¥Ù„Ù‰ Ø£ØµÙˆØ§Øª Ø¨Ø´Ø±ÙŠØ© ØªÙ†Ø¨Ø¶ Ø¨Ø§Ù„Ø­ÙŠØ§Ø© ÙˆØ§Ù„Ù…Ø´Ø§Ø¹Ø± Ù„Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ§Ù„ÙŠÙˆØªÙŠÙˆØ¨.", "features": ["Ø£ØµÙˆØ§Øª Ø¨Ø´Ø±ÙŠØ© Ø¹Ø±Ø¨ÙŠØ© ÙØµÙŠØ­Ø© ÙˆØ¨Ù„Ù‡Ø¬Ø§Øª Ù…ØªØ¹Ø¯Ø¯Ø© Ø°Ø§Øª Ù†Ø¨Ø±Ø© Ø·Ø¨ÙŠØ¹ÙŠØ© Ù„Ø§ Ù…Ø«ÙŠÙ„ Ù„Ù‡Ø§", "Ù…ÙŠØ²Ø© Ø§Ø³ØªÙ†Ø³Ø§Ø® Ø§Ù„ØµÙˆØª Voice Cloning Ù„Ø¥Ù†Ø´Ø§Ø¡ Ù†Ø³Ø®ØªÙƒ Ø§Ù„ØµÙˆØªÙŠØ© Ø§Ù„Ø®Ø§ØµØ©", "ØªØ¹Ø¯ÙŠÙ„ Ø·Ø¨Ù‚Ø© Ø§Ù„ØµÙˆØª ÙˆØ§Ù„Ø³Ø±Ø¹Ø© ÙˆÙ…Ø³ØªÙˆÙ‰ Ø§Ù„Ù…Ø´Ø§Ø¹Ø± ÙˆØ§Ù„Ø§Ù†ÙØ¹Ø§Ù„Ø§Øª", "ØªØ±Ø®ÙŠØµ ØªØ¬Ø§Ø±ÙŠ ÙƒØ§Ù…Ù„ Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ø£ØµÙˆØ§Øª ÙÙŠ Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ§Ù„Ø£ÙÙ„Ø§Ù… Ø§Ù„ÙˆØ«Ø§Ø¦Ù‚ÙŠØ©"], "where_to_use": ["Ù…Ù†ØµØ© elevenlabs.io"], "how_to_use": ["Ù„ØµÙ‚ Ø§Ù„Ù†Øµ Ø§Ù„Ø¹Ø±Ø¨ÙŠ ÙˆØ§Ø®ØªÙŠØ§Ø± Ø§Ù„ØµÙˆØª Ø§Ù„Ù…Ù†Ø§Ø³Ø¨ ÙˆØªØ­Ù…ÙŠÙ„ Ù…Ù„Ù MP3 ÙÙˆØ±Ø§Ù‹"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¨Ø§Ø´ØªØ±Ø§Ùƒ Starter Ø£Ùˆ Creator.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø¹Ù„Ù‰ elevenlabs.io.", "Ø§Ø®ØªØ± Ù†Ø¨Ø±Ø© Ø§Ù„ØµÙˆØª ÙˆØ§Ù„ØµÙ‚ Ù†ØµÙƒ ÙˆØ§Ø³ØªÙ…Ø¹ Ù„Ù„Ù†ØªÙŠØ¬Ø© Ø§Ù„Ù…Ø°Ù‡Ù„Ø©."], "account_type": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_suno_ai','Suno AI Music Generator Pro 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø³ÙˆÙ†Ùˆ Ù„ØªÙˆÙ„ÙŠØ¯ Ø§Ù„Ù…ÙˆØ³ÙŠÙ‚Ù‰ ÙˆØ§Ù„Ø£Ù„Ø­Ø§Ù† (Suno AI Music)','suno','Ø³ÙˆÙ†Ùˆ Ù„Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ (Suno AI)','design','#E11D48','linear-gradient(135deg, #881337 0%, #be123c 50%, #e11d48 100%)','Suno AI','assets/official_icons/suno.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',30,68,true,'{"usd": 7.0, "sar": 26.8, "yer_sanaa": 3752, "yer_aden": 14000}'::jsonb,'ØªÙˆÙ„ÙŠØ¯ Ø£Ù†Ø§Ø´ÙŠØ¯ ÙˆØ£ØºØ§Ù†Ù ÙˆØ£Ù„Ø­Ø§Ù† ÙƒØ§Ù…Ù„Ø© Ù…Ù† Ø§Ù„ÙƒÙ„Ù…Ø§Øª ÙˆØ§Ù„Ù†ØµÙˆØµ Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© ÙˆØ§Ù„Ø¥Ù†Ø¬Ù„ÙŠØ²ÙŠØ© Ø¨Ø¬ÙˆØ¯Ø© Ø§Ø³ØªÙˆØ¯ÙŠÙˆ Ø§Ø­ØªØ±Ø§ÙÙŠØ© ÙˆØ­Ù‚ÙˆÙ‚ ØªØ¬Ø§Ø±ÙŠØ©.','{"raw_description_ar": "Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø±Ø§Ø¦Ø¯Ø© ÙÙŠ ØªØ­ÙˆÙŠÙ„ Ø§Ù„ÙƒÙ„Ù…Ø§Øª ÙˆØ§Ù„Ø£Ø´Ø¹Ø§Ø± Ø¥Ù„Ù‰ Ù…Ù‚Ø·ÙˆØ¹Ø§Øª Ù…ÙˆØ³ÙŠÙ‚ÙŠØ© ÙˆØ£Ù†Ø§Ø´ÙŠØ¯ Ù…ØªÙƒØ§Ù…Ù„Ø© Ø§Ù„Ù„Ø­Ù† ÙˆØ§Ù„ØºÙ†Ø§Ø¡ Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ.", "features": ["ØªÙˆÙ„ÙŠØ¯ Ø­ØªÙ‰ 500 Ø£ØºÙ†ÙŠØ© Ø£Ùˆ Ù†Ø´ÙŠØ¯ Ø´Ù‡Ø±ÙŠØ§Ù‹ Ø¨Ø¬ÙˆØ¯Ø© ØµÙˆØªÙŠØ© Ø¹Ø§Ù„ÙŠØ©", "Ø­Ù‚ÙˆÙ‚ Ø§Ù„Ù…Ù„ÙƒÙŠØ© Ø§Ù„ØªØ¬Ø§Ø±ÙŠØ© Ø§Ù„ÙƒØ§Ù…Ù„Ø© Ù„Ù„Ø£Ø¹Ù…Ø§Ù„ Ø§Ù„Ù…Ù†ØªØ¬Ø©", "Ø¯Ø¹Ù… Ø§Ù„Ø£Ù†Ù…Ø§Ø· Ø§Ù„Ù…ÙˆØ³ÙŠÙ‚ÙŠØ© ÙˆØ§Ù„Ø¥Ù†Ø´Ø§Ø¯ÙŠØ© Ø§Ù„Ù…Ø®ØªÙ„ÙØ© ÙˆØ§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ©", "Ø¥Ù…ÙƒØ§Ù†ÙŠØ© ØªÙ…Ø¯ÙŠØ¯ Ø§Ù„Ù…Ù‚Ø§Ø·Ø¹ ÙˆØªØ®ØµÙŠØµ Ù†Ù…Ø· Ø§Ù„Ø¹Ø²Ù ÙˆØ§Ù„Ø¥ÙŠÙ‚Ø§Ø¹ Ø¨Ø¯Ù‚Ø©"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ suno.com ÙˆØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ù‡Ø§ØªÙ"], "how_to_use": ["ÙƒØªØ§Ø¨Ø© ÙƒÙ„Ù…Ø§Øª Ø§Ù„Ù‚ØµÙŠØ¯Ø© Ø£Ùˆ Ø§Ù„Ù†Ø´ÙŠØ¯ ÙˆØ§Ø®ØªÙŠØ§Ø± Ø§Ù„Ù†Ù…Ø· Ø§Ù„ÙÙ†ÙŠ"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø² Ø¨Ø®Ø·Ø© Pro.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¹Ù„Ù‰ Ù…ÙˆÙ‚Ø¹ suno.com.", "Ø§ÙƒØªØ¨ ÙƒÙ„Ù…Ø§ØªÙƒ ÙˆØ§Ø¶ØºØ· Create Ù„Ù„Ø§Ø³ØªÙ…Ø§Ø¹ Ù„Ø¥Ù†ØªØ§Ø¬Ùƒ ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_netflix_premium','Netflix Premium 4K UHD 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ù†ØªÙÙ„ÙƒØ³ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… 4K (Netflix UHD) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','entertainment','Ù†ØªÙÙ„ÙƒØ³ (Netflix)','entertainment','#E50914','linear-gradient(135deg, #7f0000 0%, #b30710 50%, #e50914 100%)','Netflix 4K','assets/official_icons/netflix.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ (30 ÙŠÙˆÙ…)','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙÙˆØ±ÙŠ ÙˆØ­Ù„ Ø£ÙŠ ØªÙˆÙ‚Ù Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø± ÙƒØ§Ù…Ù„Ø§Ù‹.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',40,450,true,'{"usd": 3.5, "sar": 13.4, "yer_sanaa": 1876, "yer_aden": 7000}'::jsonb,'Ø£Ø¹Ù„Ù‰ Ø¨Ø§Ù‚Ø© Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø¨Ø¬ÙˆØ¯Ø© 4K Ultra HD ÙˆØµÙˆØª Ø¯ÙˆÙ„Ø¨ÙŠ Ø£ØªÙ…ÙˆØ³ØŒ Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§ØªØŒ Ù…Ø¹ Ù…Ù„Ù Ø´Ø®ØµÙŠ Ø®Ø§Øµ Ø¨Ùƒ Ø¨Ø±Ù‚Ù… Ø³Ø±ÙŠ PIN.','{"raw_description_ar": "Ø§Ø³ØªÙ…ØªØ¹ Ø¨Ù…Ø´Ø§Ù‡Ø¯Ø© Ø£Ø­Ø¯Ø« Ø§Ù„Ø£ÙÙ„Ø§Ù… ÙˆØ§Ù„Ù…Ø³Ù„Ø³Ù„Ø§Øª ÙˆØ§Ù„ÙˆØ«Ø§Ø¦Ù‚ÙŠØ§Øª Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© ÙˆØ§Ù„Ù…Ø³Ù„Ø³Ù„Ø§Øª Ø§Ù„Ù…Ø¹Ø±Ø¨Ø© Ø¨Ø£Ø¹Ù„Ù‰ Ø¬ÙˆØ¯Ø© Ù…Ù…ÙƒÙ†Ø© 4K UHD Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª.", "features": ["Ù…Ø´Ø§Ù‡Ø¯Ø© Ø¨Ø£Ø¹Ù„Ù‰ Ø¯Ù‚Ø© 4K Ultra HD Ù…Ø¹ ØªÙ‚Ù†ÙŠØ© Ø§Ù„Ø£Ù„ÙˆØ§Ù† HDR Ùˆ Dolby Vision", "Ù…Ù„Ù Ø´Ø®ØµÙŠ Ø®Ø§Øµ Ø¨Ùƒ Profile Ù…Ø­Ù…ÙŠ Ø¨Ø±Ù…Ø² Ø³Ø±ÙŠ PIN Ù„Ø®ØµÙˆØµÙŠØ© ØªØ§Ù…Ø©", "Ø¥Ù…ÙƒØ§Ù†ÙŠØ© ØªÙ†Ø²ÙŠÙ„ Ø§Ù„Ø­Ù„Ù‚Ø§Øª ÙˆØ§Ù„Ø£ÙÙ„Ø§Ù… Ù„Ù„Ù…Ø´Ø§Ù‡Ø¯Ø© Ø¨Ø¯ÙˆÙ† Ø¥Ù†ØªØ±Ù†Øª", "ÙŠØ¹Ù…Ù„ Ø¨Ø³Ù„Ø§Ø³Ø© Ø¹Ù„Ù‰ Ø§Ù„Ø´Ø§Ø´Ø§Øª Ø§Ù„Ø°ÙƒÙŠØ© Smart TV ÙˆØ£Ø¬Ù‡Ø²Ø© Ø§Ù„Ù‡Ø§ØªÙ ÙˆØ§Ù„Ù„Ø§Ø¨ØªÙˆØ¨"], "where_to_use": ["Ø§Ù„Ø´Ø§Ø´Ø§Øª Ø§Ù„Ø°ÙƒÙŠØ© (Ø³Ø§Ù…Ø³ÙˆÙ†Ø¬ØŒ Ø¥Ù„ Ø¬ÙŠ)ØŒ Ø§Ù„Ù‡ÙˆØ§ØªÙ (Android & iPhone)ØŒ ÙˆØ§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ±"], "how_to_use": ["ØªØ³Ø¬ÙŠÙ„ Ø§Ù„Ø¯Ø®ÙˆÙ„ ÙˆØ§Ø®ØªÙŠØ§Ø± Ù…Ù„ÙÙƒ Ø§Ù„Ù…Ø®ØµØµ ÙˆØ¥Ø¯Ø®Ø§Ù„ Ø±Ù…Ø²Ùƒ Ø§Ù„Ø³Ø±ÙŠ"], "activation_methods": "Ù…Ù„Ù Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø®Ø§Øµ Ø¨Ùƒ Ø¯Ø§Ø®Ù„ Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…Ø³ØªÙ‚Ø± ÙˆÙ…Ø¶Ù…ÙˆÙ† Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø¥ÙŠÙ…ÙŠÙ„ Ø§Ù„Ø­Ø³Ø§Ø¨ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± ÙˆØ±Ù‚Ù… Ù…Ù„ÙÙƒ ÙˆØ§Ù„Ù€ PIN.", "Ø§ÙØªØ­ ØªØ·Ø¨ÙŠÙ‚ Netflix ÙˆØ³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„.", "Ø§Ø®ØªØ± Ù…Ù„ÙÙƒ Ø§Ù„Ø®Ø§Øµ ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨Ø§Ù„Ù…Ø´Ø§Ù‡Ø¯Ø© Ø§Ù„Ù…Ù…ØªØ¹Ø© Ø¨Ø¬ÙˆØ¯Ø© ÙØ§Ø¦Ù‚Ø©."], "account_type": "Ù…Ù„Ù Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø®Ø§Øµ 4K", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ ÙˆØ¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_youtube_premium','YouTube Premium Individual/Family 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ ÙŠÙˆØªÙŠÙˆØ¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… (YouTube Premium) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','entertainment','ÙŠÙˆØªÙŠÙˆØ¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… (YouTube)','entertainment','#FF0000','linear-gradient(135deg, #880000 0%, #cc0000 50%, #ff0000 100%)','YouTube Premium','assets/official_icons/youtube.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',70,520,true,'{"usd": 2.5, "sar": 9.6, "yer_sanaa": 1340, "yer_aden": 5000}'::jsonb,'Ù…Ø´Ø§Ù‡Ø¯Ø© ÙƒØ§ÙØ© Ù…Ù‚Ø§Ø·Ø¹ ÙŠÙˆØªÙŠÙˆØ¨ Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ù…Ø²Ø¹Ø¬Ø©ØŒ ÙˆØ§Ù„ØªØ´ØºÙŠÙ„ ÙÙŠ Ø§Ù„Ø®Ù„ÙÙŠØ© Ø£Ø«Ù†Ø§Ø¡ Ø¥ØºÙ„Ø§Ù‚ Ø§Ù„Ø´Ø§Ø´Ø©ØŒ ÙˆØ§Ø´ØªØ±Ø§Ùƒ Ù…Ø¬Ø§Ù†ÙŠ ÙÙŠ ØªØ·Ø¨ÙŠÙ‚ YouTube Music.','{"raw_description_ar": "Ø§Ù„ØªØ±Ù‚ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ù„Ø­Ø³Ø§Ø¨Ùƒ ÙÙŠ ÙŠÙˆØªÙŠÙˆØ¨ Ù„Ù„Ø§Ø³ØªÙ…ØªØ§Ø¹ Ø¨ØªØ¬Ø±Ø¨Ø© Ù…Ø´Ø§Ù‡Ø¯Ø© Ù†Ù‚ÙŠØ© Ø®Ø§Ù„ÙŠØ© ØªÙ…Ø§Ù…Ø§Ù‹ Ù…Ù† Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ù…Ø¹ Ø¥Ù…ÙƒØ§Ù†ÙŠØ© ØªØ´ØºÙŠÙ„ Ø§Ù„ØµÙˆØª ÙÙŠ Ø§Ù„Ø®Ù„ÙÙŠØ©.", "features": ["Ø­Ø°Ù ÙƒØ§ÙØ© Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ù‚Ø¨Ù„ ÙˆØ£Ø«Ù†Ø§Ø¡ Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ù†Ù‡Ø§Ø¦ÙŠØ§Ù‹", "Ù…ÙŠØ²Ø© ØªØ´ØºÙŠÙ„ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ ÙˆØ§Ù„ØµÙˆØª ÙÙŠ Ø§Ù„Ø®Ù„ÙÙŠØ© Ø¹Ù†Ø¯ Ù‚ÙÙ„ Ø§Ù„Ø´Ø§Ø´Ø© Ø£Ùˆ ÙØªØ­ ØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø£Ø®Ø±Ù‰", "ØªÙ†Ø²ÙŠÙ„ Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ù„Ù…Ø´Ø§Ù‡Ø¯ØªÙ‡Ø§ ÙÙŠ Ø£ÙŠ ÙˆÙ‚Øª Ø¯ÙˆÙ† Ø§ØªØµØ§Ù„ Ø¨Ø§Ù„Ø¥Ù†ØªØ±Ù†Øª", "ÙˆØµÙˆÙ„ Ù…Ø¬Ø§Ù†ÙŠ ÙˆØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„ØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ù…ÙˆØ³ÙŠÙ‚Ù‰ Ø§Ù„Ø±Ø³Ù…ÙŠ YouTube Music"], "where_to_use": ["ÙƒØ§ÙØ© Ø§Ù„Ø£Ø¬Ù‡Ø²Ø©: Ø§Ù„Ù‡ÙˆØ§ØªÙØŒ Ø§Ù„Ø´Ø§Ø´Ø§Øª Ø§Ù„Ø°ÙƒÙŠØ©ØŒ Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ±ØŒ ÙˆØ§Ù„Ø³ÙŠØ§Ø±Ø§Øª"], "how_to_use": ["Ø§Ø³ØªØ®Ø¯Ø§Ù… ØªØ·Ø¨ÙŠÙ‚ ÙŠÙˆØªÙŠÙˆØ¨ Ø§Ù„Ø±Ø³Ù…ÙŠ ÙƒØ§Ù„Ù…Ø¹ØªØ§Ø¯ Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª"], "activation_methods": "ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ ÙˆÙ…Ø¨Ø§Ø´Ø± Ø¹Ù„Ù‰ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ Ø§Ù„Ø´Ø®ØµÙŠ (Ø¨Ø¯ÙˆÙ† Ø·Ù„Ø¨ ÙƒÙ„Ù…Ø© Ø§Ù„Ø³Ø±).", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ (Gmail) Ø¹Ù†Ø¯ Ø§Ù„Ø·Ù„Ø¨.", "Ø³ØªØµÙ„Ùƒ Ø±Ø³Ø§Ù„Ø© Ø¯Ø¹ÙˆØ© Ø±Ø³Ù…ÙŠØ© Ù…Ù† Google Ø¥Ù„Ù‰ Ø¨Ø±ÙŠØ¯Ùƒ.", "Ø§Ø¶ØºØ· Ø¹Ù„Ù‰ Ù‚Ø¨ÙˆÙ„ Ø§Ù„Ø¯Ø¹ÙˆØ© ÙˆØ³ÙŠØªØ­ÙˆÙ„ Ø­Ø³Ø§Ø¨Ùƒ ÙÙˆØ±Ø§Ù‹ Ø¥Ù„Ù‰ YouTube Premium."], "account_type": "ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ Ø¥ÙŠÙ…ÙŠÙ„Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø±ÙŠØ¯.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_spotify_premium','Spotify Premium Individual 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø³Ø¨ÙˆØªÙŠÙØ§ÙŠ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… (Spotify Premium) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','entertainment','Ø³Ø¨ÙˆØªÙŠÙØ§ÙŠ (Spotify)','entertainment','#1DB954','linear-gradient(135deg, #0d5926 0%, #168a3f 50%, #1db954 100%)','Spotify','assets/official_icons/spotify.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',50,340,true,'{"usd": 2.2, "sar": 8.4, "yer_sanaa": 1179, "yer_aden": 4400}'::jsonb,'Ø§Ø³ØªÙ…Ø§Ø¹ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Ù„Ù„Ù…ÙˆØ³ÙŠÙ‚Ù‰ ÙˆØ§Ù„Ø¨ÙˆØ¯ÙƒØ§Ø³Øª Ø¨Ø¯ÙˆÙ† Ø¥Ø¹Ù„Ø§Ù†Ø§ØªØŒ Ø¨Ø¬ÙˆØ¯Ø© ØµÙˆØªÙŠØ© Ù†Ù‚ÙŠØ© ÙØ§Ø¦Ù‚Ø©ØŒ Ù…Ø¹ Ø¥Ù…ÙƒØ§Ù†ÙŠØ© Ø§Ù„ØªÙ†Ø²ÙŠÙ„ ÙˆØ§Ù„Ø§Ø³ØªÙ…Ø§Ø¹ Ø£ÙˆÙÙ„Ø§ÙŠÙ† ÙˆØªØ®Ø·ÙŠ Ù„Ø§ Ù…Ø­Ø¯ÙˆØ¯.','{"raw_description_ar": "Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„ØµÙˆØªÙŠ Ø§Ù„Ø£ÙˆÙ„ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„Ù„Ø§Ø³ØªÙ…Ø§Ø¹ Ù„ÙƒØ§ÙØ© Ø§Ù„Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„ØµÙˆØªÙŠØ© ÙˆØ§Ù„Ø¨ÙˆØ¯ÙƒØ§Ø³Øª Ø¨Ø¯ÙˆÙ† Ø£ÙŠ ÙÙˆØ§ØµÙ„ Ø¥Ø¹Ù„Ø§Ù†ÙŠØ© ÙˆØ¨Ø£Ø¹Ù„Ù‰ Ø¬ÙˆØ¯Ø© ØµÙˆØªÙŠØ©.", "features": ["Ø§Ø³ØªÙ…Ø§Ø¹ Ù†Ù‚ÙŠ Ø¨Ø¯ÙˆÙ† Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ØªØ¬Ø§Ø±ÙŠØ© Ù…Ø²Ø¹Ø¬Ø© Ù†Ù‡Ø§Ø¦ÙŠØ§Ù‹", "ØªØ®Ø·ÙŠ Ø§Ù„Ø£ØºØ§Ù†ÙŠ ÙˆØ§Ù„Ù…Ù‚Ø§Ø·Ø¹ Ø§Ù„ØµÙˆØªÙŠØ© Ø¨Ø´ÙƒÙ„ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ Unlimited Skips", "ØªÙ†Ø²ÙŠÙ„ Ø§Ù„Ø£Ù„Ø¨ÙˆÙ…Ø§Øª ÙˆØ§Ù„Ø¨ÙˆØ¯ÙƒØ§Ø³Øª Ù„Ù„Ø§Ø³ØªÙ…Ø§Ø¹ Ø¨Ø¯ÙˆÙ† Ø§ØªØµØ§Ù„ Ø¨Ø§Ù„Ø¥Ù†ØªØ±Ù†Øª", "Ø£Ø¹Ù„Ù‰ Ø¬ÙˆØ¯Ø© ØµÙˆØªÙŠØ© Very High Quality (320kbps) ØªÙØ§Ø¹Ù„ÙŠØ©"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ Spotify Ø¹Ù„Ù‰ Ø§Ù„Ù‡ÙˆØ§ØªÙ ÙˆØ§Ù„Ø´Ø§Ø´Ø§Øª ÙˆØ§Ù„Ø³ÙŠØ§Ø±Ø§Øª ÙˆØ³Ù…Ø§Ø¹Ø§Øª Ø§Ù„Ø¨Ù„ÙˆØªÙˆØ«"], "how_to_use": ["ØªØ´ØºÙŠÙ„ Ù‚ÙˆØ§Ø¦Ù… Ø§Ù„ØªØ´ØºÙŠÙ„ Ø§Ù„Ù…ÙØ¶Ù„Ø© ÙˆØ§Ù„Ø¨ÙˆØ¯ÙƒØ§Ø³Øª ÙŠÙˆÙ…ÙŠØ§Ù‹"], "activation_methods": "ØªØ±Ù‚ÙŠØ© Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ Ø±Ø³Ù…ÙŠØ§Ù‹ Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯ Ø­Ø³Ø§Ø¨Ùƒ Ø£Ùˆ Ø§Ø³ØªÙ„Ù… Ø§Ù„Ø­Ø³Ø§Ø¨ Ø§Ù„Ø¬Ø§Ù‡Ø² Ø§Ù„Ù…ÙØ¹Ù„.", "Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨Ø§Ù„Ù…ÙˆØ³ÙŠÙ‚Ù‰ ÙˆØ§Ù„Ø¨ÙˆØ¯ÙƒØ§Ø³Øª Ø¨Ù„Ø§ Ø­Ø¯ÙˆØ¯."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_discord_nitro','Discord Nitro Full Boost Plan 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯ Ù†ÙŠØªØ±Ùˆ (Discord Nitro) - Ø´Ù‡Ø± ÙƒØ§Ù…Ù„','discord','Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯ (Discord)','entertainment','#5865F2','linear-gradient(135deg, #2b327b 0%, #4752c4 50%, #5865f2 100%)','Discord Nitro','assets/official_icons/discord.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',35,110,true,'{"usd": 5.5, "sar": 21.0, "yer_sanaa": 2948, "yer_aden": 11000}'::jsonb,'Ø¨Ø§Ù‚Ø© Ù†ÙŠØªØ±Ùˆ Ø§Ù„ÙƒØ§Ù…Ù„Ø© Ù…Ø¹ 2 Ø³ÙŠØ±ÙØ± Ø¨ÙˆØ³ØªØŒ ÙˆØ¨Ø« Ø£Ù„Ø¹Ø§Ø¨ Ø¨Ø¯Ù‚Ø© 4K 60fpsØŒ ÙˆØ±ÙØ¹ Ù…Ù„ÙØ§Øª Ø¨Ø­Ø¬Ù… 500MBØŒ ÙˆØ§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„Ø±Ù…ÙˆØ² Ø§Ù„ØªØ¹Ø¨ÙŠØ±ÙŠØ© ÙÙŠ Ø£ÙŠ Ù…ÙƒØ§Ù†.','{"raw_description_ar": "Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„Ø£ÙØ¶Ù„ Ù„Ù…Ø­Ø¨ÙŠ Ø§Ù„Ø£Ù„Ø¹Ø§Ø¨ ÙˆÙ…Ø¬ØªÙ…Ø¹Ø§Øª Ø§Ù„ØªÙ‚Ù†ÙŠØ© Ø¹Ù„Ù‰ Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯ Ù…Ø¹ ÙØªØ­ ÙƒØ§ÙØ© Ù…ÙŠØ²Ø§Øª Ø§Ù„ØªØ®ØµÙŠØµ ÙˆØ§Ù„Ù…Ø¸Ù‡Ø± ÙˆØ§Ù„Ø¨Ø«.", "features": ["2 ØªØ±Ù‚ÙŠØ§Øª Ù…Ø¬Ø§Ù†ÙŠØ© Ù„Ù„Ø³ÙŠØ±ÙØ±Ø§Øª (2 Server Boosts) Ø´Ù‡Ø±ÙŠØ§Ù‹ Ù…Ø¹ Ø®ØµÙ… 30% Ù„Ù„Ø¨Ù‚ÙŠØ©", "Ù…Ø´Ø§Ø±ÙƒØ© Ø´Ø§Ø´Ø© ÙˆØ¨Ø« Ø¨Ø¯Ù‚Ø© ÙØ§Ø¦Ù‚Ø© HD 4K Ø¨Ù…Ø¹Ø¯Ù„ 60 Ø¥Ø·Ø§Ø± ÙÙŠ Ø§Ù„Ø«Ø§Ù†ÙŠØ©", "Ø±ÙØ¹ Ù…Ù„ÙØ§Øª ÙˆÙ…Ø³ØªÙ†Ø¯Ø§Øª ÙˆÙÙŠØ¯ÙŠÙˆÙ‡Ø§Øª Ø¶Ø®Ù…Ø© Ø­ØªÙ‰ 500 Ù…ÙŠØ¬Ø§Ø¨Ø§ÙŠØª", "ØªØ®ØµÙŠØµ ÙƒØ§Ù…Ù„ Ù„Ù„Ù…Ù„Ù Ø§Ù„Ø´Ø®ØµÙŠ: ØµÙˆØ± Ù…ØªØ­Ø±ÙƒØ© GIF ÙˆØ¨Ø§Ù†Ø± Ù…Ø®ØµØµ ÙˆØ´Ø§Ø±Ø§Øª Ù†Ø§Ø¯Ø±Ø©"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ Discord Ø¹Ù„Ù‰ Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ù‡Ø§ØªÙ ÙˆØ§Ù„Ù…ØªØµÙØ­"], "how_to_use": ["ØªÙØ¹ÙŠÙ„ Ø§Ù„Ø±Ø§Ø¨Ø· ÙÙŠ Ø­Ø³Ø§Ø¨Ùƒ Ø£Ùˆ Ø§Ø³ØªÙ„Ø§Ù… ÙƒÙˆØ¯ Ø§Ù„Ù‡Ø¯ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠ"], "activation_methods": "Ø±Ø§Ø¨Ø· ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ù…Ø¨Ø§Ø´Ø± (Gift Link) Ù„Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ.", "step_by_step_activation": ["Ø§Ø³ØªÙ„Ù… Ø±Ø§Ø¨Ø· Ù‡Ø¯ÙŠØ© Ø¯ÙŠØ³ÙƒÙˆØ±Ø¯ Ù†ÙŠØªØ±Ùˆ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "Ø§ÙØªØ­ Ø§Ù„Ø±Ø§Ø¨Ø· ÙˆØ£Ù†Øª Ù…Ø³Ø¬Ù„ ÙÙŠ Ø­Ø³Ø§Ø¨Ùƒ ÙˆØ§Ø¶ØºØ· Ù‚Ø¨ÙˆÙ„ Accept Gift.", "Ø³ÙŠØªÙ… ØªÙØ¹ÙŠÙ„ Ù†ÙŠØªØ±Ùˆ ÙÙŠ Ø­Ø³Ø§Ø¨Ùƒ ÙÙˆØ±Ø§Ù‹ Ø¨ÙƒÙ„ Ù…Ù…ÙŠØ²Ø§ØªÙ‡."], "account_type": "Ø±Ø§Ø¨Ø· ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_telegram_premium','Telegram Premium Official 3 Months','Ø§Ø´ØªØ±Ø§Ùƒ ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ (Telegram Premium) - 3 Ø£Ø´Ù‡Ø±','telegram','ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… (Telegram)','productivity','#229ED9','linear-gradient(135deg, #0f5478 0%, #1773a4 50%, #229ed9 100%)','Telegram Premium','assets/official_icons/telegram.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ù…Ø¯Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ (3 Ø£Ø´Ù‡Ø±)','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ ÙƒØ§Ù…Ù„ Ù…ÙˆØ«Ù‚ Ø¹Ù„Ù‰ ÙŠÙˆØ²Ø± Ø­Ø³Ø§Ø¨Ùƒ Ø¨Ø¯ÙˆÙ† Ø§Ù„Ø­Ø§Ø¬Ø© Ù„ÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ±.','3 Ø£Ø´Ù‡Ø± (90 ÙŠÙˆÙ…)',55,260,true,'{"usd": 9.0, "sar": 34.5, "yer_sanaa": 4824, "yer_aden": 18000}'::jsonb,'ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ ÙŠÙˆØ²Ø± Ø­Ø³Ø§Ø¨Ùƒ: Ø´Ø§Ø±Ø© Ø§Ù„Ù†Ø¬Ù…Ø© Ø§Ù„Ù…Ø¶ÙŠØ¦Ø©ØŒ Ø±ÙØ¹ Ù…Ù„ÙØ§Øª Ø­ØªÙ‰ 4GBØŒ ØªØ­ÙˆÙŠÙ„ Ø§Ù„Ø±Ø³Ø§Ø¦Ù„ Ø§Ù„ØµÙˆØªÙŠØ© Ù„Ù†ØµÙˆØµØŒ ÙˆØ³Ø±Ø¹Ø© ØªÙ†Ø²ÙŠÙ„ Ù…Ø¶Ø§Ø¹ÙØ©.','{"raw_description_ar": "Ø§Ù„ØªØ±Ù‚ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ø§Ù„Ù…Ø±Ù…ÙˆÙ‚Ø© Ù„ØªØ·Ø¨ÙŠÙ‚ ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… ØªÙ…Ù†Ø­Ùƒ Ø´Ø§Ø±Ø© Ø§Ù„Ù†Ø¬Ù…Ø© Ø§Ù„Ø²Ø±Ù‚Ø§Ø¡ Ø§Ù„Ù…Ø¶ÙŠØ¦Ø© Ø¨Ø¬Ø§Ù†Ø¨ Ø§Ø³Ù…ÙƒØŒ ÙˆÙ…Ø¶Ø§Ø¹ÙØ© ÙƒØ§ÙØ© Ø­Ø¯ÙˆØ¯ Ø§Ù„ØªØ·Ø¨ÙŠÙ‚ ÙˆØ¥Ù„ØºØ§Ø¡ Ø£ÙŠ Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ø¨Ø§Ù„Ù‚Ù†ÙˆØ§Øª.", "features": ["Ø´Ø§Ø±Ø© Ø§Ù„Ù†Ø¬Ù…Ø© Ø§Ù„Ù…Ù…ÙŠØ²Ø© Ø¨Ø¬Ø§Ù†Ø¨ Ø§Ø³Ù…Ùƒ ÙÙŠ Ø§Ù„Ù…Ø­Ø§Ø¯Ø«Ø§Øª ÙˆØ§Ù„Ù‚Ù†ÙˆØ§Øª", "Ø±ÙØ¹ ÙˆÙ…Ø´Ø§Ø±ÙƒØ© Ù…Ù„ÙØ§Øª Ø¹Ù…Ù„Ø§Ù‚Ø© ØªØµÙ„ Ø¥Ù„Ù‰ 4 Ø¬ÙŠØ¬Ø§Ø¨Ø§ÙŠØª Ù„Ù„Ù…Ù„Ù Ø§Ù„ÙˆØ§Ø­Ø¯", "ØªØ­ÙˆÙŠÙ„ Ø§Ù„ØªØ³Ø¬ÙŠÙ„Ø§Øª Ø§Ù„ØµÙˆØªÙŠØ© ÙˆÙ…Ù‚Ø§Ø·Ø¹ Ø§Ù„ÙÙŠØ¯ÙŠÙˆ Ø¥Ù„Ù‰ Ù†ØµÙˆØµ Ù…ÙƒØªÙˆØ¨Ø© ÙÙˆØ±Ø§Ù‹", "Ø³Ø±Ø¹Ø© ØªÙ†Ø²ÙŠÙ„ ÙØ§Ø¦Ù‚Ø© ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Ù„Ù„ÙˆØ³Ø§Ø¦Ø· ÙˆØ§Ù„Ù…Ù„ÙØ§Øª ÙˆØ§Ù„Ø£ÙÙ„Ø§Ù…", "Ù…Ø¶Ø§Ø¹ÙØ© Ø¹Ø¯Ø¯ Ø§Ù„Ù‚Ù†ÙˆØ§Øª ÙˆØ§Ù„Ù…Ø¬Ù„Ø¯Ø§Øª ÙˆØ§Ù„Ù…Ø­Ø§Ø¯Ø«Ø§Øª Ø§Ù„Ù…Ø«Ø¨ØªØ© Ù…Ø±ØªÙŠÙ†"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ Telegram Ø¹Ù„Ù‰ Ø§Ù„Ù‡ÙˆØ§ØªÙ ÙˆØ£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ù…ØªØµÙØ­"], "how_to_use": ["Ø¥Ø±Ø³Ø§Ù„ Ø§Ø³Ù… Ø§Ù„Ù…Ø³ØªØ®Ø¯Ù… Ø§Ù„Ø®Ø§Øµ Ø¨Ùƒ (Username) ÙÙ‚Ø· Ù„Ù†Ø±Ø³Ù„ Ù„Ùƒ Ø§Ù„ØªÙØ¹ÙŠÙ„ ÙƒÙ‡Ø¯ÙŠØ© Ø±Ø³Ù…ÙŠØ©"], "activation_methods": "Ø¥Ù‡Ø¯Ø§Ø¡ Ø±Ø³Ù…ÙŠ Ù…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± Ù…Ù†ØµØ© Fragment Ø§Ù„ØªØ§Ø¨Ø¹Ø© Ù„ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… Ø¥Ù„Ù‰ Ø§Ø³Ù… Ù…Ø³ØªØ®Ø¯Ù… Ø­Ø³Ø§Ø¨Ùƒ (Ø¨Ø¯ÙˆÙ† Ø·Ù„Ø¨ Ø±Ù‚Ù… Ø§Ù„Ù‡Ø§ØªÙ Ø£Ùˆ ÙƒÙ„Ù…Ø© Ø§Ù„Ø³Ø± Ø¥Ø·Ù„Ø§Ù‚Ø§Ù‹).", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø§Ø³Ù… Ø§Ù„Ù…Ø³ØªØ®Ø¯Ù… Ø§Ù„Ø®Ø§Øµ Ø¨Ùƒ ÙÙŠ ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… (@username).", "Ù†Ø±Ø³Ù„ Ù„Ùƒ Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„ØªØ±Ù‚ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© ÙƒÙ‡Ø¯ÙŠØ© Ù…Ø¨Ø§Ø´Ø±Ø©.", "Ø³ØªØµÙ„Ùƒ Ø±Ø³Ø§Ù„Ø© ØªÙ‡Ù†Ø¦Ø© Ù…Ù† ØªÙŠÙ„ÙŠØ¬Ø±Ø§Ù… ÙˆØªØªØ­ÙˆÙ„ Ø´Ø§Ø±Ø© Ø­Ø³Ø§Ø¨Ùƒ Ø¥Ù„Ù‰ Premium ÙÙˆØ±Ø§Ù‹."], "account_type": "ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ ÙˆÙ…Ø¨Ø§Ø´Ø± Ø¹Ù„Ù‰ ÙŠÙˆØ²Ø±Ùƒ.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_notion_ai','Notion Plus & Notion AI 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ù†ÙˆØ´Ù† Ø§Ù„Ø°ÙƒÙŠ Ù„Ù„Ø¥Ù†ØªØ§Ø¬ÙŠØ© (Notion AI Pro) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','notion','Ù†ÙˆØ´Ù† (Notion)','productivity','#000000','linear-gradient(135deg, #18181b 0%, #27272a 50%, #3f3f46 100%)','Notion AI','assets/official_icons/notion.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',30,115,true,'{"usd": 8.0, "sar": 30.7, "yer_sanaa": 4288, "yer_aden": 16000}'::jsonb,'Ù…Ù†ØµØ© Ø¥Ø¯Ø§Ø±Ø© Ø§Ù„Ù…Ø´Ø§Ø±ÙŠØ¹ ÙˆØªÙ†Ø¸ÙŠÙ… Ø§Ù„Ø­ÙŠØ§Ø© ÙˆØ§Ù„Ø£Ø¹Ù…Ø§Ù„ Ø§Ù„Ø£ÙˆÙ„Ù‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù…Ø¹ Ø§Ù„Ù…Ø³Ø§Ø¹Ø¯ Ø§Ù„Ø°ÙƒÙŠ Ù„ÙƒØªØ§Ø¨Ø© Ø§Ù„Ù…Ù„Ø§Ø­Ø¸Ø§Øª ÙˆØªÙ„Ø®ÙŠØµ Ø§Ù„Ø¬Ø¯Ø§ÙˆÙ„ ÙˆØ§Ù„Ù…Ø´Ø§Ø±ÙŠØ¹.','{"raw_description_ar": "Ø§Ù„Ø£Ø¯Ø§Ø© Ø§Ù„Ø´Ø§Ù…Ù„Ø© Ù„Ù„Ø·Ù„Ø§Ø¨ ÙˆØ§Ù„Ø´Ø±ÙƒØ§Øª Ù„Ø¥Ø¯Ø§Ø±Ø© Ù‚ÙˆØ§Ø¹Ø¯ Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª ÙˆØ§Ù„Ù…Ù‡Ø§Ù… Ø§Ù„ÙŠÙˆÙ…ÙŠØ© ÙˆØªÙˆØ«ÙŠÙ‚ Ø§Ù„Ù…Ø´Ø§Ø±ÙŠØ¹ Ø¨Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ø§Ù„ØªÙˆÙ„ÙŠØ¯ÙŠ.", "features": ["ÙˆØµÙˆÙ„ ÙƒØ§Ù…Ù„ Ù„Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ø§Ù„Ù…Ø¯Ù…Ø¬ Notion AI Ù„ØªÙ„Ø®ÙŠØµ ÙˆÙƒØªØ§Ø¨Ø© Ø§Ù„Ù†ØµÙˆØµ", "Ù…Ø³Ø§Ø­Ø© ØªØ®Ø²ÙŠÙ† ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Ù„Ø±ÙØ¹ Ø§Ù„Ù…Ù„ÙØ§Øª ÙˆØ§Ù„Ù…Ø±ÙÙ‚Ø§Øª", "ØªØ§Ø±ÙŠØ® ØªØ¹Ø¯ÙŠÙ„ Ø§Ù„ØµÙØ­Ø§Øª ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯ ÙˆØ§Ø³ØªØ¹Ø§Ø¯Ø© Ø§Ù„Ø¥ØµØ¯Ø§Ø±Ø§Øª Ø§Ù„Ø³Ø§Ø¨Ù‚Ø©", "Ø¯Ø¹ÙˆØ© Ø­ØªÙ‰ 100 Ø¶ÙŠÙ Ù„Ù„Ù…Ø´Ø§Ø±ÙƒØ© ÙˆØ§Ù„ØªØ¹Ø§ÙˆÙ† Ø¹Ù„Ù‰ ØµÙØ­Ø§Øª Ù…Ø­Ø¯Ø¯Ø©"], "where_to_use": ["Ø§Ù„Ù…ØªØµÙØ­ ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø³Ø·Ø­ Ø§Ù„Ù…ÙƒØªØ¨ Ù„Ù†Ø¸Ø§Ù…ÙŠ Windows Ùˆ Mac ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø§Ù„Ù‡ÙˆØ§ØªÙ"], "how_to_use": ["Ø¨Ù†Ø§Ø¡ Ù…Ø³Ø§Ø­Ø§Øª Ø§Ù„Ø¹Ù…Ù„ ÙˆÙ„ÙˆØ­Ø§Øª ÙƒØ§Ù†Ø¨Ø§Ù† ÙˆÙ‚ÙˆØ§Ø¹Ø¯ Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª ÙˆØ¬Ø¯Ø§ÙˆÙ„ Ø§Ù„Ù…Ø°Ø§ÙƒØ±Ø©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù‘Ù„ Ø¨Ø§Ù„ÙƒØ§Ù…Ù„ Ø£Ùˆ ØªØ±Ù‚ÙŠØ© Ù…Ø³Ø§Ø­Ø© Ø¹Ù…Ù„Ùƒ.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø© Ù„Ùƒ.", "Ø§Ø¨Ø¯Ø£ Ø¨Ø¨Ù†Ø§Ø¡ Ù‚ÙˆØ§Ù„Ø¨Ùƒ ÙˆØ§Ø³ØªØ®Ø¯Ù… Ø§Ù„Ø°ÙƒØ§Ø¡ Ø§Ù„Ø§ØµØ·Ù†Ø§Ø¹ÙŠ Ù„ÙƒØªØ§Ø¨Ø© Ø§Ù„Ù…Ø­ØªÙˆÙ‰ ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±Ùˆ Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_duolingo_super','Duolingo Super Family Plan 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ø¯ÙˆÙˆÙ„ÙŠÙ†Ø¬Ùˆ Ù„ØªØ¹Ù„Ù… Ø§Ù„Ù„ØºØ§Øª (Duolingo Super) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','duolingo','Ø¯ÙˆÙˆÙ„ÙŠÙ†Ø¬Ùˆ (Duolingo)','productivity','#58CC02','linear-gradient(135deg, #2d6a01 0%, #3f9502 50%, #58cc02 100%)','Duolingo Super','assets/official_icons/duolingo.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',40,230,true,'{"usd": 4.5, "sar": 17.2, "yer_sanaa": 2412, "yer_aden": 9000}'::jsonb,'ØªØ¹Ù„Ù… Ø§Ù„Ø¥Ù†Ø¬Ù„ÙŠØ²ÙŠØ© ÙˆØ§Ù„Ù„ØºØ§Øª Ø¨Ø¯ÙˆÙ† Ø¥Ø¹Ù„Ø§Ù†Ø§ØªØŒ Ù…Ø¹ Ù‚Ù„ÙˆØ¨ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Ù„Ø¹Ø¯Ù… Ø§Ù„ØªÙˆÙ‚Ù Ø¹Ù†Ø¯ Ø§Ù„Ø®Ø·Ø£ØŒ ÙˆØ§Ø®ØªØ¨Ø§Ø±Ø§Øª ØªØ®Ø·ÙŠ Ø§Ù„Ù…Ø³ØªÙˆÙŠØ§Øª Ø¨Ø¯ÙˆÙ† Ù‚ÙŠÙˆØ¯.','{"raw_description_ar": "Ø§Ù„ØªØ·Ø¨ÙŠÙ‚ Ø§Ù„Ø£ÙƒØ«Ø± Ù…ØªØ¹Ø© ÙˆÙØ¹Ø§Ù„ÙŠØ© Ù„ØªØ¹Ù„Ù… Ø§Ù„Ù„ØºØ§Øª Ø§Ù„Ø£Ø¬Ù†Ø¨ÙŠØ© Ø¨Ø§Ù„ÙƒØ§Ù…Ù„ Ù…Ø¹ Ù…ÙŠØ²Ø§Øª Super Ø§Ù„Ø­ØµØ±ÙŠØ© Ù„ØªØ³Ø±ÙŠØ¹ Ø§Ù„ØªØ¹Ù„Ù… ÙˆØ¥ØªÙ‚Ø§Ù† Ø§Ù„Ù…Ø­Ø§Ø¯Ø«Ø©.", "features": ["Ù‚Ù„ÙˆØ¨ ÙˆØ·Ø§Ù‚Ø© ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Unlimited Hearts Ù„Ù„Ø§Ø³ØªÙ…Ø±Ø§Ø± ÙÙŠ Ø§Ù„ØªØ¹Ù„Ù… Ø¯ÙˆÙ† Ø§Ù†ØªØ¸Ø§Ø±", "Ø¥Ù„ØºØ§Ø¡ ÙƒØ§ÙØ© Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ø§Ù„ØªØ±ÙˆÙŠØ¬ÙŠØ© Ù„ØªÙˆÙÙŠØ± Ø¨ÙŠØ¦Ø© ØªØ¹Ù„ÙŠÙ…ÙŠØ© Ù‡Ø§Ø¯Ø¦Ø© ÙˆØ³Ø±ÙŠØ¹Ø©", "Ù…Ø±Ø§Ø¬Ø¹Ø© Ø§Ù„Ø£Ø®Ø·Ø§Ø¡ ÙˆØªØ¯Ø±ÙŠØ¨Ø§Øª Ù…Ø®ØµØµØ© Ù„ØªØ«Ø¨ÙŠØª Ø§Ù„Ù‚ÙˆØ§Ø¹Ø¯ ÙˆØ§Ù„Ù…ÙØ±Ø¯Ø§Øª Ø§Ù„ØµØ¹Ø¨Ø©", "Ø§Ø®ØªØ¨Ø§Ø±Ø§Øª Ù‚ÙŠØ§Ø³ Ø§Ù„Ù…Ø³ØªÙˆÙ‰ ÙˆØªØ¬Ø§ÙˆØ² Ø§Ù„Ø¯Ø±ÙˆØ³ Ø§Ù„Ø³Ù‡Ù„Ø© Ù…Ø¬Ø§Ù†Ø§Ù‹"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ Duolingo Ø¹Ù„Ù‰ Ø£Ø¬Ù‡Ø²Ø© iPhone Ùˆ Android ÙˆØ§Ù„Ù…ØªØµÙØ­"], "how_to_use": ["Ø§Ù„Ù…Ù…Ø§Ø±Ø³Ø© Ø§Ù„ÙŠÙˆÙ…ÙŠØ© Ù„Ù„Ø¯Ø±ÙˆØ³ Ø§Ù„ØªÙØ§Ø¹Ù„ÙŠØ© ÙˆØ§Ù„Ø§Ø³ØªÙ…Ø§Ø¹ Ù„Ù„Ù…Ø­Ø§Ø¯Ø«Ø§Øª"], "activation_methods": "Ø¥Ø¶Ø§ÙØ© Ø±Ø³Ù…ÙŠØ© Ø¹Ù„Ù‰ Ø¨Ø±ÙŠØ¯ Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ Ø¨Ø¯ÙˆÙ† Ø§Ù„Ø­Ø§Ø¬Ø© Ù„ÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ±.", "step_by_step_activation": ["Ø£Ø±Ø³Ù„ Ø¨Ø±ÙŠØ¯Ùƒ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ Ø§Ù„Ù…Ø³Ø¬Ù„ ÙÙŠ Ø¯ÙˆÙˆÙ„ÙŠÙ†Ø¬Ùˆ.", "Ø³ØªØµÙ„Ùƒ Ø¯Ø¹ÙˆØ© Ø±Ø³Ù…ÙŠØ© Ù„Ù„Ø§Ù†Ø¶Ù…Ø§Ù… Ø¥Ù„Ù‰ Ø®Ø·Ø© Super Ø§Ù„Ø¹Ø§Ø¦Ù„ÙŠØ©.", "Ø§Ù‚Ø¨Ù„ Ø§Ù„Ø¯Ø¹ÙˆØ© ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨Ù‚Ù„ÙˆØ¨ ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© ÙˆØ¨Ø¯ÙˆÙ† Ø¥Ø¹Ù„Ø§Ù†Ø§Øª Ù„Ù…Ø¯Ø© Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©."], "account_type": "ØªÙØ¹ÙŠÙ„ Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ Ø­Ø³Ø§Ø¨Ùƒ Ø§Ù„Ø´Ø®ØµÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø±ÙŠØ¯.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_tradingview_premium','TradingView Premium Plan 1 Month','Ø§Ø´ØªØ±Ø§Ùƒ ØªØ±ÙŠØ¯Ù†Ø¬ ÙÙŠÙˆ Ù„ØªØ­Ù„ÙŠÙ„ Ø§Ù„Ø£Ø³ÙˆØ§Ù‚ (TradingView Premium)','tradingview','ØªØ±ÙŠØ¯Ù†Ø¬ ÙÙŠÙˆ (TradingView)','productivity','#2962FF','linear-gradient(135deg, #1034a6 0%, #1e4bd8 50%, #2962ff 100%)','TradingView','assets/official_icons/tradingview.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø´Ù‡Ø±.','Ø´Ù‡Ø± ÙƒØ§Ù…Ù„ (30 ÙŠÙˆÙ…)',25,85,true,'{"usd": 9.5, "sar": 36.4, "yer_sanaa": 5092, "yer_aden": 19000}'::jsonb,'Ø§Ù„Ù…Ù†ØµØ© Ø§Ù„Ø£ÙˆÙ„Ù‰ Ù„Ù…ØªØ¯Ø§ÙˆÙ„ÙŠ Ø§Ù„Ø¹Ù…Ù„Ø§Øª Ø§Ù„Ø±Ù‚Ù…ÙŠØ© ÙˆØ§Ù„Ø£Ø³Ù‡Ù… ÙˆØ§Ù„ÙÙˆØ±ÙƒØ³ Ù…Ø¹ 25 Ù…Ø¤Ø´Ø± ÙÙŠ Ø§Ù„Ø±Ø³Ù… Ø§Ù„Ø¨ÙŠØ§Ù†ÙŠ Ø§Ù„ÙˆØ§Ø­Ø¯ØŒ Ùˆ8 Ø±Ø³ÙˆÙ… Ø¨ÙŠØ§Ù†ÙŠØ© ÙÙŠ Ø´Ø§Ø´Ø© ÙˆØ§Ø­Ø¯Ø©.','{"raw_description_ar": "Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ Ø§Ù„Ø§Ø­ØªØ±Ø§ÙÙŠ Ø§Ù„Ø£Ù‚ÙˆÙ‰ Ù„Ù„Ù…ØªØ¯Ø§ÙˆÙ„ÙŠÙ† ÙˆØ§Ù„Ù…Ø­Ù„Ù„ÙŠÙ† Ø§Ù„Ù…Ø§Ù„ÙŠÙŠÙ† Ù„ØªØ­Ù„ÙŠÙ„ Ø­Ø±ÙƒØ© Ø§Ù„Ø£Ø³ÙˆØ§Ù‚ Ø§Ù„Ù…Ø§Ù„ÙŠØ© Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ø¨Ø¯Ù‚Ø© Ù…ØªÙ†Ø§Ù‡ÙŠØ©.", "features": ["Ø¥Ù…ÙƒØ§Ù†ÙŠØ© ÙØªØ­ Ø­ØªÙ‰ 8 Ø´Ø§Ø´Ø§Øª ÙˆØ±Ø³ÙˆÙ… Ø¨ÙŠØ§Ù†ÙŠØ© ÙÙŠ Ù†Ø§ÙØ°Ø© ÙˆØ§Ø­Ø¯Ø© Ù…ØªØ²Ø§Ù…Ù†Ø©", "Ø¥Ø¶Ø§ÙØ© Ø­ØªÙ‰ 25 Ù…Ø¤Ø´Ø±Ø§Ù‹ ÙÙ†ÙŠØ§Ù‹ Ù„ÙƒÙ„ Ø´Ø§Ø´Ø© ØªØ­Ù„ÙŠÙ„ÙŠØ©", "ØªÙ†Ø¨ÙŠÙ‡Ø§Øª ÙÙˆØ±ÙŠØ© ØºÙŠØ± Ù…Ø­Ø¯ÙˆØ¯Ø© Ø¹Ø¨Ø± Ø§Ù„Ø±Ø³Ø§Ø¦Ù„ Ø§Ù„Ù‚ØµÙŠØ±Ø© ÙˆØ§Ù„Ø¨Ø±ÙŠØ¯ ÙˆØ§Ù„ØªØ·Ø¨ÙŠÙ‚", "Ø¨ÙŠØ§Ù†Ø§Øª ÙˆÙÙˆØ§ØµÙ„ Ø²Ù…Ù†ÙŠØ© Ø«Ø§Ù†ÙŠØ© ÙØ§Ø¦Ù‚Ø© Ø§Ù„Ø¯Ù‚Ø© Ù„ØªØ­Ù„ÙŠÙ„ Ø­Ø±ÙƒØ© Ø§Ù„Ø³ÙŠÙˆÙ„Ø©"], "where_to_use": ["Ù…ÙˆÙ‚Ø¹ tradingview.com ÙˆØªØ·Ø¨ÙŠÙ‚Ø§Øª Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ù‡ÙˆØ§ØªÙ"], "how_to_use": ["Ø§Ù„ØªØ­Ù„ÙŠÙ„ Ø§Ù„ÙÙ†ÙŠ Ù„Ù„Ø¹Ù…Ù„Ø§Øª Ø§Ù„Ø±Ù‚Ù…ÙŠØ© ÙˆØ§Ù„Ø°Ù‡Ø¨ ÙˆØ§Ù„Ø¹Ù…Ù„Ø§Øª Ø§Ù„Ø£Ø¬Ù†Ø¨ÙŠØ©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ Ø¬Ø§Ù‡Ø² Ù„Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø§Ù„ÙÙˆØ±ÙŠ.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙÙŠ ØªØ±ÙŠØ¯Ù†Ø¬ ÙÙŠÙˆ Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø©.", "Ø§ÙØªØ­ Ø§Ù„Ø´Ø§Ø±Øª ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨ÙƒØ§ÙØ© Ù…Ø¤Ø´Ø±Ø§Øª Ø¨Ø§Ù‚Ø© Premium ÙÙˆØ±Ø§Ù‹."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_win11_pro','Windows 11 Pro OEM/Retail Original License Key','Ù…ÙØªØ§Ø­ ØªÙ†Ø´ÙŠØ· ÙˆÙŠÙ†Ø¯ÙˆØ² 11 Ø¨Ø±Ùˆ Ø£ØµÙ„ÙŠ (Windows 11 Pro) - Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø©','microsoft','Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª ÙˆÙŠÙ†Ø¯ÙˆØ² (Windows)','microsoft','#0078D4','linear-gradient(135deg, #003e73 0%, #005a9e 50%, #0078d4 100%)','Windows 11','assets/official_icons/windows.svg',true,'Ø¶Ù…Ø§Ù† Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© ÙˆØªÙ†Ø´ÙŠØ· Ø±Ø³Ù…ÙŠ Ø¯Ø§Ø¦Ù…','Ø¶Ù…Ø§Ù† ØªÙ†Ø´ÙŠØ· Ø±Ù‚Ù…ÙŠ Ø±Ø³Ù…ÙŠ Ø¯Ø§Ø¦Ù… ÙŠØ±ØªØ¨Ø· Ø¨Ø§Ù„Ù„ÙˆØ­Ø© Ø§Ù„Ø£Ù… Ù„Ø¬Ù‡Ø§Ø²Ùƒ Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø©.','Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© (ØªÙ†Ø´ÙŠØ· Ø¯Ø§Ø¦Ù…)',100,680,true,'{"usd": 3.0, "sar": 11.5, "yer_sanaa": 1608, "yer_aden": 6000}'::jsonb,'Ù…ÙØªØ§Ø­ Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ 100% Ù„ØªÙ†Ø´ÙŠØ· Windows 11 Pro Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© Ù…Ø¹ Ø§Ø³ØªÙ„Ø§Ù… ÙƒØ§ÙØ© Ø§Ù„ØªØ­Ø¯ÙŠØ«Ø§Øª Ø§Ù„Ø£Ù…Ù†ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ù…Ù† Ø³ÙŠØ±ÙØ±Ø§Øª Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª Ù…Ø¨Ø§Ø´Ø±Ø©.','{"raw_description_ar": "ØªØ®Ù„Øµ Ù…Ù† Ø¹Ù„Ø§Ù…Ø© Ø§Ù„ØªÙ†Ø´ÙŠØ· Ø§Ù„Ù…Ø§Ø¦ÙŠØ© Ø§Ù„Ù…Ø²Ø¹Ø¬Ø© ÙˆØ§Ø­ØµÙ„ Ø¹Ù„Ù‰ ØªØ±Ù‚ÙŠØ© Ø±Ø³Ù…ÙŠØ© ÙƒØ§Ù…Ù„Ø© Ù„Ù†Ø¸Ø§Ù… Ø§Ù„ØªØ´ØºÙŠÙ„ ÙˆÙŠÙ†Ø¯ÙˆØ² 11 Ø¨Ø±Ùˆ Ù„ØªÙØ¹ÙŠÙ„ ÙƒØ§ÙØ© Ù…ÙŠØ²Ø§Øª Ø§Ù„Ø£Ù…Ø§Ù† ÙˆØ§Ù„Ø£Ø¯Ø§Ø¡ Ø§Ù„Ø¹Ø§Ù„ÙŠ.", "features": ["ØªÙ†Ø´ÙŠØ· Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© Ù„Ø¬Ù‡Ø§Ø² ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ø­Ø¯ (ÙŠØ±ØªØ¨Ø· Ø¨Ø§Ù„Ø¹ØªØ§Ø¯ Hardware)", "ÙŠØ¯Ø¹Ù… Ø§Ù„ØªØ­Ø¯ÙŠØ«Ø§Øª Ø§Ù„Ø£Ù…Ù†ÙŠØ© Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ø§Ù„Ù…Ø¨Ø§Ø´Ø±Ø© Ù…Ù† Ø´Ø±ÙƒØ© Microsoft Ø¯ÙˆÙ† Ø£ÙŠ Ù…Ø´Ø§ÙƒÙ„", "ÙŠØ¯Ø¹Ù… Ø§Ù„Ù„ØºØªÙŠÙ† Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© ÙˆØ§Ù„Ø¥Ù†Ø¬Ù„ÙŠØ²ÙŠØ© ÙˆÙƒØ§ÙØ© Ø§Ù„Ù„ØºØ§Øª Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ø¨Ù†Ù‚Ø±Ø© ÙˆØ§Ø­Ø¯Ø©", "ØªÙØ¹ÙŠÙ„ ØªØ´ÙÙŠØ± Ø§Ù„Ø£Ù‚Ø±Ø§Øµ Ø§Ù„Ù…ØªÙ‚Ø¯Ù… BitLocker ÙˆÙ…ÙŠØ²Ø§Øª Ø§Ù„Ø£Ù…Ø§Ù† Ø§Ù„Ø§ÙØªØ±Ø§Ø¶ÙŠØ© Hyper-V"], "where_to_use": ["Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± Ø§Ù„Ù…ÙƒØªØ¨ÙŠØ© (PC) ÙˆØ§Ù„Ù„Ø§Ø¨ØªÙˆØ¨ Ø¨Ù…Ø®ØªÙ„Ù Ø§Ù„Ø£Ù†ÙˆØ§Ø¹"], "how_to_use": ["Ø¥Ø¯Ø®Ø§Ù„ Ø§Ù„Ù…ÙØªØ§Ø­ Ø§Ù„Ø±Ù‚Ù…ÙŠ Ø§Ù„Ù…ÙƒÙˆÙ† Ù…Ù† 25 Ø­Ø±ÙØ§Ù‹ ÙÙŠ Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª Ø§Ù„Ù†Ø¸Ø§Ù… Ù„ØªÙ†Ø´ÙŠØ· ÙˆÙŠÙ†Ø¯ÙˆØ² ÙÙˆØ±Ø§Ù‹"], "activation_methods": "Ù…ÙØªØ§Ø­ ØªØ±Ø®ÙŠØµ Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ (Retail / OEM Key) Ù…ÙƒÙˆÙ† Ù…Ù† 25 Ø±Ù…Ø²Ø§Ù‹.", "step_by_step_activation": ["Ø§ÙØªØ­ Ø§Ù„Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª (Settings) ÙÙŠ Ø¬Ù‡Ø§Ø²Ùƒ Ø«Ù… Ø§Ø®ØªØ± (System) Ø«Ù… (Activation).", "Ø§Ø¶ØºØ· Ø¹Ù„Ù‰ ØªØºÙŠÙŠØ± Ù…ÙØªØ§Ø­ Ø§Ù„Ù…Ù†ØªØ¬ (Change product key).", "Ø£Ø¯Ø®Ù„ Ø§Ù„ÙƒÙˆØ¯ Ø§Ù„Ù…ÙƒÙˆÙ† Ù…Ù† 25 Ø±Ù…Ø²Ø§Ù‹ ÙˆØ§Ø¶ØºØ· ØªÙ†Ø´ÙŠØ· (Activate).", "Ø³ÙŠØ¸Ù‡Ø± Ù„Ùƒ ÙÙˆØ±Ø§Ù‹: (Windows is activated with a digital license)."], "account_type": "Ù…ÙØªØ§Ø­ ØªÙ†Ø´ÙŠØ· Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ ÙˆÙ…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙÙˆØ± ØªØ£ÙƒÙŠØ¯ Ø§Ù„Ø¯ÙØ¹.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø®Ø·ÙˆØ© Ø¨Ø®Ø·ÙˆØ© Ø­ØªÙ‰ ØªÙ…Ø§Ù… Ø§Ù„ØªÙ†Ø´ÙŠØ· Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_win10_pro','Windows 10 Pro OEM/Retail Original License Key','Ù…ÙØªØ§Ø­ ØªÙ†Ø´ÙŠØ· ÙˆÙŠÙ†Ø¯ÙˆØ² 10 Ø¨Ø±Ùˆ Ø£ØµÙ„ÙŠ (Windows 10 Pro) - Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø©','microsoft','Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª ÙˆÙŠÙ†Ø¯ÙˆØ² (Windows)','microsoft','#0078D4','linear-gradient(135deg, #002b54 0%, #004b87 50%, #0078d4 100%)','Windows 10','assets/official_icons/windows.svg',true,'Ø¶Ù…Ø§Ù† Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© ÙˆØªÙ†Ø´ÙŠØ· Ø±Ø³Ù…ÙŠ Ø¯Ø§Ø¦Ù…','Ø¶Ù…Ø§Ù† ØªÙ†Ø´ÙŠØ· Ø£ØµÙ„ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø©.','Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© (ØªÙ†Ø´ÙŠØ· Ø¯Ø§Ø¦Ù…)',80,540,true,'{"usd": 2.8, "sar": 10.7, "yer_sanaa": 1500, "yer_aden": 5600}'::jsonb,'ØªÙ†Ø´ÙŠØ· Ø£ØµÙ„ÙŠ Ø¯Ø§Ø¦Ù… Ù„Ù†Ø¸Ø§Ù… ÙˆÙŠÙ†Ø¯ÙˆØ² 10 Ø¨Ø±Ùˆ ÙŠØ¯Ø¹Ù… Ø§Ù„Ù†ÙˆØ§ØªÙŠÙ† 32 Ùˆ 64 Ø¨Øª Ù…Ø¹ Ø¯Ø¹Ù… ÙƒØ§Ù…Ù„ Ù„Ù„ØªØ­Ø¯ÙŠØ«Ø§Øª ÙˆØ­Ù…Ø§ÙŠØ© Ø£Ù…Ù†ÙŠØ© Ù…ØªÙƒØ§Ù…Ù„Ø© Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø©.','{"raw_description_ar": "Ø§Ù„Ù…ÙØªØ§Ø­ Ø§Ù„Ø±Ù‚Ù…ÙŠ Ø§Ù„Ù…Ø¹ØªÙ…Ø¯ Ù„ØªÙØ¹ÙŠÙ„ Ù†Ø¸Ø§Ù… Windows 10 Pro Ù„Ø¬Ù‡Ø§Ø²Ùƒ Ø¨Ø´ÙƒÙ„ Ø¯Ø§Ø¦Ù… ÙˆÙ‚Ø§Ù†ÙˆÙ†ÙŠ 100% Ù„Ù„ØªØ®Ù„Øµ Ù…Ù† Ù…Ø´Ø§ÙƒÙ„ Ø§Ù„ØªÙˆÙ‚Ù ÙˆØ§Ù„ØªÙ‡Ù†ÙŠØ¬.", "features": ["ØªÙ†Ø´ÙŠØ· Ø£ØµÙ„ÙŠ Ù…Ø¯Ù‰ Ø§Ù„Ø­ÙŠØ§Ø© Ù„Ø¬Ù‡Ø§Ø² ÙƒÙ…Ø¨ÙŠÙˆØªØ± Ø£Ùˆ Ù„Ø§Ø¨ØªÙˆØ¨ ÙˆØ§Ø­Ø¯", "Ø§Ø³ØªÙ„Ø§Ù… Ø§Ù„ØªØ­Ø¯ÙŠØ«Ø§Øª Ø§Ù„Ø£Ù…Ù†ÙŠØ© ÙˆØ¥ØµÙ„Ø§Ø­Ø§Øª Ø§Ù„Ø§Ø³ØªÙ‚Ø±Ø§Ø± Ù…Ù† Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª Ù…Ø¨Ø§Ø´Ø±Ø©", "Ø¯Ø¹Ù… ÙƒØ§Ù…Ù„ Ù„Ù„Ù†ÙˆØ§Ø© 32-bit Ùˆ 64-bit Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ© ÙˆØ§Ù„Ø¥Ù†Ø¬Ù„ÙŠØ²ÙŠØ©", "ØªÙØ¹ÙŠÙ„ ÙƒØ§Ù…Ù„ Ù„ØµÙ„Ø§Ø­ÙŠØ§Øª Ø³Ø·Ø­ Ø§Ù„Ù…ÙƒØªØ¨ Ø§Ù„Ø¨Ø¹ÙŠØ¯ Remote Desktop ÙˆØªØ´ÙÙŠØ± BitLocker"], "where_to_use": ["ÙƒØ§ÙØ© Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± Ø§Ù„Ù…ÙƒØªØ¨ÙŠØ© ÙˆØ§Ù„Ù„Ø§Ø¨ØªÙˆØ¨ Ø¨Ù†Ø¸Ø§Ù… Windows 10"], "how_to_use": ["Ø¥Ø¯Ø®Ø§Ù„ Ø§Ù„ÙƒÙˆØ¯ ÙÙŠ Ù‚Ø§Ø¦Ù…Ø© Ø§Ù„ØªÙ†Ø´ÙŠØ· Activation Settings"], "activation_methods": "Ù…ÙØªØ§Ø­ ØªÙ†Ø´ÙŠØ· Ø±Ù‚Ù…ÙŠ Ù…ÙƒÙˆÙ‘Ù† Ù…Ù† 25 Ø±Ù…Ø²Ø§Ù‹.", "step_by_step_activation": ["Ø§Ø¯Ø®Ù„ Ø¹Ù„Ù‰ Ø§Ù„Ø¥Ø¹Ø¯Ø§Ø¯Ø§Øª Ø«Ù… Ø§Ù„ØªØ­Ø¯ÙŠØ« ÙˆØ§Ù„Ø£Ù…Ø§Ù† Ø«Ù… Ø§Ù„ØªÙ†Ø´ÙŠØ·.", "Ø§Ø®ØªØ± ØªØºÙŠÙŠØ± Ù…ÙØªØ§Ø­ Ø§Ù„Ù…Ù†ØªØ¬ ÙˆØ£Ù„ØµÙ‚ Ø§Ù„Ù…ÙØªØ§Ø­ Ø§Ù„Ù…Ø±Ø³Ù„ Ù„Ùƒ ÙˆØ§Ø¶ØºØ· ØªÙ†Ø´ÙŠØ·."], "account_type": "Ù…ÙØªØ§Ø­ ØªØ±Ø®ÙŠØµ Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_office_365','Microsoft 365 Pro Enterprise 5 Devices 1TB OneDrive 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª 365 ÙˆØ³Ø¹Ø© 1TB (Office 365) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','microsoft','Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª Ø£ÙˆÙÙŠØ³ (Office 365)','microsoft','#D83B01','linear-gradient(135deg, #7c1c00 0%, #aa2b01 50%, #d83b01 100%)','Office 365','assets/official_icons/microsoft.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)','Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ ÙØªØ±Ø© Ø§Ù„Ø§Ø´ØªØ±Ø§Ùƒ.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',45,410,true,'{"usd": 5.0, "sar": 19.2, "yer_sanaa": 2680, "yer_aden": 10000}'::jsonb,'ØªØ«Ø¨ÙŠØª Ø±Ø³Ù…ÙŠ Ù„Ø¨Ø±Ø§Ù…Ø¬ Word Ùˆ Excel Ùˆ PowerPoint Ø¹Ù„Ù‰ 5 Ø£Ø¬Ù‡Ø²Ø© Ù…Ø®ØªÙ„ÙØ© (ÙƒÙ…Ø¨ÙŠÙˆØªØ±ØŒ Ù…Ø§ÙƒØŒ Ø¢ÙŠØ¨Ø§Ø¯ØŒ Ø¬ÙˆØ§Ù„) Ù…Ø¹ Ù…Ø³Ø§Ø­Ø© Ø³Ø­Ø§Ø¨ÙŠØ© 1000 Ø¬ÙŠØ¬Ø§Ø¨Ø§ÙŠØª 1TB OneDrive.','{"raw_description_ar": "Ø§Ù„Ø­Ø²Ù…Ø© Ø§Ù„Ù…ÙƒØªØ¨ÙŠØ© Ø§Ù„Ø£Ù‡Ù… Ù„Ù„Ø·Ù„Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø§Ø­Ø«ÙŠÙ† ÙˆØ§Ù„Ù…ÙˆØ¸ÙÙŠÙ†ØŒ ØªØªØ¶Ù…Ù† Ø£Ø­Ø¯Ø« Ø¥ØµØ¯Ø§Ø±Ø§Øª Ø¨Ø±Ø§Ù…Ø¬ Ø§Ù„Ø£ÙˆÙÙŠØ³ Ù…Ø¹ Ù…Ø³Ø§Ø­Ø© Ø³Ø­Ø§Ø¨ÙŠØ© Ø¶Ø®Ù…Ø© 1 ØªÙŠØ±Ø§Ø¨Ø§ÙŠØª Ù„Ø­ÙØ¸ Ù…Ù„ÙØ§ØªÙƒ ÙˆØµÙˆØ±Ùƒ Ø¨Ø£Ù…Ø§Ù† ÙØ§Ø¦Ù‚.", "features": ["ØªØ«Ø¨ÙŠØª Ø±Ø³Ù…ÙŠ Ù„Ø¨Ø±Ø§Ù…Ø¬ Office Ø§Ù„Ø£ØµÙ„ÙŠØ© Ø¹Ù„Ù‰ 5 Ø£Ø¬Ù‡Ø²Ø© Ù„Ù†ÙØ³ Ø§Ù„Ù…Ø³ØªØ®Ø¯Ù… (PC, Mac, Tablet, Phone)", "Ù…Ø³Ø§Ø­Ø© ØªØ®Ø²ÙŠÙ† Ø³Ø­Ø§Ø¨ÙŠØ© Ø®Ø§ØµØ© Ø¨Ùƒ 1000GB (1TB) Ø¹Ù„Ù‰ OneDrive Ù…Ø¹ Ù…ÙŠØ²Ø© Ø§Ù„Ù…Ø²Ø§Ù…Ù†Ø© Ø§Ù„ØªÙ„Ù‚Ø§Ø¦ÙŠØ©", "Ø£Ø­Ø¯Ø« Ø¥ØµØ¯Ø§Ø±Ø§Øª ÙˆÙˆØ±Ø¯ ÙˆØ¥ÙƒØ³Ù„ ÙˆØ¨ÙˆØ±Ø¨ÙˆÙŠÙ†Øª Ù…Ø¹ ØªØ­Ø¯ÙŠØ«Ø§Øª Ø§Ù„Ù…ÙŠØ²Ø§Øª Ø§Ù„Ø¬Ø¯ÙŠØ¯Ø© Ø´Ù‡Ø±ÙŠØ§Ù‹", "Ø¯Ø¹Ù… ÙƒØ§Ù…Ù„ Ù„Ù‚ÙˆØ§Ù„Ø¨ Ø§Ù„Ø¹Ù…Ù„ Ø§Ù„Ø§Ø­ØªØ±Ø§ÙÙŠØ© ÙˆØ§Ù„ØªØ¯Ù‚ÙŠÙ‚ Ø§Ù„Ø¥Ù…Ù„Ø§Ø¦ÙŠ Ø¨Ø§Ù„Ù„ØºØ© Ø§Ù„Ø¹Ø±Ø¨ÙŠØ©"], "where_to_use": ["Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± (Windows & Mac) ÙˆØ§Ù„Ø£Ø¬Ù‡Ø²Ø© Ø§Ù„Ù„ÙˆØ­ÙŠØ© ÙˆØ§Ù„Ù‡ÙˆØ§ØªÙ Ø§Ù„Ø°ÙƒÙŠØ©"], "how_to_use": ["ØªØ³Ø¬ÙŠÙ„ Ø§Ù„Ø¯Ø®ÙˆÙ„ ÙÙŠ Ù…ÙˆÙ‚Ø¹ portal.office.com ÙˆØªØ­Ù…ÙŠÙ„ Ø§Ù„Ø­Ø²Ù…Ø© ÙˆØªØ«Ø¨ÙŠØªÙ‡Ø§"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª Ø±Ø³Ù…ÙŠ Ø®Ø§Øµ Ø¨Ùƒ Ù…Ø¹ ÙƒÙ„Ù…Ø© Ø³Ø± Ø£ÙˆÙ„ÙŠØ© ØªÙ‚ÙˆÙ… Ø¨ØªØºÙŠÙŠØ±Ù‡Ø§ Ø¨Ù†ÙØ³Ùƒ.", "step_by_step_activation": ["Ø§Ø¯Ø®Ù„ Ø¹Ù„Ù‰ Ø§Ù„Ø±Ø§Ø¨Ø· Ø§Ù„Ø±Ø³Ù…ÙŠ portal.office.com.", "Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¨Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± Ø§Ù„Ù…Ø³Ù„Ù…Ø© Ù„Ùƒ.", "Ù‚Ù… Ø¨ØªØ¹ÙŠÙŠÙ† ÙƒÙ„Ù…Ø© Ø³Ø± Ø¬Ø¯ÙŠØ¯Ø© Ø®Ø§ØµØ© Ø¨Ùƒ ÙÙˆØ± Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø§Ù„Ø£ÙˆÙ„.", "Ø§Ø¶ØºØ· Ø¹Ù„Ù‰ Ø²Ø± (Install Apps) Ù„ØªØ­Ù…ÙŠÙ„ Ø­Ø²Ù…Ø© Ø§Ù„Ø¨Ø±Ø§Ù…Ø¬ ÙˆØªØ«Ø¨ÙŠØªÙ‡Ø§ Ø¹Ù„Ù‰ Ø¬Ù‡Ø§Ø²Ùƒ Ù…Ø¨Ø§Ø´Ø±Ø©."], "account_type": "Ø­Ø³Ø§Ø¨ Ù…Ø§ÙŠÙƒØ±ÙˆØ³ÙˆÙØª Ø±Ø³Ù…ÙŠ Ø®Ø§Øµ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ ÙˆÙ…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙÙˆØ± ØªØ£ÙƒÙŠØ¯ Ø§Ù„Ø¯ÙØ¹.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ ÙˆØªØ«Ø¨ÙŠØª Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_nordvpn','NordVPN Ultimate Security 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ù†ÙˆØ±Ø¯ ÙÙŠ Ø¨ÙŠ Ø¥Ù† Ù„Ù„Ø£Ù…Ø§Ù† (NordVPN) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','security','Ù†ÙˆØ±Ø¯ ÙÙŠ Ø¨ÙŠ Ø¥Ù† (NordVPN)','security','#4687FF','linear-gradient(135deg, #1d4ed8 0%, #4687ff 50%, #93c5fd 100%)','NordVPN','assets/official_icons/nordvpn.svg',true,'Ø¶Ù…Ø§Ù† ÙƒØ§Ù…Ù„ Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ø±Ø³Ù…ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',30,160,true,'{"usd": 11.0, "sar": 42.1, "yer_sanaa": 5896, "yer_aden": 22000}'::jsonb,'ØªØµÙØ­ Ø¢Ù…Ù† ÙˆÙ…Ø­Ù…ÙŠ 100%ØŒ ÙˆØªØ´ÙÙŠØ± Ø¹Ø³ÙƒØ±ÙŠ Ù„Ø¨ÙŠØ§Ù†Ø§ØªÙƒØŒ ÙˆÙØªØ­ ÙƒØ§ÙØ© Ø§Ù„Ù…ÙˆØ§Ù‚Ø¹ ÙˆØ§Ù„Ø®Ø¯Ù…Ø§Øª Ø§Ù„Ù…Ø­Ø¬ÙˆØ¨Ø© Ø¨Ø£ÙƒØ«Ø± Ù…Ù† 6000 Ø³ÙŠØ±ÙØ± Ø¹Ø§Ù„Ù…ÙŠ ÙØ§Ø¦Ù‚ Ø§Ù„Ø³Ø±Ø¹Ø©.','{"raw_description_ar": "Ø§Ù„Ø®Ø¯Ù…Ø© Ø§Ù„Ø£Ù‚ÙˆÙ‰ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ ÙÙŠ Ø­Ù…Ø§ÙŠØ© Ø§Ù„Ø®ØµÙˆØµÙŠØ© ÙˆØªØ£Ù…ÙŠÙ† Ø§Ù„Ø§ØªØµØ§Ù„ØŒ ØªØ¯Ø¹Ù… ØªØ´ØºÙŠÙ„ Ø§Ù„Ø£Ù„Ø¹Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø« Ø¨Ø¬ÙˆØ¯Ø© 4K Ø¯ÙˆÙ† Ø£ÙŠ Ø¨Ø·Ø¡ Ø£Ùˆ Ø§Ù†Ù‚Ø·Ø§Ø¹.", "features": ["ØªØ´ÙÙŠØ± Ø¹Ø³ÙƒØ±ÙŠ Ù…ØªÙ‚Ø¯Ù… ÙˆØ­Ù…Ø§ÙŠØ© Ù…Ù† Ø§Ù„ØªØªØ¨Ø¹ ÙˆØ§Ù„Ù…ÙˆØ§Ù‚Ø¹ Ø§Ù„Ø¶Ø§Ø±Ø© ÙˆØ¨Ø§Ø¨ Ø§Ù„Ø«ØºØ±Ø§Øª", "Ø³ÙŠØ±ÙØ±Ø§Øª ÙØ§Ø¦Ù‚Ø© Ø§Ù„Ø³Ø±Ø¹Ø© ØªØ¯Ø¹Ù… Ø¨Ø±ÙˆØªÙˆÙƒÙˆÙ„ NordLynx Ø§Ù„Ø«ÙˆØ±ÙŠ Ù„Ù„Ø£Ù„Ø¹Ø§Ø¨ ÙˆØ§Ù„Ø¨Ø«", "ÙŠØ¹Ù…Ù„ Ø¹Ù„Ù‰ Ø£Ù†Ø¸Ù…Ø© Windows Ùˆ Mac Ùˆ iOS Ùˆ Android ÙˆØ§Ù„Ø´Ø§Ø´Ø§Øª ÙˆØ£Ø¬Ù‡Ø²Ø© Ø§Ù„Ø±Ø§ÙˆØªØ±", "Ù…ÙŠØ²Ø© Ø­Ù…Ø§ÙŠØ© Ø§Ù„ØªÙ‡Ø¯ÙŠØ¯Ø§Øª Ø§Ù„Ù…Ø¯Ù…Ø¬Ø© Threat Protection Ù„Ø­Ø¸Ø± Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ§Ù„Ø¨Ø±Ù…Ø¬ÙŠØ§Øª Ø§Ù„Ø®Ø¨ÙŠØ«Ø©"], "where_to_use": ["ØªØ·Ø¨ÙŠÙ‚ NordVPN Ø§Ù„Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ ÙƒØ§ÙØ© Ø£Ø¬Ù‡Ø²ØªÙƒ Ø§Ù„Ø°ÙƒÙŠØ©"], "how_to_use": ["Ø§Ø®ØªÙŠØ§Ø± Ø§Ù„Ø¯ÙˆÙ„Ø© Ø§Ù„Ù…Ø±Ø§Ø¯ Ø§Ù„Ø§ØªØµØ§Ù„ Ø¨Ù‡Ø§ ÙˆØ§Ù„Ø¶ØºØ· Ø¹Ù„Ù‰ Connect Ø¨Ù†Ù‚Ø±Ø© Ø²Ø± ÙˆØ§Ø­Ø¯Ø©"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø² Ù„Ù„ØªØ³Ù„ÙŠÙ… Ø§Ù„ÙÙˆØ±ÙŠ.", "step_by_step_activation": ["Ø­Ù…Ù„ ØªØ·Ø¨ÙŠÙ‚ NordVPN Ø§Ù„Ø±Ø³Ù…ÙŠ Ø¹Ù„Ù‰ Ø¬Ù‡Ø§Ø²Ùƒ.", "Ø³Ø¬Ù„ Ø§Ù„Ø¯Ø®ÙˆÙ„ Ø¨Ø§Ù„Ø¨Ø±ÙŠØ¯ Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠ ÙˆÙƒÙ„Ù…Ø© Ø§Ù„Ù…Ø±ÙˆØ± Ø§Ù„Ù…Ø³Ù„Ù…Ø© Ù„Ùƒ.", "Ø§Ø®ØªØ± Ø§Ù„Ø¯ÙˆÙ„Ø© ÙˆØ§Ø¶ØºØ· Ø§ØªØµØ§Ù„ (Quick Connect) ÙˆØ§Ø³ØªÙ…ØªØ¹ Ø¨Ø­Ø±ÙŠØ© Ø§Ù„ØªØµÙØ­ Ø¨Ø£Ù…Ø§Ù†."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_expressvpn','ExpressVPN Ultra Fast 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ø¥ÙƒØ³Ø¨Ø±ÙŠØ³ ÙÙŠ Ø¨ÙŠ Ø¥Ù† (ExpressVPN) - Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','security','Ø¥ÙƒØ³Ø¨Ø±ÙŠØ³ ÙÙŠ Ø¨ÙŠ Ø¥Ù† (ExpressVPN)','security','#DA291C','linear-gradient(135deg, #7c140d 0%, #b21e14 50%, #da291c 100%)','ExpressVPN','assets/official_icons/expressvpn.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯ Ø·ÙˆØ§Ù„ Ø§Ù„Ù…Ø¯Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',25,140,true,'{"usd": 12.0, "sar": 45.9, "yer_sanaa": 6432, "yer_aden": 24000}'::jsonb,'Ø³ÙŠØ±ÙØ±Ø§Øª ÙØ§Ø¦Ù‚Ø© Ø§Ù„Ø³Ø±Ø¹Ø© ÙÙŠ 105 Ø¯ÙˆÙ„Ø©ØŒ ØªØ´ÙÙŠØ± Ù…ØªÙ‚Ø¯Ù… 256-bitØŒ ÙˆØ¨Ø±ÙˆØªÙˆÙƒÙˆÙ„ Lightway Ø§Ù„Ø­ØµØ±ÙŠ Ù„ØªØ¬Ø§ÙˆØ² Ø§Ù„Ø­Ø¬Ø¨ Ø§Ù„ØµØ§Ø±Ù… ÙÙŠ Ø£ØµØ¹Ø¨ Ø§Ù„Ø¨ÙŠØ¦Ø§Øª.','{"raw_description_ar": "Ø§Ù„Ø®ÙŠØ§Ø± Ø§Ù„Ø£ÙˆÙ„ Ù„Ù…Ù† ÙŠØ¨Ø­Ø« Ø¹Ù† Ø£Ù‚ØµÙ‰ Ø³Ø±Ø¹Ø© ÙˆØ«Ø¨Ø§Øª ÙÙŠ Ø§Ù„Ø§ØªØµØ§Ù„ ÙˆÙØªØ­ Ø§Ù„Ù…Ù†ØµØ§Øª ÙˆØ§Ù„Ø¨Ø«ÙˆØ« Ø§Ù„Ø¹Ø§Ù„Ù…ÙŠØ© Ø¨Ø¯ÙˆÙ† Ø£ÙŠ ØªÙ‚Ø·ÙŠØ¹.", "features": ["Ø³ÙŠØ±ÙØ±Ø§Øª Ù…Ù†ØªØ´Ø±Ø© ÙÙŠ Ø£ÙƒØ«Ø± Ù…Ù† 105 Ø¯ÙˆÙ„ Ø­ÙˆÙ„ Ø§Ù„Ø¹Ø§Ù„Ù…", "Ø¨Ø±ÙˆØªÙˆÙƒÙˆÙ„ Lightway Ø§Ù„Ø­ØµØ±ÙŠ ÙØ§Ø¦Ù‚ Ø§Ù„Ø³Ø±Ø¹Ø© ÙˆØ§Ù„Ø£Ù…Ø§Ù† ÙˆØ®ÙØ© Ø§Ù„ÙˆØ²Ù†", "Ø³ÙŠØ§Ø³Ø© ØµØ§Ø±Ù…Ø© Ù„Ù…Ù†Ø¹ ØªØ³Ø¬ÙŠÙ„ Ø§Ù„Ø³Ø¬Ù„Ø§Øª ÙˆØ§Ù„Ø£Ù†Ø´Ø·Ø© (No-Logs Policy)", "Ø³Ù‡ÙˆÙ„Ø© Ø§Ù„Ø§Ø³ØªØ®Ø¯Ø§Ù… Ø¨Ù†Ù‚Ø±Ø© Ø²Ø± ÙˆØ§Ø­Ø¯Ø© ÙˆØªÙˆØ§ÙÙ‚ Ù…Ø¹ ÙƒØ§ÙØ© Ø§Ù„Ø£Ù†Ø¸Ù…Ø©"], "where_to_use": ["Ø§Ù„Ù‡ÙˆØ§ØªÙ ÙˆØ§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ø´Ø§Ø´Ø§Øª Ø§Ù„Ø°ÙƒÙŠØ©"], "how_to_use": ["Ø¥Ø¯Ø®Ø§Ù„ ÙƒÙˆØ¯ Ø§Ù„ØªÙ†Ø´ÙŠØ· Activation Code ÙÙŠ Ø§Ù„ØªØ·Ø¨ÙŠÙ‚"], "activation_methods": "ÙƒÙˆØ¯ ØªÙ†Ø´ÙŠØ· Ø±Ø³Ù…ÙŠ Ø£ØµÙ„ÙŠ Ø£Ùˆ Ø­Ø³Ø§Ø¨ Ù…ÙØ¹Ù„ Ø¬Ø§Ù‡Ø².", "step_by_step_activation": ["Ø­Ù…Ù„ ØªØ·Ø¨ÙŠÙ‚ ExpressVPN Ø¹Ù„Ù‰ Ø¬Ù‡Ø§Ø²Ùƒ.", "Ø£Ù„ØµÙ‚ ÙƒÙˆØ¯ Ø§Ù„ØªÙ†Ø´ÙŠØ· Ø§Ù„Ù…Ø³Ù„Ù… Ù„Ùƒ ÙÙŠ Ø®Ø§Ù†Ø© Activation Code.", "Ø§ØªØµÙ„ ÙÙˆØ±Ø§Ù‹ Ø¨Ø£ÙŠ Ø¯ÙˆÙ„Ø© ÙÙŠ Ø§Ù„Ø¹Ø§Ù„Ù… Ø¨Ø³Ø±Ø¹Ø§Øª Ù‚ÙŠØ§Ø³ÙŠØ©."], "account_type": "Ø§Ø´ØªØ±Ø§Ùƒ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ù…ÙØ¹Ù„", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_protonvpn','ProtonVPN Plus Swiss Privacy 1 Year','Ø§Ø´ØªØ±Ø§Ùƒ Ø¨Ø±ÙˆØªÙˆÙ† ÙÙŠ Ø¨ÙŠ Ø¥Ù† Ø§Ù„Ø³ÙˆÙŠØ³Ø±ÙŠ (ProtonVPN Plus)','security','Ø¨Ø±ÙˆØªÙˆÙ† ÙÙŠ Ø¨ÙŠ Ø¥Ù† (ProtonVPN)','security','#6D4AFF','linear-gradient(135deg, #371b8f 0%, #522ec4 50%, #6d4aff 100%)','ProtonVPN','assets/official_icons/protonvpn.svg',true,'Ø¶Ù…Ø§Ù† Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','Ø¶Ù…Ø§Ù† Ø§Ø³ØªØ¨Ø¯Ø§Ù„ Ù…Ø¹ØªÙ…Ø¯.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',20,95,true,'{"usd": 10.0, "sar": 38.3, "yer_sanaa": 5360, "yer_aden": 20000}'::jsonb,'Ø£Ø¹Ù„Ù‰ Ù…Ø¹Ø§ÙŠÙŠØ± Ø§Ù„Ø®ØµÙˆØµÙŠØ© Ø§Ù„Ù…Ø´ÙØ±Ø© ØªØ­Øª Ø­Ù…Ø§ÙŠØ© Ø§Ù„Ù‚ÙˆØ§Ù†ÙŠÙ† Ø§Ù„Ø³ÙˆÙŠØ³Ø±ÙŠØ© Ø§Ù„ØµØ§Ø±Ù…Ø© Ù…Ø¹ Ù…ÙŠØ²Ø© Ø§Ù„ØªÙˆØ¬ÙŠÙ‡ Ø§Ù„Ø¢Ù…Ù† Secure Core ÙˆØ³Ø±Ø¹Ø§Øª 10Gbps.','{"raw_description_ar": "Ø§Ù„Ø´Ø¨ÙƒØ© Ø§Ù„Ø³ÙˆÙŠØ³Ø±ÙŠØ© Ø§Ù„Ø¢Ù…Ù†Ø© Ø§Ù„Ù…ØµÙ…Ù…Ø© Ø®ØµÙŠØµØ§Ù‹ Ù„Ù„Ù…Ø¯Ø§ÙØ¹ÙŠÙ† Ø¹Ù† Ø§Ù„Ø®ØµÙˆØµÙŠØ© ÙˆØ§Ù„Ù…Ø³ØªØ®Ø¯Ù…ÙŠÙ† Ø§Ù„Ø°ÙŠÙ† ÙŠØ·Ù„Ø¨ÙˆÙ† Ø£Ù‚ØµÙ‰ Ø¯Ø±Ø¬Ø§Øª Ø§Ù„Ø³Ø±ÙŠØ© ÙˆØ§Ù„ØªØ´ÙÙŠØ±.", "features": ["Ø®ÙˆØ§Ø¯Ù… Ù…Ø´ÙØ±Ø© ØªØ­Øª Ø§Ù„Ø£Ø±Ø¶ ÙÙŠ Ø³ÙˆÙŠØ³Ø±Ø§ Ø¨Ù†Ø¸Ø§Ù… Ø§Ù„ØªÙˆØ¬ÙŠÙ‡ Ø§Ù„Ù…Ø²Ø¯ÙˆØ¬ Secure Core", "Ø³Ø±Ø¹Ø§Øª ÙØ§Ø¦Ù‚Ø© ØªØµÙ„ Ø¥Ù„Ù‰ 10Gbps Ù…Ø¹ Ù…ÙŠØ²Ø© VPN Accelerator", "Ø­Ù…Ø§ÙŠØ© NetShield Ø§Ù„Ù…ØªÙ‚Ø¯Ù…Ø© Ù„Ù…Ù†Ø¹ Ø§Ù„Ø¥Ø¹Ù„Ø§Ù†Ø§Øª ÙˆØ¨Ø±Ù…Ø¬ÙŠØ§Øª Ø§Ù„ØªØ¬Ø³Ø³", "ØªØ´ÙÙŠØ± AES-256 Ù…Ø¯Ø¹ÙˆÙ… Ø¨Ø§Ù„Ù‚ÙˆØ§Ù†ÙŠÙ† Ø§Ù„Ø³ÙˆÙŠØ³Ø±ÙŠØ© Ø§Ù„Ø£ÙƒØ«Ø± ØµØ±Ø§Ù…Ø© ÙÙŠ Ø§Ù„Ø¹Ø§Ù„Ù…"], "where_to_use": ["ÙƒØ§ÙØ© Ø£Ù†Ø¸Ù…Ø© Ø§Ù„ØªØ´ØºÙŠÙ„ Windows Ùˆ Mac Ùˆ Linux Ùˆ iOS Ùˆ Android"], "how_to_use": ["ØªØ³Ø¬ÙŠÙ„ Ø§Ù„Ø¯Ø®ÙˆÙ„ ÙˆØ§Ù„Ø§ØªØµØ§Ù„ Ø¨Ø§Ù„Ø®Ø§Ø¯Ù… Ø§Ù„Ø³ÙˆÙŠØ³Ø±ÙŠ Ø£Ùˆ Ø£ÙŠ Ø®Ø§Ø¯Ù… Ø¹Ø§Ù„Ù…ÙŠ"], "activation_methods": "Ø­Ø³Ø§Ø¨ Ø±Ø³Ù…ÙŠ Ù…ÙØ¹Ù„ Ø¨Ø§Ø´ØªØ±Ø§Ùƒ Plus.", "step_by_step_activation": ["Ø³Ø¬Ù„ Ø¯Ø®ÙˆÙ„Ùƒ ÙÙŠ ØªØ·Ø¨ÙŠÙ‚ ProtonVPN Ø¨Ø§Ù„Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ù…Ø³Ù„Ù…Ø©.", "Ø§Ø®ØªØ± Secure Core Ø£Ùˆ Ø£ÙŠ Ø¯ÙˆÙ„Ø© ÙˆØ§ØªØµÙ„ Ø¨Ø£Ù…Ø§Ù† Ù…Ø·Ù„Ù‚."], "account_type": "Ø­Ø³Ø§Ø¨ Ø¨Ø±ÙŠÙ…ÙŠÙˆÙ… Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;
INSERT INTO public.products(id,raw_name,title,service_key,service_name,category,brand_color,brand_gradient,brand_label,icon,is_guaranteed,warranty_text,warranty_policy,duration,stock,sold,in_stock,prices,card_desc,modal_data,is_active) VALUES('prod_kaspersky','Kaspersky Total Security 1 Device 1 Year','Ø­Ù…Ø§ÙŠØ© ÙƒØ§Ø³Ø¨Ø±Ø³ÙƒÙŠ ØªÙˆØªØ§Ù„ Ø³ÙŠÙƒÙŠÙˆØ±ØªÙŠ (Kaspersky Total Security)','security','ÙƒØ§Ø³Ø¨Ø±Ø³ÙƒÙŠ (Kaspersky)','security','#00A88E','linear-gradient(135deg, #005c4e 0%, #00a88e 50%, #5eead4 100%)','Kaspersky','assets/official_icons/kaspersky.svg',true,'Ø¶Ù…Ø§Ù† Ø±Ø³Ù…ÙŠ ÙƒØ§Ù…Ù„ Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø©','Ø¶Ù…Ø§Ù† Ø£ØµÙ„ÙŠ Ù…Ø¹ØªÙ…Ø¯ Ù…Ù† Ø³ÙŠØ±ÙØ±Ø§Øª ÙƒØ§Ø³Ø¨Ø±Ø³ÙƒÙŠ Ø§Ù„Ø±Ø³Ù…ÙŠØ© Ø·ÙˆØ§Ù„ Ø§Ù„Ø³Ù†Ø©.','Ø³Ù†Ø© ÙƒØ§Ù…Ù„Ø© (12 Ø´Ù‡Ø±)',35,140,true,'{"usd": 7.0, "sar": 26.8, "yer_sanaa": 3752, "yer_aden": 14000}'::jsonb,'Ø¯Ø±Ø¹ Ø§Ù„Ø­Ù…Ø§ÙŠØ© Ø§Ù„Ø´Ø§Ù…Ù„ Ø¶Ø¯ Ø§Ù„ÙÙŠØ±ÙˆØ³Ø§Øª ÙˆØ¨Ø±Ø§Ù…Ø¬ Ø§Ù„ÙØ¯ÙŠØ© ÙˆØ§Ù„ØªØ¬Ø³Ø³ ÙˆØ­Ù…Ø§ÙŠØ© Ø§Ù„Ù…Ø¹Ø§Ù…Ù„Ø§Øª Ø§Ù„Ø¨Ù†ÙƒÙŠØ© ÙˆÙ…ÙƒØ§ÙØ­Ø© Ø§Ù„Ø§Ø®ØªØ±Ø§Ù‚ Ù…Ø¹ ÙØ­Øµ Ø¯Ø§Ø¦Ù… ÙˆÙÙˆØ±ÙŠ.','{"raw_description_ar": "Ø§Ù„Ø¨Ø±Ù†Ø§Ù…Ø¬ Ø§Ù„Ø£ÙØ¶Ù„ Ø¹Ø§Ù„Ù…ÙŠØ§Ù‹ Ù„Ø­Ù…Ø§ÙŠØ© Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± ÙˆØ§Ù„Ù‡Ø§ØªÙ Ù…Ù† ÙƒØ§ÙØ© Ø§Ù„ØªÙ‡Ø¯ÙŠØ¯Ø§Øª Ø§Ù„Ø±Ù‚Ù…ÙŠØ© ÙˆØ§Ù„Ø§Ø®ØªØ±Ø§Ù‚Ø§Øª Ø§Ù„Ø®Ø¨ÙŠØ«Ø© ÙˆØªØ£Ù…ÙŠÙ† Ø¨ÙŠØ§Ù†Ø§Øª Ø§Ù„Ø¨Ø·Ø§Ù‚Ø§Øª ÙˆØ§Ù„Ù…Ø¯ÙÙˆØ¹Ø§Øª Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠØ©.", "features": ["Ù…ÙƒØ§ÙØ­Ø© ÙÙŠØ±ÙˆØ³Ø§Øª ÙÙˆØ±ÙŠØ© ÙˆØ´Ø§Ù…Ù„Ø© ØªÙØ­Øµ Ø§Ù„Ù…Ù„ÙØ§Øª ÙˆØ§Ù„Ø±ÙˆØ§Ø¨Ø· Ø§Ù„Ù…Ø´Ø¨ÙˆÙ‡Ø© ÙÙŠ Ø£Ø¬Ø²Ø§Ø¡ Ù…Ù† Ø§Ù„Ø«Ø§Ù†ÙŠØ©", "Ø­Ù…Ø§ÙŠØ© Ø§Ù„Ù…Ø¹Ø§Ù…Ù„Ø§Øª ÙˆØ§Ù„Ù…Ø¯ÙÙˆØ¹Ø§Øª Ø§Ù„Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠØ© ÙˆÙ…ÙˆØ§Ù‚Ø¹ Ø§Ù„Ø¨Ù†ÙˆÙƒ Ø¹Ø¨Ø± Ù…ØªØµÙØ­ Safe Money Ø§Ù„Ù…Ø´ÙØ±", "Ø£Ø¯Ø§Ø© Ù…ØªÙ‚Ø¯Ù…Ø© Ù„ØªÙ†Ø¸ÙŠÙ ÙˆØªØ³Ø±ÙŠØ¹ Ø§Ù„Ø¬Ù‡Ø§Ø² ÙˆØ­Ø°Ù Ø§Ù„Ù…Ù„ÙØ§Øª Ø§Ù„Ù…Ø¤Ù‚ØªØ© ÙˆØ¨Ù‚Ø§ÙŠØ§ Ø§Ù„Ø¨Ø±Ø§Ù…Ø¬", "Ø¬Ø¯Ø§Ø± Ù†Ø§Ø±ÙŠ Ø°ÙƒÙŠ ÙˆÙ…ÙƒØ§ÙØ­Ø© Ø¨Ø±Ø§Ù…Ø¬ Ø§Ù„ÙØ¯ÙŠØ© Ø§Ù„Ù…Ø´ÙØ±Ø© ÙˆØªØ£Ù…ÙŠÙ† ÙƒØ§Ù…ÙŠØ±Ø§ Ø§Ù„ÙˆÙŠØ¨ Ù…Ù† Ø§Ù„ØªØ¬Ø³Ø³"], "where_to_use": ["Ø§Ù„ÙƒÙ…Ø¨ÙŠÙˆØªØ± Ø§Ù„Ù…ÙƒØªØ¨ÙŠ PC ÙˆØ§Ù„Ù„Ø§Ø¨ØªÙˆØ¨ ÙˆØ§Ù„Ù‡ÙˆØ§ØªÙ Ø§Ù„Ø°ÙƒÙŠØ©"], "how_to_use": ["Ø¥Ø¯Ø®Ø§Ù„ ÙƒÙˆØ¯ Ø§Ù„ØªÙØ¹ÙŠÙ„ Ø§Ù„Ø±Ù‚Ù…ÙŠ Ø§Ù„Ù…ÙƒÙˆÙ† Ù…Ù† 20 Ø±Ù…Ø²Ø§Ù‹ ÙÙŠ Ø¨Ø±Ù†Ø§Ù…Ø¬ ÙƒØ§Ø³Ø¨Ø±Ø³ÙƒÙŠ"], "activation_methods": "ÙƒÙˆØ¯ ØªÙØ¹ÙŠÙ„ Ø±Ù‚Ù…ÙŠ Ø£ØµÙ„ÙŠ (Retail Key) ÙŠØ±ØªØ¨Ø· Ø¨Ø­Ø³Ø§Ø¨Ùƒ ÙÙŠ My Kaspersky.", "step_by_step_activation": ["Ø­Ù…Ù„ Ø¨Ø±Ù†Ø§Ù…Ø¬ ÙƒØ§Ø³Ø¨Ø±Ø³ÙƒÙŠ Ø§Ù„Ø±Ø³Ù…ÙŠ Ù…Ù† Ø§Ù„Ù…ÙˆÙ‚Ø¹ Ø§Ù„Ø±Ø³Ù…ÙŠ my.kaspersky.com.", "Ø§ÙØªØ­ Ø§Ù„Ø¨Ø±Ù†Ø§Ù…Ø¬ ÙˆØ§Ø¶ØºØ· Ø¹Ù„Ù‰ Ø®Ø§Ù†Ø© Ø¥Ø¯Ø®Ø§Ù„ Ø±Ù…Ø² Ø§Ù„ØªÙ†Ø´ÙŠØ· (Enter activation code).", "Ø£Ù„ØµÙ‚ Ø§Ù„ÙƒÙˆØ¯ Ø§Ù„Ù…ÙƒÙˆÙ† Ù…Ù† 20 Ø±Ù…Ø²Ø§Ù‹ ÙˆØ§Ø¶ØºØ· ØªÙØ¹ÙŠÙ„ (Activate).", "Ø³ÙŠØ¸Ù‡Ø± Ù„Ùƒ Ø§Ù„ØªÙ†Ø´ÙŠØ· Ø¨Ù†Ø¬Ø§Ø­ Ù…Ø¹ Ø¸Ù‡ÙˆØ± Ù…Ø¯Ø© 365 ÙŠÙˆÙ…Ø§Ù‹ Ø­Ù…Ø§ÙŠØ© ÙƒØ§Ù…Ù„Ø©."], "account_type": "Ù…ÙØªØ§Ø­ ØªØ±Ø®ÙŠØµ Ø±Ù‚Ù…ÙŠ Ø±Ø³Ù…ÙŠ", "delivery_format": "ØªØ³Ù„ÙŠÙ… ÙÙˆØ±ÙŠ ÙˆÙ…Ø¨Ø§Ø´Ø± Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ ÙÙˆØ± ØªØ£ÙƒÙŠØ¯ Ø§Ù„Ø¯ÙØ¹.", "support_info": "Ø¯Ø¹Ù… ÙÙ†ÙŠ ÙˆØ¥Ø±Ø´Ø§Ø¯Ø§Øª ØªØ«Ø¨ÙŠØª Ø¹Ø¨Ø± ÙˆØ§ØªØ³Ø§Ø¨ 782611415."}'::jsonb,true) ON CONFLICT (id) DO NOTHING;

COMMIT;

-- Apply after 202612030001_wallet_hub.sql.
-- Adds store custom logo support (logo_url) to wallet_pages and public RPC.
BEGIN;

ALTER TABLE public.wallet_pages
  ADD COLUMN IF NOT EXISTS logo_url text NOT NULL DEFAULT '';

ALTER TABLE public.wallet_pages
  DROP CONSTRAINT IF EXISTS wallet_pages_logo_url_check;

ALTER TABLE public.wallet_pages
  ADD CONSTRAINT wallet_pages_logo_url_check CHECK (
    logo_url = ''
    OR (
      length(logo_url) <= 120000
      AND (
        logo_url ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+

SELECT
  (SELECT count(*) FROM public.products) AS products_count,
  (SELECT count(*) FROM public.categories) AS categories_count,
  (SELECT count(*) FROM public.payment_methods) AS payment_methods_count,
  (SELECT count(*) FROM public.store_schema_migrations) AS migrations_count;

        OR logo_url ~ '^assets/[A-Za-z0-9_./-]+\.(png|jpg|jpeg|webp)

SELECT
  (SELECT count(*) FROM public.products) AS products_count,
  (SELECT count(*) FROM public.categories) AS categories_count,
  (SELECT count(*) FROM public.payment_methods) AS payment_methods_count,
  (SELECT count(*) FROM public.store_schema_migrations) AS migrations_count;

      )
    )
  );

CREATE OR REPLACE FUNCTION public.get_public_wallet_page(p_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $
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
    'logo_url', v_page.logo_url,
    'whatsapp', v_page.whatsapp,
    'notice', v_page.notice,
    'default_theme', v_page.default_theme,
    'default_layout', v_page.default_layout,
    'entries', v_entries
  );
END $;

REVOKE ALL ON FUNCTION public.get_public_wallet_page(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_wallet_page(text) TO anon, authenticated;

INSERT INTO public.store_schema_migrations(version)
VALUES ('202612030002_wallet_logo')
ON CONFLICT DO NOTHING;

COMMIT;
NOTIFY pgrst, 'reload schema';


SELECT
  (SELECT count(*) FROM public.products) AS products_count,
  (SELECT count(*) FROM public.categories) AS categories_count,
  (SELECT count(*) FROM public.payment_methods) AS payment_methods_count,
  (SELECT count(*) FROM public.store_schema_migrations) AS migrations_count;

