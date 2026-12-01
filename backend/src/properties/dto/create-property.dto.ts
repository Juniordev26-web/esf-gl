import { IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export class CreatePropertyDto {
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  name: string;

  @IsString()
  @MinLength(2)
  @MaxLength(200)
  address: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  city?: string;
}
