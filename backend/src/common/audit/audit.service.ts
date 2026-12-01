import { Injectable } from '@nestjs/common';
import { createHash } from 'crypto';
import { PrismaService } from '../../prisma/prisma.service';

export interface AuditEntry {
  actorId?: string | null;
  action: string;
  targetType?: string;
  targetId?: string;
  metadata?: Record<string, unknown>;
  ip?: string;
}

@Injectable()
export class AuditService {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Journal append-only : chaque entrée contient le hash de la précédente.
   * Toute modification du passé casse la chaîne et devient détectable.
   */
  async log(entry: AuditEntry): Promise<void> {
    const previous = await this.prisma.auditLog.findFirst({
      orderBy: { createdAt: 'desc' },
      select: { hash: true },
    });

    const prevHash = previous?.hash ?? null;
    const payload = {
      ...entry,
      prevHash,
      createdAt: new Date().toISOString(),
    };
    const hash = createHash('sha256')
      .update(JSON.stringify(payload))
      .digest('hex');

    await this.prisma.auditLog.create({
      data: {
        actorId: entry.actorId ?? null,
        action: entry.action,
        targetType: entry.targetType ?? null,
        targetId: entry.targetId ?? null,
        metadata: entry.metadata as never,
        ip: entry.ip ?? null,
        prevHash,
        hash,
      },
    });
  }
}
