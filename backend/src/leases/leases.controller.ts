import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
} from '@nestjs/common';
import { Role } from '@prisma/client';
import { LeasesService } from './leases.service';
import { CreateLeaseDto } from './dto/create-lease.dto';
import { EndLeaseDto } from './dto/end-lease.dto';
import { UpdateLeaseRentDto } from './dto/update-lease-rent.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AuthUser } from '../common/types/auth-user';

@Controller('leases')
export class LeasesController {
  constructor(private readonly leases: LeasesService) {}

  @Post()
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  create(@CurrentUser() user: AuthUser, @Body() dto: CreateLeaseDto) {
    return this.leases.create(user, dto);
  }

  @Get()
  findAll(@CurrentUser() user: AuthUser) {
    return this.leases.findAll(user);
  }

  @Get('active')
  @Roles(Role.TENANT)
  active(@CurrentUser() user: AuthUser) {
    return this.leases.activeLeaseForTenant(user.id);
  }

  @Get(':id')
  findOne(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.leases.findOne(user, id);
  }

  @Patch(':id/rent')
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  updateRent(
    @CurrentUser() user: AuthUser,
    @Param('id') id: string,
    @Body() dto: UpdateLeaseRentDto,
  ) {
    return this.leases.updateRent(user, id, dto);
  }

  @Patch(':id/end')
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  end(
    @CurrentUser() user: AuthUser,
    @Param('id') id: string,
    @Body() dto: EndLeaseDto,
  ) {
    return this.leases.end(user, id, dto.endDate);
  }
}
