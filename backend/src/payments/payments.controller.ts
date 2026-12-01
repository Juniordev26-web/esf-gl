import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Query,
  Res,
  StreamableFile,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { Role } from '@prisma/client';
import { Response } from 'express';
import { PaymentsService } from './payments.service';
import { DeclarePaymentDto } from './dto/declare-payment.dto';
import { ConfirmPaymentDto } from './dto/confirm-payment.dto';
import { RejectPaymentDto } from './dto/reject-payment.dto';
import { ListPaymentsDto } from './dto/list-payments.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { CurrentUser } from '../common/decorators/current-user.decorator';
import { AuthUser } from '../common/types/auth-user';

@Controller('payments')
export class PaymentsController {
  constructor(private readonly payments: PaymentsService) {}

  @Post()
  @Roles(Role.TENANT)
  @UseInterceptors(
    FileInterceptor('proof', { limits: { fileSize: 5 * 1024 * 1024 } }),
  )
  declare(
    @CurrentUser() user: AuthUser,
    @Body() dto: DeclarePaymentDto,
    @UploadedFile() proof?: Express.Multer.File,
  ) {
    return this.payments.declare(user, dto, proof);
  }

  @Get('summary')
  summary(@CurrentUser() user: AuthUser) {
    return this.payments.summary(user);
  }

  @Get('mine')
  @Roles(Role.TENANT)
  mine(
    @CurrentUser() user: AuthUser,
    @Query() filters: ListPaymentsDto,
  ) {
    return this.payments.list(user, filters);
  }

  @Get()
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  list(@CurrentUser() user: AuthUser, @Query() filters: ListPaymentsDto) {
    return this.payments.list(user, filters);
  }

  @Get(':id/receipt.pdf')
  async receipt(
    @CurrentUser() user: AuthUser,
    @Param('id') id: string,
    @Res({ passthrough: true }) res: Response,
  ) {
    const { buffer, filename } = await this.payments.getReceiptPdf(user, id);
    res.set({
      'Content-Type': 'application/pdf',
      'Content-Disposition': `attachment; filename="${filename}"`,
      'Content-Length': buffer.length.toString(),
    });
    return new StreamableFile(buffer);
  }

  @Post(':id/confirmation-otp')
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  requestOtp(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.payments.requestConfirmationOtp(user, id);
  }

  @Post(':id/confirm')
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  confirm(
    @CurrentUser() user: AuthUser,
    @Param('id') id: string,
    @Body() dto: ConfirmPaymentDto,
  ) {
    return this.payments.confirm(user, id, dto.otp);
  }

  @Post(':id/reject')
  @Roles(Role.LANDLORD, Role.SUPER_ADMIN)
  reject(
    @CurrentUser() user: AuthUser,
    @Param('id') id: string,
    @Body() dto: RejectPaymentDto,
  ) {
    return this.payments.reject(user, id, dto.reason);
  }

  @Get(':id')
  findOne(@CurrentUser() user: AuthUser, @Param('id') id: string) {
    return this.payments.findOne(user, id);
  }
}
