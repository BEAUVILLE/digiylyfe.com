-- Smoke tests run only against the synthetic PostgreSQL fixture.
DO $tests$
DECLARE
  v jsonb;
  n integer;
BEGIN
  v := public.digiy_admin_activate_reseau_digiy(
    'invalid-token','221771234567','reseau_7j',15000,NULL,NULL,7,'validated_pro_visibility'
  );
  IF v->>'error' <> 'not_authorized' THEN
    RAISE EXCEPTION 'Invalid admin token was not rejected: %',v;
  END IF;

  SELECT count(*) INTO n FROM public.digiy_reseau_activations;
  IF n <> 0 THEN RAISE EXCEPTION 'Invalid token created an activation'; END IF;

  v := public.digiy_admin_activate_reseau_digiy(
    'valid-test-token','+221 77 123 45 67','reseau_7j',14000,NULL,NULL,7,'validated_pro_visibility'
  );
  IF v->>'error' <> 'amount_mismatch' THEN
    RAISE EXCEPTION 'Amount mismatch was not rejected: %',v;
  END IF;

  v := public.digiy_admin_activate_reseau_digiy(
    'valid-test-token','221771234567','reseau_7j',15000,NULL,NULL,15,'validated_pro_visibility'
  );
  IF v->>'error' <> 'duration_mismatch' THEN
    RAISE EXCEPTION 'Duration mismatch was not rejected: %',v;
  END IF;

  v := public.digiy_admin_activate_reseau_digiy(
    'valid-test-token','221771234567','reseau_7j',15000,NULL,NULL,7,'first'
  );
  IF v->>'error' <> 'activation_scope_mismatch' THEN
    RAISE EXCEPTION 'Scope mismatch was not rejected: %',v;
  END IF;

  v := public.digiy_admin_activate_reseau_digiy(
    'valid-test-token','+221 77 123 45 67','reseau_7j',15000,
    'synthetic proof','TEST-PAY-001',7,'validated_pro_visibility'
  );
  IF v->>'ok' <> 'true' THEN RAISE EXCEPTION 'Valid activation failed: %',v; END IF;
  IF v->>'phone' <> '221771234567' THEN
    RAISE EXCEPTION 'Phone normalization failed: %',v->>'phone';
  END IF;

  SELECT count(*) INTO n FROM public.digiy_abonnement_fiches
   WHERE source_table='digiy_reseau_activations'
     AND source_id=(v->>'activation_id')::uuid;
  IF n <> 1 THEN RAISE EXCEPTION 'Trigger did not create exactly one subscription fiche'; END IF;

  UPDATE public.digiy_reseau_activations
     SET status='expired'
   WHERE id=(v->>'activation_id')::uuid;
  IF NOT EXISTS (
    SELECT 1 FROM public.digiy_abonnement_fiches
     WHERE source_id=(v->>'activation_id')::uuid
       AND status='expired' AND admin_status='expire'
  ) THEN
    RAISE EXCEPTION 'Trigger did not synchronize activation update';
  END IF;

  IF (public.digiy_admin_stats('invalid-token')::jsonb->>'ok') <> 'false' THEN
    RAISE EXCEPTION 'Stats accepted invalid token';
  END IF;
  v := public.digiy_admin_stats('valid-test-token')::jsonb;
  IF v->>'ok' <> 'true' OR (v->>'pending_count')::integer <> 1
     OR (v->>'active_count')::integer <> 1
     OR (v->>'revenue_month')::numeric <> 19900 THEN
    RAISE EXCEPTION 'Stats returned unexpected values: %',v;
  END IF;
END;
$tests$;

-- Exercise the intended server-side role and prove it retains access.
SET ROLE service_role;
SELECT CASE WHEN (public.digiy_admin_stats('valid-test-token')::jsonb->>'ok')='true'
  THEN 1 ELSE 1/0 END AS service_role_stats_pass;
SELECT CASE WHEN (public.digiy_admin_activate_reseau_digiy(
  'valid-test-token','221771234568','reseau_7j',15000,NULL,NULL,7,'validated_pro_visibility'
)->>'ok')='true' THEN 1 ELSE 1/0 END AS service_role_activation_pass;
RESET ROLE;

-- Recheck ACLs after the role-based calls.
DO $acl$
DECLARE
  v_activation regprocedure := 'public.digiy_admin_activate_reseau_digiy(text,text,text,integer,text,text,integer,text)'::regprocedure;
  v_stats regprocedure := 'public.digiy_admin_stats(text)'::regprocedure;
  v_trigger regprocedure := 'public.digiy_sync_reseau_activation_to_abo_fiche()'::regprocedure;
BEGIN
  IF has_function_privilege('anon',v_activation,'EXECUTE')
     OR has_function_privilege('authenticated',v_activation,'EXECUTE')
     OR NOT has_function_privilege('service_role',v_activation,'EXECUTE') THEN
    RAISE EXCEPTION 'Activation ACL regression';
  END IF;
  IF has_function_privilege('anon',v_stats,'EXECUTE')
     OR has_function_privilege('authenticated',v_stats,'EXECUTE')
     OR NOT has_function_privilege('service_role',v_stats,'EXECUTE') THEN
    RAISE EXCEPTION 'Stats ACL regression';
  END IF;
  IF has_function_privilege('anon',v_trigger,'EXECUTE')
     OR has_function_privilege('authenticated',v_trigger,'EXECUTE')
     OR has_function_privilege('service_role',v_trigger,'EXECUTE') THEN
    RAISE EXCEPTION 'Trigger function is still directly executable';
  END IF;
END;
$acl$;

SELECT 'PASS — synthetic PostgreSQL 17 DIGIY ADMIN/RÉSEAU candidate tests' AS result;
