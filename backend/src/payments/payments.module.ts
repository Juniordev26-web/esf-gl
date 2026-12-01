import { Module } from '@nestjs/common';
import { PaymentsController } from './payments.controller';
import { PaymentsService } from './payments.service';
import { ReceiptsController } from './receipts.controller';

@Module({
  controllers: [PaymentsController, ReceiptsController],
  providers: [PaymentsService],
  exports: [PaymentsService],
})
export class PaymentsModule {}
