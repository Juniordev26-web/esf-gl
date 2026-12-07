import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Role } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { NotificationsService } from '../notifications/notifications.service';
import { AuthUser } from '../common/types/auth-user';
import { CreateLeaseDto } from './dto/create-lease.dto';
import { UpdateLeaseRentDto } from './dto/update-lease-rent.dto';

const leaseInclude = {
  unit: {
    include: {
      property: {
        include: {
          landlord: {
            select: { id: true, fullName: true, phone: true },
          },
        },
      },
    },
  },
  tenant: { select: { id: true, fullName: true, phone: true, email: true } },
} as const;

@Injectable()
export class LeasesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly notifications: NotificationsService,
  ) {}

  async create(user: AuthUser, dto: CreateLeaseDto) {
    const unit = await this.prisma.unit.findFirst({
      where: {
        id: dto.unitId,
        ...(user.role === Role.SUPER_ADMIN
          ? {}
          : { property: { landlordId: user.id } }),
      },
      include: { property: true },
    });

    if (!unit) {
      throw new NotFoundException('Logement introuvable dans vos cours.');
    }

    const tenant = await this.prisma.user.findUnique({
      where: { phone: dto.tenantPhone },
    });

    if (!tenant || tenant.role !== Role.TENANT) {
      throw new BadRequestException(
        'Aucun locataire avec ce numéro. Le locataire doit d’abord créer son compte.',
      );
    }

    const activeLease = await this.prisma.lease.findFirst({
      where: { unitId: unit.id, isActive: true },
    });

    if (activeLease) {
      throw new ConflictException('Ce logement a déjà un bail actif.');
    }

    const lease = await this.prisma.lease.create({
      data: {
        unitId: unit.id,
        tenantId: tenant.id,
        monthlyRent: dto.monthlyRent ?? unit.monthlyRent,
        startDate: new Date(dto.startDate),
      },
      include: leaseInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'LEASE_CREATED',
      targetType: 'Lease',
      targetId: lease.id,
      metadata: { unitId: unit.id, tenantId: tenant.id },
    });

    await this.notifications.notify(
      tenant.id,
      'LEASE_CREATED',
      'Un bail vous a été attribué',
      `Logement ${unit.label} — ${unit.property.name}. Loyer mensuel : ${lease.monthlyRent} FCFA.`,
    );

    return lease;
  }

  findAll(user: AuthUser) {
    let where = {};

    if (user.role === Role.TENANT) {
      where = { tenantId: user.id };
    } else if (user.role === Role.LANDLORD) {
      where = { unit: { property: { landlordId: user.id } } };
    }

    return this.prisma.lease.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      include: leaseInclude,
    });
  }

  async findOne(user: AuthUser, id: string) {
    const lease = await this.prisma.lease.findFirst({
      where: {
        id,
        ...(user.role === Role.TENANT
          ? { tenantId: user.id }
          : user.role === Role.LANDLORD
            ? { unit: { property: { landlordId: user.id } } }
            : {}),
      },
      include: leaseInclude,
    });

    if (!lease) {
      throw new NotFoundException('Bail introuvable.');
    }

    return lease;
  }

  async end(user: AuthUser, id: string, endDate?: string) {
    const lease = await this.findOne(user, id);

    if (!lease.isActive) {
      throw new BadRequestException('Ce bail est déjà terminé.');
    }

    const updated = await this.prisma.lease.update({
      where: { id },
      data: {
        isActive: false,
        endDate: endDate ? new Date(endDate) : new Date(),
      },
      include: leaseInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'LEASE_ENDED',
      targetType: 'Lease',
      targetId: id,
    });

    await this.notifications.notify(
      lease.tenantId,
      'LEASE_ENDED',
      'Fin de bail enregistrée',
      `Le bail du logement ${lease.unit.label} est désormais clôturé.`,
    );

    return updated;
  }

  async updateRent(user: AuthUser, id: string, dto: UpdateLeaseRentDto) {
    const lease = await this.findOne(user, id);

    if (!lease.isActive) {
      throw new BadRequestException('Ce bail est déjà terminé.');
    }

    const previousRent = lease.monthlyRent;

    if (previousRent === dto.monthlyRent) {
      return lease;
    }

    const updated = await this.prisma.lease.update({
      where: { id },
      data: { monthlyRent: dto.monthlyRent },
      include: leaseInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'LEASE_RENT_UPDATED',
      targetType: 'Lease',
      targetId: id,
      metadata: { previousRent, monthlyRent: dto.monthlyRent },
    });

    await this.notifications.notify(
      lease.tenantId,
      'LEASE_RENT_UPDATED',
      'Loyer mis à jour',
      `Le loyer du logement ${lease.unit.label} passe à ` +
        `${dto.monthlyRent} FCFA par mois.`,
    );

    return updated;
  }

  /** Bail actif du locataire connecté (utilisé par les paiements et signalements). */
  async activeLeaseForTenant(tenantId: string) {
    const lease = await this.prisma.lease.findFirst({
      where: { tenantId, isActive: true },
      include: leaseInclude,
      orderBy: { startDate: 'desc' },
    });

    if (!lease) {
      throw new BadRequestException(
        'Aucun bail actif. Contactez votre bailleur pour rattacher votre logement.',
      );
    }

    return lease;
  }
}
