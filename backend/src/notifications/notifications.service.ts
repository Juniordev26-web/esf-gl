import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createTransport, Transporter } from 'nodemailer';
import { PrismaService } from '../prisma/prisma.service';

export interface OtpRecipient {
  phone?: string | null;
  email?: string | null;
  fullName?: string | null;
  role?: string | null;
}

const OTP_LABELS: Record<string, string> = {
  PASSWORD_RESET: 'réinitialisation de votre mot de passe',
  PAYMENT_CONFIRMATION: 'confirmation de votre paiement',
};

// Version sans accents pour rester en encodage GSM-7 (1 SMS au lieu de 3).
const SMS_LABELS: Record<string, string> = {
  PASSWORD_RESET: 'reinitialisation du mot de passe',
  PAYMENT_CONFIRMATION: 'confirmation du paiement',
};

const OTP_TTL_MINUTES = 10;

/**
 * Point d'entrée unique des notifications.
 *
 * Les OTP partent en priorité par SMS (Twilio) puis, en cas d'échec ou
 * d'absence de configuration SMS, par e-mail (SMTP). Aucun code n'est
 * journalisé en production.
 */
@Injectable()
export class NotificationsService implements OnModuleInit {
  private readonly logger = new Logger(NotificationsService.name);
  private readonly smtp: Transporter | null;
  private readonly smtpFrom: string;
  private readonly twilio: {
    sid: string;
    token: string;
    from: string;
  } | null;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {
    const host = this.config.get<string>('SMTP_HOST')?.trim();
    const user = this.config.get<string>('SMTP_USER')?.trim();
    const pass = this.config.get<string>('SMTP_PASS')?.trim();
    const port = Number(this.config.get<string>('SMTP_PORT') ?? 587);
    const secure =
      this.config.get<string>('SMTP_SECURE') === 'true' || port === 465;

    this.smtp =
      host && user && pass
        ? createTransport({
            host,
            port,
            secure,
            auth: { user, pass },
            connectionTimeout: 15_000,
            greetingTimeout: 15_000,
            socketTimeout: 20_000,
          })
        : null;
    this.smtpFrom =
      this.config.get<string>('SMTP_FROM')?.trim() || user || 'no-reply@esf-gl.bf';

    const sid = this.config.get<string>('TWILIO_ACCOUNT_SID')?.trim();
    const token = this.config.get<string>('TWILIO_AUTH_TOKEN')?.trim();
    const from = this.config.get<string>('TWILIO_FROM_NUMBER')?.trim();

    this.twilio = sid && token && from ? { sid, token, from } : null;

    this.logger.log(
      `Canaux OTP — SMS : ${this.twilio ? 'configuré' : 'absent'}, ` +
        `e-mail : ${this.smtp ? 'configuré' : 'absent'}, ` +
        `adresse bailleur dédiée : ${
          this.config.get<string>('LANDLORD_NOTIFICATION_EMAIL')?.trim()
            ? 'définie'
            : 'absente'
        }`,
    );
  }

  async onModuleInit(): Promise<void> {
    if (!this.smtp) return;
    try {
      await this.smtp.verify();
      this.logger.log('SMTP : connexion vérifiée, les identifiants sont valides.');
    } catch (error) {
      this.logger.error(
        `SMTP : vérification échouée — ${this.describe(error)}`,
      );
    }
  }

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

  async sendOtp(
    recipient: OtpRecipient,
    code: string,
    purpose: string,
  ): Promise<void> {
    // Le bailleur peut recevoir ses OTP sur une adresse dédiée sans que son
    // identifiant de connexion change.
    const notificationEmail =
      recipient.role === 'LANDLORD'
        ? this.config.get<string>('LANDLORD_NOTIFICATION_EMAIL')?.trim() ||
          recipient.email
        : recipient.email;

    const label = OTP_LABELS[purpose] ?? 'vérification de votre identité';
    const smsLabel = SMS_LABELS[purpose] ?? 'verification';
    const smsMessage =
      `ESF-GL : code ${smsLabel} : ${code}. ` +
      `Valable ${OTP_TTL_MINUTES} min. Ne le partagez avec personne.`;

    const delivered: string[] = [];

    if (this.twilio && recipient.phone) {
      try {
        await this.sendSms(recipient.phone, smsMessage);
        delivered.push('SMS');
      } catch (error) {
        this.logger.error(
          `[OTP ${purpose}] échec de l'envoi SMS : ${this.describe(error)}`,
        );
      }
    }

    if (delivered.length === 0 && this.smtp && notificationEmail) {
      try {
        await this.sendEmail(recipient, notificationEmail, label, code);
        delivered.push('e-mail');
      } catch (error) {
        this.logger.error(
          `[OTP ${purpose}] échec de l'envoi e-mail : ${this.describe(error)}`,
        );
      }
    }

    if (delivered.length > 0) {
      this.logger.log(
        `[OTP ${purpose}] envoyé par ${delivered.join(' + ')} à ` +
          this.maskTarget(recipient.phone, notificationEmail),
      );
      return;
    }

    const configured = Boolean(this.twilio || this.smtp);
    const isProduction = this.config.get<string>('NODE_ENV') === 'production';

    if (!configured) {
      if (isProduction) {
        this.logger.error(
          `[OTP ${purpose}] aucun canal configuré (Twilio/SMTP) : ` +
            'le destinataire ne peut pas recevoir son code.',
        );
      } else {
        // Aide au développement local uniquement, jamais en production.
        this.logger.warn(
          `[OTP ${purpose}] canal non configuré — code ${code} pour ` +
            this.maskRecipient(recipient),
        );
      }
      return;
    }

    this.logger.error(
      `[OTP ${purpose}] tous les canaux ont échoué pour ` +
        this.maskRecipient(recipient),
    );
  }

  private async sendSms(phone: string, message: string): Promise<void> {
    const { sid, token, from } = this.twilio!;
    const response = await fetch(
      `https://api.twilio.com/2010-04-01/Accounts/${encodeURIComponent(sid)}/Messages.json`,
      {
        method: 'POST',
        headers: {
          Authorization:
            'Basic ' + Buffer.from(`${sid}:${token}`).toString('base64'),
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: new URLSearchParams({
          To: this.normalizePhone(phone),
          From: from,
          Body: message,
        }),
        signal: AbortSignal.timeout(15_000),
      },
    );

    if (!response.ok) {
      const detail = await response.text();
      throw new Error(`Twilio ${response.status} ${detail.slice(0, 300)}`);
    }
  }

  private async sendEmail(
    recipient: OtpRecipient,
    to: string,
    label: string,
    code: string,
  ): Promise<void> {
    const name = recipient.fullName?.trim() || 'bonjour';
    const greeting = recipient.fullName ? `Bonjour ${name},` : 'Bonjour,';
    const subject = `ESF-GL — Code de ${label}`;
    const text =
      `${greeting}\n\n` +
      `Votre code de ${label} est : ${code}\n\n` +
      `Il expire dans ${OTP_TTL_MINUTES} minutes. ` +
      'Ne le communiquez à personne.\n\n' +
      "Si vous n'êtes pas à l'origine de cette demande, ignorez ce message.\n\n" +
      "L'équipe ESF-GL";

    const html =
      `<p>${this.escape(greeting)}</p>` +
      `<p>Votre code de ${this.escape(label)} est :</p>` +
      `<p style="font-size:24px;font-weight:bold;letter-spacing:4px">${this.escape(code)}</p>` +
      `<p>Il expire dans ${OTP_TTL_MINUTES} minutes. ` +
      'Ne le communiquez à personne.</p>' +
      "<p>Si vous n'êtes pas à l'origine de cette demande, ignorez ce message.</p>" +
      '<p>— ESF-GL</p>';

    await this.smtp!.sendMail({
      from: this.smtpFrom,
      to,
      subject,
      text,
      html,
    });
  }

  private normalizePhone(phone: string): string {
    const cleaned = phone.replace(/[^\d+]/g, '');
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.startsWith('00')) return `+${cleaned.slice(2)}`;
    if (cleaned.length === 8) return `+226${cleaned}`;
    return `+${cleaned}`;
  }

  private maskRecipient(recipient: OtpRecipient): string {
    return this.maskTarget(recipient.phone, recipient.email);
  }

  private maskTarget(phone?: string | null, email?: string | null): string {
    if (phone) {
      const digits = phone.replace(/[^\d+]/g, '');
      return `${digits.slice(0, 4)}****${digits.slice(-2)}`;
    }
    if (email) {
      const [local, domain] = email.split('@');
      const visible = local.slice(0, 2);
      return domain ? `${visible}***@${domain}` : `${visible}***`;
    }
    return 'destinataire inconnu';
  }

  private escape(value: string): string {
    return value
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  private describe(error: unknown): string {
    if (error instanceof Error) return error.message;
    return String(error);
  }
}
