# ESF-GL — application mobile

Application Flutter pour les trois profils d’ESF-GL :

- **Locataire** : logement et bail, déclaration de paiement avec justificatif, historique, téléchargement des reçus PDF, signalements de la cour.
- **Bailleur** : paiements à valider (confirmation par code OTP), reçus, gestion des cours/logements/baux, suivi des signalements.
- **Super administrateur** : supervision, gestion des comptes (désactivation, réinitialisation du mot de passe), signalements et journal d’audit.

## Prérequis

- Flutter 3.50 ou plus récent (`flutter --version`)
- Pour compiler l’APK Android : un **JDK 17 ou 21** (Temurin recommandé). Le JRE
  IBM 1.7 livré avec certains logiciels (SPSS) ne fonctionne pas avec Gradle.
  Configurez-le avec `flutter config --jdk-dir="C:\chemin\vers\jdk-21"`.
- L’API ESF-GL démarrée sur `http://localhost:3000/api` (voir le README à la racine)

## Lancer l’application

```bash
cd mobile
flutter pub get
flutter run -d chrome   # ou: flutter run -d <device>
```

L’URL de l’API dépend de la plateforme :

| Cible | URL par défaut |
|---|---|
| Web / Windows / macOS | `http://localhost:3000/api` |
| Émulateur Android | `http://10.0.2.2:3000/api` |
| Appareil physique | l’IP du serveur sur le réseau local |

L’adresse peut être changée directement dans l’application :
**Connexion → Adresse du serveur**. Le choix est enregistré sur l’appareil et
remplace la valeur compilée. Changer de serveur déconnecte l’utilisateur.

Pour un appareil physique, le téléphone et le serveur doivent être sur le même
réseau Wi-Fi et l’API doit écouter sur toutes les interfaces. Surchargez l’URL :

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000/api
```

> Le MVP utilise HTTP en clair sur le réseau local. Android
> (`usesCleartextTraffic`) et iOS (`NSAllowsArbitraryLoads`) l’autorisent
> uniquement pour le développement : passez à HTTPS avant toute mise en
> production.

## Tester sur un téléphone Android (USB)

Le plus simple pour un test sur appareil physique, sans configurer le pare-feu :

1. Activez le **débogage USB** sur le téléphone et branchez-le au PC.
2. Vérifiez qu’il est détecté :

   ```bash
   adb devices
   ```

3. Redirigez le port de l’API vers le téléphone :

   ```bash
   adb reverse tcp:3000 tcp:3000
   ```

4. Lancez l’application en pointant vers `localhost` :

   ```bash
   flutter run -d <id_du_telephone> \
     --dart-define=API_BASE_URL=http://localhost:3000/api
   ```

   Ou installez directement un APK construit avec la même option :

   ```bash
   flutter build apk --release \
     --dart-define=API_BASE_URL=http://localhost:3000/api
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

`adb reverse` doit être rejoué après chaque rebranchement. Sans USB, utilisez
l’IP du PC sur le réseau local (ex. `http://192.168.100.31:3000/api`) et
autorisez le port 3000 dans le pare-feu Windows.

## Comptes initiaux

Aucun identifiant n'est prérempli dans l'application. Les comptes créés par
`npm run seed` sont `admin@gmail.com` et `bailleur@gmail.com` ; leurs mots de
passe sont définis par `SEED_ADMIN_PASSWORD` et `SEED_LANDLORD_PASSWORD` côté
API et doivent être changés à la première connexion (**Mon profil → Changer le
mot de passe**).

Le super admin peut créer d'autres comptes depuis **Comptes → Ajouter un
utilisateur** et activer la double authentification TOTP depuis **Mon profil →
Sécurité**. Un mot de passe oublié se réinitialise depuis l'écran de connexion
(**Mot de passe oublié ?**).

En développement, `EXPOSE_DEV_OTP=true` côté API renvoie le code OTP dans la
réponse : la boîte de dialogue de validation le préremplit automatiquement.

## Distribution par lien

```bash
flutter build apk --release \
  --dart-define=API_BASE_URL=https://esf-gl.exemple.bf/api
```

Uploadez `build/app/outputs/flutter-apk/app-release.apk` et envoyez le lien.
Voir `deploy/README.md` à la racine pour le serveur HTTPS et la page de
téléchargement.

## Vérifications

```bash
flutter analyze
flutter test
flutter build web --release
flutter build apk --release   # nécessite le SDK Android
```

## Organisation du code

```text
lib/
  core/       client HTTP (tokens, refresh, multipart, PDF), modèles, formatage
  screens/
    admin/    supervision, comptes, audit
    landlord/ paiements (OTP, rejet), cours et logements
    tenant/   accueil, paiements et déclaration
    shared/   signalements, profil
  ui/         thème et composants communs
  app_scope.dart  injection de l’API et de la session
  main.dart       point d’entrée et navigation par rôle
```
