# PV — ÉPREUVE ISOLÉE ADHÉSION → 4 MASTERS
Date : 2026-12-23
Branche : `recette/adhesion-master-contract-20261223`
Statut : recette technique PASS PARTIEL — aucune publication.

## Périmètre et protections
- Branche de recette distincte de `main`.
- Aucun déploiement Supabase.
- Fonction active `digiy-adhesion-card-bridge` laissée en version 11, empreinte inchangée : `49bc2c258062bbf0c6d0a1cf98f8b48a80b2c73f5f6be03aa05f48b9a843df94`.
- Aucun dossier réel lu ou modifié par cette épreuve ; uniquement des données fictives en mémoire.
- Les quatre fichiers Master canoniques sont présents dans la branche ; les blocs CARD et les huit scripts inline (deux par Master) passent l'analyse syntaxique.

## Résultats PASS
1. Contrat unifié : 3 prestations acceptées, 4 acceptées, 2 refusées ; quatrième valeur vide ignorée.
2. Adaptateur unifié : correspondances vérifiées :
   - SERVICE_ARTISAN → `services` / `photoUrl`
   - COMMERCE → `products` / `photoUrl`
   - LIEU_TOURISME → `features` / `photoUrl`
   - BEAUTE_RESTAURATION_ACTIVITE_VISUELLE → `offers` / `heroPhotoUrl`
3. Pont candidat : les quatre types Master produisent le bon identifiant Master ; 8 langues créées ; langue source conservée ; autres langues marquées à valider.
4. Pays : `country_id` transmis tel quel ; si absent, pays laissé vide et `country_missing=true` — aucun pays deviné depuis le téléphone.
5. Géographie : territoire, zone de base, zones et territoires d'intervention, devise, indicatif et fuseau conservés.
6. Publication : traduction en attente ou photo temporaire bloque la publication ; seule une carte marquée publiée, avec 8 langues validées et photo non temporaire, est signalée publiée.
7. Sécurité de recette : l'adaptateur SERVICE_ARTISAN dédié applique désormais les mêmes verrous de publication.
8. Générateur : syntaxe JavaScript valide ; note d'aide corrigée sur 3 éléments minimum / 4 maximum.
9. Schéma Supabase consulté en lecture seule : les colonnes demandées par le pont candidat existent dans `public.digiy_adhesion_requests` ; la table `public.digiy_service_requests` est également présente.

## Réserve BLOQUANTE avant fusion
Le pont candidat fournit une URL signée de prévisualisation et marque la photo `temporaire=true`. Le générateur met à jour l'URL saisie mais ne dispose pas encore d'un geste explicite et traçable permettant de confirmer qu'une URL GARAGE MÉDIA définitive a remplacé la photo temporaire. Le verrou de publication reste donc fermé pour ce dossier tant que cette preuve n'existe pas. Ne pas lever ce verrou automatiquement.

## Réserve d'intégration
Le test a exécuté les adaptateurs et la transformation pure du pont avec des données fictives. Il n'a pas appelé l'Edge Function active, n'a pas réalisé d'import depuis une session atelier et n'a pas exécuté les quatre pages dans un navigateur. Ces étapes restent à effectuer dans une recette contrôlée avant toute fusion.

## Décision
Épreuve de contrat et de correspondance des quatre Masters : PASS.
Parcours complet réel, photo définitive GARAGE MÉDIA et validation navigateur : NON VALIDÉS.
Aucune fusion, publication ou modification de production autorisée par ce PV.
