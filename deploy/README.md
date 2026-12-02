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
