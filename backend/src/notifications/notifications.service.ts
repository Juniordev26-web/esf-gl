import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

/**
 * Point d'entrée unique des notifications.
 * MVP : persistance en base + logs. Les canaux SMS, email et push
 * viendront se brancher ici sans modifier le reste du code.
 */
@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly prisma: PrismaService) {}

  async notify(
    userId: string,
    type: string,
    title: string,
    body: string,
  ): Promise<void> {
    await this.prisma.notification.create({
      data: { userId, type, title, body },
    });
    this.logger.log(`[${type}] utilisateur ${userId} — ${title}`);
  }

  async sendOtp(phone: string, code: string, purpose: string): Promise<void> {
    // À remplacer par la passerelle SMS retenue au Burkina Faso.
    this.logger.warn(
      `[OTP ${purpose}] ${phone} → ${code} (canal SMS non configuré, code loggé)`,
    );
  }
}
