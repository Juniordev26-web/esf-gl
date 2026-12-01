import { IssuePriority } from '@prisma/client';
import {
  IsEnum,
  IsOptional,
  IsString,
  MaxLength,
  MinLength,
} from 'class-validator';

export class CreateIssueDto {
  @IsString()
  @MinLength(3)
  @MaxLength(120)
  title: string;

  @IsString()
  @MinLength(5)
  @MaxLength(2000)
  description: string;

  @IsString()
  @MinLength(2)
  @MaxLength(60)
  category: string;

  @IsOptional()
  @IsEnum(IssuePriority)
  priority?: IssuePriority;
}
