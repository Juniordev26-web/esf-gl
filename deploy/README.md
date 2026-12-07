# Déploiement distant ESF-GL

Objectif : une seule API publique en HTTPS, accessible par tous les téléphones,
et un APK à télécharger par lien.

## Option A — sans domaine (le plus rapide)

Vous n'avez pas besoin d'acheter de domaine : **Render** fournit une URL HTTPS
publique automatique.

1. Mettre le projet sur GitHub/GitLab (le fichier `render.yaml` est à la racine).
2. Sur https://dashboard.render.com : **New + → Blueprint** → choisir le dépôt.
3. Render crée :
   - API : `https://esf-gl-api.onrender.com/api`
   - Base PostgreSQL : `esf-gl-db`
   - Page de téléchargement : `https://esf-gl-download.onrender.com/`
4. L'APK fourni (`esf-gl.apk`) est déjà compilé avec l'URL de l'API Render.
   Envoyez simplement `https://esf-gl-download.onrender.com/`.

Le fichier `render.yaml` utilise actuellement des plans gratuits (veille de
l'API après inactivité, expiration de la base gratuite, preuves non
persistantes). Repassez aux plans payants pour la production.

> Sécurité : le blueprint déclare `ALLOWED_ORIGINS`, `SEED_ADMIN_PASSWORD` et
> `SEED_LANDLORD_PASSWORD`. Sur un service déjà créé, lancez **Manual Sync**
> (ou **Blueprint → Sync**) pour appliquer ces variables. Les valeurs générées
> sont visibles dans **Environment** et ne servent qu'à créer les comptes
> manquants : un mot de passe existant n'est jamais écrasé.

> Si le nom `esf-gl-api` est déjà pris, Render ajoute un suffixe. Dans ce cas,
> mettez à jour l'URL dans l'application (**Connexion → Adresse du serveur**)
> ou dites-moi la nouvelle URL et je rebuild l'APK.

## Option B — avec VPS et domaine

### Ce qu'il faut

- Un serveur (VPS ou machine on-premise) avec Docker + Docker Compose.
- Un nom de domaine pointant vers ce serveur, par exemple `esf-gl.exemple.bf`.
- Les ports 80 et 443 ouverts.
- Une adresse email pour Let's Encrypt.

> Android : le lien d'installation fonctionne avec un APK signé (release).
> L'utilisateur doit autoriser l'installation d'applications inconnues.
> iOS : il faut passer par TestFlight / l'App Store ; un APK ne s'installe pas sur iPhone.

## 2. Configuration du serveur

Copiez d'abord le projet dans `/opt/esf-gl` sur le serveur. Ensuite, deux options :

**Option automatique** (Ubuntu 22.04/24.04) :

```bash
sudo bash /opt/esf-gl/deploy/setup-server.sh
```

Le script installe Docker, demande le domaine/email/secrets, génère le
certificat, démarre les services, initialise la base et active le renouvellement.

**Option manuelle** :

```bash
cd /opt/esf-gl/deploy
cp .env.example .env
# Modifier DOMAIN, EMAIL, POSTGRES_PASSWORD et JWT_ACCESS_SECRET
```

Puis générer le certificat HTTPS initial (une seule fois, port 80 libre) :

```bash
docker compose --profile tools run --rm certbot-init
```

Démarrer la base, l'API et Nginx :

```bash
docker compose up -d --build db redis api nginx
```

Initialiser la base et les comptes de départ :

```bash
docker compose run --rm api npx prisma db push
docker compose run --rm api npm run seed
```

Vérification :

```bash
curl https://$DOMAIN/api/health
# {"status":"ok",...}
```

Renouvellement automatique des certificats :

```bash
docker compose --profile tools up -d certbot-renew
```

## 3. Comptes initiaux

Le seed crée uniquement `admin@gmail.com` et `bailleur@gmail.com`, et seulement
s'ils n'existent pas. Les mots de passe proviennent de
`SEED_ADMIN_PASSWORD` / `SEED_LANDLORD_PASSWORD` (obligatoires sur une base
vierge en production) et ne sont jamais journalisés.

Changez ces mots de passe après la première connexion depuis **Mon profil →
Changer le mot de passe**. Le super admin peut ensuite créer d'autres comptes
(bailleur, locataire ou admin) depuis **Comptes → Ajouter un utilisateur**, et
activer la double authentification TOTP depuis **Mon profil → Sécurité**.

## 4. APK à distribuer

L'application demande l'adresse du serveur au premier lancement : écran de
connexion → **Adresse du serveur** → `https://VOTRE-DOMAIN/api`. Le choix est
enregistré sur le téléphone.

Vous pouvez aussi la fixer à la compilation :

```bash
cd mobile
flutter build apk --release \
  --dart-define=API_BASE_URL=https://esf-gl.exemple.bf/api
```

Le fichier se trouve ici :

```text
mobile/build/app/outputs/flutter-apk/app-release.apk
```

L'APK est déjà présent dans ce dossier sous le nom `esf-gl.apk`. Nginx le sert
directement avec la page fournie. Envoyez ce lien à la personne :

```text
https://VOTRE-DOMAIN/download/
```

Elle télécharge l'APK, l'ouvre et autorise l'installation depuis cette source.
Le bouton pointe vers `https://VOTRE-DOMAIN/download/esf-gl.apk`.

## 5. Activer SMS et e-mail (OTP)

Sans configuration, les codes OTP (mot de passe oublié, confirmation d'un
paiement) sont uniquement écrits dans les journaux du serveur. L'API essaie
d'abord le SMS Twilio, puis l'e-mail via l'API HTTPS Brevo ou, à défaut, via
SMTP.

> **Important — Render gratuit** : depuis septembre 2025, les services Render
> gratuits bloquent les connexions sortantes vers les ports SMTP `25`, `465`
> et `587` (erreur `Connection timeout`). Sur le plan gratuit, utilisez donc
> l'**API HTTPS Brevo** ci-dessous. Le SMTP fonctionnera de nouveau après le
> passage à un plan payant.

### Twilio (SMS)

1. Créer un compte sur <https://www.twilio.com/try-twilio> et valider l'adresse
   e-mail ainsi qu'un numéro de téléphone.
2. Dans **Console → Account Info**, copier **Account SID** et **Auth Token**.
3. Acheter un numéro compatible SMS (**Phone Numbers → Buy a number**) ou
   demander un **Sender ID** alphanumérique (`ESF-GL`). Pour le Burkina Faso,
   Twilio peut exiger un Sender ID enregistré ; un numéro Twilio fonctionne
   aussi.
4. En période d'essai, ajouter chaque destinataire dans **Phone Numbers →
   Verified Caller IDs**. Le compte doit être passé en payant pour envoyer vers
   n'importe quel numéro burkinabè ; le crédit d'essai est limité.

Variables à renseigner :

```dotenv
TWILIO_ACCOUNT_SID=ACxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
TWILIO_AUTH_TOKEN=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
TWILIO_FROM_NUMBER=+1xxxxxxxxxx
```

### Brevo (API HTTPS — recommandé sur Render gratuit)

1. Créer un compte sur <https://www.brevo.com> (gratuit, 300 e-mails/jour).
2. **Senders, Domains & Dedicated IPs → Senders** : ajouter et vérifier
   l'adresse expéditrice (un code arrive par e-mail).
3. **SMTP & API → API Keys** : créer une clé, la copier (commence par
   `xkeysib-`).
4. Renseigner :

```dotenv
BREVO_API_KEY=xkeysib-xxxxxxxxxxxxxxxx
MAIL_FROM="ESF-GL <adresse-expediteur-verifiee@gmail.com>"
```

L'application utilise Brevo en priorité (port 443, jamais bloqué), puis SMTP
si Brevo n'est pas configuré ou échoue.

### Gmail SMTP (plan payant ou serveur VPS)

1. Activer la **validation en deux étapes** sur le compte Google.
2. Ouvrir <https://myaccount.google.com/apppasswords> et créer un **mot de passe
   d'application** (16 caractères). Ne pas utiliser le mot de passe habituel.
3. Renseigner :

```dotenv
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_SECURE=false
SMTP_USER=adresse-expediteur@gmail.com
SMTP_PASS=motdepasseapplication
SMTP_FROM="ESF-GL <adresse-expediteur@gmail.com>"
```

Pour que le bailleur reçoive ses OTP sur une adresse précise sans changer son
identifiant de connexion, ajouter :

```dotenv
LANDLORD_NOTIFICATION_EMAIL=adresse-reception@gmail.com
```

Gmail limite l'envoi à environ 500 destinataires par jour, ce qui suffit pour
les OTP. Outlook (`smtp-mail.outlook.com:587`) fonctionne aussi mais Microsoft
désactive souvent l'authentification SMTP basique : Gmail est plus simple.

### Renseigner les variables sur Render

1. Tableau de bord Render → service **esf-gl-api** → **Environment**.
2. Ajouter les variables ci-dessus (une par ligne), puis **Save Changes**.
   Render redéploie automatiquement.
3. Vérifier que les canaux sont bien pris en compte en ouvrant
   `https://esf-gl-api.onrender.com/api/health` : le bloc `notifications` doit
   indiquer `"sms": true`, `"emailApi": true` (Brevo) et/ou `"email": true`
   (SMTP), ainsi que `"landlordEmail": true` si l'adresse dédiée du bailleur
   est définie. Ces valeurs sont de simples booléens, aucun secret n'est
   exposé. Les journaux du service affichent aussi `Brevo : clé API vérifiée`
   ou l'erreur exacte au démarrage.
4. Vérifier ensuite depuis l'application : **Mot de passe oublié ?** doit
   déclencher un SMS ou un e-mail. Le code n'apparaît jamais dans la réponse
   HTTP quand `EXPOSE_DEV_OTP=false`.

> Ne mettez jamais ces valeurs dans Git : `backend/.env` et `deploy/.env` sont
> ignorés. En cas de fuite, révoquer l'**Auth Token** Twilio et le mot de passe
> d'application Gmail, puis les régénérer.
