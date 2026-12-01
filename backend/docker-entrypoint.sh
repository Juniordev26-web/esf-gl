#!/bin/sh
set -e

# Initialisation idempotente : Prisma db push + seed des deux comptes de départ.
# Le seed ne remplace jamais un mot de passe déjà défini.
if [ "${SKIP_DB_INIT:-false}" != "true" ]; then
  echo "ESF-GL : application du schéma Prisma..."
  npx prisma db push
fi

if [ "${RUN_SEED:-true}" = "true" ]; then
  echo "ESF-GL : vérification des comptes initiaux..."
  npm run seed
fi

echo "ESF-GL : démarrage de l'API..."
exec node dist/main.js
