# Candidat Supabase — raccordement adhésion / MASTER

Source de départ : projet Supabase `digiy-core`, fonction `digiy-adhesion-card-bridge`, version 11, empreinte initiale `49bc2c258062bbf0c6d0a1cf98f8b48a80b2c73f5f6be03aa05f48b9a843df94`.

Ce fichier est une copie de recette uniquement. Il n'est pas déployé dans Supabase et ne modifie aucune fonction active.

Corrections candidates :
- utilise le pays canonique `country_id`, sans l'inférer depuis le préfixe téléphonique ;
- conserve territoire, zone de base et zones/territoires d'intervention ;
- conserve e-mail, langue source, devise, indicatif et fuseau ;
- conserve la photo signée comme temporaire jusqu'à sa prise en charge par GARAGE MÉDIA et une URL permanente.
