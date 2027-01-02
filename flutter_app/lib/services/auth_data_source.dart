import 'dart:async';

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

enum AuthEventType {
  initialSession,
  signedIn,
  signedOut,
  tokenRefreshed,
  userUpdated,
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
    this.demoOtpCode,
    this.message,
    this.identity,
    this.isRateLimited = false,
    this.isSessionExpired = false,
    this.retryAfterSeconds,
  });

  final bool success;
  final bool requiresOtp;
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
      emailVerified: user.emailConfirmedAt != null || session != null,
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
  })  : _gateway = gateway ?? LiveSupabaseAuthGateway(),
        _nowUtc = nowUtc ?? (() => DateTime.now().toUtc());

  final SupabaseAuthGateway _gateway;
  final Duration resendCooldown;
  final DateTime Function() _nowUtc;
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

  AuthOperationResult _mapError(Object error, {required String fallback}) {
    final raw = error.toString();
    final lower = raw.toLowerCase();

    if (error is ArgumentError) {
      return AuthOperationResult(
        success: false,
        message: error.message?.toString() ?? fallback,
      );
    }
    if (lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        lower.contains('429') ||
        lower.contains('over_email_send_rate_limit')) {
      return const AuthOperationResult(
        success: false,
        isRateLimited: true,
        message:
            'Too many OTP requests. Please wait a minute before trying again.',
      );
    }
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
      return AuthOperationResult(success: false, message: error.message);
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
      return _mapError(e, fallback: 'Could not send email OTP. Please try again.');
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
      return _mapError(e, fallback: 'Could not resend OTP. Please try again.');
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
