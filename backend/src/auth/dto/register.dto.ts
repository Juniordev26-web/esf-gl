import { Role } from '@prisma/client';
import {
  IsEmail,
  IsIn,
  IsOptional,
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

  @IsOptional()
  @IsEmail()
  email?: string;

  @IsString()
  @MinLength(8, { message: 'Le mot de passe doit contenir au moins 8 caractères.' })
  @MaxLength(128)
  password: string;

  @IsIn([Role.TENANT], {
    message: 'L’inscription publique est réservée aux locataires.',
  })
  role: Role;
}
