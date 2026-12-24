-- Synthetic PostgreSQL 17 fixture for the DIGIY ADMIN/RÉSEAU candidate.
-- Never connect this fixture to Supabase production.

DO $roles$
BEGIN
  CREATE ROLE anon NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;
DO $roles$
BEGIN
  CREATE ROLE authenticated NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;
DO $roles$
BEGIN
  CREATE ROLE service_role NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;

CREATE TABLE public.digiy_reseau_activations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  phone text NOT NULL,
  module text NOT NULL,
  plan text NOT NULL,
  amount_xof integer NOT NULL,
  duration_days integer NOT NULL,
  activation_scope text NOT NULL,
  note text,
  payment_ref text,
  status text NOT NULL,
  starts_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  admin_token text
);

CREATE TABLE public.digiy_abonnement_fiches (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  source_table text NOT NULL,
  source_id uuid NOT NULL,
  phone text,
  module text,
  plan text,
  amount_xof integer,
  currency text,
  payment_ref text,
  status text,
  starts_at timestamptz,
  expires_at timestamptz,
  fiche_title text,
  fiche_type text,
  internal_summary text,
  public_summary text,
  visibility_days integer,
  included_items jsonb,
  admin_actions jsonb,
  module_rights jsonb,
  pay_status text,
  admin_status text,
  admin_note text,
  updated_by text,
  updated_at timestamptz DEFAULT now(),
  UNIQUE(source_table, source_id)
);

CREATE TABLE public.pre_registrations (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  status text NOT NULL
);
CREATE TABLE public.digiy_subscriptions (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  status text NOT NULL,
  price_monthly integer NOT NULL,
  current_period_end timestamptz
);

INSERT INTO public.pre_registrations(status) VALUES ('pending_payment');
INSERT INTO public.digiy_subscriptions(status,price_monthly,current_period_end)
VALUES ('active',19900,now()+interval '30 days');

CREATE OR REPLACE FUNCTION public.digiy_admin_check_token(p_token text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT p_token = 'valid-test-token' $$;
CREATE OR REPLACE FUNCTION public.digiy_is_admin_token(p_token text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT false $$;

GRANT EXECUTE ON FUNCTION public.digiy_admin_check_token(text) TO service_role;
GRANT EXECUTE ON FUNCTION public.digiy_is_admin_token(text) TO service_role;

-- Placeholder is replaced by the candidate. The trigger is intentionally
-- created first to prove CREATE OR REPLACE preserves and executes it.
CREATE OR REPLACE FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public
AS $$ BEGIN RETURN NEW; END $$;

CREATE TRIGGER trg_sync_reseau_activation_to_abo_fiche
AFTER INSERT OR UPDATE ON public.digiy_reseau_activations
FOR EACH ROW EXECUTE FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche();
