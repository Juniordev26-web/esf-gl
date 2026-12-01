import { PrismaClient, Role } from '@prisma/client';
import { hash } from '@node-rs/argon2';

const prisma = new PrismaClient();

/**
 * Amorçage minimal : uniquement les deux comptes de départ.
 * Aucun locataire, cour, bail, paiement ni signalement de démonstration.
 * Les mots de passe ne sont écrasés qu'à la création du compte.
 */
async function main() {
  const adminPassword = await hash('Admin123!');
  const landlordPassword = await hash('Bailleur123!');

  const admin = await prisma.user.upsert({
    where: { email: 'admin@gmail.com' },
    update: {
      fullName: 'Administrateur ESF-GL',
      phone: '+22670000001',
      role: Role.SUPER_ADMIN,
      isActive: true,
    },
    create: {
      fullName: 'Administrateur ESF-GL',
      phone: '+22670000001',
      email: 'admin@gmail.com',
      passwordHash: adminPassword,
      role: Role.SUPER_ADMIN,
      isActive: true,
    },
  });

  const landlord = await prisma.user.upsert({
    where: { email: 'bailleur@gmail.com' },
    update: {
      fullName: 'Bailleur ESF-GL',
      phone: '+22670000002',
      role: Role.LANDLORD,
      isActive: true,
    },
    create: {
      fullName: 'Bailleur ESF-GL',
      phone: '+22670000002',
      email: 'bailleur@gmail.com',
      passwordHash: landlordPassword,
      role: Role.LANDLORD,
      isActive: true,
    },
  });

  console.log('');
  console.log('=== ESF-GL — comptes initiaux (à changer) ===');
  console.log('Super admin : admin@gmail.com / Admin123!');
  console.log('Bailleur    : bailleur@gmail.com / Bailleur123!');
  console.log('');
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
