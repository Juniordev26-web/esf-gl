# ESF-GL — Gestion des loyers

Application mobile de déclaration et de validation des paiements de loyer, avec génération de reçus, pour le Burkina Faso.

## Vision

Trois profils strictement séparés :

- **Locataire** : déclare son paiement (espèces, Orange Money, Moov Money, carte) avec une preuve, suit son historique, télécharge son reçu et signale les problèmes de sa cour.
- **Bailleur** : gère ses cours et logements (création, modification, loyers), valide les paiements reçus (code OTP), génère les reçus, consulte l'historique de ses biens et répond aux signalements.
- **Super admin** : accès global pour le support technique, avec audit de chaque intervention.

Au MVP, l'argent ne transite pas par l'application : le bailleur confirme la réception et le système émet le reçu. L'intégration mobile money arrive en phase 2.

## Documentation

- [Cahier des charges complet](docs/cahier-des-charges.md) — choix techniques, modèle de données, sécurité, fonctionnalités, planning.
- [Application mobile](mobile/README.md) — lancement, configuration de l'API, comptes initiaux.
- [Déploiement distant](deploy/README.md) — HTTPS, domaine, APK à télécharger par lien.

## Stack

Flutter · NestJS · Prisma · PostgreSQL · Redis · Docker Compose · Nginx · Next.js (admin, phase ultérieure) · serveur on-premise.

| Couche | Technologie |
|---|---|
| Mobile | Flutter 3 / Dart, `http`, `shared_preferences`, `file_picker`, `open_filex` |
| API | NestJS 10, Prisma 5, PostgreSQL 16, Redis 7 |
| Reçus | PDF généré côté serveur (`pdfkit`) + QR de vérification |
| Stockage MVP | Disque local (`UPLOAD_DIR`) — MinIO/S3 prévu en phase 2 |

## Démarrage rapide

### Prérequis

- Docker Desktop (PostgreSQL + Redis)
- **Node.js 20 ou 22 LTS** — Prisma 5 n'est pas encore compatible avec Node 26
- Flutter 3.50+ pour l'application mobile
- **JDK 17 ou 21** pour compiler l'APK Android (Temurin recommandé, à pointer via `flutter config --jdk-dir=...`)
- PowerShell (Windows), bash ou zsh

### 1. Base de données et cache

```bash
docker compose up -d db redis
```

Les conteneurs exposent volontairement des ports non standard pour cohabiter avec
une installation locale :

| Service | Hôte | Conteneur |
|---|---|---|
| PostgreSQL | `localhost:5433` | `5432` |
| Redis | `localhost:6380` | `6379` |

Accès base : utilisateur `loyer`, mot de passe `loyer_dev_password`, base `loyer`.

### 2. API

```bash
cd backend
cp .env.example .env        # puis ajustez les secrets
npm install
npx prisma generate
npx prisma db push
npm run seed                # comptes initiaux uniquement
npm run start:dev
```

L'API écoute sur `http://localhost:3000/api` (santé : `GET /api/health`).

Variables principales de `backend/.env` :

| Variable | Rôle |
|---|---|
| `DATABASE_URL` | `postgresql://loyer:loyer_dev_password@localhost:5433/loyer` |
| `JWT_ACCESS_SECRET` | Secret des jetons d'accès (à changer en production) |
| `UPLOAD_DIR` | Dossier des preuves et reçus PDF |
| `PUBLIC_BASE_URL` | URL publique utilisée dans les QR de vérification |
| `EXPOSE_DEV_OTP` | `true` en développement : renvoie l'OTP dans la réponse |
| `ALLOWED_ORIGINS` | Origines navigateur autorisées, séparées par des virgules (CORS) |
| `SEED_ADMIN_PASSWORD` | Mot de passe initial du super admin (base vierge) |
| `SEED_LANDLORD_PASSWORD` | Mot de passe initial du bailleur (base vierge) |
| `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN` | Identifiants Twilio pour l'envoi des OTP par SMS |
| `TWILIO_FROM_NUMBER` | Numéro ou expéditeur alphanumérique Twilio |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_SECURE` | Serveur SMTP de secours (Gmail : `smtp.gmail.com:587`) |
| `SMTP_USER` / `SMTP_PASS` | Compte SMTP et mot de passe d'application |
| `SMTP_FROM` | Expéditeur affiché, par exemple `ESF-GL <adresse@gmail.com>` |
| `BREVO_API_KEY` | Clé API Brevo : envoi d'e-mail par HTTPS (obligatoire sur Render gratuit) |
| `MAIL_FROM` | Expéditeur vérifié dans Brevo, par exemple `ESF-GL <adresse@gmail.com>` |
| `LANDLORD_NOTIFICATION_EMAIL` | Adresse qui reçoit les OTP du bailleur (son login reste inchangé) |

Les OTP (réinitialisation du mot de passe, confirmation d'un paiement) partent
d'abord par SMS via Twilio, puis par e-mail (API HTTPS Brevo, ou SMTP en
secours). Les services Render gratuits bloquant les ports SMTP, Brevo est le
canal recommandé tant que l'application reste sur le plan gratuit. Voir
[deploy/README.md](deploy/README.md#5-activer-sms-et-e-mail-otp) pour créer les
comptes et renseigner les variables.

### 3. Application mobile

```bash
cd mobile
flutter pub get
flutter run -d chrome
```

Voir [mobile/README.md](mobile/README.md) pour l'émulateur Android
(`10.0.2.2`), un appareil physique (`--dart-define=API_BASE_URL=...`) et les
détails de compilation.

## Comptes initiaux

Les comptes de démonstration ont été supprimés. Le seed ne crée que deux
comptes, et uniquement s'ils n'existent pas encore :

| Profil | Identifiant |
|---|---|
| Super admin | `admin@gmail.com` |
| Bailleur | `bailleur@gmail.com` |

L'adresse email est obligatoire à l'inscription et lors de la création d'un
compte par le super administrateur : elle sert de secours pour recevoir les
codes de réinitialisation et de confirmation.

Les mots de passe sont lus dans `SEED_ADMIN_PASSWORD` et
`SEED_LANDLORD_PASSWORD`. Sur une base vierge en production, ces variables sont
obligatoires et ne sont jamais affichées dans les journaux. En développement,
des valeurs de repli sont utilisées et affichées une seule fois.

À la première connexion, changez le mot de passe depuis **Mon profil →
Changer le mot de passe**. Le super admin peut activer la double
authentification (TOTP) depuis **Mon profil → Sécurité**, et réinitialiser un
mot de passe oublié depuis l'écran de connexion (**Mot de passe oublié ?**).

## Accès distant et installation par lien

Voir [deploy/README.md](deploy/README.md). En résumé :

1. API publique en HTTPS derrière Nginx (`https://VOTRE-DOMAIN/api`).
2. APK release signé, uploadé sur un lien HTTPS.
3. L'utilisateur saisit l'adresse du serveur au premier lancement
   (écran de connexion → **Adresse du serveur**) ; le réglage est mémorisé.

Aucune redirection USB n'est nécessaire pour les utilisateurs finaux.

## Parcours principal

1. Le locataire déclare un paiement pour le mois courant (montant, moyen, référence, justificatif photo/PDF).
2. Le bailleur consulte la déclaration, demande un code OTP puis confirme la réception.
3. L'API génère un reçu PDF numéroté `REC-AAAA-NNNNNN`, avec empreinte SHA-256 et QR code.
4. Le reçu est téléchargeable par le locataire et vérifiable publiquement sur `GET /api/verify/:numero`.

Les signalements de cour sont visibles par les autres locataires de la même cour ;
seuls le bailleur et le super admin peuvent changer leur statut.

## Sécurité

- Mots de passe hachés avec **Argon2id** (`@node-rs/argon2`).
- Jeton d'accès JWT court (15 min) + refresh token opaque stocké haché en base, révocable.
- Codes OTP hachés en base, à usage unique et avec expiration.
- Validation stricte des entrées (`class-validator`, `ValidationPipe` global) et limitation de débit.
- Contrôles d'accès par rôle et par ressource (un locataire ne voit que ses baux/paiements, un bailleur que ses biens).
- Journal d'audit **append-only** avec chaîne de hachage SHA-256.
- Reçus immuables : PDF généré côté serveur, numérotation séquentielle, QR de vérification.

> Le stockage HTTP en clair et `EXPOSE_DEV_OTP` sont réservés au développement.
> En production : HTTPS via Nginx, `EXPOSE_DEV_OTP=false`, secrets aléatoires,
> sauvegardes `pg_dump` + dossier `uploads` sur un disque/NAS.

## API principale

| Méthode | Route | Accès |
|---|---|---|
| `POST` | `/auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout` | public / authentifié |
| `GET` | `/auth/me` | authentifié |
| `GET/POST` | `/properties`, `/properties/:id/units` | bailleur, super admin |
| `GET/POST` | `/leases`, `/leases/active`, `/leases/:id/end` | selon rôle |
| `POST` | `/payments` (multipart + justificatif) | locataire |
| `GET` | `/payments/mine`, `/payments/summary` | locataire / bailleur |
| `POST` | `/payments/:id/confirmation-otp`, `/confirm`, `/reject` | bailleur |
| `GET` | `/payments/:id/receipt.pdf` | locataire du bail, bailleur, admin |
| `GET` | `/verify/:numero` | public |
| `GET/POST` | `/issues`, `/issues/:id/messages`, `/issues/:id/status` | selon rôle |
| `GET` | `/admin/stats`, `/admin/users`, `/admin/audit` | super admin |
| `PATCH/POST` | `/admin/users/:id/status`, `/admin/users/:id/reset-password` | super admin |

## Structure du dépôt

```text
backend/    API NestJS, schéma Prisma, seed, stockage local
mobile/     application Flutter (locataire, bailleur, super admin)
docs/       cahier des charges
docker-compose.yml   PostgreSQL (5433) + Redis (6380)
```
