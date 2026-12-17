import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PaymentMethod, PaymentStatus, Role } from '@prisma/client';
import { createHash } from 'crypto';
import PDFDocument from 'pdfkit';
import { toDataURL } from 'qrcode';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { NotificationsService } from '../notifications/notifications.service';
import { OtpService } from '../common/otp/otp.service';
import { StorageService } from '../storage/storage.service';
import { AuthUser } from '../common/types/auth-user';
import { DeclarePaymentDto } from './dto/declare-payment.dto';
import { ListPaymentsDto } from './dto/list-payments.dto';

const MAX_PROOF_SIZE = 5 * 1024 * 1024;
const OTP_PURPOSE = 'PAYMENT_CONFIRMATION';

const paymentInclude = {
  proofs: true,
  receipt: true,
  reviewedBy: { select: { id: true, fullName: true } },
  lease: {
    include: {
      tenant: { select: { id: true, fullName: true, phone: true } },
      unit: {
        include: {
          property: {
            include: {
              landlord: { select: { id: true, fullName: true, phone: true } },
            },
          },
        },
      },
    },
  },
};

const MONTHS = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

const METHOD_LABELS: Record<PaymentMethod, string> = {
  CASH: 'Espèces',
  ORANGE_MONEY: 'Orange Money',
  MOOV_MONEY: 'Moov Money',
  CARD: 'Carte bancaire',
};

function formatAmount(value: number): string {
  return value.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
}

function formatDate(value: Date): string {
  return new Intl.DateTimeFormat('fr-FR', { dateStyle: 'long' }).format(value);
}

function maskName(fullName: string): string {
  const parts = fullName.trim().split(/\s+/);
  if (parts.length === 1) return parts[0];
  return `${parts[0]} ${parts[parts.length - 1][0].toUpperCase()}.`;
}

@Injectable()
export class PaymentsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly notifications: NotificationsService,
    private readonly otp: OtpService,
    private readonly storage: StorageService,
    private readonly config: ConfigService,
  ) {}

  async declare(
    user: AuthUser,
    dto: DeclarePaymentDto,
    file?: Express.Multer.File,
  ) {
    const lease = await this.prisma.lease.findFirst({
      where: { id: dto.leaseId, tenantId: user.id, isActive: true },
      include: { unit: { include: { property: true } } },
    });

    if (!lease) {
      throw new NotFoundException(
        'Bail actif introuvable. Vérifiez que votre logement est bien rattaché.',
      );
    }

    const existing = await this.prisma.payment.findFirst({
      where: {
        leaseId: lease.id,
        periodYear: dto.periodYear,
        periodMonth: dto.periodMonth,
        status: {
          in: [
            PaymentStatus.SUBMITTED,
            PaymentStatus.PENDING_VALIDATION,
            PaymentStatus.CONFIRMED,
            PaymentStatus.RECEIPT_GENERATED,
            PaymentStatus.DISPUTED,
          ],
        },
      },
    });

    if (existing) {
      throw new ConflictException(
        'Un paiement est déjà en cours ou validé pour ce mois.',
      );
    }

    let proof:
      | {
          storageKey: string;
          mimeType: string;
          size: number;
          sha256: string;
        }
      | undefined;

    if (file) {
      if (!this.storage.isAllowedMime(file.mimetype)) {
        throw new BadRequestException(
          'Justificatif invalide. Formats acceptés : JPG, PNG, WEBP ou PDF.',
        );
      }
      if (file.size > MAX_PROOF_SIZE) {
        throw new BadRequestException('Le justificatif ne doit pas dépasser 5 Mo.');
      }
      const saved = await this.storage.save(
        file.buffer,
        file.mimetype,
        file.originalname,
        'proofs',
      );
      proof = {
        storageKey: saved.key,
        mimeType: saved.mimeType,
        size: saved.size,
        sha256: saved.sha256,
      };
    }

    const payment = await this.prisma.payment.create({
      data: {
        leaseId: lease.id,
        periodMonth: dto.periodMonth,
        periodYear: dto.periodYear,
        amount: dto.amount,
        method: dto.method,
        status: PaymentStatus.PENDING_VALIDATION,
        transactionRef: dto.transactionRef?.trim() || null,
        note: dto.note?.trim() || null,
        proofs: proof ? { create: proof } : undefined,
      },
      include: paymentInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'PAYMENT_DECLARED',
      targetType: 'Payment',
      targetId: payment.id,
      metadata: {
        amount: payment.amount,
        method: payment.method,
        month: payment.periodMonth,
        year: payment.periodYear,
      },
    });

    await this.notifications.notify(
      lease.unit.property.landlordId,
      'PAYMENT_SUBMITTED',
      'Nouveau paiement à valider',
      `${user.fullName} a déclaré ${formatAmount(payment.amount)} FCFA pour ${MONTHS[payment.periodMonth - 1]} ${payment.periodYear} (logement ${lease.unit.label}).`,
    );

    return payment;
  }

  async list(user: AuthUser, filters: ListPaymentsDto) {
    const where: Record<string, unknown> = {};

    if (user.role === Role.TENANT) {
      where.lease = { tenantId: user.id };
    } else if (user.role === Role.LANDLORD) {
      where.lease = { unit: { property: { landlordId: user.id } } };
    }

    if (filters.status) where.status = filters.status;
    if (filters.leaseId) where.leaseId = filters.leaseId;
    if (filters.year) where.periodYear = filters.year;
    if (filters.month) where.periodMonth = filters.month;

    return this.prisma.payment.findMany({
      where,
      include: paymentInclude,
      orderBy: [
        { periodYear: 'desc' },
        { periodMonth: 'desc' },
        { submittedAt: 'desc' },
      ],
    });
  }

  async summary(user: AuthUser) {
    const baseWhere: Record<string, unknown> = {};

    if (user.role === Role.TENANT) {
      baseWhere.lease = { tenantId: user.id };
    } else if (user.role === Role.LANDLORD) {
      baseWhere.lease = { unit: { property: { landlordId: user.id } } };
    }

    const [pending, confirmed, rejected, aggregate] = await Promise.all([
      this.prisma.payment.count({
        where: { ...baseWhere, status: PaymentStatus.PENDING_VALIDATION },
      }),
      this.prisma.payment.count({
        where: {
          ...baseWhere,
          status: {
            in: [PaymentStatus.CONFIRMED, PaymentStatus.RECEIPT_GENERATED],
          },
        },
      }),
      this.prisma.payment.count({
        where: { ...baseWhere, status: PaymentStatus.REJECTED },
      }),
      this.prisma.payment.aggregate({
        where: {
          ...baseWhere,
          status: {
            in: [PaymentStatus.CONFIRMED, PaymentStatus.RECEIPT_GENERATED],
          },
        },
        _sum: { amount: true },
      }),
    ]);

    return {
      pendingCount: pending,
      confirmedCount: confirmed,
      rejectedCount: rejected,
      confirmedAmount: aggregate._sum.amount ?? 0,
      currency: 'XOF',
    };
  }

  async findOne(user: AuthUser, id: string) {
    const payment = await this.prisma.payment.findFirst({
      where: this.scopeWhere(user, id),
      include: paymentInclude,
    });

    if (!payment) {
      throw new NotFoundException('Paiement introuvable.');
    }

    return payment;
  }

  async requestConfirmationOtp(user: AuthUser, id: string) {
    const payment = await this.findForReview(user, id);

    if (payment.status !== PaymentStatus.PENDING_VALIDATION) {
      throw new BadRequestException(
        'Ce paiement ne peut plus être confirmé dans son état actuel.',
      );
    }

    const code = await this.otp.issue(user.id, OTP_PURPOSE, payment.id);
    await this.notifications.sendOtp(
      {
        phone: user.phone,
        email: user.email,
        fullName: user.fullName,
        role: user.role,
      },
      code,
      OTP_PURPOSE,
    );

    const expose =
      this.config.get<string>('EXPOSE_DEV_OTP') === 'true' &&
      this.config.get<string>('NODE_ENV') !== 'production';

    return {
      message: 'Code de confirmation envoyé par SMS ou par e-mail.',
      expiresInMinutes: 10,
      ...(expose ? { devCode: code } : {}),
    };
  }

  async confirm(user: AuthUser, id: string, otpCode: string) {
    const payment = await this.findForReview(user, id);

    if (payment.status !== PaymentStatus.PENDING_VALIDATION) {
      throw new BadRequestException(
        'Ce paiement ne peut plus être confirmé dans son état actuel.',
      );
    }

    await this.otp.verify(user.id, OTP_PURPOSE, otpCode, payment.id);

    const result = await this.prisma.$transaction(async (tx) => {
      // Verrou de ligne : empêche deux confirmations simultanées.
      await tx.$queryRaw`SELECT id FROM "Payment" WHERE id = ${id} FOR UPDATE`;

      const fresh = await tx.payment.findUnique({
        where: { id },
        include: paymentInclude,
      });

      if (!fresh || fresh.status !== PaymentStatus.PENDING_VALIDATION) {
        throw new ConflictException('Ce paiement a déjà été traité.');
      }

      await tx.payment.update({
        where: { id },
        data: {
          status: PaymentStatus.CONFIRMED,
          reviewedAt: new Date(),
          reviewedById: user.id,
        },
      });

      const counterKey = `receipt-${fresh.periodYear}`;
      const counter = await tx.counter.upsert({
        where: { key: counterKey },
        create: { key: counterKey, value: 1 },
        update: { value: { increment: 1 } },
      });

      const number = `REC-${fresh.periodYear}-${String(counter.value).padStart(6, '0')}`;
      const issuedAt = new Date();
      const hash = createHash('sha256')
        .update(
          JSON.stringify({
            paymentId: fresh.id,
            number,
            amount: fresh.amount,
            leaseId: fresh.leaseId,
            periodYear: fresh.periodYear,
            periodMonth: fresh.periodMonth,
            confirmedById: user.id,
            issuedAt: issuedAt.toISOString(),
          }),
        )
        .digest('hex');

      const receipt = await tx.receipt.create({
        data: {
          paymentId: fresh.id,
          number,
          hash,
          issuedById: user.id,
          issuedAt,
        },
      });

      const updated = await tx.payment.update({
        where: { id },
        data: { status: PaymentStatus.RECEIPT_GENERATED },
        include: paymentInclude,
      });

      return { payment: updated, receipt };
    });

    await this.audit.log({
      actorId: user.id,
      action: 'PAYMENT_CONFIRMED',
      targetType: 'Payment',
      targetId: id,
      metadata: { receiptNumber: result.receipt.number },
    });

    await this.notifications.notify(
      payment.lease.tenantId,
      'PAYMENT_CONFIRMED',
      'Paiement confirmé',
      `Votre paiement de ${formatAmount(payment.amount)} FCFA a été confirmé. Reçu ${result.receipt.number} disponible au téléchargement.`,
    );

    return result;
  }

  async reject(user: AuthUser, id: string, reason: string) {
    const payment = await this.findForReview(user, id);

    if (payment.status !== PaymentStatus.PENDING_VALIDATION) {
      throw new BadRequestException(
        'Ce paiement ne peut plus être rejeté dans son état actuel.',
      );
    }

    const updated = await this.prisma.payment.update({
      where: { id },
      data: {
        status: PaymentStatus.REJECTED,
        rejectionReason: reason.trim(),
        reviewedAt: new Date(),
        reviewedById: user.id,
      },
      include: paymentInclude,
    });

    await this.audit.log({
      actorId: user.id,
      action: 'PAYMENT_REJECTED',
      targetType: 'Payment',
      targetId: id,
      metadata: { reason: reason.trim() },
    });

    await this.notifications.notify(
      payment.lease.tenantId,
      'PAYMENT_REJECTED',
      'Paiement rejeté',
      `Votre paiement de ${formatAmount(payment.amount)} FCFA a été rejeté. Motif : ${reason.trim()}`,
    );

    return updated;
  }

  async getReceiptPdf(user: AuthUser, paymentId: string) {
    const payment = await this.findOne(user, paymentId);

    if (!payment.receipt) {
      throw new NotFoundException(
        'Aucun reçu disponible. Le paiement doit d’abord être confirmé.',
      );
    }

    // On régénère à chaque téléchargement pour appliquer les dernières mises
    // à jour de mise en page (tampon/signature, etc.).
    const buffer = await this.renderReceiptPdf(payment);
    const key = `receipts/${payment.receipt.number}.pdf`;
    await this.storage.write(key, buffer);
    if (payment.receipt.storageKey !== key) {
      await this.prisma.receipt.update({
        where: { id: payment.receipt.id },
        data: { storageKey: key },
      });
    }

    return { buffer, filename: `${payment.receipt.number}.pdf` };
  }

  async verifyReceipt(number: string) {
    const receipt = await this.prisma.receipt.findUnique({
      where: { number },
      include: {
        payment: {
          include: {
            lease: {
              include: {
                tenant: { select: { fullName: true } },
                unit: {
                  include: {
                    property: { select: { name: true, city: true } },
                  },
                },
              },
            },
          },
        },
      },
    });

    if (!receipt) {
      throw new NotFoundException('Reçu introuvable.');
    }

    const payment = receipt.payment;

    return {
      valid: true,
      number: receipt.number,
      issuedAt: receipt.issuedAt,
      hash: receipt.hash,
      amount: payment.amount,
      method: payment.method,
      period: { month: payment.periodMonth, year: payment.periodYear },
      property: payment.lease.unit.property.name,
      city: payment.lease.unit.property.city,
      unit: payment.lease.unit.label,
      tenant: maskName(payment.lease.tenant.fullName),
    };
  }

  private findForReview(user: AuthUser, id: string) {
    return this.prisma.payment.findFirst({
      where: {
        id,
        ...(user.role === Role.SUPER_ADMIN
          ? {}
          : { lease: { unit: { property: { landlordId: user.id } } } }),
      },
      include: paymentInclude,
    }).then((payment) => {
      if (!payment) {
        throw new NotFoundException('Paiement introuvable.');
      }
      return payment;
    });
  }

  private scopeWhere(user: AuthUser, id: string): Record<string, unknown> {
    if (user.role === Role.TENANT) {
      return { id, lease: { tenantId: user.id } };
    }
    if (user.role === Role.LANDLORD) {
      return { id, lease: { unit: { property: { landlordId: user.id } } } };
    }
    return { id };
  }

  private async renderReceiptPdf(payment: any): Promise<Buffer> {
    const receipt = payment.receipt;
    const tenant = payment.lease.tenant;
    const unit = payment.lease.unit;
    const property = unit.property;
    const landlord = property.landlord;

    const verifyUrl = `${this.config.get<string>('PUBLIC_BASE_URL') ?? 'http://localhost:3000'}/api/verify/${receipt.number}`;
    const qrDataUrl = await toDataURL(verifyUrl, { margin: 1, width: 200 });
    const qrBuffer = Buffer.from(qrDataUrl.split(',')[1], 'base64');

    const doc = new PDFDocument({ size: 'A5', margin: 36 });
    const chunks: Buffer[] = [];
    doc.on('data', (chunk: Buffer) => chunks.push(chunk));
    const finished = new Promise<Buffer>((resolve, reject) => {
      doc.on('end', () => resolve(Buffer.concat(chunks)));
      doc.on('error', reject);
    });

    doc
      .fontSize(20)
      .font('Helvetica-Bold')
      .fillColor('#0f3d63')
      .text('ESF-GL', { align: 'center' });
    doc
      .fontSize(9)
      .font('Helvetica')
      .fillColor('#555555')
      .text('Gestion des loyers', { align: 'center' });
    doc.moveDown(0.6);
    doc
      .fontSize(13)
      .font('Helvetica-Bold')
      .fillColor('#111111')
      .text('REÇU DE PAIEMENT DE LOYER', { align: 'center' });
    doc
      .fontSize(10)
      .font('Helvetica')
      .text(`N° ${receipt.number}`, { align: 'center' });
    doc.moveDown(1);

    const rows: Array<[string, string]> = [
      ['Date d’émission', formatDate(receipt.issuedAt)],
      ['Bailleur', `${landlord.fullName} — ${landlord.phone}`],
      ['Locataire', `${tenant.fullName} — ${tenant.phone}`],
      ['Bien', `${property.name}, ${property.address}, ${property.city}`],
      ['Logement', unit.label],
      ['Période', `${MONTHS[payment.periodMonth - 1]} ${payment.periodYear}`],
      ['Montant', `${formatAmount(payment.amount)} FCFA`],
      ['Moyen de paiement', METHOD_LABELS[payment.method as PaymentMethod]],
      ['Référence', payment.transactionRef ?? '—'],
    ];

    let y = 150;
    for (const [label, value] of rows) {
      doc.fontSize(9).font('Helvetica-Bold').fillColor('#333333');
      doc.text(label, 36, y, { width: 110 });
      doc.font('Helvetica').fillColor('#111111');
      doc.text(value, 150, y, { width: 234 });
      y += 20;
    }

    // A5 = 595pt de haut, marge bas 36 => limite 559. On place le bloc QR
    // assez haut et on désactive les sauts de page automatiques.
    const qrY = Math.max(y + 10, 332);
    doc.image(qrBuffer, 36, qrY, { width: 64 });
    doc
      .fontSize(7)
      .font('Helvetica-Bold')
      .fillColor('#333333')
      .text('Vérification du reçu', 108, qrY + 2, { lineBreak: false });
    doc
      .fontSize(6.5)
      .font('Helvetica')
      .fillColor('#444444')
      .text(verifyUrl, 108, qrY + 14, { width: 266, lineBreak: false });
    doc
      .fontSize(6)
      .fillColor('#777777')
      .text(`Empreinte : ${receipt.hash.slice(0, 32)}…`, 108, qrY + 30, {
        width: 266,
        lineBreak: false,
      });

    const signY = 430;
    doc
      .fontSize(7)
      .font('Helvetica-Bold')
      .fillColor('#333333')
      .text('Signature du locataire', 36, signY, {
        width: 150,
        align: 'center',
        lineBreak: false,
      });
    doc.text('Cachet et signature du bailleur', 210, signY, {
      width: 168,
      align: 'center',
      lineBreak: false,
    });
    doc
      .moveTo(50, signY + 42)
      .lineTo(170, signY + 42)
      .strokeColor('#999999')
      .lineWidth(0.5)
      .stroke();
    doc
      .moveTo(225, signY + 42)
      .lineTo(365, signY + 42)
      .strokeColor('#999999')
      .lineWidth(0.5)
      .stroke();

    // Cachet visuel "confirmé" (preuve de validation dans l'application).
    const stampX = 294;
    const stampY = signY + 10;
    doc.save();
    doc
      .circle(stampX, stampY + 16, 28)
      .lineWidth(1)
      .strokeColor('#1a7a5a')
      .stroke();
    doc
      .circle(stampX, stampY + 16, 24)
      .lineWidth(0.5)
      .strokeColor('#1a7a5a')
      .stroke();
    doc
      .fontSize(6)
      .font('Helvetica-Bold')
      .fillColor('#1a7a5a')
      .text('ESF-GL', stampX - 28, stampY + 4, {
        width: 56,
        align: 'center',
        lineBreak: false,
      });
    doc
      .fontSize(4.5)
      .font('Helvetica-Bold')
      .fillColor('#1a7a5a')
      .text('PAIEMENT CONFIRMÉ', stampX - 28, stampY + 14, {
        width: 56,
        align: 'center',
        lineBreak: false,
      });
    doc
      .fontSize(4.2)
      .font('Helvetica')
      .fillColor('#1a7a5a')
      .text(formatDate(receipt.issuedAt), stampX - 28, stampY + 24, {
        width: 56,
        align: 'center',
        lineBreak: false,
      });
    doc.restore();

    doc
      .fontSize(7)
      .fillColor('#777777')
      .text(
        'Document généré par ESF-GL. Toute modification invalide son empreinte.',
        36,
        530,
        { width: 348, align: 'center', lineBreak: false },
      );

    doc.end();
    return finished;
  }
}
