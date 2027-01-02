import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/purchoony_repository.dart';

class FakeSupabaseAuthGateway implements SupabaseAuthGateway {
  final StreamController<AuthEvent> _events =
      StreamController<AuthEvent>.broadcast();

  AuthIdentity? sessionIdentity;
  bool expired = false;
  String expectedOtp = '847291';
  bool shouldRateLimitNextSend = false;
  Map<String, dynamic>? backendProfile;
  Map<String, dynamic>? lastSentMetadata;
  bool? lastShouldCreateUser;
  bool rpcIsAdmin = false;
  int signOutCount = 0;

  @override
  AuthIdentity? get currentIdentity => sessionIdentity;

  @override
  bool get isSessionExpired => expired;

  @override
  Stream<AuthEvent> get authEvents => _events.stream;

  void emitEvent(AuthEvent event) => _events.add(event);

  @override
  Future<AuthIdentity?> restoreSession() async {
    if (sessionIdentity == null || expired) return null;
    return sessionIdentity;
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
    lastSentMetadata = {
      'full_name': fullName,
      'phone': phone,
      'area_colony': areaColony,
      'role': role == UserRole.shopkeeper ? 'shopkeeper' : 'customer',
    };
    return AuthIdentity(
      id: '11111111-2222-4333-8444-555555555555',
      email: email.trim().toLowerCase(),
      emailVerified: false,
      source: AccountAuthSource.supabaseAuth,
      userMetadata: lastSentMetadata!,
    );
  }

  @override
  Future<AuthIdentity?> signInWithPassword({
    required String email,
    required String password,
  }) async {
    throw Exception('invalid_credentials: Invalid login credentials');
  }

  @override
  Future<void> sendPasswordlessEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async {
    if (shouldRateLimitNextSend) {
      shouldRateLimitNextSend = false;
      throw Exception('over_email_send_rate_limit: too many requests (429)');
    }
    lastShouldCreateUser = shouldCreateUser;
    lastSentMetadata = data;
  }

  @override
  Future<AuthIdentity?> verifyEmailOtp({
    required String email,
    required String token,
    required EmailOtpPurpose purpose,
  }) async {
    if (token != expectedOtp) {
      throw Exception('Invalid token: otp code does not match');
    }
    final existingId = sessionIdentity?.id ?? '11111111-2222-4333-8444-555555555555';
    sessionIdentity = AuthIdentity(
      id: existingId,
      email: email.trim().toLowerCase(),
      emailVerified: true,
      source: AccountAuthSource.supabaseAuth,
      userMetadata: lastSentMetadata ?? const {},
      expiresAtEpochSeconds:
          DateTime.now().toUtc().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
              1000,
    );
    expired = false;
    return sessionIdentity;
  }

  @override
  Future<void> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    if (shouldRateLimitNextSend) {
      shouldRateLimitNextSend = false;
      throw Exception('429 rate limit exceeded');
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<AuthIdentity?> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async =>
      sessionIdentity;

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<bool> checkIsAdmin() async => rpcIsAdmin;

  @override
  Future<void> signOut() async {
    signOutCount++;
    sessionIdentity = null;
    expired = false;
    _events.add(const AuthEvent(type: AuthEventType.signedOut));
  }

  @override
  Future<Map<String, dynamic>?> fetchMyProfile() async => backendProfile;

  @override
  Future<void> upsertProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) async {
    backendProfile = {
      'id': sessionIdentity?.id,
      'email': email,
      'full_name': fullName,
      'phone': phone,
      'area_colony': areaColony,
      'role': role == UserRole.shopkeeper ? 'shopkeeper' : 'customer',
      'email_verified': emailVerified,
    };
  }
}

class _FakeCatalogDataSource implements CatalogDataSource {
  static const _items = [
    MasterProduct(
      id: '00000000-0000-4000-8000-000000000101',
      name: 'Aashirvaad Atta',
      brand: 'Aashirvaad',
      category: 'Atta & Rice',
      packSize: '5 kg',
      mrp: 295,
      defaultPrice: 279,
      contents: 'Whole wheat atta',
      isLiveCatalogItem: true,
    ),
  ];

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    return const CatalogPageResult(
      items: _items,
      totalCount: 1,
      hasMore: false,
      fromLiveSource: true,
    );
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async {
    for (final p in _items) {
      if (p.barcode == barcode) return p;
    }
    return null;
  }
}

void main() {
  group('Phase 6A — Auth Abstraction, OTP & Secure Role Architecture', () {
    test('Local Demo auth works in dev mode and isolates demo Admin flag', () async {
      final kv = InMemoryKeyValueStore();
      final repo = PurchoonyRepository(
        operationalDataSource: LocalOperationalDataSource(store: kv),
        catalogDataSource: _FakeCatalogDataSource(),
        authMode: AuthMode.localDemo,
        allowLocalDemoAuth: true,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      final customerLogin = await repo.loginWithEmail(
        email: 'ramesh@purchoony.in',
        password: 'Password@1',
      );
      expect(customerLogin.success, isTrue);
      expect(repo.activeRole, UserRole.customer);
      expect(repo.canAccessAdminPanel, isFalse);

      final adminLogin = await repo.loginWithEmail(
        email: 'admin@purchoony.in',
        password: 'Password@1',
      );
      expect(adminLogin.success, isTrue);
      expect(repo.canAccessAdminPanel, isTrue);
      expect(repo.isLocalDemoAccountActive, isTrue);
      repo.dispose();
    });

    test('Local Demo auth is strictly blocked when disabled', () async {
      final repo = PurchoonyRepository(
        operationalDataSource:
            LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        catalogDataSource: _FakeCatalogDataSource(),
        authMode: AuthMode.localDemo,
        allowLocalDemoAuth: false,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      final login = await repo.loginWithEmail(
        email: 'admin@purchoony.in',
        password: 'Password@1',
      );
      expect(login.success, isFalse);
      expect(repo.canAccessAdminPanel, isFalse);
      repo.dispose();
    });

    test('Supabase Auth mode uses passwordless OTP and rejects demo OTP 123456',
        () async {
      final gateway = FakeSupabaseAuthGateway()..expectedOtp = '739204';
      var currentTime = DateTime.utc(2027, 1, 1, 10, 0, 0);
      final authSource = SupabaseAuthDataSource(
        gateway: gateway,
        nowUtc: () => currentTime,
      );

      final repo = PurchoonyRepository(
        operationalDataSource:
            LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        catalogDataSource: _FakeCatalogDataSource(),
        authDataSource: authSource,
        authMode: AuthMode.supabaseAuth,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      // Password login is disabled in passwordless OTP mode.
      final pwdAttempt = await repo.loginWithEmail(
        email: 'ramesh@purchoony.in',
        password: 'Password@1',
      );
      expect(pwdAttempt.success, isFalse);

      // Send OTP succeeds without returning any demo OTP code.
      final sendRes = await repo.sendPasswordlessEmailOtp(
        email: 'realcustomer@example.com',
        fullName: 'Anita Sharma',
        role: UserRole.customer,
      );
      expect(sendRes.success, isTrue);
      expect(sendRes.requiresOtp, isTrue);
      expect(sendRes.demoOtpCode, isNull);
      expect(gateway.lastShouldCreateUser, isTrue);

      // Demo OTP 123456 is strictly rejected.
      final demoOtpAttempt = await repo.verifyEmailOtp(
        email: 'realcustomer@example.com',
        code: '123456',
        purpose: EmailOtpPurpose.login,
      );
      expect(demoOtpAttempt.success, isFalse);
      expect(repo.isSignedIn, isFalse);

      // Correct OTP succeeds and signs in as Customer with Supabase UUID.
      final okVerify = await repo.verifyEmailOtp(
        email: 'realcustomer@example.com',
        code: '739204',
        purpose: EmailOtpPurpose.login,
      );
      expect(okVerify.success, isTrue);
      expect(repo.isSignedIn, isTrue);
      expect(repo.currentAccount?.id, '11111111-2222-4333-8444-555555555555');
      expect(repo.currentAccount?.authSource, AccountAuthSource.supabaseAuth);
      expect(repo.activeRole, UserRole.customer);
      expect(repo.canAccessAdminPanel, isFalse);

      // Resend immediately hits cooldown rate limit.
      final earlyResend = await repo.resendEmailOtp(
        email: 'realcustomer@example.com',
        purpose: EmailOtpPurpose.login,
      );
      expect(earlyResend.success, isFalse);

      // After 61 seconds resend succeeds again.
      currentTime = currentTime.add(const Duration(seconds: 61));
      final lateResend = await repo.resendEmailOtp(
        email: 'realcustomer@example.com',
        purpose: EmailOtpPurpose.login,
      );
      expect(lateResend.success, isTrue);

      repo.dispose();
    });

    test('Server-side rate limit errors are mapped cleanly', () async {
      final gateway = FakeSupabaseAuthGateway()..shouldRateLimitNextSend = true;
      final authSource = SupabaseAuthDataSource(gateway: gateway);
      final res = await authSource.sendEmailOtp(email: 'user@example.com');
      expect(res.success, isFalse);
      expect(res.isRateLimited, isTrue);
    });

    test('Admin cannot self-register or gain access via email spoofing or cached JSON',
        () async {
      final gateway = FakeSupabaseAuthGateway();
      final authSource = SupabaseAuthDataSource(gateway: gateway);

      // Self-registering as admin is blocked by AuthDataSource.
      final blocked = await authSource.sendEmailOtp(
        email: 'hacker@example.com',
        data: const {'role': 'admin'},
      );
      expect(blocked.success, isFalse);

      // Spoofing admin@purchoony.in email in Supabase mode does NOT grant Admin.
      gateway
        ..expectedOtp = '445566'
        ..backendProfile = {
          'id': '22222222-2222-4222-8222-222222222222',
          'email': 'admin@purchoony.in',
          'role': 'customer',
          'full_name': 'Not Really Admin',
        };
      final repo = PurchoonyRepository(
        operationalDataSource:
            LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        catalogDataSource: _FakeCatalogDataSource(),
        authDataSource: authSource,
        authMode: AuthMode.supabaseAuth,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      await repo.sendPasswordlessEmailOtp(email: 'admin@purchoony.in');
      await repo.verifyEmailOtp(
        email: 'admin@purchoony.in',
        code: '445566',
        purpose: EmailOtpPurpose.login,
      );
      expect(repo.canAccessAdminPanel, isFalse);
      expect(repo.activeRole, UserRole.customer);
      // Ordinary Supabase user cannot approve shop applications.
      expect(
        () => repo.adminApproveShopRequest('REQ-1001'),
        throwsStateError,
      );
      // Client-side switchRole cannot elevate role in Supabase Auth mode.
      repo.switchRole(UserRole.shopkeeper);
      expect(repo.activeRole, UserRole.customer);

      // Cached JSON cannot forge admin authority for supabase_auth accounts.
      final forged = AuthAccount.fromJson({
        'id': '22222222-2222-4222-8222-222222222222',
        'email': 'admin@purchoony.in',
        'role': 'shopkeeper',
        'app_role': 'admin',
        'auth_source': 'supabase_auth',
        'email_verified': true,
      });
      expect(forged.appRole, AppUserRole.customer);
      expect(forged.isBackendVerifiedAdmin, isFalse);

      // Backend-verified admin role DOES grant Admin panel access.
      gateway.backendProfile = {
        'id': '99999999-9999-4999-8999-999999999999',
        'email': 'owner@purchoony.in',
        'role': 'admin',
        'full_name': 'Platform Admin',
      };
      gateway.sessionIdentity = AuthIdentity(
        id: '99999999-9999-4999-8999-999999999999',
        email: 'owner@purchoony.in',
        emailVerified: true,
        source: AccountAuthSource.supabaseAuth,
      );
      gateway.emitEvent(
        AuthEvent(
          type: AuthEventType.signedIn,
          identity: gateway.sessionIdentity,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repo.canAccessAdminPanel, isTrue);
      repo.dispose();
    });

    test('Session restoration, expiry, sign-out preserve local operational data',
        () async {
      final kv = InMemoryKeyValueStore();
      final dataSource = LocalOperationalDataSource(store: kv);

      // Seed local operational data using a demo customer session.
      final demoRepo = PurchoonyRepository(
        operationalDataSource: dataSource,
        catalogDataSource: _FakeCatalogDataSource(),
        authMode: AuthMode.localDemo,
        autoLoadLiveCatalog: false,
      );
      await demoRepo.initialize();
      demoRepo.addAddress(
        label: 'Home',
        houseFlat: '42, 4th Cross',
        landmark: 'Near Metro',
      );
      final savedOrderCount = demoRepo.orders.length;
      final savedAddressCount = demoRepo.addresses.length;
      await demoRepo.flushPersistence();
      demoRepo.dispose();

      // Restore valid Supabase session -> preserves local operational records.
      final gateway = FakeSupabaseAuthGateway()
        ..sessionIdentity = AuthIdentity(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          email: 'shop@example.com',
          emailVerified: true,
          source: AccountAuthSource.supabaseAuth,
          expiresAtEpochSeconds:
              DateTime.now().toUtc().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
                  1000,
        )
        ..backendProfile = {
          'id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          'email': 'shop@example.com',
          'role': 'shopkeeper',
          'full_name': 'Real Shop Owner',
        };

      final sbRepo = PurchoonyRepository(
        operationalDataSource: dataSource,
        catalogDataSource: _FakeCatalogDataSource(),
        authDataSource: SupabaseAuthDataSource(gateway: gateway),
        authMode: AuthMode.supabaseAuth,
        autoLoadLiveCatalog: false,
      );
      await sbRepo.initialize();
      expect(sbRepo.isSignedIn, isTrue);
      expect(sbRepo.activeRole, UserRole.shopkeeper);
      expect(sbRepo.canAccessAdminPanel, isFalse);
      // Shop is NOT auto-linked to demo shop-1 by email or name.
      expect(sbRepo.ownedShopId, isNull);
      expect(sbRepo.orders.length, savedOrderCount);
      expect(sbRepo.addresses.length, savedAddressCount);

      // Sign-out clears session without wiping local data.
      await sbRepo.signOut();
      expect(sbRepo.isSignedIn, isFalse);
      expect(gateway.signOutCount, 1);
      expect(sbRepo.orders.length, savedOrderCount);
      expect(sbRepo.addresses.length, savedAddressCount);

      // Expired session event clears session and sets notice message.
      gateway.emitEvent(
        const AuthEvent(
          type: AuthEventType.sessionExpired,
          message: 'Your session expired. Please sign in again with email OTP.',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(sbRepo.isSignedIn, isFalse);
      expect(sbRepo.authNoticeMessage, isNotNull);
      expect(sbRepo.orders.length, savedOrderCount);
      sbRepo.dispose();
    });

    test('Production CSV export omits local_password and blocks admin CSV elevation',
        () async {
      final dataSource = LocalOperationalDataSource(store: InMemoryKeyValueStore());
      final repo = PurchoonyRepository(
        operationalDataSource: dataSource,
        catalogDataSource: _FakeCatalogDataSource(),
        authDataSource: SupabaseAuthDataSource(gateway: FakeSupabaseAuthGateway()),
        authMode: AuthMode.supabaseAuth,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();

      final csvBundle = repo.exportOperationalCsvBundle();
      final profilesCsv = csvBundle['profiles.csv']!;
      expect(profilesCsv.split('\n').first.contains('local_password'), isFalse);

      // Importing a supabase_auth row with app_role = admin must fail validation.
      final maliciousBundle = Map<String, String>.from(csvBundle);
      maliciousBundle['profiles.csv'] =
          'id,email,full_name,phone,area_colony,role,app_role,auth_source,email_verified,owned_shop_id\n'
          '33333333-3333-4333-8333-333333333333,evil@example.com,Evil,+911234567890,Area,shopkeeper,admin,supabase_auth,true,\n';
      final importResult = dataSource.importCsvBundle(
        maliciousBundle,
        baseDefaults: repo.buildOperationalSnapshot(),
      );
      expect(importResult.success, isFalse);
      expect(
        importResult.errors.any((e) => e.contains('admin role cannot be imported')),
        isTrue,
      );
      repo.dispose();
    });

    test('Read-only master_products catalogue remains functional in Supabase Auth mode',
        () async {
      final repo = PurchoonyRepository(
        operationalDataSource:
            LocalOperationalDataSource(store: InMemoryKeyValueStore()),
        catalogDataSource: _FakeCatalogDataSource(),
        authDataSource: SupabaseAuthDataSource(gateway: FakeSupabaseAuthGateway()),
        authMode: AuthMode.supabaseAuth,
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      await repo.loadLiveCatalog(reset: true);
      expect(
        repo.masterProducts.any((p) => p.name == 'Aashirvaad Atta' && p.isLiveCatalogItem),
        isTrue,
      );
      repo.dispose();
    });
  });
}
