import { IsString, Length } from 'class-validator';

export class ConfirmPaymentDto {
  @IsString()
  @Length(6, 6, { message: 'Le code de confirmation doit contenir 6 chiffres.' })
  otp: string;
}
