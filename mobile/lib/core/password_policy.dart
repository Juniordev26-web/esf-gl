const int passwordMinLength = 12;
const int passwordMaxLength = 128;

final RegExp passwordPattern = RegExp(
  r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{12,128}$',
);

/// Même politique que le backend : 12 caractères, une majuscule,
/// une minuscule et un chiffre.
String? validatePassword(String? value) {
  final password = value ?? '';
  if (password.length < passwordMinLength) {
    return 'Au moins $passwordMinLength caractères.';
  }
  if (password.length > passwordMaxLength) {
    return 'Au plus $passwordMaxLength caractères.';
  }
  if (!passwordPattern.hasMatch(password)) {
    return 'Ajoutez une majuscule, une minuscule et un chiffre.';
  }
  return null;
}
