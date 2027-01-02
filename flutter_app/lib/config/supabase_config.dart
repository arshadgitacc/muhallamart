import 'package:flutter/foundation.dart';

/// Operational backend configuration (shops, orders, inventory, carts).
/// Kept unset so all operational state remains safely local until
/// operational Supabase migration is explicitly approved in a later phase.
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

  /// Phase 6A opt-in switch for real Supabase Email OTP authentication.
  /// Operational data (orders, carts, inventory, shops) stays strictly local.
  /// Enable via `--dart-define=PURCHOONY_ENABLE_SUPABASE_AUTH=true`.
  static const bool enableSupabaseAuth = bool.fromEnvironment(
    'PURCHOONY_ENABLE_SUPABASE_AUTH',
    defaultValue: false,
  );

  /// Supabase Auth URL (defaults to Purchoony2.0 project URL when omitted).
  /// Override via `--dart-define=PURCHOONY_SUPABASE_AUTH_URL=...`.
  static const String _authUrlOverride = String.fromEnvironment(
    'PURCHOONY_SUPABASE_AUTH_URL',
    defaultValue: '',
  );

  /// Supabase Auth publishable/anon key (defaults to catalogue publishable key).
  /// Never place a `service_role` or secret key here.
  static const String _authKeyOverride = String.fromEnvironment(
    'PURCHOONY_SUPABASE_AUTH_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  static String get authUrl =>
      _authUrlOverride.trim().isNotEmpty ? _authUrlOverride.trim() : catalogueUrl;

  static String get authPublishableKey => _authKeyOverride.trim().isNotEmpty
      ? _authKeyOverride.trim()
      : cataloguePublishableKey;

  static bool get isAuthConfigured =>
      authUrl.startsWith('https://') &&
      !authUrl.contains('YOUR_SUPABASE_URL') &&
      authPublishableKey.isNotEmpty &&
      !authPublishableKey.contains('YOUR_SUPABASE_ANON_KEY');

  /// True only when real Supabase Email OTP Auth is explicitly opted in AND configured.
  static bool get shouldUseSupabaseAuth =>
      enableSupabaseAuth && isAuthConfigured;

  /// Development-only Local Demo Auth guard.
  /// Strictly hidden in release builds and whenever Supabase Auth mode is enabled.
  static bool get allowLocalDemoAuth => !kReleaseMode && !enableSupabaseAuth;

  /// Phase 7.2 Supabase Storage bucket used for master product images.
  /// Override at build time via `--dart-define=PURCHOONY_PRODUCT_IMAGES_BUCKET=...`.
  static const String productImagesBucket = String.fromEnvironment(
    'PURCHOONY_PRODUCT_IMAGES_BUCKET',
    defaultValue: 'product-images',
  );

  /// Maximum allowed file size per uploaded product photograph (5 MB).
  static const int maxProductImageBytes = 5 * 1024 * 1024;

  /// Maximum number of images accepted in a single upload batch.
  static const int maxImagesPerUploadBatch = 10;

  /// Strict allowlist of image MIME types accepted for product uploads.
  static const List<String> allowedProductImageMimeTypes = <String>[
    'image/jpeg',
    'image/png',
    'image/webp',
  ];
}
