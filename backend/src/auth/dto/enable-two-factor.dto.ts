import { IsString, Matches } from 'class-validator';

export class EnableTwoFactorDto {
  @IsString()
  @Matches(/^[0-9]{6}$/, { message: 'Le code doit contenir 6 chiffres.' })
  code: string;
}
