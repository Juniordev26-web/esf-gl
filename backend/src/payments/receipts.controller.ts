import { Controller, Get, Param } from '@nestjs/common';
import { PaymentsService } from './payments.service';
import { Public } from '../common/decorators/public.decorator';

@Controller('verify')
export class ReceiptsController {
  constructor(private readonly payments: PaymentsService) {}

  /** Vérification publique d'un reçu via son numéro ou son QR code. */
  @Public()
  @Get(':number')
  verify(@Param('number') number: string) {
    return this.payments.verifyReceipt(number);
  }
}
