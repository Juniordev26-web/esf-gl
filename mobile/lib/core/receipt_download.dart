import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import 'platform_open_stub.dart'
    if (dart.library.io) 'platform_open_io.dart'
    if (dart.library.js_interop) 'platform_open_web.dart';

/// Télécharge le reçu PDF depuis l'API puis l'ouvre sur l'appareil.
Future<void> downloadAndOpenReceipt(
  BuildContext context, {
  required String paymentId,
  required String receiptNumber,
}) async {
  final api = AppScope.of(context).api;
  try {
    final bytes = await api.download('/payments/$paymentId/receipt.pdf');
    await openPdfBytes(bytes, '$receiptNumber.pdf');
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Theme.of(context).colorScheme.error,
            content: Text('Téléchargement impossible : $error'),
          ),
        );
    }
  }
}
