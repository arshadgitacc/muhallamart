/// Operational backend configuration (Auth, shops, orders).
/// Kept unset in Phase 1 so all operational state remains safely local/demo
/// until durable local storage (Phase 2) and Supabase migration (Phase 5).
class SupabaseConfig {
  static const String url = 'YOUR_SUPABASE_URL';
  static const String anonKey = 'YOUR_SUPABASE_ANON_KEY';

  static bool get isConfigured =>
      url.startsWith('https://') &&
      !url.contains('YOUR_SUPABASE_URL') &&
      anonKey.isNotEmpty &&
      !anonKey.contains('YOUR_SUPABASE_ANON_KEY');

  /// Read-only master product catalogue connection (Purchoony2.0).
  /// Override at build time via `--dart-define=PURCHOONY_SUPABASE_URL=...`
  /// and `--dart-define=PURCHOONY_SUPABASE_PUBLISHABLE_KEY=...`.
  static const String catalogueUrl = String.fromEnvironment(
    'PURCHOONY_SUPABASE_URL',
    defaultValue: 'https://bddhcxathvqkucyzrxmi.supabase.co',
  );

  static const String cataloguePublishableKey = String.fromEnvironment(
    'PURCHOONY_SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_Kqt2GnBISQO-xcrFrUzjZA_xRSK6u-P',
  );

  static bool get isCatalogueConfigured =>
      catalogueUrl.startsWith('https://') &&
      !catalogueUrl.contains('YOUR_SUPABASE_URL') &&
      cataloguePublishableKey.isNotEmpty &&
      !cataloguePublishableKey.contains('YOUR_SUPABASE_ANON_KEY');
}
