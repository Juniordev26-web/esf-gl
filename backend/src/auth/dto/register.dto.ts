import { Role } from '@prisma/client';
import {
  PASSWORD_MAX_LENGTH,
  PASSWORD_MESSAGE,
  PASSWORD_MIN_LENGTH,
  PASSWORD_PATTERN,
} from '../../common/validation/password';
import {
  IsEmail,
  IsIn,
  IsString,
  Matches,
  MaxLength,
  MinLength,
} from 'class-validator';

export class RegisterDto {
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  fullName: string;

  @IsString()
  @Matches(/^\+?[0-9]{8,15}$/, {
    message: 'Le téléphone doit contenir entre 8 et 15 chiffres.',
  })
  phone: string;

  @IsEmail({}, { message: 'Adresse email invalide.' })
  @MaxLength(190, { message: 'Adresse email invalide.' })
  email: string;

  @IsString()
  @MinLength(PASSWORD_MIN_LENGTH, { message: PASSWORD_MESSAGE })
  @MaxLength(PASSWORD_MAX_LENGTH)
  @Matches(PASSWORD_PATTERN, { message: PASSWORD_MESSAGE })
  password: string;

  @IsIn([Role.TENANT], {
    message: 'L’inscription publique est réservée aux locataires.',
  })
  role: Role;
}
