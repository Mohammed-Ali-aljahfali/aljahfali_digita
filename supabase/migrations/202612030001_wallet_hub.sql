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
