import { Controller, Get } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';
import { Public } from '../common/decorators/public.decorator';

@Controller()
export class HealthController {
  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {}

  @Public()
  @Get('health')
  async health() {
    let database = 'ok';
    try {
      await this.prisma.$queryRaw`SELECT 1`;
    } catch {
      database = 'unreachable';
    }

    return {
      status: database === 'ok' ? 'ok' : 'degraded',
      service: 'ESF-GL API',
      database,
      // Indique seulement si les canaux sont configurés, jamais les secrets.
      notifications: {
        sms: this.hasAll('TWILIO_ACCOUNT_SID', 'TWILIO_AUTH_TOKEN', 'TWILIO_FROM_NUMBER'),
        email: this.hasAll('SMTP_HOST', 'SMTP_USER', 'SMTP_PASS'),
        emailApi: this.hasAll('BREVO_API_KEY'),
        landlordEmail: this.hasAll('LANDLORD_NOTIFICATION_EMAIL'),
      },
      timestamp: new Date().toISOString(),
    };
  }

  private hasAll(...keys: string[]): boolean {
    return keys.every((key) => Boolean(this.config.get<string>(key)?.trim()));
  }
}
