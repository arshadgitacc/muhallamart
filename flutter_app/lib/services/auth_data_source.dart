import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import 'supabase_service.dart';

/// Authentication mode separating local development preview from real
/// Supabase Email OTP authentication.
enum AuthMode {
  /// Development-only local accounts and demo OTP (`123456`).
  /// Disabled in release builds and whenever Supabase Auth is enabled.
  localDemo,

  /// Real passwordless Supabase Email OTP authentication.
  /// Never accepts demo OTPs, never auto-links demo accounts by email,
  /// and resolves roles authoritatively from the backend.
  supabaseAuth,
}

enum EmailOtpPurpose { signup, login, recovery }

/// Shared email format validator used by auth services and forms.
bool isValidAuthEmail(String email) {
  final trimmed = email.trim();
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed);
}

/// Validates password strength for registration and password reset.
/// Returns a user-facing error message, or `null` when valid.
String? validateAuthPasswordStrength(String password) {
  if (password.length < 8) {
    return 'Password must be at least 8 characters long.';
  }
  if (!RegExp(r'[A-Z]').hasMatch(password)) {
    return 'Password must include at least one uppercase letter.';
  }
  if (!RegExp(r'[a-z]').hasMatch(password)) {
    return 'Password must include at least one lowercase letter.';
  }
  if (!RegExp(r'[0-9]').hasMatch(password)) {
    return 'Password must include at least one number.';
  }
  return null;
}

enum AuthEventType {
  initialSession,
  signedIn,
  signedOut,
  tokenRefreshed,
  userUpdated,
  passwordRecovery,
  sessionExpired,
}

class AuthIdentity {
  const AuthIdentity({
    required this.id,
    required this.email,
    required this.emailVerified,
    required this.source,
    this.userMetadata = const {},
    this.expiresAtEpochSeconds,
  });

  final String id;
  final String email;
  final bool emailVerified;
  final AccountAuthSource source;
  final Map<String, dynamic> userMetadata;
  final int? expiresAtEpochSeconds;

  bool isExpiredAt(DateTime nowUtc) {
    final exp = expiresAtEpochSeconds;
    if (exp == null) return false;
    return nowUtc.millisecondsSinceEpoch ~/ 1000 >= exp;
  }
}

class AuthEvent {
  const AuthEvent({
    required this.type,
    this.identity,
    this.message,
  });

  final AuthEventType type;
  final AuthIdentity? identity;
  final String? message;
}

class AuthOperationResult {
  const AuthOperationResult({
    required this.success,
    this.requiresOtp = false,
    this.requiresEmailVerification = false,
    this.demoOtpCode,
    this.message,
    this.identity,
    this.isRateLimited = false,
    this.isSessionExpired = false,
    this.retryAfterSeconds,
  });

  final bool success;
  final bool requiresOtp;
  final bool requiresEmailVerification;
  final String? demoOtpCode;
  final String? message;
  final AuthIdentity? identity;
  final bool isRateLimited;
  final bool isSessionExpired;
  final int? retryAfterSeconds;
}

/// Narrow interface wrapping Supabase Auth calls so `SupabaseAuthDataSource`
/// can be unit-tested cleanly without a live network connection.
abstract class SupabaseAuthGateway {
  AuthIdentity? get currentIdentity;
  bool get isSessionExpired;
  Stream<AuthEvent> get authEvents;

  Future<AuthIdentity?> restoreSession();

  Future<AuthIdentity?> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  });

  Future<AuthIdentity?> signInWithPassword({
    required String email,
    required String password,
  });

  Future<void> sendPasswordlessEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  });

  Future<AuthIdentity?> verifyEmailOtp({
    required String email,
    required String token,
    required EmailOtpPurpose purpose,
  });

  Future<void> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  });

  Future<void> sendPasswordReset(String email);

  Future<AuthIdentity?> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  });

  Future<void> updatePassword(String newPassword);

  Future<bool> checkIsAdmin();

  Future<void> signOut();

  Future<Map<String, dynamic>?> fetchMyProfile();

  Future<void> upsertProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  });
}

/// Production gateway backed by `SupabaseService` (`supabase_flutter`).
class LiveSupabaseAuthGateway implements SupabaseAuthGateway {
  LiveSupabaseAuthGateway({SupabaseService? service})
      : _service = service ?? SupabaseService();

  final SupabaseService _service;

  AuthIdentity _toIdentity(User user, Session? session) {
    return AuthIdentity(
      id: user.id,
      email: (user.email ?? '').trim().toLowerCase(),
      emailVerified: user.emailConfirmedAt != null,
      source: AccountAuthSource.supabaseAuth,
      userMetadata: Map<String, dynamic>.from(user.userMetadata ?? const {}),
      expiresAtEpochSeconds: session?.expiresAt,
    );
  }

  @override
  AuthIdentity? get currentIdentity {
    final user = _service.currentUser;
    if (user == null) return null;
    return _toIdentity(user, _service.currentSession);
  }

  @override
  bool get isSessionExpired => _service.isSessionExpired;

  @override
  Stream<AuthEvent> get authEvents => _service.onAuthStateChange.map((state) {
        final session = state.session;
        final user = session?.user;
        final identity = user == null ? null : _toIdentity(user, session);

        switch (state.event) {
          case AuthChangeEvent.initialSession:
            if (session != null && _service.isSessionExpired) {
              return const AuthEvent(
                type: AuthEventType.sessionExpired,
                message: 'Your session expired. Please sign in again.',
              );
            }
            return AuthEvent(
              type: AuthEventType.initialSession,
              identity: identity,
            );
          case AuthChangeEvent.signedIn:
            return AuthEvent(type: AuthEventType.signedIn, identity: identity);
          case AuthChangeEvent.signedOut:
            return const AuthEvent(type: AuthEventType.signedOut);
          case AuthChangeEvent.tokenRefreshed:
            return AuthEvent(
              type: AuthEventType.tokenRefreshed,
              identity: identity,
            );
          case AuthChangeEvent.userUpdated:
            return AuthEvent(
              type: AuthEventType.userUpdated,
              identity: identity,
            );
          case AuthChangeEvent.passwordRecovery:
            return AuthEvent(
              type: AuthEventType.passwordRecovery,
              identity: identity,
              message: 'Set a new password to finish recovering your account.',
            );
          default:
            return AuthEvent(
              type: AuthEventType.initialSession,
              identity: identity,
            );
        }
      });

  @override
  Future<AuthIdentity?> restoreSession() async {
    final session = await _service.refreshSessionIfNeeded();
    final user = session?.user ?? _service.currentUser;
    if (session == null || user == null) return null;
    if (_service.isSessionExpired) {
      await _service.signOut();
      return null;
    }
    return _toIdentity(user, session);
  }

  @override
  Future<AuthIdentity?> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final res = await _service.signUpWithEmail(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
      areaColony: areaColony,
      role: role,
    );
    final user = res.user ?? res.session?.user;
    if (user == null) return null;
    // Supabase obfuscates duplicate emails when confirm-email is enabled by
    // returning a user with an empty identities list and no session.
    if (res.session == null &&
        user.identities != null &&
        user.identities!.isEmpty) {
      throw const AuthException(
        'An account with this email already exists.',
        statusCode: '422',
        code: 'user_already_exists',
      );
    }
    return _toIdentity(user, res.session);
  }

  @override
  Future<AuthIdentity?> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final res = await _service.signInWithEmail(
      email: email,
      password: password,
    );
    final user = res.user ?? res.session?.user;
    if (user == null) return null;
    return _toIdentity(user, res.session);
  }

  @override
  Future<void> sendPasswordlessEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) {
    return _service.sendPasswordlessEmailOtp(
      email: email,
      shouldCreateUser: shouldCreateUser,
      data: data,
    );
  }

  @override
  Future<AuthIdentity?> verifyEmailOtp({
    required String email,
    required String token,
    required EmailOtpPurpose purpose,
  }) async {
    final otpType = purpose == EmailOtpPurpose.signup
        ? OtpType.signup
        : purpose == EmailOtpPurpose.recovery
            ? OtpType.recovery
            : OtpType.email;
    final res = await _service.verifyEmailOtp(
      email: email,
      token: token,
      type: otpType,
    );
    final user = res.user ?? res.session?.user;
    if (user == null) return null;
    return _toIdentity(user, res.session);
  }

  @override
  Future<void> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    if (purpose == EmailOtpPurpose.login) {
      await _service.sendPasswordlessEmailOtp(
        email: email,
        shouldCreateUser: true,
      );
      return;
    }
    final type = purpose == EmailOtpPurpose.recovery
        ? OtpType.recovery
        : OtpType.signup;
    if (purpose == EmailOtpPurpose.recovery) {
      await _service.sendPasswordResetOtp(email);
    } else {
      await _service.resendEmailOtp(email: email, type: type);
    }
  }

  @override
  Future<void> sendPasswordReset(String email) {
    return _service.sendPasswordResetOtp(email);
  }

  @override
  Future<AuthIdentity?> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    final res = await _service.verifyRecoveryOtpAndSetPassword(
      email: email,
      token: token,
      newPassword: newPassword,
    );
    final user = res.user ?? _service.currentUser;
    if (user == null) return null;
    return _toIdentity(user, _service.currentSession);
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    await _service.updatePassword(newPassword);
  }

  @override
  Future<bool> checkIsAdmin() => _service.checkIsAdmin();

  @override
  Future<void> signOut() => _service.signOut();

  @override
  Future<Map<String, dynamic>?> fetchMyProfile() => _service.fetchMyProfile();

  @override
  Future<void> upsertProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) {
    return _service.upsertProfile(
      fullName: fullName,
      email: email,
      phone: phone,
      areaColony: areaColony,
      role: role,
      emailVerified: emailVerified,
    );
  }
}

/// Abstract authentication strategy used by `PurchoonyRepository`.
abstract class AuthDataSource {
  AuthMode get mode;
  AuthIdentity? get currentIdentity;
  bool get hasActiveSession;
  bool get isSessionExpired;
  Stream<AuthEvent> get authEvents;

  Future<AuthIdentity?> restoreSession();

  Future<AuthOperationResult> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  });

  Future<AuthOperationResult> signInWithPassword({
    required String email,
    required String password,
  });

  Future<AuthOperationResult> sendEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  });

  Future<AuthOperationResult> verifyEmailOtp({
    required String email,
    required String code,
    required EmailOtpPurpose purpose,
  });

  Future<AuthOperationResult> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  });

  Future<AuthOperationResult> sendPasswordReset(String email);

  Future<AuthOperationResult> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<AuthOperationResult> updatePassword(String newPassword);

  Future<bool> checkIsAdmin();

  Future<void> signOut();

  Future<Map<String, dynamic>?> fetchVerifiedProfile();

  Future<void> upsertNonAdminProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  });

  void dispose();
}

/// Passwordless Supabase Email OTP authentication data source.
/// Enforces cooldown/rate-limit protection, strict OTP validation (no `123456`
/// demo bypass), session expiration checks, and server-authoritative profiles.
class SupabaseAuthDataSource implements AuthDataSource {
  SupabaseAuthDataSource({
    SupabaseAuthGateway? gateway,
    this.resendCooldown = const Duration(seconds: 60),
    DateTime Function()? nowUtc,
    void Function(String message)? logDiagnostic,
  })  : _gateway = gateway ?? LiveSupabaseAuthGateway(),
        _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
        _logDiagnostic = logDiagnostic ?? debugPrint;

  final SupabaseAuthGateway _gateway;
  final Duration resendCooldown;
  final DateTime Function() _nowUtc;
  final void Function(String message) _logDiagnostic;
  final Map<String, DateTime> _lastOtpSentByEmail = {};

  @override
  AuthMode get mode => AuthMode.supabaseAuth;

  @override
  AuthIdentity? get currentIdentity => _gateway.currentIdentity;

  @override
  bool get hasActiveSession =>
      _gateway.currentIdentity != null && !_gateway.isSessionExpired;

  @override
  bool get isSessionExpired => _gateway.isSessionExpired;

  @override
  Stream<AuthEvent> get authEvents => _gateway.authEvents;

  int? _remainingCooldownSeconds(String normalizedEmail) {
    final lastSent = _lastOtpSentByEmail[normalizedEmail];
    if (lastSent == null) return null;
    final elapsed = _nowUtc().difference(lastSent);
    final remaining = resendCooldown - elapsed;
    if (remaining.inSeconds <= 0) return null;
    return remaining.inSeconds;
  }

  /// Blocks self-registration as `admin` on the client side as defense in depth
  /// (server-side triggers and RLS also enforce this).
  Map<String, dynamic>? _sanitizeSignUpMetadata(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final cleaned = Map<String, dynamic>.from(raw);
    final requestedRole = '${cleaned['role'] ?? ''}'.trim().toLowerCase();
    if (requestedRole == 'admin') {
      throw ArgumentError(
        'Admin accounts cannot be self-registered. Provision admins server-side.',
      );
    }
    if (requestedRole != 'customer' && requestedRole != 'shopkeeper') {
      cleaned['role'] = 'customer';
    } else {
      cleaned['role'] = requestedRole;
    }
    return cleaned;
  }

  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _supabaseKeyPattern = RegExp(
    r'sb_(?:publishable|secret)_[A-Za-z0-9_-]+',
    caseSensitive: false,
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._-]+',
    caseSensitive: false,
  );
  static final RegExp _sensitiveKvPattern = RegExp(
    r'(password|passwd|access_token|refresh_token|apikey|api_key|secret|client_secret|authorization)\s*[:=]\s*[^\s,;}\]]+',
    caseSensitive: false,
  );

  /// Scrubs tokens, passwords, and API keys before writing diagnostic logs.
  static String redactSensitive(String input) {
    return input
        .replaceAll(_jwtPattern, '[REDACTED_JWT]')
        .replaceAll(_supabaseKeyPattern, '[REDACTED_KEY]')
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAllMapped(
          _sensitiveKvPattern,
          (m) => '${m.group(1)}=[REDACTED]',
        );
  }

  String? _safeCodeTag(String? code, String? statusCode) {
    final parts = <String>[];
    if (statusCode != null && RegExp(r'^\d{3}$').hasMatch(statusCode.trim())) {
      parts.add('HTTP ${statusCode.trim()}');
    }
    if (code != null && RegExp(r'^[a-zA-Z0-9_.-]{2,48}$').hasMatch(code.trim())) {
      parts.add(code.trim());
    }
    return parts.isEmpty ? null : parts.join(', ');
  }

  void _logAuthError(String operation, Object error) {
    String? statusCode;
    String? code;
    String message;
    if (error is AuthException) {
      statusCode = error.statusCode;
      code = error.code;
      message = error.message;
    } else if (error is ArgumentError) {
      message = error.message?.toString() ?? error.toString();
    } else {
      message = error.toString();
    }

    final safeMsg = redactSensitive(message);
    final safeCode = code == null ? 'none' : redactSensitive(code);
    final safeStatus = statusCode == null ? 'none' : redactSensitive(statusCode);
    _logDiagnostic(
      '[PurchoonyAuth][$operation] type=${error.runtimeType} '
      'statusCode=$safeStatus code=$safeCode message=$safeMsg',
    );
  }

  bool _isNetworkError(Object error, String lower) {
    final isRetryableFetch =
        error.runtimeType.toString().toLowerCase().contains('retryablefetch');
    return error is TimeoutException ||
        isRetryableFetch ||
        lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('handshakeexception') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('connection closed') ||
        lower.contains('connection timed out') ||
        lower.contains('software caused connection abort') ||
        lower.contains('broken pipe') ||
        lower.contains('timed out') ||
        lower.contains('failed to fetch') ||
        lower.contains('xmlhttprequest') ||
        lower.contains('network');
  }

  AuthOperationResult _mapPasswordAuthError(
    Object error, {
    required String fallback,
    required String operation,
  }) {
    final statusCode = error is AuthException ? error.statusCode?.trim() : null;
    final code = error is AuthException ? error.code?.trim().toLowerCase() : null;
    final message = error is AuthException ? error.message : error.toString();
    final lower = '${code ?? ''} $message ${error.toString()}'.toLowerCase();
    final tag = _safeCodeTag(code, statusCode);
    final tagSuffix = tag == null ? '' : ' ($tag)';

    if (error is ArgumentError) {
      return AuthOperationResult(
        success: false,
        message: redactSensitive(error.message?.toString() ?? fallback),
      );
    }
    if (statusCode == '429' ||
        code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        lower.contains('for security purposes, you can only request')) {
      return const AuthOperationResult(
        success: false,
        isRateLimited: true,
        message: 'Too many attempts. Please wait a minute before trying again.',
      );
    }
    if (_isNetworkError(error, lower)) {
      return const AuthOperationResult(
        success: false,
        message:
            'Unable to reach the authentication server. Check your internet connection and try again.',
      );
    }

    if (operation == 'signInWithPassword') {
      if (code == 'email_not_confirmed' ||
          lower.contains('email not confirmed')) {
        return const AuthOperationResult(
          success: false,
          requiresOtp: true,
          requiresEmailVerification: true,
          message:
              'Please verify your email address with the 6-digit code sent during registration.',
        );
      }
      if (code == 'invalid_credentials' ||
          lower.contains('invalid login credentials') ||
          lower.contains('invalid credentials')) {
        return const AuthOperationResult(
          success: false,
          message:
              'Incorrect email or password. Use Forgot Password if you previously signed in with Email OTP.',
        );
      }
      if (code == 'user_banned' || lower.contains('user is banned')) {
        return const AuthOperationResult(
          success: false,
          message: 'This account is currently disabled.',
        );
      }
    }

    if (operation == 'signUpWithPassword') {
      if (code == 'user_already_exists' ||
          code == 'email_exists' ||
          lower.contains('already registered') ||
          lower.contains('already exists')) {
        return const AuthOperationResult(
          success: false,
          message:
              'An account with this email already exists. Please sign in or use Forgot Password.',
        );
      }
      if (code == 'weak_password' || lower.contains('weak password')) {
        return const AuthOperationResult(
          success: false,
          message:
              'Password is too weak. Use at least 8 characters with uppercase, lowercase, and a number.',
        );
      }
      if (code == 'email_address_invalid' ||
          (code == 'validation_failed' && lower.contains('email')) ||
          lower.contains('invalid email') ||
          lower.contains('unable to validate email')) {
        return const AuthOperationResult(
          success: false,
          message: 'Enter a valid email address.',
        );
      }
      if (lower.contains('error sending confirmation email') ||
          lower.contains('smtp') ||
          lower.contains('mailer') ||
          lower.contains('email delivery')) {
        return AuthOperationResult(
          success: false,
          message:
              'Account could not send verification email$tagSuffix. Check Supabase SMTP settings and try again.',
        );
      }
    }

    if (operation == 'updatePassword') {
      if (code == 'same_password' ||
          lower.contains('new password should be different')) {
        return const AuthOperationResult(
          success: false,
          message: 'Choose a new password different from your current password.',
        );
      }
      if (code == 'weak_password' || lower.contains('weak password')) {
        return const AuthOperationResult(
          success: false,
          message:
              'Password is too weak. Use at least 8 characters with uppercase, lowercase, and a number.',
        );
      }
      if (lower.contains('session') &&
          (lower.contains('missing') || lower.contains('expired'))) {
        return const AuthOperationResult(
          success: false,
          isSessionExpired: true,
          message:
              'Your recovery session has expired. Request a fresh password reset email.',
        );
      }
    }

    if (error is AuthException) {
      return AuthOperationResult(
        success: false,
        message: redactSensitive(error.message),
      );
    }
    return AuthOperationResult(success: false, message: fallback);
  }

  AuthOperationResult _mapError(
    Object error, {
    required String fallback,
    bool isSendOtpOperation = false,
  }) {
    final statusCode = error is AuthException ? error.statusCode?.trim() : null;
    final code = error is AuthException ? error.code?.trim().toLowerCase() : null;
    final message = error is AuthException ? error.message : error.toString();
    final lower = '${code ?? ''} $message ${error.toString()}'.toLowerCase();
    final tag = _safeCodeTag(code, statusCode);
    final tagSuffix = tag == null ? '' : ' ($tag)';

    if (error is ArgumentError) {
      return AuthOperationResult(
        success: false,
        message: redactSensitive(error.message?.toString() ?? fallback),
      );
    }

    // 1. Rate limiting (client-side cooldown is checked before the call).
    if (statusCode == '429' ||
        code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        code == 'email_send_rate_limit' ||
        lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        lower.contains('429') ||
        lower.contains('for security purposes, you can only request')) {
      return const AuthOperationResult(
        success: false,
        isRateLimited: true,
        message:
            'Too many OTP requests. Please wait a minute before trying again.',
      );
    }

    if (isSendOtpOperation) {
      // 2. Network / timeout / retryable fetch failures.
      if (_isNetworkError(error, lower)) {
        return const AuthOperationResult(
          success: false,
          message:
              'Unable to reach the authentication server. Check your internet connection and try again.',
        );
      }

      // 3. Invalid email address (check before any generic "invalid" rule).
      if (code == 'email_address_invalid' ||
          (code == 'validation_failed' && lower.contains('email')) ||
          lower.contains('unable to validate email') ||
          lower.contains('invalid email') ||
          lower.contains('is not a valid email') ||
          lower.contains('malformed email') ||
          (lower.contains('email address') && lower.contains('invalid'))) {
        return const AuthOperationResult(
          success: false,
          message:
              'Enter a valid email address that can receive verification codes.',
        );
      }

      // 4. SMTP / email delivery errors.
      if (lower.contains('email address not authorized') ||
          (lower.contains('not authorized') && lower.contains('email'))) {
        return AuthOperationResult(
          success: false,
          message:
              'Email delivery is restricted for this recipient$tagSuffix. Configure a custom SMTP provider in Supabase Auth.',
        );
      }
      if (lower.contains('error sending confirmation email') ||
          lower.contains('error sending magic link') ||
          lower.contains('error sending recovery email') ||
          lower.contains('error sending invite') ||
          lower.contains('error sending email') ||
          lower.contains('failed to send email') ||
          lower.contains('could not send email') ||
          lower.contains('email delivery') ||
          lower.contains('smtp') ||
          lower.contains('mailer') ||
          lower.contains('mail server') ||
          lower.contains('535 ') ||
          lower.contains('550 ') ||
          (code == 'unexpected_failure' &&
              (statusCode == '500' || statusCode == '502' || statusCode == '503')) ||
          ((statusCode == '500' || statusCode == '502' || statusCode == '503' || statusCode == '504') &&
              (lower.contains('email') || lower.contains('otp') || lower.contains('mail')))) {
        return AuthOperationResult(
          success: false,
          message:
              'The email service could not send the OTP$tagSuffix. Please try again later or check Supabase SMTP settings.',
        );
      }

      // 5. Supabase Auth / project configuration errors.
      if (code == 'email_provider_disabled' ||
          code == 'signup_disabled' ||
          code == 'provider_disabled' ||
          lower.contains('email logins are disabled') ||
          lower.contains('signups not allowed') ||
          lower.contains('signup is disabled') ||
          lower.contains('email provider is disabled')) {
        return AuthOperationResult(
          success: false,
          message:
              'Email OTP sign-in is disabled in Supabase Auth settings$tagSuffix. Enable the Email provider and signups.',
        );
      }
      if (error is AssertionError ||
          statusCode == '401' ||
          statusCode == '403' ||
          statusCode == '404' ||
          code == 'bad_jwt' ||
          lower.contains('invalid api key') ||
          lower.contains('no api key') ||
          lower.contains('api key') ||
          lower.contains('invalid jwt') ||
          lower.contains('supabase.initialize') ||
          lower.contains('must initialize the supabase') ||
          lower.contains('not initialized') ||
          lower.contains('project not found') ||
          lower.contains('redirect')) {
        return AuthOperationResult(
          success: false,
          message:
              'Authentication service configuration error$tagSuffix. Verify the Supabase URL, publishable key, and Auth settings.',
        );
      }

      // 6. Other AuthException during send/resend: never label it "Invalid verification code".
      if (error is AuthException) {
        return AuthOperationResult(
          success: false,
          message: 'Could not send email OTP$tagSuffix. Please try again.',
        );
      }

      return AuthOperationResult(success: false, message: fallback);
    }

    // Existing OTP verification / session error mapping (preserved unchanged).
    if (lower.contains('otp_expired') ||
        lower.contains('token has expired') ||
        lower.contains('expired')) {
      return const AuthOperationResult(
        success: false,
        isSessionExpired: true,
        message:
            'Your OTP or session has expired. Please request a new 6-digit code.',
      );
    }
    if (lower.contains('invalid') || lower.contains('token')) {
      return const AuthOperationResult(
        success: false,
        message:
            'Invalid verification code. Enter the latest 6-digit OTP sent to your email.',
      );
    }
    if (lower.contains('network') || lower.contains('socketexception')) {
      return const AuthOperationResult(
        success: false,
        message:
            'Unable to reach authentication server. Check your internet connection.',
      );
    }
    if (error is AuthException) {
      return AuthOperationResult(
        success: false,
        message: redactSensitive(error.message),
      );
    }
    return AuthOperationResult(success: false, message: fallback);
  }

  @override
  Future<AuthIdentity?> restoreSession() async {
    try {
      return await _gateway.restoreSession();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthOperationResult> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidAuthEmail(normalizedEmail)) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter a valid email address.',
      );
    }
    final pwdError = validateAuthPasswordStrength(password);
    if (pwdError != null) {
      return AuthOperationResult(success: false, message: pwdError);
    }
    final remaining = _remainingCooldownSeconds(normalizedEmail);
    if (remaining != null) {
      return AuthOperationResult(
        success: false,
        isRateLimited: true,
        retryAfterSeconds: remaining,
        message: 'Please wait ${remaining}s before trying again.',
      );
    }

    try {
      final identity = await _gateway.signUpWithPassword(
        email: normalizedEmail,
        password: password,
        fullName: fullName.trim(),
        phone: phone.trim(),
        areaColony: areaColony.trim(),
        role: role,
      );
      if (identity == null) {
        return const AuthOperationResult(
          success: false,
          message: 'Could not create your account. Please try again.',
        );
      }
      _lastOtpSentByEmail[normalizedEmail] = _nowUtc();
      if (!identity.emailVerified) {
        return AuthOperationResult(
          success: true,
          requiresOtp: true,
          requiresEmailVerification: true,
          identity: identity,
          message:
              'Account created! Enter the 6-digit verification code sent to $normalizedEmail.',
        );
      }
      return AuthOperationResult(
        success: true,
        requiresOtp: false,
        identity: identity,
        message: 'Account created and verified.',
      );
    } catch (e) {
      _logAuthError('signUpWithPassword', e);
      return _mapPasswordAuthError(
        e,
        fallback: 'Could not create your account. Please try again.',
        operation: 'signUpWithPassword',
      );
    }
  }

  @override
  Future<AuthOperationResult> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidAuthEmail(normalizedEmail)) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter a valid email address.',
      );
    }
    if (password.isEmpty) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter your password.',
      );
    }

    try {
      final identity = await _gateway.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      if (identity == null) {
        return const AuthOperationResult(
          success: false,
          message: 'Sign-in did not return an active session. Please try again.',
        );
      }
      if (!identity.emailVerified) {
        return AuthOperationResult(
          success: false,
          requiresOtp: true,
          requiresEmailVerification: true,
          identity: identity,
          message:
              'Please verify your email address ($normalizedEmail) before signing in.',
        );
      }
      return AuthOperationResult(success: true, identity: identity);
    } catch (e) {
      _logAuthError('signInWithPassword', e);
      return _mapPasswordAuthError(
        e,
        fallback: 'Could not sign in. Please check your credentials and try again.',
        operation: 'signInWithPassword',
      );
    }
  }

  @override
  Future<AuthOperationResult> sendEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!normalizedEmail.contains('@') || !normalizedEmail.contains('.')) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter a valid email address.',
      );
    }
    final remaining = _remainingCooldownSeconds(normalizedEmail);
    if (remaining != null) {
      return AuthOperationResult(
        success: false,
        isRateLimited: true,
        retryAfterSeconds: remaining,
        message: 'Please wait ${remaining}s before requesting another OTP.',
      );
    }

    try {
      final sanitizedData = _sanitizeSignUpMetadata(data);
      await _gateway.sendPasswordlessEmailOtp(
        email: normalizedEmail,
        shouldCreateUser: shouldCreateUser,
        data: sanitizedData,
      );
      _lastOtpSentByEmail[normalizedEmail] = _nowUtc();
      return AuthOperationResult(
        success: true,
        requiresOtp: true,
        message: 'A 6-digit verification code was sent to $normalizedEmail.',
      );
    } catch (e) {
      _logAuthError('sendEmailOtp', e);
      return _mapError(
        e,
        fallback: 'Could not send email OTP. Please try again.',
        isSendOtpOperation: true,
      );
    }
  }

  @override
  Future<AuthOperationResult> verifyEmailOtp({
    required String email,
    required String code,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final token = code.trim();
    if (token.length != 6 || !RegExp(r'^\d{6}$').hasMatch(token)) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter the 6-digit numeric OTP sent to your email.',
      );
    }

    try {
      final identity = await _gateway.verifyEmailOtp(
        email: normalizedEmail,
        token: token,
        purpose: purpose,
      );
      if (identity == null) {
        return const AuthOperationResult(
          success: false,
          message:
              'Verification did not return an active session. Request a fresh OTP.',
        );
      }
      return AuthOperationResult(success: true, identity: identity);
    } catch (e) {
      _logAuthError('verifyEmailOtp', e);
      return _mapError(
        e,
        fallback: 'Invalid or expired OTP code. Please try again.',
      );
    }
  }

  @override
  Future<AuthOperationResult> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final remaining = _remainingCooldownSeconds(normalizedEmail);
    if (remaining != null) {
      return AuthOperationResult(
        success: false,
        isRateLimited: true,
        retryAfterSeconds: remaining,
        message: 'Please wait ${remaining}s before resending OTP.',
      );
    }

    try {
      await _gateway.resendEmailOtp(email: normalizedEmail, purpose: purpose);
      _lastOtpSentByEmail[normalizedEmail] = _nowUtc();
      return AuthOperationResult(
        success: true,
        requiresOtp: true,
        message: 'A new 6-digit OTP was sent to $normalizedEmail.',
      );
    } catch (e) {
      _logAuthError('resendEmailOtp', e);
      return _mapError(
        e,
        fallback: 'Could not resend OTP. Please try again.',
        isSendOtpOperation: true,
      );
    }
  }

  @override
  Future<AuthOperationResult> sendPasswordReset(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!isValidAuthEmail(normalizedEmail)) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter a valid registered email address.',
      );
    }
    final remaining = _remainingCooldownSeconds(normalizedEmail);
    if (remaining != null) {
      return AuthOperationResult(
        success: false,
        isRateLimited: true,
        retryAfterSeconds: remaining,
        message: 'Please wait ${remaining}s before requesting another reset email.',
      );
    }
    try {
      await _gateway.sendPasswordReset(normalizedEmail);
      _lastOtpSentByEmail[normalizedEmail] = _nowUtc();
      return AuthOperationResult(
        success: true,
        requiresOtp: true,
        message:
            'Password reset instructions sent to $normalizedEmail. Follow the link or enter the 6-digit recovery code from your email.',
      );
    } catch (e) {
      _logAuthError('sendPasswordReset', e);
      return _mapError(
        e,
        fallback: 'Could not send password reset email. Please try again.',
        isSendOtpOperation: true,
      );
    }
  }

  @override
  Future<AuthOperationResult> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final token = code.trim();
    if (token.length != 6 || !RegExp(r'^\d{6}$').hasMatch(token)) {
      return const AuthOperationResult(
        success: false,
        message: 'Enter the 6-digit numeric recovery code sent to your email.',
      );
    }
    final pwdError = validateAuthPasswordStrength(newPassword);
    if (pwdError != null) {
      return AuthOperationResult(success: false, message: pwdError);
    }
    try {
      final identity = await _gateway.verifyRecoveryOtpAndSetPassword(
        email: normalizedEmail,
        token: token,
        newPassword: newPassword,
      );
      return AuthOperationResult(
        success: true,
        identity: identity,
        message: 'Password updated! Please sign in with your new password.',
      );
    } catch (e) {
      _logAuthError('verifyRecoveryOtpAndSetPassword', e);
      return _mapError(
        e,
        fallback: 'Could not reset password. Request a fresh recovery code.',
      );
    }
  }

  @override
  Future<AuthOperationResult> updatePassword(String newPassword) async {
    final pwdError = validateAuthPasswordStrength(newPassword);
    if (pwdError != null) {
      return AuthOperationResult(success: false, message: pwdError);
    }
    try {
      await _gateway.updatePassword(newPassword);
      return const AuthOperationResult(
        success: true,
        message: 'Password updated! Please sign in with your new password.',
      );
    } catch (e) {
      _logAuthError('updatePassword', e);
      return _mapPasswordAuthError(
        e,
        fallback: 'Could not update password. Request a fresh reset email.',
        operation: 'updatePassword',
      );
    }
  }

  @override
  Future<bool> checkIsAdmin() async {
    try {
      return await _gateway.checkIsAdmin();
    } catch (e) {
      _logAuthError('checkIsAdmin', e);
      return false;
    }
  }

  @override
  Future<void> signOut() async {
    await _gateway.signOut();
  }

  @override
  Future<Map<String, dynamic>?> fetchVerifiedProfile() =>
      _gateway.fetchMyProfile();

  @override
  Future<void> upsertNonAdminProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) {
    return _gateway.upsertProfile(
      fullName: fullName,
      email: email,
      phone: phone,
      areaColony: areaColony,
      role: role,
      emailVerified: emailVerified,
    );
  }

  @override
  void dispose() {}
}

/// Development-only local demo authentication data source.
/// Keeps demo OTP (`123456`) strictly isolated from `SupabaseAuthDataSource`.
class LocalDemoAuthDataSource implements AuthDataSource {
  LocalDemoAuthDataSource({this.demoOtp = '123456'});

  final String demoOtp;
  final StreamController<AuthEvent> _events =
      StreamController<AuthEvent>.broadcast();
  final Map<String, String> _pendingOtpByEmail = {};
  AuthIdentity? _currentIdentity;

  @override
  AuthMode get mode => AuthMode.localDemo;

  @override
  AuthIdentity? get currentIdentity => _currentIdentity;

  @override
  bool get hasActiveSession => _currentIdentity != null;

  @override
  bool get isSessionExpired => false;

  @override
  Stream<AuthEvent> get authEvents => _events.stream;

  void setActiveDemoIdentity(AuthIdentity? identity) {
    _currentIdentity = identity;
    if (identity == null) {
      _events.add(const AuthEvent(type: AuthEventType.signedOut));
    } else {
      _events.add(AuthEvent(type: AuthEventType.signedIn, identity: identity));
    }
  }

  @override
  Future<AuthIdentity?> restoreSession() async => _currentIdentity;

  @override
  Future<AuthOperationResult> sendEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    _pendingOtpByEmail[normalizedEmail] = demoOtp;
    return AuthOperationResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: demoOtp,
      message: 'Demo OTP sent to $normalizedEmail.',
    );
  }

  @override
  Future<AuthOperationResult> verifyEmailOtp({
    required String email,
    required String code,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final token = code.trim();
    final expected = _pendingOtpByEmail[normalizedEmail] ?? demoOtp;
    if (token != expected && token != demoOtp) {
      return const AuthOperationResult(
        success: false,
        message: 'Invalid OTP code. Use demo OTP 123456.',
      );
    }
    _pendingOtpByEmail.remove(normalizedEmail);
    return const AuthOperationResult(success: true);
  }

  @override
  Future<AuthOperationResult> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    _pendingOtpByEmail[normalizedEmail] = demoOtp;
    return AuthOperationResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: demoOtp,
      message: 'Fresh demo OTP sent to $normalizedEmail.',
    );
  }

  @override
  Future<AuthOperationResult> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    _pendingOtpByEmail[normalizedEmail] = demoOtp;
    return AuthOperationResult(
      success: true,
      requiresOtp: true,
      requiresEmailVerification: true,
      demoOtpCode: demoOtp,
      message: 'Verification OTP sent to $normalizedEmail.',
    );
  }

  @override
  Future<AuthOperationResult> signInWithPassword({
    required String email,
    required String password,
  }) async {
    return const AuthOperationResult(
      success: false,
      message: 'Use local demo repository login in demo mode.',
    );
  }

  @override
  Future<AuthOperationResult> sendPasswordReset(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    _pendingOtpByEmail[normalizedEmail] = demoOtp;
    return AuthOperationResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: demoOtp,
      message: 'Demo recovery OTP sent to $normalizedEmail.',
    );
  }

  @override
  Future<AuthOperationResult> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    return const AuthOperationResult(
      success: true,
      message: 'Password updated! Please sign in with your new password.',
    );
  }

  @override
  Future<AuthOperationResult> updatePassword(String newPassword) async {
    return const AuthOperationResult(
      success: true,
      message: 'Password updated! Please sign in with your new password.',
    );
  }

  @override
  Future<bool> checkIsAdmin() async => false;

  @override
  Future<void> signOut() async {
    _currentIdentity = null;
    _events.add(const AuthEvent(type: AuthEventType.signedOut));
  }

  @override
  Future<Map<String, dynamic>?> fetchVerifiedProfile() async => null;

  @override
  Future<void> upsertNonAdminProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) async {}

  @override
  void dispose() {
    _events.close();
  }
}
