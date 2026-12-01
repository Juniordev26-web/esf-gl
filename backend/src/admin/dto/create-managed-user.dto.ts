import {
  IsEmail,
  IsIn,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
  MinLength,
} from 'class-validator';
import { Role } from '@prisma/client';

export class CreateManagedUserDto {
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
  @MinLength(8, {
    message: 'Le mot de passe doit contenir au moins 8 caractères.',
  })
  @MaxLength(128)
  password: string;

  @IsIn([Role.TENANT, Role.LANDLORD, Role.SUPER_ADMIN], {
    message: 'Le rôle doit être TENANT, LANDLORD ou SUPER_ADMIN.',
  })
  role: Role;
}

