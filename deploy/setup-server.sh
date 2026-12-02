#!/usr/bin/env bash
# Installation automatisée ESF-GL sur un VPS Ubuntu 22.04/24.04.
# Usage : copier le projet dans /opt/esf-gl puis : sudo bash deploy/setup-server.sh
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Ce script doit être lancé avec sudo ou en root." >&2
  exit 1
fi

APP_DIR="${APP_DIR:-/opt/esf-gl}"

echo "=== ESF-GL — préparation du serveur ==="
read -rp "Nom de domaine pointant déjà vers ce serveur (ex: esf-gl.exemple.bf) : " DOMAIN
read -rp "Email pour Let's Encrypt : " EMAIL
read -rsp "Mot de passe PostgreSQL (long et aléatoire) : " PGPASS; echo
read -rsp "Secret JWT (long et aléatoire) : " JWT; echo

if [[ -z "$DOMAIN" || -z "$EMAIL" || -z "$PGPASS" || -z "$JWT" ]]; then
  echo "Toutes les valeurs sont obligatoires." >&2
  exit 1
fi

echo
echo "Vérifiez que le DNS A de $DOMAIN pointe vers l'IP de ce serveur,"
echo "et que les ports 80 et 443 sont ouverts."
read -rp "Continuer ? [o/N] " OK
[[ "$OK" == "o" || "$OK" == "O" ]] || exit 0

echo "=== Installation de Docker ==="
apt-get update
apt-get install -y ca-certificates curl git unzip
install -m 0755 -d /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/docker.asc ]]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
fi
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker

if [[ ! -d "$APP_DIR/deploy" ]]; then
  echo "Copiez le projet dans $APP_DIR puis relancez ce script." >&2
  exit 1
fi

cd "$APP_DIR/deploy"
cat > .env <<EOF
DOMAIN=$DOMAIN
EMAIL=$EMAIL
POSTGRES_PASSWORD=$PGPASS
JWT_ACCESS_SECRET=$JWT
EOF
chmod 600 .env

echo "=== Certificat HTTPS initial ==="
docker compose --profile tools run --rm certbot-init

echo "=== Démarrage des services ==="
docker compose up -d --build db redis api nginx

echo "=== Base de données et comptes initiaux ==="
docker compose run --rm api npx prisma db push
docker compose run --rm api npm run seed

echo "=== Renouvellement automatique des certificats ==="
docker compose --profile tools up -d certbot-renew

echo
echo "Terminé."
echo "Santé API : https://$DOMAIN/api/health"
echo "Téléchargement APK : https://$DOMAIN/download/"
echo "Comptes : admin@gmail.com et bailleur@gmail.com (mots de passe SEED_*_PASSWORD, à changer)"
