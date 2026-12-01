import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PaymentStatus, Role } from '@prisma/client';
import { hash as argonHash } from '@node-rs/argon2';
import { randomBytes } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { AuthUser } from '../common/types/auth-user';
import { ListUsersDto } from './dto/list-users.dto';
import { CreateManagedUserDto } from './dto/create-managed-user.dto';

const userSelect = {
  id: true,
  fullName: true,
  phone: true,
  email: true,
  role: true,
  isActive: true,
  createdAt: true,
  updatedAt: true,
};

@Injectable()
export class AdminService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async listUsers(query: ListUsersDto) {
    const where: Record<string, unknown> = {};
    if (query.role) where.role = query.role;
    if (query.q) {
      where.OR = [
        { fullName: { contains: query.q, mode: 'insensitive' } },
        { phone: { contains: query.q } },
        { email: { contains: query.q, mode: 'insensitive' } },
      ];
    }

    return this.prisma.user.findMany({
      where,
      select: userSelect,
      orderBy: { createdAt: 'desc' },
    });
  }

  async setUserStatus(
    admin: AuthUser,
    userId: string,
    isActive: boolean,
  ) {
    if (admin.id === userId && !isActive) {
      throw new BadRequestException(
        'Vous ne pouvez pas désactiver votre propre compte.',
      );
    }

    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Utilisateur introuvable.');
    }

    const updated = await this.prisma.user.update({
      where: { id: userId },
      data: { isActive },
      select: userSelect,
    });

    // Révoque immédiatement les sessions en cas de désactivation.
    if (!isActive) {
      await this.prisma.session.updateMany({
        where: { userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });
    }

    await this.audit.log({
      actorId: admin.id,
      action: isActive ? 'ADMIN_USER_ENABLED' : 'ADMIN_USER_DISABLED',
      targetType: 'User',
      targetId: userId,
    });

    return updated;
  }

  async createManagedUser(admin: AuthUser, dto: CreateManagedUserDto) {
    const email = dto.email?.trim().toLowerCase() || null;
    const existing = await this.prisma.user.findFirst({
      where: {
        OR: [{ phone: dto.phone.trim() }, ...(email ? [{ email }] : [])],
      },
    });
    if (existing) {
      throw new ConflictException(
        'Un compte existe déjà avec ce téléphone ou cet email.',
      );
    }

    const passwordHash = await argonHash(dto.password);
    const user = await this.prisma.user.create({
      data: {
        fullName: dto.fullName.trim(),
        phone: dto.phone.trim(),
        email,
        passwordHash,
        role: dto.role,
      },
      select: userSelect,
    });

    const action =
      dto.role === Role.SUPER_ADMIN
        ? 'ADMIN_SUPER_ADMIN_CREATED'
        : dto.role === Role.LANDLORD
          ? 'ADMIN_LANDLORD_CREATED'
          : 'ADMIN_TENANT_CREATED';

    await this.audit.log({
      actorId: admin.id,
      action,
      targetType: 'User',
      targetId: user.id,
      metadata: { role: user.role },
    });

    return user;
  }

  async resetPassword(admin: AuthUser, userId: string) {
    const user = await this.prisma.user.findUnique({ where: { id: userId } });
    if (!user) {
      throw new NotFoundException('Utilisateur introuvable.');
    }

    const tempPassword = `ESF-${randomBytes(4).toString('hex')}`;
    const passwordHash = await argonHash(tempPassword);

    await this.prisma.$transaction([
      this.prisma.user.update({
        where: { id: userId },
        data: { passwordHash },
      }),
      this.prisma.session.updateMany({
        where: { userId, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ]);

    await this.audit.log({
      actorId: admin.id,
      action: 'ADMIN_PASSWORD_RESET',
      targetType: 'User',
      targetId: userId,
    });

    return {
      userId,
      fullName: user.fullName,
      phone: user.phone,
      tempPassword,
      message:
        'Communiquez ce mot de passe temporaire à l’utilisateur par un canal sûr.',
    };
  }

  async listAudit(limit = 100, actorId?: string, action?: string) {
    return this.prisma.auditLog.findMany({
      where: {
        ...(actorId ? { actorId } : {}),
        ...(action ? { action } : {}),
      },
      orderBy: { createdAt: 'desc' },
      take: Math.min(Math.max(limit, 1), 500),
      include: {
        actor: { select: { id: true, fullName: true, role: true } },
      },
    });
  }

  async stats() {
    const [
      users,
      tenants,
      landlords,
      properties,
      leases,
      pendingPayments,
      confirmedPayments,
      openIssues,
      collected,
    ] = await Promise.all([
      this.prisma.user.count(),
      this.prisma.user.count({ where: { role: Role.TENANT } }),
      this.prisma.user.count({ where: { role: Role.LANDLORD } }),
      this.prisma.property.count(),
      this.prisma.lease.count({ where: { isActive: true } }),
      this.prisma.payment.count({
        where: { status: PaymentStatus.PENDING_VALIDATION },
      }),
      this.prisma.payment.count({
        where: {
          status: {
            in: [PaymentStatus.CONFIRMED, PaymentStatus.RECEIPT_GENERATED],
          },
        },
      }),
      this.prisma.issue.count({
        where: { status: { in: ['OPEN', 'IN_PROGRESS'] } },
      }),
      this.prisma.payment.aggregate({
        where: {
          status: {
            in: [PaymentStatus.CONFIRMED, PaymentStatus.RECEIPT_GENERATED],
          },
        },
        _sum: { amount: true },
      }),
    ]);

    return {
      users,
      tenants,
      landlords,
      properties,
      activeLeases: leases,
      pendingPayments,
      confirmedPayments,
      openIssues,
      collectedAmount: collected._sum.amount ?? 0,
      currency: 'XOF',
    };
  }
}
