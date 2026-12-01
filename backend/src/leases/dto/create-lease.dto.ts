import { Type } from 'class-transformer';
import {
  IsDateString,
  IsInt,
  IsOptional,
  IsUUID,
  Matches,
  Min,
} from 'class-validator';

export class CreateLeaseDto {
  @IsUUID()
  unitId: string;

  @Matches(/^\+?[0-9]{8,15}$/, {
    message: 'Le téléphone du locataire est invalide.',
  })
  tenantPhone: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  monthlyRent?: number;

  @IsDateString()
  startDate: string;
}
