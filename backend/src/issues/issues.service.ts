import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  IssuePriority,
  IssueStatus,
  Role,
} from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { NotificationsService } from '../notifications/notifications.service';
import { StorageService } from '../storage/storage.service';
import { AuthUser } from '../common/types/auth-user';
import { CreateIssueDto } from './dto/create-issue.dto';
import { CreateMessageDto } from './dto/create-message.dto';
import { UpdateIssueStatusDto } from './dto/update-issue-status.dto';

const MAX_PHOTO_SIZE = 5 * 1024 * 1024;

const issueListInclude = {
  author: { select: { id: true, fullName: true } },
  property: { select: { id: true, name: true, city: true } },
  _count: { select: { messages: true } },
  messages: {
    orderBy: { createdAt: 'desc' as const },
    take: 1,
    include: { author: { select: { fullName: true } } },
  },
};

@Injectable()
export class IssuesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly notifications: NotificationsService,
    private readonly storage: StorageService,
  ) {}

  async create(
    user: AuthUser,
    dto: CreateIssueDto,
    photo?: Express.Multer.File,
  ) {
    const lease = await this.prisma.lease.findFirst({
      where: { tenantId: user.id, isActive: true },
      include: { unit: { include: { property: true } } },
    });

    if (!lease) {
      throw new BadRequestException(
        'Aucun bail actif. Contactez votre bailleur pour rattacher votre logement.',
      );
    }

    let photoKey: string | null = null;

    if (photo) {
      if (!this.storage.isAllowedMime(photo.mimetype)) {
        throw new BadRequestException(
          'Photo invalide. Formats acceptés : JPG, PNG, WEBP.',
        );
      }
      if (photo.size > MAX_PHOTO_SIZE) {
        throw new BadRequestException('La photo ne doit pas dépasser 5 Mo.');
      }
      const saved = await this.storage.save(
        photo.buffer,
        photo.mimetype,
        photo.originalname,
        'issues',
      );
      photoKey = saved.key;
    }

    const issue = await this.prisma.issue.create({
      data: {
        propertyId: lease.unit.propertyId,
        leaseId: lease.id,
        authorId: user.id,
        title: dto.title.trim(),
        description: dto.description.trim(),
        category: dto.category.trim(),
        priority: dto.priority ?? IssuePriority.MEDIUM,
        photoKey,
      },
      include: issueListInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'ISSUE_CREATED',
      targetType: 'Issue',
      targetId: issue.id,
      metadata: { propertyId: lease.unit.propertyId, category: issue.category },
    });

    await this.notifications.notify(
      lease.unit.property.landlordId,
      'ISSUE_CREATED',
      'Nouveau signalement',
      `${user.fullName} (logement ${lease.unit.label}) : ${issue.title}`,
    );

    return issue;
  }

  async list(user: AuthUser, propertyId?: string) {
    const where: Record<string, unknown> = {};

    if (user.role === Role.TENANT) {
      const lease = await this.prisma.lease.findFirst({
        where: { tenantId: user.id, isActive: true },
        include: { unit: { select: { propertyId: true } } },
      });
      if (!lease) {
        throw new BadRequestException(
          'Aucun bail actif. Contactez votre bailleur pour rattacher votre logement.',
        );
      }
      where.propertyId = lease.unit.propertyId;
    } else if (user.role === Role.LANDLORD) {
      where.property = { landlordId: user.id };
      if (propertyId) where.propertyId = propertyId;
    } else if (propertyId) {
      where.propertyId = propertyId;
    }

    return this.prisma.issue.findMany({
      where,
      include: issueListInclude,
      orderBy: [{ status: 'asc' }, { createdAt: 'desc' }],
    });
  }

  async findOne(user: AuthUser, id: string) {
    await this.assertAccess(user, id);

    const issue = await this.prisma.issue.findUnique({
      where: { id },
      include: {
        author: { select: { id: true, fullName: true } },
        property: { select: { id: true, name: true, city: true, address: true } },
        messages: {
          orderBy: { createdAt: 'asc' },
          include: { author: { select: { id: true, fullName: true, role: true } } },
        },
      },
    });

    if (!issue) {
      throw new NotFoundException('Signalement introuvable.');
    }

    return issue;
  }

  async addMessage(user: AuthUser, id: string, dto: CreateMessageDto) {
    const issue = await this.assertAccess(user, id);

    const message = await this.prisma.issueMessage.create({
      data: { issueId: id, authorId: user.id, body: dto.body.trim() },
      include: { author: { select: { id: true, fullName: true, role: true } } },
    });

    // Règle métier : la réponse du bailleur/admin fait passer un signalement
    // ouvert en cours de traitement.
    if (
      user.role !== Role.TENANT &&
      issue.status === IssueStatus.OPEN
    ) {
      await this.prisma.issue.update({
        where: { id },
        data: { status: IssueStatus.IN_PROGRESS },
      });
      await this.audit.log({
        actorId: user.id,
        action: 'ISSUE_STATUS_UPDATED',
        targetType: 'Issue',
        targetId: id,
        metadata: { status: IssueStatus.IN_PROGRESS, reason: 'LANDLORD_REPLY' },
      });
    }

    const landlordId = issue.property.landlordId;

    if (user.role === Role.TENANT) {
      await this.notifications.notify(
        landlordId,
        'ISSUE_MESSAGE',
        'Nouveau message sur un signalement',
        `${user.fullName} : ${dto.body.trim().slice(0, 120)}`,
      );
    } else {
      await this.notifications.notify(
        issue.authorId,
        'ISSUE_MESSAGE',
        'Réponse à votre signalement',
        `${user.fullName} : ${dto.body.trim().slice(0, 120)}`,
      );
    }

    return message;
  }

  async updateStatus(user: AuthUser, id: string, dto: UpdateIssueStatusDto) {
    const issue = await this.assertAccess(user, id);

    if (user.role === Role.TENANT) {
      const allowed: IssueStatus[] = [IssueStatus.RESOLVED, IssueStatus.OPEN];
      if (!allowed.includes(dto.status)) {
        throw new ForbiddenException(
          'Vous pouvez uniquement confirmer la résolution ou rouvrir le signalement.',
        );
      }
    }

    const updated = await this.prisma.issue.update({
      where: { id },
      data: { status: dto.status },
      include: issueListInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'ISSUE_STATUS_UPDATED',
      targetType: 'Issue',
      targetId: id,
      metadata: { status: dto.status },
    });

    const targetUserId =
      user.role === Role.TENANT ? issue.property.landlordId : issue.authorId;
    await this.notifications.notify(
      targetUserId,
      'ISSUE_STATUS',
      'Statut d’un signalement mis à jour',
      `« ${issue.title} » : ${dto.status}`,
    );

    return updated;
  }

  private async assertAccess(user: AuthUser, id: string) {
    const issue = await this.prisma.issue.findUnique({
      where: { id },
      include: { property: { select: { landlordId: true } } },
    });

    if (!issue) {
      throw new NotFoundException('Signalement introuvable.');
    }

    if (user.role === Role.SUPER_ADMIN) {
      return issue;
    }

    if (user.role === Role.LANDLORD) {
      if (issue.property.landlordId !== user.id) {
        throw new ForbiddenException('Ce signalement ne concerne pas vos cours.');
      }
      return issue;
    }

    const lease = await this.prisma.lease.findFirst({
      where: { tenantId: user.id, isActive: true },
      include: { unit: { select: { propertyId: true } } },
    });

    if (!lease || lease.unit.propertyId !== issue.propertyId) {
      throw new ForbiddenException(
        'Ce signalement ne concerne pas votre cour.',
      );
    }

    return issue;
  }
}
