import { BadRequestException, Injectable } from '@nestjs/common';
import { createHash, randomInt } from 'crypto';
import { PrismaService } from '../../prisma/prisma.service';

const MAX_ATTEMPTS = 5;
const DEFAULT_TTL_MINUTES = 10;

function sha256(value: string): string {
  return createHash('sha256').update(value).digest('hex');
}

@Injectable()
export class OtpService {
  constructor(private readonly prisma: PrismaService) {}

  /** Émet un code à 6 chiffres et invalide les codes précédents du même usage. */
  async issue(
    userId: string,
    purpose: string,
    targetId?: string,
    ttlMinutes = DEFAULT_TTL_MINUTES,
  ): Promise<string> {
    const code = randomInt(100000, 1000000).toString();

    await this.prisma.otpCode.updateMany({
      where: { userId, purpose, targetId: targetId ?? null, consumedAt: null },
      data: { consumedAt: new Date() },
    });

    await this.prisma.otpCode.create({
      data: {
        userId,
        purpose,
        targetId: targetId ?? null,
        codeHash: sha256(code),
        expiresAt: new Date(Date.now() + ttlMinutes * 60_000),
      },
    });

    return code;
  }

  async verify(
    userId: string,
    purpose: string,
    code: string,
    targetId?: string,
  ): Promise<void> {
    const otp = await this.prisma.otpCode.findFirst({
      where: {
        userId,
        purpose,
        targetId: targetId ?? null,
        consumedAt: null,
      },
      orderBy: { createdAt: 'desc' },
    });

    if (!otp) {
      throw new BadRequestException(
        'Aucun code valide. Demandez un nouveau code.',
      );
    }

    if (otp.expiresAt.getTime() < Date.now()) {
      throw new BadRequestException(
        'Ce code a expiré. Demandez un nouveau code.',
      );
    }

    if (otp.attempts >= MAX_ATTEMPTS) {
      throw new BadRequestException(
        'Trop de tentatives. Demandez un nouveau code.',
      );
    }

    if (otp.codeHash !== sha256(code)) {
      await this.prisma.otpCode.update({
        where: { id: otp.id },
        data: { attempts: { increment: 1 } },
      });
      throw new BadRequestException('Code incorrect.');
    }

    await this.prisma.otpCode.update({
      where: { id: otp.id },
      data: { consumedAt: new Date() },
    });
  }
}
