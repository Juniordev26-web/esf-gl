import {
  BadRequestException,
  ConflictException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Role, User } from '@prisma/client';
import { hash as argonHash, verify as argonVerify } from '@node-rs/argon2';
import { createHash, randomBytes } from 'crypto';
import { authenticator } from 'otplib';
import { PrismaService } from '../prisma/prisma.service';
import { AuditService } from '../common/audit/audit.service';
import { NotificationsService } from '../notifications/notifications.service';
import { OtpService } from '../common/otp/otp.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';

const REFRESH_TTL_DAYS = 7;
const TWO_FACTOR_PURPOSE = '2fa';
const PASSWORD_RESET_PURPOSE = 'PASSWORD_RESET';

export interface PublicUser {
  id: string;
  fullName: string;
  phone: string;
  email: string | null;
  role: Role;
  isActive: boolean;
  twoFactorEnabled: boolean;
  createdAt: Date;
}

export interface AuthResult {
  accessToken: string;
  refreshToken: string;
  user: PublicUser;
}

export interface TwoFactorChallenge {
  twoFactorRequired: true;
  challengeToken: string;
}

export type LoginResult = AuthResult | TwoFactorChallenge;

export interface TwoFactorStatus {
  enabled: boolean;
  configured: boolean;
}

export interface TwoFactorSetup {
  secret: string;
  otpauthUrl: string;
}

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
    private readonly audit: AuditService,
    private readonly otp: OtpService,
    private readonly notifications: NotificationsService,
  ) {}

  async register(dto: RegisterDto): Promise<AuthResult> {
    const existing = await this.prisma.user.findFirst({
      where: {
        OR: [
          { phone: dto.phone },
          ...(dto.email ? [{ email: dto.email.toLowerCase() }] : []),
        ],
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
        phone: dto.phone,
        email: dto.email ? dto.email.toLowerCase() : null,
        passwordHash,
        role: dto.role,
      },
    });

    await this.audit.log({
      actorId: user.id,
      action: 'USER_REGISTERED',
      targetType: 'User',
      targetId: user.id,
      metadata: { role: user.role },
    });

    return this.issueTokens(user);
  }

  async login(dto: LoginDto): Promise<LoginResult> {
    const user = await this.findByLogin(dto.identifier);

    if (!user || !user.isActive) {
      throw new UnauthorizedException(
        'Téléphone/email ou mot de passe incorrect.',
      );
    }

    const valid = await argonVerify(user.passwordHash, dto.password);
    if (!valid) {
      throw new UnauthorizedException(
        'Téléphone/email ou mot de passe incorrect.',
      );
    }

    if (
      user.role === Role.SUPER_ADMIN &&
      user.twoFactorEnabled &&
      user.twoFactorSecret
    ) {
      const challengeToken = await this.jwt.signAsync(
        { sub: user.id, purpose: TWO_FACTOR_PURPOSE },
        { expiresIn: '5m' },
      );

      await this.audit.log({
        actorId: user.id,
        action: 'USER_LOGIN_2FA_CHALLENGE',
        targetType: 'User',
        targetId: user.id,
      });

      return { twoFactorRequired: true, challengeToken };
    }

    await this.audit.log({
      actorId: user.id,
      action: 'USER_LOGIN',
      targetType: 'User',
      targetId: user.id,
    });

    return this.issueTokens(user);
  }

  /**
   * Deuxième étape de connexion : le mot de passe a déjà été validé et un
   * jeton de défi à courte durée de vie a été émis.
   */
  async verifyTwoFactor(
    challengeToken: string,
    code: string,
  ): Promise<AuthResult> {
    const user = await this.resolveChallenge(challengeToken);

    if (!user.twoFactorEnabled || !user.twoFactorSecret) {
      throw new UnauthorizedException(
        'La double authentification n’est pas active pour ce compte.',
      );
    }

    if (!this.verifyTotp(user.twoFactorSecret, code)) {
      await this.audit.log({
        actorId: user.id,
        action: 'USER_2FA_FAILED',
        targetType: 'User',
        targetId: user.id,
      });
      throw new UnauthorizedException('Code de vérification invalide.');
    }

    await this.audit.log({
      actorId: user.id,
      action: 'USER_LOGIN_2FA',
      targetType: 'User',
      targetId: user.id,
    });

    return this.issueTokens(user);
  }

  async changePassword(
    userId: string,
    currentPassword: string,
    newPassword: string,
  ): Promise<AuthResult> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    const valid = await argonVerify(user.passwordHash, currentPassword);
    if (!valid) {
      throw new BadRequestException('Le mot de passe actuel est incorrect.');
    }

    if (currentPassword === newPassword) {
      throw new BadRequestException(
        'Le nouveau mot de passe doit être différent de l’ancien.',
      );
    }

    const passwordHash = await argonHash(newPassword);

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
      actorId: userId,
      action: 'USER_PASSWORD_CHANGED',
      targetType: 'User',
      targetId: userId,
    });

    const fresh = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    // Les autres appareils sont déconnectés, celui-ci reçoit une session neuve.
    return this.issueTokens(fresh);
  }

  async forgotPassword(identifier: string) {
    const user = await this.findByLogin(identifier);
    let devCode: string | undefined;

    if (user && user.isActive) {
      const code = await this.otp.issue(user.id, PASSWORD_RESET_PURPOSE);
      await this.notifications.sendOtp(
        {
          phone: user.phone,
          email: user.email,
          fullName: user.fullName,
          role: user.role,
        },
        code,
        PASSWORD_RESET_PURPOSE,
      );
      await this.notifications.notify(
        user.id,
        PASSWORD_RESET_PURPOSE,
        'Réinitialisation du mot de passe',
        'Un code de réinitialisation a été demandé pour votre compte.',
      );
      await this.audit.log({
        actorId: user.id,
        action: 'USER_PASSWORD_RESET_REQUESTED',
        targetType: 'User',
        targetId: user.id,
      });

      if (this.config.get<string>('EXPOSE_DEV_OTP') === 'true') {
        devCode = code;
      }
    }

    return {
      message:
        'Si un compte correspond à ces informations, un code de ' +
        'réinitialisation a été envoyé.',
      ...(devCode ? { devCode } : {}),
    };
  }

  async resetPassword(
    identifier: string,
    code: string,
    newPassword: string,
  ): Promise<{ success: true }> {
    const user = await this.findByLogin(identifier);

    if (!user || !user.isActive) {
      throw new BadRequestException('Code invalide ou expiré.');
    }

    await this.otp.verify(user.id, PASSWORD_RESET_PURPOSE, code);

    const passwordHash = await argonHash(newPassword);
    await this.prisma.$transaction([
      this.prisma.user.update({
        where: { id: user.id },
        data: { passwordHash },
      }),
      this.prisma.session.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: new Date() },
      }),
    ]);

    await this.audit.log({
      actorId: user.id,
      action: 'USER_PASSWORD_RESET_COMPLETED',
      targetType: 'User',
      targetId: user.id,
    });

    return { success: true };
  }

  async twoFactorStatus(userId: string): Promise<TwoFactorStatus> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
      select: { twoFactorEnabled: true, twoFactorSecret: true },
    });

    return {
      enabled: user.twoFactorEnabled,
      configured: Boolean(user.twoFactorSecret),
    };
  }

  async setupTwoFactor(userId: string): Promise<TwoFactorSetup> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    if (user.role !== Role.SUPER_ADMIN) {
      throw new BadRequestException(
        'La double authentification est réservée aux super administrateurs.',
      );
    }

    if (user.twoFactorEnabled) {
      throw new BadRequestException(
        'La double authentification est déjà activée.',
      );
    }

    const secret = authenticator.generateSecret();
    await this.prisma.user.update({
      where: { id: userId },
      data: { twoFactorSecret: secret, twoFactorEnabled: false },
    });

    await this.audit.log({
      actorId: userId,
      action: 'USER_2FA_SETUP_STARTED',
      targetType: 'User',
      targetId: userId,
    });

    return {
      secret,
      otpauthUrl: authenticator.keyuri(
        user.email ?? user.phone,
        'ESF-GL',
        secret,
      ),
    };
  }

  async enableTwoFactor(
    userId: string,
    code: string,
  ): Promise<{ enabled: true }> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    if (!user.twoFactorSecret) {
      throw new BadRequestException(
        'Lancez d’abord la configuration de la double authentification.',
      );
    }
    if (user.twoFactorEnabled) {
      throw new BadRequestException(
        'La double authentification est déjà activée.',
      );
    }

    if (!this.verifyTotp(user.twoFactorSecret, code)) {
      throw new BadRequestException(
        'Code invalide. Vérifiez l’heure de votre téléphone et réessayez.',
      );
    }

    await this.prisma.user.update({
      where: { id: userId },
      data: { twoFactorEnabled: true },
    });

    await this.audit.log({
      actorId: userId,
      action: 'USER_2FA_ENABLED',
      targetType: 'User',
      targetId: userId,
    });

    return { enabled: true };
  }

  async disableTwoFactor(
    userId: string,
    password: string,
    code: string,
  ): Promise<{ enabled: false }> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });

    if (!user.twoFactorEnabled || !user.twoFactorSecret) {
      throw new BadRequestException(
        'La double authentification n’est pas activée.',
      );
    }

    const valid = await argonVerify(user.passwordHash, password);
    if (!valid) {
      throw new BadRequestException('Mot de passe incorrect.');
    }

    if (!this.verifyTotp(user.twoFactorSecret, code)) {
      throw new BadRequestException('Code de vérification invalide.');
    }

    await this.prisma.user.update({
      where: { id: userId },
      data: { twoFactorSecret: null, twoFactorEnabled: false },
    });

    await this.audit.log({
      actorId: userId,
      action: 'USER_2FA_DISABLED',
      targetType: 'User',
      targetId: userId,
    });

    return { enabled: false };
  }

  async refresh(refreshToken: string): Promise<AuthResult> {
    const session = await this.prisma.session.findUnique({
      where: { tokenHash: this.hashToken(refreshToken) },
      include: { user: true },
    });

    if (
      !session ||
      session.revokedAt ||
      session.expiresAt.getTime() < Date.now() ||
      !session.user.isActive
    ) {
      throw new UnauthorizedException('Session expirée. Reconnectez-vous.');
    }

    await this.prisma.session.update({
      where: { id: session.id },
      data: { revokedAt: new Date() },
    });

    return this.issueTokens(session.user);
  }

  async logout(refreshToken: string): Promise<{ success: true }> {
    await this.prisma.session.updateMany({
      where: {
        tokenHash: this.hashToken(refreshToken),
        revokedAt: null,
      },
      data: { revokedAt: new Date() },
    });
    return { success: true };
  }

  async me(userId: string): Promise<PublicUser> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
    });
    return this.toPublicUser(user);
  }

  private async findByLogin(identifier: string): Promise<User | null> {
    const value = identifier.trim();
    const email = value.toLowerCase();

    // Le téléphone peut être saisi avec ou sans indicatif (+226), avec des
    // espaces ou des tirets. On teste les variantes courantes pour que la
    // connexion et la réinitialisation fonctionnent dans tous les cas.
    const phoneCandidates = new Set<string>();
    if (/^[+0-9][0-9\s.-]*$/.test(value)) {
      const digits = value.replace(/\D/g, '');
      if (digits.length >= 8) {
        phoneCandidates.add(value);
        phoneCandidates.add(digits);
        phoneCandidates.add(`+${digits}`);
        if (digits.length === 8) {
          phoneCandidates.add(`226${digits}`);
          phoneCandidates.add(`+226${digits}`);
        }
        if (digits.length === 11 && digits.startsWith('226')) {
          const local = digits.slice(3);
          phoneCandidates.add(local);
          phoneCandidates.add(`+${local}`);
        }
      }
    }

    return this.prisma.user.findFirst({
      where: {
        OR: [
          { email },
          ...[...phoneCandidates].map((phone) => ({ phone })),
        ],
      },
    });
  }

  private async resolveChallenge(challengeToken: string): Promise<User> {
    let payload: { sub?: string; purpose?: string };

    try {
      payload = await this.jwt.verifyAsync(challengeToken);
    } catch {
      throw new UnauthorizedException(
        'Vérification expirée. Reconnectez-vous.',
      );
    }

    if (payload.purpose !== TWO_FACTOR_PURPOSE || !payload.sub) {
      throw new UnauthorizedException('Jeton de vérification invalide.');
    }

    const user = await this.prisma.user.findUnique({
      where: { id: payload.sub },
    });

    if (!user || !user.isActive) {
      throw new UnauthorizedException('Compte introuvable ou désactivé.');
    }

    return user;
  }

  private verifyTotp(secret: string, code: string): boolean {
    try {
      authenticator.options = { window: 1 };
      return authenticator.verify({ token: code, secret });
    } catch {
      return false;
    }
  }

  private async issueTokens(user: User): Promise<AuthResult> {
    const accessToken = await this.jwt.signAsync({
      sub: user.id,
      role: user.role,
    });

    const refreshToken = randomBytes(48).toString('hex');
    const expiresAt = new Date(
      Date.now() + REFRESH_TTL_DAYS * 24 * 60 * 60 * 1000,
    );

    await this.prisma.session.create({
      data: {
        userId: user.id,
        tokenHash: this.hashToken(refreshToken),
        expiresAt,
      },
    });

    return {
      accessToken,
      refreshToken,
      user: this.toPublicUser(user),
    };
  }

  private hashToken(token: string): string {
    return createHash('sha256').update(token).digest('hex');
  }

  private toPublicUser(user: User): PublicUser {
    return {
      id: user.id,
      fullName: user.fullName,
      phone: user.phone,
      email: user.email,
      role: user.role,
      isActive: user.isActive,
      twoFactorEnabled: user.twoFactorEnabled,
      createdAt: user.createdAt,
    };
  }
}
