import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "@supabase/supabase-js";

const ALLOWED_ORIGIN = "https://digiylyfe.com";
const LANGS = ["fr", "en", "es", "pt", "it", "de", "nl", "ar"];
const MASTER_MAP = {
  service: "SERVICE_ARTISAN",
  commerce: "COMMERCE",
  lieu: "LIEU_TOURISME",
  visuel: "BEAUTE_RESTAURATION_ACTIVITE_VISUELLE",
};

function cors() {
  return {
    "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}

function clean(value) {
  return String(value ?? "").trim();
}

function slugify(value) {
  return clean(value)
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 90) || "adherent";
}

function objectOrEmpty(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

function normalizeLegacyItems(row) {
  const source = Array.isArray(row?.elements_metier)
    ? row.elements_metier
    : Array.isArray(row?.services)
    ? row.services
    : Array.isArray(row?.products)
    ? row.products
    : Array.isArray(row?.features)
    ? row.features
    : Array.isArray(row?.offers)
    ? row.offers
    : [];

  return source.slice(0, 4).map((item, index) => ({
    id: clean(item && typeof item === "object" ? item.id : "") || `element_${index + 1}`,
    libelle: clean(item && typeof item === "object" ? item.libelle ?? item.label : item),
  }));
}

function siteStatus(rows) {
  const site = rows.filter((row) => row.request_type === "site");
  if (!site.length) return null;
  if (site.some((row) => row.status === "livree")) return "livre";
  if (site.some((row) => row.status === "en_cours")) return "en_cours";
  return "en_attente";
}

function ficheValidation(rows) {
  const fiche = rows.filter((row) => row.request_type === "fiche");
  if (!fiche.length) return "brouillon";
  if (fiche.some((row) => row.status === "livree")) return "valide";
  if (fiche.some((row) => ["acceptee", "en_cours"].includes(row.status))) return "en_attente";
  return "brouillon";
}

function buildUnified(data, options) {
  const master = MASTER_MAP[options.masterType];
  if (!master) throw new Error("invalid_master_type");

  const legacyI18n = objectOrEmpty(data.card_i18n);
  const sourceLang = LANGS.includes(clean(data.source_lang).slice(0, 2).toLowerCase())
    ? clean(data.source_lang).slice(0, 2).toLowerCase()
    : "fr";

  const submittedItems = [data.service_1, data.service_2, data.service_3, data.service_4].map((value, index) => ({
    id: `element_${index + 1}`,
    libelle: clean(value),
  }));

  const sourceLegacy = objectOrEmpty(legacyI18n[sourceLang]);
  const sourceItems = normalizeLegacyItems(sourceLegacy);
  const baseItems = [0, 1, 2, 3].map((index) => ({
    id: clean(sourceItems[index]?.id) || submittedItems[index].id,
    libelle: clean(sourceItems[index]?.libelle) || submittedItems[index].libelle,
  }));
  const baseJob = clean(sourceLegacy.metier_label ?? sourceLegacy.job) || clean(data.job_label);
  const baseZone = clean(sourceLegacy.zone) || clean(data.zone_label);
  const baseAccroche = clean(sourceLegacy.accroche) || [baseJob, baseZone].filter(Boolean).join(" · ");
  const baseDescription = clean(sourceLegacy.description);

  const contenuI18n = {};
  for (const lang of LANGS) {
    const row = objectOrEmpty(legacyI18n[lang]);
    const localizedItems = normalizeLegacyItems(row);
    const hasOwnContent = Boolean(
      clean(row.metier_label ?? row.job) ||
      clean(row.zone) ||
      localizedItems.some((item) => clean(item.libelle)) ||
      clean(row.accroche) ||
      clean(row.description)
    );

    contenuI18n[lang] = {
      accroche: clean(row.accroche) || baseAccroche,
      metier_label: clean(row.metier_label ?? row.job) || baseJob,
      description: clean(row.description) || (lang === sourceLang ? baseDescription : ""),
      elements_metier: [0, 1, 2, 3].map((index) => ({
        id: baseItems[index].id,
        libelle: clean(localizedItems[index]?.libelle) || baseItems[index].libelle,
      })),
      _dir: lang === "ar" ? "rtl" : "ltr",
      _a_valider: lang === sourceLang ? false : row._a_valider === false ? false : true,
    };

    if (lang !== sourceLang && !hasOwnContent) contenuI18n[lang]._a_valider = true;
  }

  const serviceRows = Array.isArray(options.serviceRows) ? options.serviceRows : [];
  const hasFiche = serviceRows.some((row) => row.request_type === "fiche");
  const hasSite = serviceRows.some((row) => row.request_type === "site");
  const country = clean(data.country_id).toUpperCase();
  const level = data.plan_code === "adherent-28000" ? 2 : 1;
  const identifiant = clean(data.public_slug) || slugify([data.pro_name, data.job_label, data.zone_label].filter(Boolean).join(" "));

  return {
    _modele: "MODELE-DONNEES-MASTER-DIGIYLYFE",
    _version: "V1-UNIFIE",
    identifiant,
    identite: {
      nom_affiche: clean(data.pro_name),
      master,
      metier: clean(data.job_label),
      ville: clean(data.zone_label),
      pays: country,
    },
    niveau_adherent: level,
    presence: {
      telephone: clean(data.phone),
      whatsapp: clean(data.whatsapp),
      email: clean(data.email) || null,
      territoire_id: clean(data.territory_id) || null,
      zone_base_id: clean(data.base_zone_id) || null,
      zones_intervention: Array.isArray(data.service_zone_ids) ? data.service_zone_ids : [],
      territoires_intervention: Array.isArray(data.service_territory_ids) ? data.service_territory_ids : [],
      qr_cible: clean(data.final_url),
      qr_image: clean(data.qr_url) || null,
      favoris: true,
    },
    contenu_i18n: contenuI18n,
    photos: {
      principale: {
        src: clean(options.photoPreviewUrl),
        alt: clean(data.pro_name) ? `Photo de ${clean(data.pro_name)}` : "Photo professionnelle",
        poids_ko_max: 150,
        temporaire: Boolean(options.photoPreviewUrl),
      },
      secondaire: null,
      _regle: "CARTE = principale seule. FICHE = principale + secondaire facultative, 2 photos maximum.",
    },
    prestations: baseItems.filter((item) => clean(item.libelle)).map((item) => ({ element_id: item.id })),
    fiche: { url: null },
    site: { demande: hasSite, statut: siteStatus(serviceRows), url: null },
    validation: {
      dossier: "valide",
      carte: "valide",
      fiche: hasFiche ? ficheValidation(serviceRows) : "brouillon",
    },
    meta: {
      dossier_id: data.id,
      cree_le: data.created_at,
      mis_a_jour_le: data.updated_at || null,
      source: "SUPABASE_BRIDGE",
      source_lang: sourceLang,
      country_id: country || null,
      country_missing: !country,
      geographie: {
        territoire_id: clean(data.territory_id) || null,
        zone_base_id: clean(data.base_zone_id) || null,
        zones_intervention: Array.isArray(data.service_zone_ids) ? data.service_zone_ids : [],
        territoires_intervention: Array.isArray(data.service_territory_ids) ? data.service_territory_ids : [],
        devise: clean(data.currency_code) || null,
        indicatif: clean(data.calling_code) || null,
        fuseau: clean(data.timezone) || null,
      },
      plan_code: data.plan_code,
      photo_storage_path: data.photo_path || null,
      photo_temporaire: Boolean(options.photoPreviewUrl),
      effective_subscription_status: options.effectiveSubscriptionStatus,
    },
  };
}

Deno.serve(async (req) => {
  const headers = cors();
  const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { ...headers, "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return json({ error: "server_configuration_error" }, 500);

  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!token) return json({ error: "missing_token" }, 401);

  const auth = createClient(url, anon, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false },
  });
  const { data: authData, error: authError } = await auth.auth.getUser(token);
  if (authError || !authData.user) return json({ error: "invalid_user" }, 401);

  const role = clean(authData.user.app_metadata?.digiy_role).toLowerCase();
  const email = clean(authData.user.email).toLowerCase();
  if (!["atelier", "admin"].includes(role) && email !== "baptistejb24@gmail.com") {
    return json({ error: "forbidden" }, 403);
  }

  let body = {};
  try { body = await req.json(); } catch { return json({ error: "invalid_json" }, 400); }

  const id = clean(body.id);
  const purpose = clean(body.purpose || "card").toLowerCase();
  const format = clean(body.format || "legacy").toLowerCase();
  const masterType = clean(body.master_type).toLowerCase();

  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
    return json({ error: "invalid_id" }, 400);
  }
  if (format === "unifie" && !MASTER_MAP[masterType]) {
    return json({ error: "invalid_master_type", allowed: Object.keys(MASTER_MAP) }, 400);
  }

  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await admin
    .from("digiy_adhesion_requests")
    .select("id,plan_code,pro_name,job_label,zone_label,phone,whatsapp,email,country_id,territory_id,base_zone_id,service_zone_ids,service_territory_ids,currency_code,calling_code,timezone,service_1,service_2,service_3,service_4,photo_path,status,payment_status,card_status,public_slug,final_url,qr_url,card_i18n,site_visible,site_published_at,subscription_started_at,paid_until,last_payment_at,subscription_status,source,source_lang,created_at,updated_at")
    .eq("id", id)
    .maybeSingle();

  if (error) return json({ error: "database_error" }, 500);
  if (!data) return json({ error: "dossier_not_found" }, 404);
  if (data.payment_status !== "confirme" || data.card_status !== "validee" || data.status !== "valide") {
    return json({ error: "dossier_not_validated", payment_status: data.payment_status, card_status: data.card_status, status: data.status }, 409);
  }

  let serviceRows = [];
  if (purpose === "fiche" || format === "unifie") {
    const { data: rows, error: serviceError } = await admin
      .from("digiy_service_requests")
      .select("request_type,status")
      .eq("adhesion_request_id", id);
    if (serviceError) return json({ error: "service_database_error" }, 500);
    serviceRows = rows || [];
  }

  if (purpose === "fiche") {
    const approved = serviceRows.some((row) => row.request_type === "fiche" && ["acceptee", "en_cours", "livree"].includes(row.status));
    if (!approved) return json({ error: "fiche_not_approved" }, 409);
  }

  let photoPreviewUrl = null;
  if (data.photo_path) {
    const { data: signed } = await admin.storage.from("digiy-adhesion-photos").createSignedUrl(data.photo_path, 3600);
    photoPreviewUrl = signed?.signedUrl || null;
  }

  const effectiveSubscriptionStatus = data.subscription_status === "resilie"
    ? "resilie"
    : data.subscription_status === "suspendu"
    ? "suspendu"
    : data.paid_until && new Date(data.paid_until).getTime() >= Date.now()
    ? "actif"
    : "a_regler";

  if (format === "unifie") {
    try {
      return json(buildUnified(data, { masterType, serviceRows, photoPreviewUrl, effectiveSubscriptionStatus }));
    } catch (e) {
      return json({ error: clean(e?.message) || "unified_transform_error" }, 400);
    }
  }

  return json({ ...data, effective_subscription_status: effectiveSubscriptionStatus, photo_preview_url: photoPreviewUrl });
});
