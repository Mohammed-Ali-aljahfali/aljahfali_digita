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
        logo_url ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$'
        OR logo_url ~ '^assets/[A-Za-z0-9_./-]+\.(png|jpg|jpeg|webp)$'
      )
    )
  );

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
    'logo_url', v_page.logo_url,
    'whatsapp', v_page.whatsapp,
    'notice', v_page.notice,
    'default_theme', v_page.default_theme,
    'default_layout', v_page.default_layout,
    'entries', v_entries
  );
END $$;

REVOKE ALL ON FUNCTION public.get_public_wallet_page(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_wallet_page(text) TO anon, authenticated;

INSERT INTO public.store_schema_migrations(version)
VALUES ('202612030002_wallet_logo')
ON CONFLICT DO NOTHING;

COMMIT;
NOTIFY pgrst, 'reload schema';
