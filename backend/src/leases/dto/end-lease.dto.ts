import { IsDateString, IsOptional } from 'class-validator';

export class EndLeaseDto {
  @IsOptional()
  @IsDateString()
  endDate?: string;
}
