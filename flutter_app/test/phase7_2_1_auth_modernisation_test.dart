import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/screens/auth_screen.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _UserEntry {
  _UserEntry({
    required this.id,
    required this.email,
    required this.password,
    required this.emailVerified,
    required this.role,
    required this.fullName,
    this.isAdminRpc = false,
  });

  final String id;
  final String email;
  String password;
  bool emailVerified;
  String role;
  String fullName;
  bool isAdminRpc;
}

class _Phase721FakeGateway implements SupabaseAuthGateway {
  final StreamController<AuthEvent> _events =
      StreamController<AuthEvent>.broadcast();
  final Map<String, _UserEntry> users = {};
  final Map<String, String> otpByEmail = {};

  AuthIdentity? _current;
  int sendOtpCalls = 0;
  int signInPasswordCalls = 0;
  int signUpPasswordCalls = 0;
  int sendResetCalls = 0;
  int updatePasswordCalls = 0;
  int checkIsAdminCalls = 0;
  EmailOtpPurpose? lastVerifyPurpose;
  String? lastUpdatedPassword;

  @override
  AuthIdentity? get currentIdentity => _current;

  @override
  bool get isSessionExpired => false;

  @override
  Stream<AuthEvent> get authEvents => _events.stream;

  void emitEvent(AuthEvent event) => _events.add(event);

  AuthIdentity _toIdentity(_UserEntry entry) => AuthIdentity(
        id: entry.id,
        email: entry.email,
        emailVerified: entry.emailVerified,
        source: AccountAuthSource.supabaseAuth,
        userMetadata: {
          'full_name': entry.fullName,
          'role': entry.role == 'admin' ? 'customer' : entry.role,
        },
        expiresAtEpochSeconds: DateTime.now()
                .toUtc()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      );

  @override
  Future<AuthIdentity?> restoreSession() async => _current;

  @override
  Future<AuthIdentity?> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    signUpPasswordCalls++;
    final key = email.trim().toLowerCase();
    if (users.containsKey(key)) {
      throw const AuthException(
        'User already registered',
        statusCode: '422',
        code: 'user_already_exists',
      );
    }
    final entry = _UserEntry(
      id: 'usr-${users.length + 1}',
      email: key,
      password: password,
      emailVerified: false,
      role: role == UserRole.shopkeeper ? 'shopkeeper' : 'customer',
      fullName: fullName,
    );
    users[key] = entry;
    otpByEmail[key] = '654321';
    return _toIdentity(entry);
  }

  @override
  Future<AuthIdentity?> signInWithPassword({
    required String email,
    required String password,
  }) async {
    signInPasswordCalls++;
    final key = email.trim().toLowerCase();
    final entry = users[key];
    if (entry == null || entry.password != password) {
      throw const AuthException(
        'Invalid login credentials',
        statusCode: '400',
        code: 'invalid_credentials',
      );
    }
    if (!entry.emailVerified) {
      throw const AuthException(
        'Email not confirmed',
        statusCode: '400',
        code: 'email_not_confirmed',
      );
    }
    _current = _toIdentity(entry);
    _events.add(AuthEvent(type: AuthEventType.signedIn, identity: _current));
    return _current;
  }

  @override
  Future<void> sendPasswordlessEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async {
    sendOtpCalls++;
  }

  @override
  Future<AuthIdentity?> verifyEmailOtp({
    required String email,
    required String token,
    required EmailOtpPurpose purpose,
  }) async {
    lastVerifyPurpose = purpose;
    final key = email.trim().toLowerCase();
    final expected = otpByEmail[key];
    final entry = users[key];
    if (entry == null || expected == null || token != expected) {
      throw const AuthException(
        'Token has expired or is invalid',
        statusCode: '403',
        code: 'otp_expired',
      );
    }
    entry.emailVerified = true;
    otpByEmail.remove(key);
    _current = _toIdentity(entry);
    return _current;
  }

  @override
  Future<void> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    otpByEmail[email.trim().toLowerCase()] = '654321';
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    sendResetCalls++;
    otpByEmail[email.trim().toLowerCase()] = '778899';
  }

  @override
  Future<AuthIdentity?> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    final key = email.trim().toLowerCase();
    if (otpByEmail[key] != token || !users.containsKey(key)) {
      throw const AuthException(
        'Invalid recovery token',
        statusCode: '403',
        code: 'otp_expired',
      );
    }
    users[key]!.password = newPassword;
    otpByEmail.remove(key);
    _current = _toIdentity(users[key]!);
    return _current;
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    updatePasswordCalls++;
    lastUpdatedPassword = newPassword;
    final current = _current;
    if (current != null && users.containsKey(current.email)) {
      users[current.email]!.password = newPassword;
    }
  }

  @override
  Future<bool> checkIsAdmin() async {
    checkIsAdminCalls++;
    final current = _current;
    if (current == null) return false;
    return users[current.email]?.isAdminRpc ?? false;
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _events.add(const AuthEvent(type: AuthEventType.signedOut));
  }

  @override
  Future<Map<String, dynamic>?> fetchMyProfile() async {
    final current = _current;
    if (current == null) return null;
    final entry = users[current.email];
    if (entry == null) return null;
    return {
      'id': entry.id,
      'email': entry.email,
      'full_name': entry.fullName,
      'phone': '+919876543210',
      'area_colony': 'Indiranagar',
      'role': entry.role,
      'email_verified': entry.emailVerified,
    };
  }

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

class _StubCatalogDataSource implements CatalogDataSource {
  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async =>
      const CatalogPageResult(
        items: [],
        totalCount: 0,
        hasMore: false,
        fromLiveSource: true,
      );

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async => null;
}

PurchoonyRepository _makeSupabaseRepo(_Phase721FakeGateway gateway) {
  return PurchoonyRepository(
    operationalDataSource:
        LocalOperationalDataSource(store: InMemoryKeyValueStore()),
    catalogDataSource: _StubCatalogDataSource(),
    authDataSource: SupabaseAuthDataSource(gateway: gateway),
    authMode: AuthMode.supabaseAuth,
    autoLoadLiveCatalog: false,
  );
}

void main() {
  group('Phase 7.2.1 — Email/Password Auth, Role Portals & Recovery', () {
    test('password strength validation enforces length, upper, lower, digit',
        () {
      expect(validateAuthPasswordStrength('short1A'), isNotNull);
      expect(validateAuthPasswordStrength('alllowercase1'), isNotNull);
      expect(validateAuthPasswordStrength('ALLUPPERCASE1'), isNotNull);
      expect(validateAuthPasswordStrength('NoNumbersHere'), isNotNull);
      expect(validateAuthPasswordStrength('StrongPass1'), isNull);
    });

    test(
        'Customer registration uses signUp + OTP verification (OtpType.signup)',
        () async {
      final gateway = _Phase721FakeGateway();
      final repo = _makeSupabaseRepo(gateway);
      await repo.initialize();

      final signUp = await repo.signUpWithEmail(
        email: 'anita@example.com',
        password: 'Password1',
        fullName: 'Anita Verma',
        phone: '+919876543210',
        areaColony: 'Koramangala',
        role: UserRole.customer,
      );
      expect(signUp.success, isTrue);
      expect(signUp.requiresOtp, isTrue);
      expect(gateway.signUpPasswordCalls, 1);
      expect(gateway.sendOtpCalls, 0);
      expect(repo.isSignedIn, isFalse);

      // Login blocked until email verified
      final unverifiedLogin = await repo.loginWithEmail(
        email: 'anita@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.customer,
      );
      expect(unverifiedLogin.success, isFalse);
      expect(unverifiedLogin.requiresEmailVerification, isTrue);

      // Verify OTP with signup purpose completes profile & logs in
      final verified = await repo.verifyEmailOtp(
        email: 'anita@example.com',
        code: '654321',
        purpose: EmailOtpPurpose.signup,
      );
      expect(verified.success, isTrue);
      expect(gateway.lastVerifyPurpose, EmailOtpPurpose.signup);
      expect(repo.isSignedIn, isTrue);
      expect(repo.activeRole, UserRole.customer);
      expect(repo.canAccessAdminPanel, isFalse);
      expect(repo.canSwitchRole, isFalse);

      repo.dispose();
    });

    test(
        'Shopkeeper registration keeps shop pending approval (never auto-approves)',
        () async {
      final gateway = _Phase721FakeGateway();
      final repo = _makeSupabaseRepo(gateway);
      await repo.initialize();

      final signUp = await repo.signUpWithEmail(
        email: 'shop@example.com',
        password: 'Password1',
        fullName: 'Suresh Nair',
        phone: '+919900112233',
        areaColony: 'HSR Layout',
        role: UserRole.shopkeeper,
      );
      expect(signUp.success, isTrue);
      final verified = await repo.verifyEmailOtp(
        email: 'shop@example.com',
        code: '654321',
        purpose: EmailOtpPurpose.signup,
      );
      expect(verified.success, isTrue);
      expect(repo.activeRole, UserRole.shopkeeper);
      expect(repo.isOwnedShopApproved, isFalse);
      expect(repo.canAccessAdminPanel, isFalse);

      // Cross-role login check blocks Customer portal login
      await repo.signOut();
      final wrongPortal = await repo.loginWithEmail(
        email: 'shop@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.customer,
      );
      expect(wrongPortal.success, isFalse);
      expect(repo.isSignedIn, isFalse);

      // Normal password login never calls signInWithOtp
      final okLogin = await repo.loginWithEmail(
        email: 'shop@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.shopkeeper,
      );
      expect(okLogin.success, isTrue);
      expect(gateway.signInPasswordCalls, greaterThan(0));
      expect(gateway.sendOtpCalls, 0);

      repo.dispose();
    });

    test(
        'Admin approval links a Supabase shopkeeper to their shop after restart',
        () async {
      final gateway = _Phase721FakeGateway();
      final store = InMemoryKeyValueStore();
      PurchoonyRepository makeRepo() => PurchoonyRepository(
            operationalDataSource: LocalOperationalDataSource(store: store),
            catalogDataSource: _StubCatalogDataSource(),
            authDataSource: SupabaseAuthDataSource(gateway: gateway),
            authMode: AuthMode.supabaseAuth,
            autoLoadLiveCatalog: false,
          );

      final repo = makeRepo();
      await repo.initialize();
      final signup = await repo.signUpWithEmail(
        email: 'approved-shop@example.com',
        password: 'Password1',
        fullName: 'Shop Owner',
        phone: '+919900112233',
        areaColony: 'HSR Layout',
        role: UserRole.shopkeeper,
      );
      expect(signup.requiresOtp, isTrue);
      final verified = await repo.verifyEmailOtp(
        email: 'approved-shop@example.com',
        code: '654321',
        purpose: EmailOtpPurpose.signup,
      );
      expect(verified.success, isTrue);

      final request = await repo.submitShopOnboardingRequest(
        shopName: 'Approved Test Kirana',
        ownerName: 'Shop Owner',
        phone: '+919900112233',
        streetLandmark: '1st Cross',
        area: 'HSR Layout',
        openTime: '7:00 AM',
        closeTime: '10:00 PM',
        minOrderAmount: 100,
        categories: const ['Dairy'],
      );
      await repo.signOut();

      gateway.users['admin@example.com'] = _UserEntry(
        id: 'usr-admin',
        email: 'admin@example.com',
        password: 'Password1',
        emailVerified: true,
        role: 'admin',
        fullName: 'Admin',
        isAdminRpc: true,
      );
      final adminLogin = await repo.loginWithEmail(
        email: 'admin@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.admin,
      );
      expect(adminLogin.success, isTrue);
      await repo.adminApproveShopRequest(request.id);
      expect(request.approvedShopId, isNotNull);
      final approvedShopId = request.approvedShopId;
      await repo.flushPersistence();
      await repo.signOut();
      repo.dispose();

      final restartedRepo = makeRepo();
      await restartedRepo.initialize();
      final shopkeeperLogin = await restartedRepo.loginWithEmail(
        email: 'approved-shop@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.shopkeeper,
      );

      expect(shopkeeperLogin.success, isTrue);
      expect(restartedRepo.isOwnedShopApproved, isTrue);
      expect(restartedRepo.ownedShopId, approvedShopId);

      restartedRepo.dispose();
    });

    test(
        'Admin login checks server-side is_admin() RPC and rejects customer/shopkeeper',
        () async {
      final gateway = _Phase721FakeGateway();
      gateway.users['cust@example.com'] = _UserEntry(
        id: 'u-cust',
        email: 'cust@example.com',
        password: 'Password1',
        emailVerified: true,
        role: 'customer',
        fullName: 'Customer',
      );
      gateway.users['admin@example.com'] = _UserEntry(
        id: 'u-admin',
        email: 'admin@example.com',
        password: 'Password1',
        emailVerified: true,
        role:
            'customer', // Admin granted via user_roles / public.is_admin() RPC
        fullName: 'Super Admin',
        isAdminRpc: true,
      );

      final repo = _makeSupabaseRepo(gateway);
      await repo.initialize();

      // Customer rejected from Admin Login
      final rejected = await repo.loginWithEmail(
        email: 'cust@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.admin,
      );
      expect(rejected.success, isFalse);
      expect(rejected.message, contains('not authorised'));
      expect(repo.isSignedIn, isFalse);
      expect(repo.canAccessAdminPanel, isFalse);

      // Authorized admin passes via checkIsAdmin() RPC
      final okAdmin = await repo.loginWithEmail(
        email: 'admin@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.admin,
      );
      expect(okAdmin.success, isTrue);
      expect(gateway.checkIsAdminCalls, greaterThan(0));
      expect(repo.canAccessAdminPanel, isTrue);
      expect(repo.canSwitchRole, isFalse);

      // Admin cannot use Customer Login portal accidentally
      await repo.signOut();
      final adminWrongPortal = await repo.loginWithEmail(
        email: 'admin@example.com',
        password: 'Password1',
        expectedLoginPortal: AppUserRole.customer,
      );
      expect(adminWrongPortal.success, isFalse);
      expect(adminWrongPortal.message, contains('Admin Login'));
      expect(repo.isSignedIn, isFalse);

      repo.dispose();
    });

    test(
        'Forgot password recovery OTP and passwordRecovery link event update password',
        () async {
      final gateway = _Phase721FakeGateway();
      gateway.users['legacy@example.com'] = _UserEntry(
        id: 'u-legacy',
        email: 'legacy@example.com',
        password: 'OldRandomPassword1',
        emailVerified: true,
        role: 'customer',
        fullName: 'Legacy User',
      );
      final repo = _makeSupabaseRepo(gateway);
      await repo.initialize();

      // 1. Recovery email + OTP flow
      final resetReq = await repo.sendForgotPasswordOtp('legacy@example.com');
      expect(resetReq.success, isTrue);
      expect(gateway.sendResetCalls, 1);

      final resetDone = await repo.resetPasswordWithOtp(
        email: 'legacy@example.com',
        code: '778899',
        newPassword: 'NewPassword1',
      );
      expect(resetDone.success, isTrue);
      expect(repo.isSignedIn, isFalse);

      final loginNew = await repo.loginWithEmail(
        email: 'legacy@example.com',
        password: 'NewPassword1',
        expectedLoginPortal: AppUserRole.customer,
      );
      expect(loginNew.success, isTrue);

      // 2. Recovery link session event sets isPasswordRecoveryPending
      gateway.emitEvent(
        const AuthEvent(type: AuthEventType.passwordRecovery),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repo.isPasswordRecoveryPending, isTrue);

      final updateDone = await repo.completePasswordRecovery('UpdatedPass2');
      expect(updateDone.success, isTrue);
      expect(repo.isPasswordRecoveryPending, isFalse);
      expect(gateway.updatePasswordCalls, 1);
      expect(gateway.lastUpdatedPassword, 'UpdatedPass2');

      repo.dispose();
    });

    testWidgets(
        'AuthScreen shows 3 login portals with no OTP button and hides signup on Admin',
        (tester) async {
      final gateway = _Phase721FakeGateway();
      final repo = _makeSupabaseRepo(gateway);
      await repo.initialize();

      await tester.pumpWidget(
        MaterialApp(home: AuthScreen(repo: repo)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Customer'), findsOneWidget);
      expect(find.text('Shopkeeper'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('Customer Login'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Send Email OTP'), findsNothing);
      expect(find.text('Sign in with Email OTP'), findsNothing);
      expect(find.text('Create Account'), findsOneWidget);

      // Selecting Admin hides public Create Account tab
      await tester.tap(find.text('Admin'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Login'), findsOneWidget);
      expect(find.text('Create Account'), findsNothing);

      // Returning to Customer shows Create Account; Sign Up has no Admin option
      await tester.tap(find.text('Customer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Password'), findsOneWidget);
      expect(find.text('Shop Owner'), findsOneWidget);
      expect(find.text('Admin'), findsNothing);

      repo.dispose();
    });
  });
}
