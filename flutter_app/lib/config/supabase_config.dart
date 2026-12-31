/// Paste your Supabase project credentials here when you are ready
/// to switch from local demo mode to live PostgreSQL + Realtime.
class SupabaseConfig {
  static const String url = 'YOUR_SUPABASE_URL';
  static const String anonKey = 'YOUR_SUPABASE_ANON_KEY';

  static bool get isConfigured =>
      url.startsWith('https://') &&
      !url.contains('YOUR_SUPABASE_URL') &&
      anonKey.isNotEmpty &&
      !anonKey.contains('YOUR_SUPABASE_ANON_KEY');
}
