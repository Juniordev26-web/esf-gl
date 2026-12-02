import { IsString, Matches, MaxLength, MinLength } from 'class-validator';

export class DisableTwoFactorDto {
  @IsString()
  @MinLength(1)
  @MaxLength(128)
  password: string;

  @IsString()
  @Matches(/^[0-9]{6}$/, { message: 'Le code doit contenir 6 chiffres.' })
  code: string;
}
