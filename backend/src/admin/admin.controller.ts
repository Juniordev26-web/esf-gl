import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { Role } from '@prisma/client';
import { AdminService } from './admin.service';
import { ListUsersDto } from './dto/list-users.dto';
import { UpdateUserStatusDto } from './dto/update-user-status.dto';
import { CreateManagedUserDto } from './dto/create-managed-user.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AuthUser } from '../common/types/auth-user';

@Controller('admin')
@Roles(Role.SUPER_ADMIN)
export class AdminController {
  constructor(private readonly admin: AdminService) {}

  @Get('stats')
  stats() {
    return this.admin.stats();
  }

  @Get('users')
  listUsers(@Query() query: ListUsersDto) {
    return this.admin.listUsers(query);
  }

  @Post('users')
  createUser(@CurrentUser() admin: AuthUser, @Body() dto: CreateManagedUserDto) {
    return this.admin.createManagedUser(admin, dto);
  }

  @Patch('users/:id/status')
  setStatus(
    @CurrentUser() admin: AuthUser,
    @Param('id') id: string,
    @Body() dto: UpdateUserStatusDto,
  ) {
    return this.admin.setUserStatus(admin, id, dto.isActive);
  }

  @Post('users/:id/reset-password')
  resetPassword(@CurrentUser() admin: AuthUser, @Param('id') id: string) {
    return this.admin.resetPassword(admin, id);
  }

  @Get('audit')
  listAudit(
    @Query('limit') limit?: string,
    @Query('actorId') actorId?: string,
    @Query('action') action?: string,
  ) {
    return this.admin.listAudit(
      limit ? Number(limit) : 100,
      actorId,
      action,
    );
  }
}
