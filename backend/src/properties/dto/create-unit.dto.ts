import { Type } from 'class-transformer';
import { IsInt, IsString, MaxLength, Min, MinLength } from 'class-validator';

export class CreateUnitDto {
  @IsString()
  @MinLength(1)
  @MaxLength(40)
  label: string;

  @Type(() => Number)
  @IsInt()
  @Min(0)
  monthlyRent: number;
}
