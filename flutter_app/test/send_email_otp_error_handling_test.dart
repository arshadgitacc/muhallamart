import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/auth_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ThrowingAuthGateway implements SupabaseAuthGateway {
  Object? sendError;
  Object? verifyError;

  @override
  AuthIdentity? get currentIdentity => null;

  @override
  bool get isSessionExpired => false;

  @override
  Stream<AuthEvent> get authEvents => const Stream<AuthEvent>.empty();

  @override
  Future<AuthIdentity?> restoreSession() async => null;

  @override
  Future<AuthIdentity?> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    if (sendError != null) throw sendError!;
    return null;
  }

  @override
  Future<AuthIdentity?> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (sendError != null) throw sendError!;
    return null;
  }

  @override
  Future<void> sendPasswordlessEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async {
    if (sendError != null) throw sendError!;
  }

  @override
  Future<AuthIdentity?> verifyEmailOtp({
    required String email,
    required String token,
    required EmailOtpPurpose purpose,
  }) async {
    if (verifyError != null) throw verifyError!;
    return null;
  }

  @override
  Future<void> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    if (sendError != null) throw sendError!;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    if (sendError != null) throw sendError!;
  }

  @override
  Future<AuthIdentity?> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    if (verifyError != null) throw verifyError!;
    return null;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    if (sendError != null) throw sendError!;
  }

  @override
  Future<bool> checkIsAdmin() async => false;

  @override
  Future<void> signOut() async {}

  @override
  Future<Map<String, dynamic>?> fetchMyProfile() async => null;

  @override
  Future<void> upsertProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) async {}
}

void main() {
  group('Send Email OTP diagnostics & error classification', () {
    late _ThrowingAuthGateway gateway;
    late List<String> logs;
    late SupabaseAuthDataSource auth;

    setUp(() {
      gateway = _ThrowingAuthGateway();
      logs = [];
      auth = SupabaseAuthDataSource(
        gateway: gateway,
        logDiagnostic: logs.add,
      );
    });

    test('distinguishes SMTP delivery failure and logs structured AuthException fields', () async {
      gateway.sendError = const AuthException(
        'Error sending confirmation email',
        statusCode: '500',
        code: 'unexpected_failure',
      );

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.message, contains('email service could not send the OTP'));
      expect(res.message, contains('HTTP 500'));
      expect(res.message, contains('unexpected_failure'));
      expect(res.message, isNot(contains('Invalid verification code')));
      expect(logs.single, contains('statusCode=500'));
      expect(logs.single, contains('code=unexpected_failure'));
      expect(logs.single, contains('Error sending confirmation email'));
    });

    test('distinguishes restricted recipient email delivery error', () async {
      gateway.sendError = const AuthException(
        'Email address not authorized',
        statusCode: '400',
        code: 'email_address_not_authorized',
      );

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.message, contains('Email delivery is restricted'));
      expect(res.message, contains('SMTP'));
    });

    test('distinguishes invalid email without blaming OTP verification code', () async {
      gateway.sendError = const AuthException(
        'Unable to validate email address: invalid format',
        statusCode: '400',
        code: 'validation_failed',
      );

      final res = await auth.sendEmailOtp(email: 'bad@email.x');
      expect(res.success, isFalse);
      expect(res.message, contains('valid email address'));
      expect(res.message, isNot(contains('Invalid verification code')));
    });

    test('distinguishes rate limit errors from status code and error code', () async {
      gateway.sendError = const AuthException(
        'For security purposes, you can only request this after 45 seconds.',
        statusCode: '429',
        code: 'over_email_send_rate_limit',
      );

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.isRateLimited, isTrue);
      expect(res.message, contains('Too many OTP requests'));
    });

    test('distinguishes network and timeout errors', () async {
      gateway.sendError = TimeoutException('Connection timed out');

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.message, contains('internet connection'));
    });

    test('distinguishes disabled email provider configuration error', () async {
      gateway.sendError = const AuthException(
        'Email logins are disabled',
        statusCode: '400',
        code: 'email_provider_disabled',
      );

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.message, contains('disabled in Supabase Auth settings'));
    });

    test('distinguishes invalid API key configuration error and redacts secrets in logs', () async {
      gateway.sendError = const AuthException(
        'Invalid API key apikey=sb_secret_supersecretvalue Bearer eyJhbGciOiJIUzI1NiJ9.abc.def',
        statusCode: '401',
        code: 'invalid_api_key',
      );

      final res = await auth.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.message, contains('configuration error'));
      expect(res.message, isNot(contains('Invalid verification code')));
      expect(res.message, isNot(contains('sb_secret_')));
      expect(res.message, isNot(contains('eyJ')));
      expect(logs.single, isNot(contains('sb_secret_supersecretvalue')));
      expect(logs.single, isNot(contains('eyJhbGciOiJIUzI1NiJ9.abc.def')));
      expect(logs.single, contains('[REDACTED'));
    });

    test('preserves existing invalid OTP verification error message', () async {
      gateway.verifyError = const AuthException(
        'Token has expired or is invalid',
        statusCode: '403',
        code: 'otp_expired',
      );

      final expired = await auth.verifyEmailOtp(
        email: 'user@example.com',
        code: '123456',
        purpose: EmailOtpPurpose.login,
      );
      expect(expired.success, isFalse);
      expect(expired.isSessionExpired, isTrue);

      gateway.verifyError = const AuthException(
        'Invalid OTP token',
        statusCode: '403',
        code: 'otp_invalid',
      );
      final invalid = await auth.verifyEmailOtp(
        email: 'user@example.com',
        code: '654321',
        purpose: EmailOtpPurpose.login,
      );
      expect(invalid.success, isFalse);
      expect(invalid.message, contains('Invalid verification code'));
    });

    test('resendEmailOtp logs and classifies SMTP error accurately', () async {
      gateway.sendError = const AuthException(
        'SMTP server rejected credentials 535',
        statusCode: '500',
        code: 'unexpected_failure',
      );

      final res = await auth.resendEmailOtp(
        email: 'user@example.com',
        purpose: EmailOtpPurpose.login,
      );
      expect(res.success, isFalse);
      expect(res.message, contains('email service could not send the OTP'));
      expect(logs.single, contains('[PurchoonyAuth][resendEmailOtp]'));
    });
  });
}
