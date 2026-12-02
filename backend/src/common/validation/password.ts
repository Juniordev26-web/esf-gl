export const PASSWORD_MIN_LENGTH = 12;
export const PASSWORD_MAX_LENGTH = 128;

/**
 * Politique minimale : 12 caractères, au moins une majuscule, une minuscule
 * et un chiffre. Les caractères spéciaux restent fortement recommandés.
 */
export const PASSWORD_PATTERN =
  /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{12,128}$/;

export const PASSWORD_MESSAGE =
  'Le mot de passe doit contenir au moins 12 caractères, dont une majuscule, ' +
  'une minuscule et un chiffre.';
