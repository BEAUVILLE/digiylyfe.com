-- ============================================================
-- DIGIY HOLDING INFINITY
-- LOT VPS 54 — CANDIDAT DURCISSEMENT ADMIN / RÉSEAU
-- Branche : candidate/admin-v5-no-cost
-- CANDIDAT UNIQUEMENT — NE PAS APPLIQUER EN PRODUCTION SANS GO
--
-- Basé sur les définitions SQL réellement lues sur digiy-core.
-- Le backend admin-digiy expose une passerelle RPC authentifiée
-- et appelle Supabase avec la clé service côté serveur.
-- Précondition de déploiement : vérifier que cette version backend
-- est bien celle en service avant de retirer les accès directs API.
-- ============================================================

BEGIN;

-- 1) Activation RÉSEAU : search_path vide, objets qualifiés.
-- Les validateurs de jeton restent ceux du modèle réel (V2 + legacy).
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
  v_plan text := pg_catalog.lower(pg_catalog.replace(coalesce(p_plan,''), '-', '_'));
  v_phone text := pg_catalog.regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  v_expected_amount integer;
  v_days integer;
  v_scope text;
  v_id uuid;
  v_starts_at timestamptz := pg_catalog.now();
  v_expires_at timestamptz;
BEGIN
  IF coalesce(pg_catalog.btrim(p_token),'') = '' OR NOT (
    coalesce(public.digiy_admin_check_token(p_token),false)
    OR coalesce(public.digiy_is_admin_token(p_token),false)
  ) THEN
    RETURN pg_catalog.jsonb_build_object('ok',false,'error','not_authorized');
  END IF;

  IF v_phone = '' OR pg_catalog.length(v_phone) < 9 THEN
    RETURN pg_catalog.jsonb_build_object('ok',false,'error','invalid_phone');
  END IF;

  IF v_plan = 'reseau_7j' THEN
    v_expected_amount := 15000;
    v_days := 7;
    v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_15j' THEN
    v_expected_amount := 25000;
    v_days := 15;
    v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_30j' THEN
    v_expected_amount := 45000;
    v_days := 30;
    v_scope := 'validated_pro_visibility';
  ELSIF v_plan = 'reseau_first' THEN
    v_expected_amount := 150000;
    v_days := 30;
    v_scope := 'first';
  ELSE
    RETURN pg_catalog.jsonb_build_object(
      'ok',false,'error','invalid_reseau_plan','plan',p_plan,
      'allowed',pg_catalog.jsonb_build_array('reseau_7j','reseau_15j','reseau_30j','reseau_first')
    );
  END IF;

  IF coalesce(p_amount_xof,0) <> v_expected_amount THEN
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

  IF p_activation_scope IS NOT NULL
     AND p_activation_scope <> ''
     AND p_activation_scope <> v_scope THEN
    RETURN pg_catalog.jsonb_build_object(
      'ok',false,'error','activation_scope_mismatch',
      'expected_activation_scope',v_scope,
      'received_activation_scope',p_activation_scope
    );
  END IF;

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

-- 2) Stats : search_path vide, tables/fonctions qualifiées.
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
  IF NOT coalesce(public.digiy_admin_check_token(p_token),false) THEN
    RETURN pg_catalog.json_build_object('ok',false,'reason','NOT_ADMIN');
  END IF;

  SELECT pg_catalog.count(*)::integer
    INTO v_pending
    FROM public.pre_registrations
   WHERE status = 'pending_payment';

  SELECT pg_catalog.count(*)::integer,
         coalesce(pg_catalog.sum(price_monthly),0)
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

-- 3) Trigger de synchronisation : search_path vide et objets qualifiés.
-- La logique métier existante est conservée ; seul le contexte d'exécution
-- est durci. Le trigger déjà posé reste en place.
CREATE OR REPLACE FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_default_days integer;
  v_visibility_days integer;
  v_title text;
  v_public_summary text;
  v_internal_summary text;
  v_included_items jsonb;
  v_admin_actions jsonb;
  v_module_rights jsonb;
  v_admin_status text;
BEGIN
  IF coalesce(NEW.module, '') <> 'RESEAU_DIGIY' THEN
    RETURN NEW;
  END IF;

  v_default_days :=
    CASE NEW.plan
      WHEN 'reseau_7j' THEN 7
      WHEN 'reseau_15j' THEN 15
      WHEN 'reseau_30j' THEN 30
      WHEN 'reseau_first' THEN 30
      ELSE 30
    END;

  v_visibility_days := greatest(coalesce(NEW.duration_days, v_default_days), v_default_days);

  v_title :=
    CASE NEW.plan
      WHEN 'reseau_7j' THEN 'RÉSEAU DIGIY · Publication 7 jours'
      WHEN 'reseau_15j' THEN 'RÉSEAU DIGIY · Publication 15 jours'
      WHEN 'reseau_30j' THEN 'RÉSEAU DIGIY · Publication 30 jours'
      WHEN 'reseau_first' THEN 'RÉSEAU DIGIY · Mise en classe FIRST'
      ELSE 'RÉSEAU DIGIY · Publication qualifiée'
    END;

  v_public_summary :=
    CASE NEW.plan
      WHEN 'reseau_first' THEN
        CASE
          WHEN v_visibility_days > 30 THEN 'Publication qualifiée RÉSEAU DIGIY active en fenêtre chantier prolongée.'
          ELSE 'Publication qualifiée RÉSEAU DIGIY active pendant 1 mois après validation ADMIN.'
        END
      ELSE 'Publication qualifiée RÉSEAU DIGIY active après validation ADMIN.'
    END;

  v_internal_summary :=
    CASE NEW.plan
      WHEN 'reseau_first' THEN
        CASE
          WHEN v_visibility_days > 30 THEN
            'Dossier interne FIRST · fenêtre chantier prolongée : qualification, cadrage, fiche interne, QR/lien, messages prêts, visibilité contrôlée.'
          ELSE
            'Dossier interne FIRST : qualification, cadrage, fiche interne, QR/lien, messages prêts, visibilité contrôlée pendant 1 mois.'
        END
      ELSE
        'Dossier interne RÉSEAU : annonce qualifiée, durée contrôlée, preuve PAY conservée, activation ADMIN.'
    END;

  v_included_items :=
    CASE NEW.plan
      WHEN 'reseau_first' THEN pg_catalog.jsonb_build_array(
        'Qualification du pro ou de l’offre',
        'Cadrage de la présentation',
        'Fiche interne abonnement',
        'QR ou lien préparé',
        'Messages prêts à partager',
        'Visibilité contrôlée',
        'Trace PAY conservée',
        'Activation ADMIN sécurisée'
      )
      ELSE pg_catalog.jsonb_build_array(
        'Publication qualifiée',
        'Durée de visibilité contrôlée',
        'Trace PAY conservée',
        'Activation ADMIN sécurisée',
        'Affichage dans le journal actif'
      )
    END;

  v_admin_actions := pg_catalog.jsonb_build_array(
    'Vérifier la preuve de paiement',
    'Valider le téléphone',
    'Contrôler la formule',
    'Activer dans Supabase',
    'Suivre expiration et renouvellement'
  );

  v_module_rights :=
    CASE NEW.plan
      WHEN 'reseau_first' THEN pg_catalog.jsonb_build_array(
        'reseau_journal_active',
        'reseau_visibility_' || v_visibility_days::text || '_days',
        'reseau_first_badge',
        'reseau_share_ready',
        'reseau_internal_fiche'
      )
      WHEN 'reseau_7j' THEN pg_catalog.jsonb_build_array(
        'reseau_journal_active',
        'reseau_visibility_' || v_visibility_days::text || '_days',
        'reseau_share_ready'
      )
      WHEN 'reseau_15j' THEN pg_catalog.jsonb_build_array(
        'reseau_journal_active',
        'reseau_visibility_' || v_visibility_days::text || '_days',
        'reseau_share_ready'
      )
      WHEN 'reseau_30j' THEN pg_catalog.jsonb_build_array(
        'reseau_journal_active',
        'reseau_visibility_' || v_visibility_days::text || '_days',
        'reseau_share_ready'
      )
      ELSE pg_catalog.jsonb_build_array('reseau_journal_active')
    END;

  v_admin_status :=
    CASE NEW.status
      WHEN 'active' THEN 'active_par_admin'
      WHEN 'cancelled' THEN 'annule_par_admin'
      WHEN 'expired' THEN 'expire'
      ELSE 'suivi_admin'
    END;

  INSERT INTO public.digiy_abonnement_fiches (
    source_table,source_id,phone,module,plan,amount_xof,currency,payment_ref,
    status,starts_at,expires_at,fiche_title,fiche_type,internal_summary,
    public_summary,visibility_days,included_items,admin_actions,module_rights,
    pay_status,admin_status,admin_note,updated_by
  ) VALUES (
    'digiy_reseau_activations',NEW.id,NEW.phone,NEW.module,NEW.plan,
    NEW.amount_xof,'XOF',NEW.payment_ref,NEW.status,NEW.starts_at,NEW.expires_at,
    v_title,'abonnement_interne',v_internal_summary,v_public_summary,
    v_visibility_days,v_included_items,v_admin_actions,v_module_rights,
    'preuve_recue',
    CASE NEW.status
      WHEN 'active' THEN 'active_par_admin'
      WHEN 'cancelled' THEN 'annule_par_admin'
      WHEN 'expired' THEN 'expire'
      ELSE 'suivi_admin'
    END,
    NEW.note,'trigger_reseau_activation_v90'
  )
  ON CONFLICT (source_table,source_id)
  DO UPDATE SET
    phone = EXCLUDED.phone,
    module = EXCLUDED.module,
    plan = EXCLUDED.plan,
    amount_xof = EXCLUDED.amount_xof,
    payment_ref = EXCLUDED.payment_ref,
    status = EXCLUDED.status,
    starts_at = EXCLUDED.starts_at,
    expires_at = EXCLUDED.expires_at,
    fiche_title = EXCLUDED.fiche_title,
    fiche_type = EXCLUDED.fiche_type,
    internal_summary = EXCLUDED.internal_summary,
    public_summary = EXCLUDED.public_summary,
    visibility_days = EXCLUDED.visibility_days,
    included_items = EXCLUDED.included_items,
    admin_actions = EXCLUDED.admin_actions,
    module_rights = EXCLUDED.module_rights,
    pay_status = EXCLUDED.pay_status,
    admin_status = EXCLUDED.admin_status,
    admin_note = EXCLUDED.admin_note,
    updated_by = EXCLUDED.updated_by,
    updated_at = pg_catalog.now();

  RETURN NEW;
END;
$function$;

-- 4) API : seules les RPC appelées par le backend authentifié restent
-- exécutables par service_role. Les clients anon/authenticated n'appellent
-- pas directement ces SECURITY DEFINER functions.
REVOKE EXECUTE ON FUNCTION public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.digiy_admin_stats(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.digiy_admin_stats(text)
  TO service_role;

-- 5) La fonction trigger n'est pas une RPC applicative.
-- PostgreSQL l'appelle via le trigger existant ; aucune exécution directe.
REVOKE ALL ON FUNCTION public.digiy_sync_reseau_activation_to_abo_fiche()
  FROM PUBLIC, anon, authenticated, service_role;

-- 6) Assertions transactionnelles : droits, search_path et trigger.
DO $check$
DECLARE
  v_path text[];
  v_trigger_count integer;
  v_signature regprocedure;
BEGIN
  v_signature := 'public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text)'::regprocedure;
  SELECT p.proconfig INTO v_path FROM pg_catalog.pg_proc p WHERE p.oid=v_signature;
  IF v_path IS NULL OR NOT ('search_path=""' = ANY(v_path)) THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: activation search_path';
  END IF;
  IF pg_catalog.has_function_privilege('anon',v_signature,'EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated',v_signature,'EXECUTE')
     OR NOT pg_catalog.has_function_privilege('service_role',v_signature,'EXECUTE') THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: activation RPC ACL';
  END IF;

  v_signature := 'public.digiy_admin_stats(text)'::regprocedure;
  SELECT p.proconfig INTO v_path FROM pg_catalog.pg_proc p WHERE p.oid=v_signature;
  IF v_path IS NULL OR NOT ('search_path=""' = ANY(v_path)) THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: stats search_path';
  END IF;
  IF pg_catalog.has_function_privilege('anon',v_signature,'EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated',v_signature,'EXECUTE')
     OR NOT pg_catalog.has_function_privilege('service_role',v_signature,'EXECUTE') THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: stats RPC ACL';
  END IF;

  v_signature := 'public.digiy_sync_reseau_activation_to_abo_fiche()'::regprocedure;
  SELECT p.proconfig INTO v_path FROM pg_catalog.pg_proc p WHERE p.oid=v_signature;
  IF v_path IS NULL OR NOT ('search_path=""' = ANY(v_path)) THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: trigger search_path';
  END IF;
  IF pg_catalog.has_function_privilege('anon',v_signature,'EXECUTE')
     OR pg_catalog.has_function_privilege('authenticated',v_signature,'EXECUTE')
     OR pg_catalog.has_function_privilege('service_role',v_signature,'EXECUTE') THEN
    RAISE EXCEPTION 'DIGIY CHECK FAILED: trigger function ACL';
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
