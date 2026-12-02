import { IsString, Matches, MaxLength, MinLength } from 'class-validator';
import {
  PASSWORD_MAX_LENGTH,
  PASSWORD_MESSAGE,
  PASSWORD_MIN_LENGTH,
  PASSWORD_PATTERN,
} from '../../common/validation/password';

export class ResetPasswordDto {
  @IsString()
  @MinLength(3)
  @MaxLength(160)
  identifier: string;

  @IsString()
  @Matches(/^[0-9]{6}$/, { message: 'Le code doit contenir 6 chiffres.' })
  code: string;

  @IsString()
  @MinLength(PASSWORD_MIN_LENGTH)
  @MaxLength(PASSWORD_MAX_LENGTH)
  @Matches(PASSWORD_PATTERN, { message: PASSWORD_MESSAGE })
  newPassword: string;
}
