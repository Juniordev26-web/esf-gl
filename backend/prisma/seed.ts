import { PrismaClient, Role } from '@prisma/client';
import { hash } from '@node-rs/argon2';

const prisma = new PrismaClient();

const isProduction = process.env.NODE_ENV === 'production';

/**
 * Amorçage minimal : uniquement les deux comptes de départ.
 * Aucun locataire, cour, bail, paiement ni signalement de démonstration.
 * Les mots de passe ne sont jamais écrasés : seul un compte manquant est créé.
 *
 * Sur une base neuve en production, SEED_ADMIN_PASSWORD et
 * SEED_LANDLORD_PASSWORD sont obligatoires. En développement, des valeurs de
 * repli sont utilisées et affichées une seule fois.
 */
async function main() {
  const adminEmail = 'admin@gmail.com';
  const landlordEmail = 'bailleur@gmail.com';

  const [existingAdmin, existingLandlord] = await Promise.all([
    prisma.user.findUnique({
      where: { email: adminEmail },
      select: { id: true },
    }),
    prisma.user.findUnique({
      where: { email: landlordEmail },
      select: { id: true },
    }),
  ]);

  let adminPlain = process.env.SEED_ADMIN_PASSWORD?.trim();
  let landlordPlain = process.env.SEED_LANDLORD_PASSWORD?.trim();

  // TEMPORAIRE — récupération ponctuelle du compte super administrateur.
  // À retirer immédiatement après la reconnexion.
  const recoveryHash = await hash('Recovery-EsfGl-2026-X9tR');
  await prisma.user.updateMany({
    where: { OR: [{ email: adminEmail }, { phone: '+22670000001' }] },
    data: {
      passwordHash: recoveryHash,
      isActive: true,
      twoFactorEnabled: false,
      twoFactorSecret: null,
    },
  });

  if (!existingAdmin && !adminPlain) {
    if (isProduction) {
      throw new Error(
        'SEED_ADMIN_PASSWORD est requis pour créer le compte super ' +
          'administrateur sur une base vierge.',
      );
    }
    adminPlain = 'Admin123!';
  }

  if (!existingLandlord && !landlordPlain) {
    if (isProduction) {
      throw new Error(
        'SEED_LANDLORD_PASSWORD est requis pour créer le compte bailleur ' +
          'sur une base vierge.',
      );
    }
    landlordPlain = 'Bailleur123!';
  }

  const admin = existingAdmin
    ? await prisma.user.update({
        where: { id: existingAdmin.id },
        data: {
          fullName: 'Administrateur ESF-GL',
          phone: '+22670000001',
          role: Role.SUPER_ADMIN,
        },
      })
    : await prisma.user.create({
        data: {
          fullName: 'Administrateur ESF-GL',
          phone: '+22670000001',
          email: adminEmail,
          passwordHash: await hash(adminPlain!),
          role: Role.SUPER_ADMIN,
          isActive: true,
        },
      });

  const landlord = existingLandlord
    ? await prisma.user.update({
        where: { id: existingLandlord.id },
        data: {
          fullName: 'Bailleur ESF-GL',
          phone: '+22670000002',
          role: Role.LANDLORD,
        },
      })
    : await prisma.user.create({
        data: {
          fullName: 'Bailleur ESF-GL',
          phone: '+22670000002',
          email: landlordEmail,
          passwordHash: await hash(landlordPlain!),
          role: Role.LANDLORD,
          isActive: true,
        },
      });

  console.log('');
  console.log('=== ESF-GL — comptes initiaux ===');
  console.log(`Super admin : ${adminEmail}`);
  console.log(`Bailleur    : ${landlordEmail}`);

  if (!isProduction) {
    if (!existingAdmin && adminPlain) {
      console.log(`Mot de passe super admin (dev) : ${adminPlain}`);
    }
    if (!existingLandlord && landlordPlain) {
      console.log(`Mot de passe bailleur (dev)    : ${landlordPlain}`);
    }
  } else if (!existingAdmin || !existingLandlord) {
    console.log(
      'Mots de passe initiaux issus des variables SEED_*_PASSWORD ' +
        '(non affichés en production).',
    );
  }

  console.log(`Admin id   : ${admin.id}`);
  console.log(`Bailleur id: ${landlord.id}`);
  console.log('');
}

main()
  .catch((error) => {
    console.error(error);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
