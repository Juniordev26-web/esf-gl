import {
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Role } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { AuthUser } from '../common/types/auth-user';
import { CreatePropertyDto } from './dto/create-property.dto';
import { UpdatePropertyDto } from './dto/update-property.dto';
import { CreateUnitDto } from './dto/create-unit.dto';
import { UpdateUnitDto } from './dto/update-unit.dto';

const tenantSelect = {
  select: { id: true, fullName: true, phone: true },
} as const;

@Injectable()
export class PropertiesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async create(user: AuthUser, dto: CreatePropertyDto) {
    const property = await this.prisma.property.create({
      data: {
        landlordId: user.id,
        name: dto.name.trim(),
        address: dto.address.trim(),
        city: dto.city?.trim() || undefined,
      },
    });

    await this.audit.log({
      actorId: user.id,
      action: 'PROPERTY_CREATED',
      targetType: 'Property',
      targetId: property.id,
      metadata: { name: property.name },
    });

    return property;
  }

  findAll(user: AuthUser) {
    const where =
      user.role === Role.SUPER_ADMIN ? {} : { landlordId: user.id };

    return this.prisma.property.findMany({
      where,
      orderBy: { createdAt: 'desc' },
      include: {
        _count: { select: { units: true } },
        units: {
          include: {
            leases: {
              where: { isActive: true },
              include: { tenant: tenantSelect },
            },
          },
        },
      },
    });
  }

  async findOne(user: AuthUser, id: string) {
    const property = await this.prisma.property.findFirst({
      where: {
        id,
        ...(user.role === Role.SUPER_ADMIN ? {} : { landlordId: user.id }),
      },
      include: {
        units: {
          include: {
            leases: {
              where: { isActive: true },
              include: { tenant: tenantSelect },
            },
          },
          orderBy: { label: 'asc' },
        },
      },
    });

    if (!property) {
      throw new NotFoundException('Cour introuvable.');
    }

    return property;
  }

  async update(user: AuthUser, id: string, dto: UpdatePropertyDto) {
    await this.findOne(user, id);

    const property = await this.prisma.property.update({
      where: { id },
      data: {
        name: dto.name?.trim(),
        address: dto.address?.trim(),
        city: dto.city?.trim(),
      },
    });

    await this.audit.log({
      actorId: user.id,
      action: 'PROPERTY_UPDATED',
      targetType: 'Property',
      targetId: id,
      metadata: dto as Record<string, unknown>,
    });

    return property;
  }

  async remove(user: AuthUser, id: string) {
    await this.findOne(user, id);
    await this.prisma.property.delete({ where: { id } });
    await this.audit.log({
      actorId: user.id,
      action: 'PROPERTY_DELETED',
      targetType: 'Property',
      targetId: id,
    });
    return { success: true };
  }

  async addUnit(user: AuthUser, propertyId: string, dto: CreateUnitDto) {
    await this.findOne(user, propertyId);

    const unit = await this.prisma.unit.create({
      data: {
        propertyId,
        label: dto.label.trim(),
        monthlyRent: dto.monthlyRent,
      },
    });

    await this.audit.log({
      actorId: user.id,
      action: 'UNIT_CREATED',
      targetType: 'Unit',
      targetId: unit.id,
      metadata: { propertyId, label: unit.label },
    });

    return unit;
  }

  async updateUnit(
    user: AuthUser,
    propertyId: string,
    unitId: string,
    dto: UpdateUnitDto,
  ) {
    await this.findOne(user, propertyId);

    const unit = await this.prisma.unit.findFirst({
      where: { id: unitId, propertyId },
    });

    if (!unit) {
      throw new NotFoundException('Logement introuvable dans cette cour.');
    }

    const updated = await this.prisma.unit.update({
      where: { id: unitId },
      data: {
        label: dto.label?.trim(),
        monthlyRent: dto.monthlyRent,
      },
    });

    await this.audit.log({
      actorId: user.id,
      action: 'UNIT_UPDATED',
      targetType: 'Unit',
      targetId: unitId,
      metadata: dto as Record<string, unknown>,
    });

    return updated;
  }
}
