import { IsString, Matches, MaxLength } from 'class-validator';

export class VerifyTwoFactorDto {
  @IsString()
  @MaxLength(2000)
  challengeToken: string;

  @IsString()
  @Matches(/^[0-9]{6}$/, { message: 'Le code doit contenir 6 chiffres.' })
  code: string;
}
