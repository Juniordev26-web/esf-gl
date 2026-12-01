# ESF-GL — Cahier des charges

**Statut :** proposition technique v1  
**Date :** 30 novembre 2026  
**Pays cible :** Burkina Faso (devise : FCFA / XOF)  
**Hébergement :** serveur local / on-premise

---

## 1. Choix validés

| Décision | Choix retenu | Conséquence |
|---|---|---|
| Client mobile | **Flutter (Dart)** | Une seule codebase iOS/Android, légère, adaptée aux téléphones bas de gamme et aux connexions lentes |
| Gestion de l'argent | **Déclaration + preuve** (phase 1) | Aucun transfert d'argent dans l'app au MVP ; le bailleur confirme la réception et génère le reçu |
| Hébergement | **On-premise** | Tout tourne en `docker compose` sur le serveur local ; aucune dépendance à un service cloud managé |
| Opérateurs visés | **Orange Money / Moov Money** | Paiement déclaré avec preuve en phase 1, intégration API/PSP à étudier en phase 2 |

> **Hypothèse :** le serveur local dispose d'un accès Internet sortant. Sans accès Internet, les notifications push/SMS doivent passer par une passerelle locale (modem GSM) — à confirmer.

---

## 2. Principe fondamental : séparer l'argent de la validation

L'application ne dit pas « j'ai reçu l'argent », elle dit « le bailleur a confirmé avoir reçu l'argent ».

```
Locataire                    Bailleur                     Système
   │                             │                            │
   ├─ Soumet un paiement ────────>│                            │
   │  (mois, montant, méthode,   │                            │
   │   preuve, ID transaction)   │                            │
   │                             ├─ Vérifie la preuve         │
   │                             ├─ Confirme (code OTP) ──────>│
   │                             │                            ├─ Verrouille le paiement
   │                             │                            ├─ Numérote le reçu
   │<──────── Reçu PDF + notification ────────────────────────┤
   │                             │                            ├─ Écrit dans l'audit log
```

**Avantages :** fonctionne avec les espèces, pas de réglementation bancaire au MVP, pas de responsabilité de garde de fonds, et le litige est résolu par une preuve + une validation tracée.

---

## 3. Acteurs et périmètre d'accès

### 3.1 Locataire
- Créer un compte, se connecter, compléter son profil.
- Voir **son** bail, **ses** échéances, **ses** paiements, **ses** reçus.
- Déclarer un paiement (espèces, Orange Money, Moov Money, carte) avec preuve.
- Télécharger son reçu PDF une fois confirmé.
- Signaler un problème dans sa cour (texte, photo, catégorie, degré d'urgence).
- Lire le fil des messages de **sa cour uniquement** (signalements + réponses du bailleur).
- Recevoir les notifications (rappel d'échéance, paiement confirmé, réponse à un signalement).

**Interdit :** voir un autre locataire, son historique, ses reçus ou ses signalements privés.

### 3.2 Bailleur
- Créer un compte, se connecter, gérer **ses** cours/immeubles, logements et baux.
- Tableau de bord : payés / en attente / en retard / litiges.
- Consulter la file des paiements à valider, examiner la preuve.
- Confirmer un paiement avec **code OTP** → génération automatique du reçu.
- Rejeter un paiement avec motif (le locataire est notifié et peut corriger).
- Voir l'historique complet de **ses** biens et exporter en CSV.
- Répondre aux signalements de ses cours.

**Interdit :** accéder aux comptes personnels des locataires. Il voit uniquement, via le bail, le nom, le logement et le statut du paiement — rien de plus.

### 3.3 Super admin
- Vue globale : tous les comptes, cours, paiements, signalements.
- Créer/révoquer des comptes, réinitialiser un mot de passe, déverrouiller un compte.
- Arbitrer les litiges, corriger un paiement, régénérer un reçu.
- Console d'audit : qui a fait quoi, quand, depuis quelle IP.
- Paramètres globaux : méthodes de paiement actives, modèles de notifications, seuils de relance.
- **Toute intervention est tracée avec un motif obligatoire** (numéro de ticket/support).

**Interdit：** utiliser son accès pour des opérations métier courantes.

### 3.4 Transverse
- Notifications push (FCM), SMS et email.
- Recherche et filtres (cour, logement, mois, statut, méthode).
- Exports CSV/PDF.
- Multilingue : français d'abord, architecture prête pour une langue locale.
- Mode dégradé : consultation de l'historique déjà chargé même sans réseau (cache local).

---

## 4. Architecture technique (on-premise)

```
                         ┌──────────────────────────┐
  Flutter (iOS/Android)  │  Nginx  (TLS, reverse    │
  Admin web (phase 2)  ──┤  proxy, rate limiting)   │
                         └────────────┬─────────────┘
                                      │
                    ┌─────────────────┼──────────────────┐
                    │                 │                  │
              ┌─────▼─────┐    ┌──────▼──────┐   ┌───────▼──────┐
              │ API NestJS│    │  Admin web  │   │  Stockage    │
              │ (RBAC,    │    │  (phase 2)  │   │  local       │
              │  OTP, PDF)│    └─────────────┘   │  (preuves,   │
              └─────┬─────┘                      │  reçus PDF)  │
                    │                            └──────────────┘
          ┌─────────┴──────────┐
          │                    │
    ┌─────▼─────┐        ┌─────▼─────┐
    │PostgreSQL │        │  Redis    │
    │ (données) │        │ (cache,   │
    └───────────┘        │  files)   │
                         └───────────┘

    ┌─────────────────────────────────────────────────┐
    │ Backup : pg_dump + dossier uploads → disque/NAS │
    │ Monitoring : healthchecks + Uptime Kuma         │
    └─────────────────────────────────────────────────┘
```

### Services Docker Compose
Développement : `db` (port hôte 5433) et `redis` (port hôte 6380).
Production : `nginx`, `api`, `admin`, `db`, `redis`, `backup`, `uptime-kuma` ;
les fichiers (preuves, reçus) sont conservés dans un volume local sauvegardé.

### Choix techniques détaillés

| Couche | Technologie | Raison |
|---|---|---|
| Mobile | Flutter 3 / Dart, `http`, `shared_preferences`, `file_picker`, `open_filex` | UI cohérente, stockage local de la session et téléchargement des reçus |
| Backend | NestJS + TypeScript, Prisma, class-validator, `@nestjs/jwt` | Guards RBAC, validation des entrées, audit centralisé |
| DB | PostgreSQL 16 — montants en **entiers FCFA** (pas de flottants) | Intégrité et exactitude des sommes |
| Cache | Redis 7 | OTP, refresh tokens révoqués, rate limiting, verrous de validation |
| Fichiers | Disque local (`UPLOAD_DIR`) au MVP | Aucune dépendance externe ; MinIO/S3 prévu en phase 2 |
| PDF | `pdfkit` côté serveur | Reçu généré côté serveur donc non modifiable par le client |
| Auth | Argon2id, JWT court (15 min) + refresh rotatif (7 j), OTP 6 chiffres | Sécurité et révocation |
| Notifications | FCM + SMS ( passerelle à choisir au BF ) + email SMTP local/ externe | Push, rappels, confirmations |
| Admin | Flutter (rôle super admin, MVP) puis Next.js + React Admin | Panneau de support pour le super admin |
| CI/CD | GitHub Actions → build d'images → `docker compose pull && up -d` sur le serveur | Déploiement reproductible |
| Monitoring | Uptime Kuma + logs JSON + Sentry self-hosté (optionnel) | Détection des pannes sans service cloud |

> **Paiement phase 2 :** à valider localement auprès d'Orange Money Burkina / Moov Money et des PSP couvrant le BF (ex. CinetPay, FedaPay, Paydunya — couverture à confirmer). Le code prévoira une interface `PaymentProvider` abstraction pour brancher le prestataire retenu sans toucher au métier.

---

## 5. Modèle de données

| Entité | Champs principaux | Remarque |
|---|---|---|
| `User` | id, email/téléphone, hash, rôle, statut, 2FA | Rôle : `TENANT`, `LANDLORD`, `SUPER_ADMIN` |
| `Property` (cour) | id, bailleurId, nom, adresse, ville | Une cour peut avoir plusieurs logements |
| `Unit` (logement) | id, propertyId, numéro, type, loyer mensuel | Loyer de référence pour les rappels |
| `Lease` (bail) | id, unitId, locataireId, début, fin, montant, statut | Un seul bail actif par logement |
| `Payment` | id, leaseId, mois, montant, méthode, statut, soumisLe, confirméLe | Statut详见 §6 |
| `PaymentProof` | id, paymentId, fichierUrl, hash, référence transaction | Une ou plusieurs preuves par paiement |
| `Receipt` | id, paymentId, numéro séquentiel, hash, pdfUrl, émisLe | Numéro format `REC-2026-000123` |
| `Issue` | id, leaseId/propertyId, titre, catégorie, urgence, statut | Signalement dans la cour |
| `IssueMessage` | id, issueId, auteurId, texte, visibleParLocataires | Fil de discussion |
| `AuditLog` | id, acteurId, action, cibleId, détails, ip, horodatage | Insert-only |
| `Notification` | id, userId, type, contenu, lu, envoyéLe | Historique des notifications |
| `Session` / `Otp` | userId, token hash, expiration | Redis |

---

## 6. Machine à états du paiement

| État | Signification | Transition autorisée par |
|---|---|---|
| `BROUILLON` | Locataire en cours de saisie | Locataire |
| `SOUMIS` | Preuve transmise, en attente | Locataire → `EN_ATTENTE_VALIDATION` |
| `EN_ATTENTE_VALIDATION` | Visible par le bailleur | Bailleur → `CONFIRMÉ` ou `REJETÉ` |
| `CONFIRMÉ` | Bailleur a confirmé réception (OTP) | Système → `REÇU_GÉNÉRÉ` |
| `REÇU_GÉNÉRÉ` | Reçu PDF disponible pour les deux | Terminal (sauf litige admin) |
| `REJETÉ` | Motif obligatoire, notifie le locataire | Locataire peut resoumettre |
| `LITIGE` | Super admin arbitre | Super admin → `CONFIRMÉ` ou `REJETÉ` |

**Règles :**
- Un mois ne peut avoir qu'un seul paiement `CONFIRMÉ`/`REÇU_GÉNÉRÉ` par bail (contrainte d'unicité partielle).
- La confirmation exige un **OTP envoyé au bailleur** et un motif d'audit.
- Le reçu est **immuable** : aucune modification, seulement une annulation avec un nouveau reçu de correction.

---

## 7. Sécurité

### 7.1 Contrôle d'accès — le point critique
Le RBAC seul ne suffit pas. **Chaque requête doit être scopée** :

- Locataire : `WHERE lease.tenantId = currentUser.id`
- Bailleur : `WHERE lease.unit.property.landlordId = currentUser.id`
- Super admin : pas de filtre, mais motif d'intervention obligatoire + audit.

Implémentation : un `ScopedRepository` central + des guards NestJS. Aucun endpoint ne retourne une ressource sans vérification d'appartenance, y compris par ID.

### 7.2 Mesures
- UUID/ULID partout (aucun ID séquentiel devinable).
- Argon2id ( mémoire 64 Mo ), JWT 15 min, refresh rotatif révoqué en Redis, 2FA TOTP pour bailleur et admin.
- OTP à usage unique, 5 tentatives max, expiration 5 min.
- Rate limiting par IP et par compte, verrouillage progressif, CAPTCHA à la connexion.
- Audit log insert-only avec hash de chaîne (chaque ligne contient le hash de la précédente).
- Fichiers : validation MIME réelle, taille max 5 Mo, stockage hors webroot, URLs signées 10 min, scan antivirus (ClamAV optionnel).
- Reçu : numéro séquentiel + hash SHA-256 du contenu + QR code contenant `numéro + hash` ; endpoint public de vérification sans donnée personnelle.
- TLS via Nginx + certificat (Let's Encrypt si domaine public, sinon CA interne).
- Chiffrement disque (LUKS) et sauvegardes chiffrées sur disque externe/NAS.
- Durée de conservation définie et conforme à la réglementation locale (à valider avec un juriste burkinabè).

---

## 8. Principaux endpoints (référence)

| Méthode | Route | Rôle | Description |
|---|---|---|---|
| POST | `/auth/register`, `/auth/login` | Tous | Inscription / connexion |
| POST | `/auth/refresh`, `/auth/2fa` | Tous | Renouvellement et 2FA |
| GET/POST | `/me`, `/me/lease` | Locataire | Profil et bail |
| POST | `/payments` | Locataire | Déclarer un paiement + preuve |
| GET | `/payments/mine` | Locataire | Historique personnel |
| GET | `/payments/receipts/:id/pdf` | Locataire, Bailleur | Télécharger le reçu |
| GET | `/payments/pending` | Bailleur | File à valider |
| POST | `/payments/:id/confirm` | Bailleur | Confirmation + OTP |
| POST | `/payments/:id/reject` | Bailleur | Rejet motivé |
| GET | `/payments/history` | Bailleur | Historique de ses cours |
| GET/POST | `/issues`, `/issues/:id/messages` | Locataire, Bailleur | Signalements et fil de la cour |
| GET | `/admin/audit`, `/admin/users` | Super admin | Audit et gestion des comptes |
| GET | `/verify/:receiptNumber` | Public | Vérification d'un reçu |

---

## 9. Plan de livraison

### Phase 1 — MVP (6 à 8 semaines)
1. Infrastructure Docker Compose + CI + sauvegardes.
2. Auth, rôles, 2FA, scopage des données.
3. Cours / logements / baux (création par le bailleur, consultation par le locataire).
4. Déclaration de paiement + upload de preuve.
5. Validation bailleur avec OTP + génération du reçu PDF + QR.
6. Historiques locataire et bailleur, téléchargement du reçu.
7. Signalements + fil de la cour.
8. Notifications in-app + email, puis push.
9. Tests et recette avec un bailleur et trois locataires pilotes.

### Phase 2
- Intégration Orange Money / Moov Money (PSP ou API directe à valider).
- SMS de rappel d'échéance, relances automatiques.
- Export CSV complet, QR de vérification public.
- Durcissement : ClamAV, CA interne, PRA testé.

### Phase 3
- Analytics (taux de recouvrement, retard moyen).
- Gestion multi-cours avancée, sous-bailleurs.
- Admin web enrichi, support multilingue.

---

## 10. Critères d'acceptation (exemples)
- Un locataire ne peut **jamais** accéder à une ressource appartenant à un autre locataire, même en devinant un UUID.
- Un bailleur ne voit que les paiements de ses propres cours.
- Un paiement confirmé produit exactement un reçu numéroté, téléchargeable par les deux parties.
- Deux confirmations concurrentes sur le même paiement sont impossibles (verrou Redis + contrainte DB).
- Chaque action sensible apparaît dans l'audit log avec acteur, date et IP.

---

## 11. Points à valider avant le développement
1. Adresse IP/domaine du serveur local et accès Internet sortant.
2. Passerelle SMS disponible au Burkina Faso et son coût.
3. Prestataire de paiement mobile money retenu pour la phase 2.
4. Nombre de cours/logements pilotes et profil des utilisateurs (alphabétisation digitale, types de téléphones).
5. Cadre légal : conservation des données et valeur probante du reçu électronique.
