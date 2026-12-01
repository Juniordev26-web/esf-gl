import 'package:file_picker/file_picker.dart';

import 'api_client.dart';

/// Sélectionne un justificatif ou une photo (5 Mo maximum) et prépare
/// l'envoi multipart vers l'API.
Future<UploadFile?> pickUploadFile({bool imagesOnly = false}) async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: imagesOnly
        ? const ['jpg', 'jpeg', 'png', 'webp']
        : const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
  );

  if (file == null) return null;
  final size = await file.length();
  if (size != null && size > 5 * 1024 * 1024) {
    throw ApiException('Fichier trop volumineux (5 Mo maximum).');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    throw ApiException('Lecture du fichier impossible.');
  }

  return UploadFile(
    bytes: bytes,
    filename: file.name,
    mimeType: mimeTypeForName(file.name),
  );
}

String mimeTypeForName(String name) {
  final extension = name.split('.').last.toLowerCase();
  return switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    _ => 'application/octet-stream',
  };
}
