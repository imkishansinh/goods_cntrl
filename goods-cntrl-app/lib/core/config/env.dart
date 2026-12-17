abstract final class Env {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://nynefqorxwmismjulxra.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_DnoCoLN0z1s6pbJyOVpKqw_uY2GT7UC',
  );

  static const String inviteBaseUrl = String.fromEnvironment(
    'INVITE_BASE_URL',
    defaultValue: 'https://go.goodscntrl.com/invite',
  );

  static const String kycConsentUrl = String.fromEnvironment(
    'KYC_CONSENT_URL',
    defaultValue: 'https://goodscntrl.com/kyc-privacy',
  );
}
