-- ============================================================
-- DIGIY HOLDING INFINITY
-- LOT VPS 54 — CANDIDAT DE DURCISSEMENT ADMIN
-- Branche : candidate/admin-v5-no-cost
-- CANDIDAT UNIQUEMENT — NE PAS APPLIQUER EN PRODUCTION SANS GO
--
-- Préparé à partir des définitions réellement lues sur digiy-core.
-- Aucun projet/branch Supabase payant créé.
-- ============================================================

BEGIN;

-- 1) Activation RÉSEAU : search_path vide et appels qualifiés.
-- La validation du jeton historique + V2 est conservée à l'identique.
CREATE OR REPLACE FUNCTION public.digiy_admin_activate_reseau_digiy(
  p_token text,
  p_phone text,
  p_plan text,
  p_amount_xof integer,
  p_note text DEFAULT NULL::text,
  p_payment_ref text DEFAULT NULL::text,
  p_duration_days integer DEFAULT NULL::integer,
  p_activation_scope text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_plan text := pg_catalog.lower(pg_catalog.replace(pg_catalog.coalesce(p_plan,''), '-', '_'));
  v_phone text := pg_catalog.regexp_replace(pg_catalog.coalesce(p_phone,''), '\\D', '', 'g');
  v_expected_amount integer;
  v_days integer;
  v_scope text;
  v_id uuid;
  v_starts_at timestamptz := pg_catalog.now();
  v_expires_at timestamptz;
BEGIN
  IF pg_catalog.coalesce(pg_catalog.btrim(p_token),'') = '' OR NOT (
    pg_catalog.coalesce(public.digiy_admin_check_token(p_token),false)
    OR pg_catalog.coalesce(public.digiy_is_admin_token(p_token),false)
  ) THEN
    RETURN pg_catalog.jsonb_build_object('ok',false,'error','not_authorized');
  END IF;

  IF v_phone = '' OR pg_catalog.length(v_phone) < 9 THEN
    RETURN pg_catalog.jsonb_build_object('ok',false,'error','invalid_phone');
  END IF;

  IF v_plan = 'reseau_7j' THEN
    v_expected_amount := 15000; v_days := 7; v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_15j' THEN
    v_expected_amount := 25000; v_days := 15; v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_30j' THEN
    v_expected_amount := 45000; v_days := 30; v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_first' THEN
    v_expected_amount := 150000; v_days := 30; v_scope := 'first';
  ELSE
    RETURN pg_catalog.jsonb_build_object(
      'ok',false,'error','invalid_reseau_plan','plan',p_plan,
      'allowed',pg_catalog.jsonb_build_array('reseau_7j','reseau_15j','reseau_30j','reseau_first')
    );
  END IF;

  IF pg_catalog.coalesce(p_amount_xof,0) <> v_expected_amount THEN
    RETURN pg_catalog.jsonb_build_object(
      'ok',false,'error','amount_mismatch','plan',v_plan,
      'expected_amount_xof',v_expected_amount,'received_amount_xof',p_amount_xof
    );
  END IF;

  IF p_duration_days IS NOT NULL AND p_duration_days > 0 AND p_duration_days <> v_days THEN
    RETURN pg_catalog.jsonb_build_object(
      'ok',false,'error','duration_mismatch','plan',v_plan,
      'expected_duration_days',v_days,'received_duration_days',p_duration_days
    );
  END IF;

  v_scope := pg_catalog.coalesce(pg_catalog.nullif(p_activation_scope,''),v_scope);
  v_expires_at := v_starts_at + pg_catalog.make_interval(days => v_days);

  INSERT INTO public.digiy_reseau_activations (
    phone,module,plan,amount_xof,duration_days,activation_scope,note,
    payment_ref,status,starts_at,expires_at,admin_token
  ) VALUES (
    v_phone,'RESEAU_DIGIY',v_plan,v_expected_amount,v_days,v_scope,p_note,
    p_payment_ref,'active',v_starts_at,v_expires_at,p_token
  )
  RETURNING id INTO v_id;

  RETURN pg_catalog.jsonb_build_object(
    'ok',true,'module','RESEAU_DIGIY','activation_id',v_id,'phone',v_phone,
    'plan',v_plan,'amount_xof',v_expected_amount,'duration_days',v_days,
    'activation_scope',v_scope,'status','active','starts_at',v_starts_at,
    'expires_at',v_expires_at,
    'message','RÉSEAU DIGIY activé. PAY garde le mouvement, ADMIN a validé, RÉSEAU peut afficher.'
  );
END;
$function$;

-- 2) Stats : search_path vide, références entièrement qualifiées.
CREATE OR REPLACE FUNCTION public.digiy_admin_stats(p_token text)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_pending integer := 0;
  v_active integer := 0;
  v_revenue numeric := 0;
BEGIN
  IF NOT pg_catalog.coalesce(public.digiy_admin_check_token(p_token),false) THEN
    RETURN pg_catalog.json_build_object('ok',false,'reason','NOT_ADMIN');
  END IF;

  SELECT pg_catalog.count(*)::integer
    INTO v_pending
    FROM public.pre_registrations
   WHERE status = 'pending_payment';

  SELECT pg_catalog.count(*)::integer,
         pg_catalog.coalesce(pg_catalog.sum(price_monthly),0)
    INTO v_active,v_revenue
    FROM public.digiy_subscriptions
   WHERE status = 'active'
     AND (current_period_end IS NULL OR current_period_end > pg_catalog.now());

  RETURN pg_catalog.json_build_object(
    'ok',true,'pending_count',v_pending,
    'active_count',v_active,'revenue_month',v_revenue
  );
END;
$function$;

-- 3) Retirer les droits PUBLIC implicites des RPC sensibles.
-- Les droits explicites existants de anon/authenticated/service_role
-- sont conservés pour éviter une rupture applicative non encore auditée.
REVOKE EXECUTE ON FUNCTION public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION public.digiy_admin_stats(text) FROM PUBLIC;

-- 4) Le trigger est appelé par PostgreSQL via son déclencheur.
-- Aucun appel RPC direct par les rôles applicatifs n'est nécessaire.
REVOKE ALL ON FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche() FROM anon, authenticated, service_role;

-- 5) Assertions : faire échouer la transaction si le durcissement
-- des search_path ou le déclencheur ne correspond pas à l'attendu.
DO $check$
DECLARE
  v_path text[];
  v_trigger_count integer;
BEGIN
  SELECT p.proconfig INTO v_path
    FROM pg_catalog.pg_proc p
   WHERE p.oid = 'public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text)'::pg_catalog.regprocedure;
  IF v_path IS NULL OR NOT ('search_path=""' = ANY(v_path)) THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: activation search_path';
  END IF;

  SELECT p.proconfig INTO v_path
    FROM pg_catalog.pg_proc p
   WHERE p.oid = 'public.digiy_admin_stats(text)'::pg_catalog.regprocedure;
  IF v_path IS NULL OR NOT ('search_path=""' = ANY(v_path)) THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: stats search_path';
  END IF;

  SELECT pg_catalog.count(*) INTO v_trigger_count
    FROM pg_catalog.pg_trigger t
    JOIN pg_catalog.pg_class c ON c.oid=t.tgrelid
    JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
   WHERE n.nspname='public'
     AND c.relname='digiy_reseau_activations'
     AND t.tgname='trg_sync_reseau_activation_to_abo_fiche'
     AND NOT t.tgisinternal;
  IF v_trigger_count <> 1 THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: expected exactly one RÉSEAU sync trigger';
  END IF;
END;
$check$;

COMMIT;

-- ============================================================
-- FIN LOT VPS 54 — CANDIDAT NON APPLIQUÉ
-- ============================================================
