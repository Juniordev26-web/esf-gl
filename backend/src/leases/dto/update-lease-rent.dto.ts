import { Type } from 'class-transformer';
import { IsInt, Min } from 'class-validator';

export class UpdateLeaseRentDto {
  @Type(() => Number)
  @IsInt()
  @Min(1)
  monthlyRent: number;
}
