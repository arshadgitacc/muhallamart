import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';
import 'catalog_data_source.dart';
import 'operational_data_source.dart';
import 'scan_feedback.dart';
import 'supabase_service.dart';

enum EmailOtpPurpose { signup, login, recovery }

class AuthActionResult {
  const AuthActionResult({
    required this.success,
    this.requiresOtp = false,
    this.demoOtpCode,
    this.message,
  });

  final bool success;
  final bool requiresOtp;
  final String? demoOtpCode;
  final String? message;
}

/// Unified state repository powering both Customer Mode and Shopkeeper Mode
/// with durable local operational persistence and read-only Supabase master
/// product catalogue integration.
class PurchoonyRepository extends ChangeNotifier {
  PurchoonyRepository({
    CatalogDataSource? catalogDataSource,
    OperationalDataSource? operationalDataSource,
    bool autoLoadLiveCatalog = true,
  })  : _catalogDataSource = catalogDataSource ??
            (SupabaseConfig.isCatalogueConfigured
                ? SupabaseReadOnlyCatalogDataSource()
                : const LocalDemoCatalogDataSource()),
        _operationalDataSource =
            operationalDataSource ?? LocalOperationalDataSource() {
    _seedDemoData();
    if (autoLoadLiveCatalog) {
      loadLiveCatalog(reset: true);
    }
  }

  final SupabaseService _supabase = SupabaseService();
  final CatalogDataSource _catalogDataSource;
  final OperationalDataSource _operationalDataSource;

  bool _initialized = false;
  bool _seededDemoInitialized = false;
  String? persistenceWarning;
  Future<void> _persistQueue = Future<void>.value();

  bool get isInitialized => _initialized;
  Future<void> flushPersistence() => _persistQueue;

  String customerName = 'Ramesh Kumar';
  String customerPhone = '+919845012345';
  String areaColony = 'Indiranagar, 4th Block';
  String activeShopId = 'shop-1';

  /// Active foreground user location (either one-shot GPS or manual colony pin).
  UserLocation userLocation = const UserLocation(
    areaColony: 'Indiranagar, 4th Block',
    latitude: 12.9719,
    longitude: 77.6412,
    source: LocationSource.manual,
  );
  double maxRadiusKm = 3.0;

  final List<SavedAddress> addresses = [];
  final List<KiranaShop> shops = [];
  final List<MasterProduct> masterProducts = [];
  final Map<String, List<ShopInventoryItem>> _inventories = {};

  CatalogSourceMode catalogMode = CatalogSourceMode.loading;
  bool isCatalogLoading = false;
  bool hasMoreLiveCatalog = false;
  int? liveCatalogTotalCount;
  String? catalogDiagnosticMessage;
  int _liveCatalogOffset = 0;
  String _lastServerSearch = '';
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
  final List<PurchoonyOrder> orders = [];
  final List<OrderIssue> issues = [];
  final List<SavedBasket> savedBaskets = [];
  final List<KhataEntry> khataEntries = [];
  final List<AppNotification> notifications = [];
  final List<String> deliveryHelpers = const [
    'Owner (Self)',
    'Raju (Helper)',
    'Imran (Helper)',
  ];
  bool incomingAlertSoundEnabled = true;
  bool orderMelodyEnabled = true;
  bool pushNotificationsEnabled = true;

  /// Independent draft carts keyed by shopId -> (productId -> quantity).
  final Map<String, Map<String, int>> cartsByShop = {};
  final Set<String> _acknowledgedShopOrderIds = {};

  final Map<String, LocalUserRecord> _localUsers = {};
  final Map<String, String> _pendingOtpByEmail = {};
  final Map<String, ShopOnboardingRequest> _onboardingByOwnerId = {};

  AuthAccount? currentAccount;
  String? ownedShopId;
  bool get isSignedIn => currentAccount != null;
  bool get isEmailVerified => currentAccount?.emailVerified ?? false;
  UserRole get activeRole => currentAccount?.role ?? UserRole.customer;

  ShopOnboardingRequest? get currentOnboardingRequest =>
      currentAccount == null ? null : _onboardingByOwnerId[currentAccount!.id];

  ShopOnboardingStatus get onboardingStatus {
    if (ownedShopId != null) return ShopOnboardingStatus.approved;
    return currentOnboardingRequest?.status ?? ShopOnboardingStatus.none;
  }

  bool get isOwnedShopApproved =>
      currentAccount?.role == UserRole.shopkeeper &&
      onboardingStatus == ShopOnboardingStatus.approved &&
      ownedShopId != null;

  int _orderSeq = 1043;

  int get unreadNotificationCount => notifications.where((n) => !n.read).length;

  int get pendingReviewCountForActiveShop => orders
      .where((o) =>
          o.shopId == activeShop.id &&
          (o.status == OrderStatus.placed ||
              o.status == OrderStatus.reviewing ||
              o.status == OrderStatus.missingItemAlert))
      .length;

  List<PurchoonyOrder> get unacknowledgedNewOrders => orders
      .where((o) =>
          o.shopId == activeShop.id &&
          o.status == OrderStatus.placed &&
          !_acknowledgedShopOrderIds.contains(o.id))
      .toList();

  Future<void> initialize() async {
    if (_initialized) return;
    final liveItemsAlreadyLoaded =
        masterProducts.where((p) => p.isLiveCatalogItem).toList();
    final result = await _operationalDataSource.loadOperationalState();
    if (_disposed) return;

    switch (result.status) {
      case OperationalLoadStatus.loaded:
        _applyOperationalSnapshot(result.snapshot!);
        if (liveItemsAlreadyLoaded.isNotEmpty) {
          _mergeCatalogProducts(liveItemsAlreadyLoaded);
        }
        _seededDemoInitialized = result.snapshot!.seededDemoInitialized;
        persistenceWarning = null;
        _initialized = true;
        break;
      case OperationalLoadStatus.restoredFromBackup:
        _applyOperationalSnapshot(result.snapshot!);
        if (liveItemsAlreadyLoaded.isNotEmpty) {
          _mergeCatalogProducts(liveItemsAlreadyLoaded);
        }
        _seededDemoInitialized = result.snapshot!.seededDemoInitialized;
        persistenceWarning = result.diagnosticMessage;
        _initialized = true;
        break;
      case OperationalLoadStatus.corruptedUnrecoverable:
        // Keep quarantined raw payload untouched; fall back safely in memory
        // without silently deleting user data.
        _seededDemoInitialized = false;
        persistenceWarning = result.diagnosticMessage;
        _initialized = true;
        break;
      case OperationalLoadStatus.empty:
        _seededDemoInitialized = true;
        persistenceWarning = null;
        _initialized = true;
        _schedulePersist();
        await flushPersistence();
        break;
    }

    if (!_disposed) {
      notifyListeners();
    }
  }

  OperationalSnapshot buildOperationalSnapshot() {
    final cachedProducts = <String, MasterProduct>{
      for (final p in masterProducts) p.id: p,
    };
    _inventories.forEach((_, list) {
      for (final item in list) {
        cachedProducts.putIfAbsent(item.product.id, () => item.product);
      }
    });

    return OperationalSnapshot(
      seededDemoInitialized: _seededDemoInitialized,
      nextOrderSeq: _orderSeq,
      activeShopId: activeShopId,
      customerName: customerName,
      customerPhone: customerPhone,
      areaColony: areaColony,
      userLocation: userLocation,
      maxRadiusKm: maxRadiusKm,
      currentAccountEmail: currentAccount?.email.toLowerCase(),
      ownedShopId: ownedShopId,
      users: _localUsers.values.toList(),
      onboardingRequests: _onboardingByOwnerId.values.toList(),
      shops: List<KiranaShop>.from(shops),
      cachedProducts: cachedProducts,
      shopInventories: {
        for (final entry in _inventories.entries)
          entry.key: List<ShopInventoryItem>.from(entry.value),
      },
      addresses: List<SavedAddress>.from(addresses),
      cartsByShop: {
        for (final entry in cartsByShop.entries)
          if (entry.value.isNotEmpty)
            entry.key: Map<String, int>.from(entry.value),
      },
      orders: List<PurchoonyOrder>.from(orders),
      issues: List<OrderIssue>.from(issues),
      savedBaskets: List<SavedBasket>.from(savedBaskets),
      khataEntries: List<KhataEntry>.from(khataEntries),
      notifications: List<AppNotification>.from(notifications),
      acknowledgedShopOrderIds: _acknowledgedShopOrderIds.toList(),
      incomingAlertSoundEnabled: incomingAlertSoundEnabled,
      orderMelodyEnabled: orderMelodyEnabled,
      pushNotificationsEnabled: pushNotificationsEnabled,
    );
  }

  void _applyOperationalSnapshot(OperationalSnapshot snapshot) {
    final seededDemoAdmin = _localUsers['admin@purchoony.in'];
    _orderSeq = snapshot.nextOrderSeq;
    customerName = snapshot.customerName;
    customerPhone = snapshot.customerPhone;
    areaColony = snapshot.areaColony;
    userLocation = snapshot.userLocation;
    maxRadiusKm = snapshot.maxRadiusKm;
    incomingAlertSoundEnabled = snapshot.incomingAlertSoundEnabled;
    orderMelodyEnabled = snapshot.orderMelodyEnabled;
    pushNotificationsEnabled = snapshot.pushNotificationsEnabled;

    _localUsers
      ..clear()
      ..addEntries(
        snapshot.users.map(
          (u) => MapEntry(u.account.email.toLowerCase(), u),
        ),
      );
    if (!SupabaseConfig.isConfigured && seededDemoAdmin != null) {
      _localUsers.putIfAbsent('admin@purchoony.in', () => seededDemoAdmin);
    }

    _onboardingByOwnerId
      ..clear()
      ..addEntries(
        snapshot.onboardingRequests.map((r) => MapEntry(r.ownerId, r)),
      );

    shops
      ..clear()
      ..addAll(snapshot.shops);
    final shopIds = shops.map((s) => s.id).toSet();

    masterProducts
      ..clear()
      ..addAll(snapshot.cachedProducts.values);

    _inventories.clear();
    for (final s in shops) {
      final rawInv = snapshot.shopInventories[s.id] ?? const [];
      final seenProductIds = <String>{};
      final deduped = <ShopInventoryItem>[];
      for (final item in rawInv) {
        if (seenProductIds.add(item.product.id)) {
          deduped.add(item);
        }
      }
      _inventories[s.id] = deduped;
    }

    addresses
      ..clear()
      ..addAll(snapshot.addresses);

    cartsByShop.clear();
    snapshot.cartsByShop.forEach((shopId, items) {
      if (!shopIds.contains(shopId)) return;
      final invProductIds =
          (_inventories[shopId] ?? const []).map((i) => i.product.id).toSet();
      final validItems = <String, int>{};
      items.forEach((productId, qty) {
        if (qty > 0 && invProductIds.contains(productId)) {
          validItems[productId] = qty;
        }
      });
      if (validItems.isNotEmpty) {
        cartsByShop[shopId] = validItems;
      }
    });

    orders
      ..clear()
      ..addAll(snapshot.orders.where((o) => shopIds.contains(o.shopId)));
    final validOrderIds = orders.map((o) => o.id).toSet();

    issues
      ..clear()
      ..addAll(snapshot.issues.where((i) => validOrderIds.contains(i.orderId)));

    savedBaskets
      ..clear()
      ..addAll(snapshot.savedBaskets);

    khataEntries
      ..clear()
      ..addAll(snapshot.khataEntries);

    notifications
      ..clear()
      ..addAll(snapshot.notifications);

    _acknowledgedShopOrderIds
      ..clear()
      ..addAll(snapshot.acknowledgedShopOrderIds);

    final maxExistingOrderSeq = orders.fold<int>(0, (maxSeq, o) {
      final match = RegExp(r'^PC-(\d+)$').firstMatch(o.orderCode.trim());
      if (match == null) return maxSeq;
      final parsed = int.tryParse(match.group(1)!) ?? 0;
      return parsed > maxSeq ? parsed : maxSeq;
    });
    if (_orderSeq <= maxExistingOrderSeq) {
      _orderSeq = maxExistingOrderSeq + 1;
    }

    if (shopIds.contains(snapshot.activeShopId)) {
      activeShopId = snapshot.activeShopId;
    } else if (shops.isNotEmpty) {
      activeShopId = shops.first.id;
    }

    final email = snapshot.currentAccountEmail?.toLowerCase();
    final matchedUser = email == null ? null : _localUsers[email];
    if (matchedUser != null) {
      currentAccount = matchedUser.account;
      final candidateShop = matchedUser.ownedShopId ?? snapshot.ownedShopId;
      ownedShopId = (candidateShop != null && shopIds.contains(candidateShop))
          ? candidateShop
          : null;
    } else {
      currentAccount = null;
      ownedShopId = null;
    }
  }

  void _schedulePersist() {
    if (!_initialized || _disposed) return;
    final snapshot = buildOperationalSnapshot();
    _persistQueue = _persistQueue
        .catchError((_) {})
        .then((_) => _operationalDataSource.saveOperationalState(snapshot));
  }

  /// Returns true when local operational state holds user-created records that
  /// a blind CSV import could accidentally overwrite.
  bool get hasOperationalData =>
      orders.isNotEmpty ||
      shops.isNotEmpty ||
      addresses.isNotEmpty ||
      cartsByShop.isNotEmpty;

  Map<String, String> exportOperationalCsvBundle() =>
      _operationalDataSource.exportCsvBundle(buildOperationalSnapshot());

  Future<CsvImportResult> importOperationalCsvBundle(
    Map<String, String> csvTables, {
    bool allowOverwrite = true,
  }) async {
    if (!allowOverwrite && hasOperationalData) {
      return const CsvImportResult(
        success: false,
        errors: [
          'Existing operational data is present. Export a backup and pass allowOverwrite: true to replace it.',
        ],
      );
    }
    final result = _operationalDataSource.importCsvBundle(
      csvTables,
      baseDefaults: buildOperationalSnapshot(),
    );
    if (!result.success || result.snapshot == null) {
      return result;
    }
    _applyOperationalSnapshot(result.snapshot!);
    _seededDemoInitialized = result.snapshot!.seededDemoInitialized;
    persistenceWarning = null;
    _initialized = true;
    _schedulePersist();
    await flushPersistence();
    if (!_disposed) {
      notifyListeners();
    }
    return result;
  }

  void acknowledgeShopOrderAlert(String orderId) {
    if (_acknowledgedShopOrderIds.add(orderId)) {
      _schedulePersist();
    }
  }

  double get khataBalance =>
      khataEntries.fold<double>(0, (sum, entry) => sum + entry.amount);

  KiranaShop get activeShop =>
      shops.firstWhere((s) => s.id == activeShopId, orElse: () => shops.first);

  SavedAddress? get defaultAddress {
    if (addresses.isEmpty) return null;
    return addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
  }

  List<ShopInventoryItem> inventoryForShop(String shopId) =>
      _inventories[shopId] ?? [];

  int stockedCountForShop(String shopId) =>
      inventoryForShop(shopId).where((i) => i.isStocked).length;

  Map<String, int> cartForShop(String shopId) =>
      cartsByShop[shopId] ?? const {};

  List<String> get activeCartShopIds =>
      cartsByShop.entries.where((e) => e.value.isNotEmpty).map((e) => e.key).toList();

  int cartItemCountForShop(String shopId) =>
      cartForShop(shopId).values.fold<int>(0, (sum, qty) => sum + qty);

  int get totalCartItemCount => cartsByShop.values.fold<int>(
        0,
        (total, shopCart) => total + shopCart.values.fold<int>(0, (sum, qty) => sum + qty),
      );

  double cartTotalForShop(String shopId) {
    final inv = inventoryForShop(shopId);
    final shopCart = cartForShop(shopId);
    double total = 0;
    shopCart.forEach((productId, qty) {
      final match = inv.where((i) => i.product.id == productId);
      if (match.isNotEmpty) {
        total += match.first.price * qty;
      }
    });
    return total;
  }

  void updateUserIdentity({
    required String area,
    required String phone,
    String? name,
  }) {
    areaColony = area;
    customerPhone = phone;
    if (name != null && name.trim().isNotEmpty) {
      customerName = name.trim();
    }
    _schedulePersist();
    notifyListeners();
  }

  static const String fixedDemoOtp = '123456';

  String _generateDemoOtp() => fixedDemoOtp;

  Future<AuthActionResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (SupabaseConfig.isConfigured) {
      try {
        final res = await _supabase.signUpWithEmail(
          email: normalizedEmail,
          password: password,
          fullName: fullName,
          phone: phone,
          areaColony: areaColony,
          role: role,
        );
        currentAccount = AuthAccount(
          id: res.user?.id ?? 'sb-${DateTime.now().millisecondsSinceEpoch}',
          email: normalizedEmail,
          fullName: fullName.trim(),
          phone: phone.trim(),
          areaColony: areaColony.trim(),
          role: role,
          emailVerified: res.session != null,
        );
        updateUserIdentity(
          area: areaColony.trim(),
          phone: phone.trim(),
          name: fullName.trim(),
        );
        if (res.session != null) {
          await _supabase.upsertProfile(
            fullName: fullName,
            email: normalizedEmail,
            phone: phone,
            areaColony: areaColony,
            role: role,
            emailVerified: true,
          );
          return const AuthActionResult(success: true);
        }
        return const AuthActionResult(
          success: true,
          requiresOtp: true,
          message: 'Enter the 6-digit verification code sent to your email.',
        );
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    if (_localUsers.containsKey(normalizedEmail)) {
      return const AuthActionResult(
        success: false,
        message: 'An account with this email already exists. Please sign in.',
      );
    }

    final account = AuthAccount(
      id: generateUuidV4(),
      email: normalizedEmail,
      fullName: fullName.trim(),
      phone: phone.trim(),
      areaColony: areaColony.trim(),
      role: role,
      emailVerified: false,
    );
    _localUsers[normalizedEmail] = LocalUserRecord(
      account: account,
      password: password,
    );
    currentAccount = account;
    ownedShopId = null;
    updateUserIdentity(
      area: areaColony.trim(),
      phone: phone.trim(),
      name: fullName.trim(),
    );

    final otp = _generateDemoOtp();
    _pendingOtpByEmail[normalizedEmail] = otp;
    _schedulePersist();
    notifyListeners();
    return AuthActionResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: otp,
      message: 'Verification OTP sent to $normalizedEmail.',
    );
  }

  Future<AuthActionResult> loginWithEmail({
    required String email,
    required String password,
    UserRole? preferredRole,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (SupabaseConfig.isConfigured) {
      try {
        await _supabase.signInWithEmail(
          email: normalizedEmail,
          password: password,
        );
        await _hydrateSupabaseSession(fallbackRole: preferredRole);
        return const AuthActionResult(success: true);
      } catch (e) {
        final msg = e.toString();
        if (msg.toLowerCase().contains('email not confirmed')) {
          return AuthActionResult(
            success: false,
            requiresOtp: true,
            message: 'Please verify your email OTP before continuing.',
          );
        }
        return AuthActionResult(success: false, message: msg);
      }
    }

    final record = _localUsers[normalizedEmail];
    if (record == null) {
      return const AuthActionResult(
        success: false,
        message: 'No account found for this email. Try Sign Up or use a demo login.',
      );
    }
    if (record.password != password) {
      return const AuthActionResult(
        success: false,
        message: 'Incorrect password. Use Forgot Password if needed.',
      );
    }

    currentAccount = record.account;
    ownedShopId = record.ownedShopId;
    if (ownedShopId != null) {
      activeShopId = ownedShopId!;
    }
    updateUserIdentity(
      area: record.account.areaColony,
      phone: record.account.phone,
      name: record.account.fullName,
    );

    if (!record.account.emailVerified) {
      final otp = _generateDemoOtp();
      _pendingOtpByEmail[normalizedEmail] = otp;
      _schedulePersist();
      notifyListeners();
      return AuthActionResult(
        success: true,
        requiresOtp: true,
        demoOtpCode: otp,
        message: 'Email not verified yet. Enter the OTP sent to $normalizedEmail.',
      );
    }
    _schedulePersist();
    notifyListeners();
    return const AuthActionResult(success: true);
  }

  Future<AuthActionResult> sendEmailLoginOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (SupabaseConfig.isConfigured) {
      try {
        await _supabase.sendEmailSignInOtp(normalizedEmail);
        return AuthActionResult(
          success: true,
          requiresOtp: true,
          message: '6-digit sign-in OTP sent to $normalizedEmail.',
        );
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    final record = _localUsers[normalizedEmail];
    if (record == null) {
      return const AuthActionResult(
        success: false,
        message: 'No account found for this email. Sign up first.',
      );
    }
    final otp = _generateDemoOtp();
    _pendingOtpByEmail[normalizedEmail] = otp;
    return AuthActionResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: otp,
      message: 'Sign-in OTP sent to $normalizedEmail.',
    );
  }

  Future<AuthActionResult> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (SupabaseConfig.isConfigured) {
      try {
        final type = purpose == EmailOtpPurpose.signup
            ? OtpType.signup
            : purpose == EmailOtpPurpose.recovery
                ? OtpType.recovery
                : OtpType.email;
        if (purpose == EmailOtpPurpose.recovery) {
          await _supabase.sendPasswordResetOtp(normalizedEmail);
        } else {
          await _supabase.resendEmailOtp(email: normalizedEmail, type: type);
        }
        return AuthActionResult(
          success: true,
          requiresOtp: true,
          message: 'A new 6-digit OTP was sent to $normalizedEmail.',
        );
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    final otp = _generateDemoOtp();
    _pendingOtpByEmail[normalizedEmail] = otp;
    return AuthActionResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: otp,
      message: 'Fresh OTP sent to $normalizedEmail.',
    );
  }

  Future<AuthActionResult> verifyEmailOtp({
    required String email,
    required String code,
    required EmailOtpPurpose purpose,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final token = code.trim();
    if (SupabaseConfig.isConfigured) {
      try {
        final otpType = purpose == EmailOtpPurpose.signup
            ? OtpType.signup
            : purpose == EmailOtpPurpose.recovery
                ? OtpType.recovery
                : OtpType.email;
        await _supabase.verifyEmailOtp(
          email: normalizedEmail,
          token: token,
          type: otpType,
        );
        if (currentAccount != null) {
          await _supabase.upsertProfile(
            fullName: currentAccount!.fullName,
            email: normalizedEmail,
            phone: currentAccount!.phone,
            areaColony: currentAccount!.areaColony,
            role: currentAccount!.role,
            emailVerified: true,
          );
        }
        await _hydrateSupabaseSession();
        return const AuthActionResult(success: true);
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    final expected = _pendingOtpByEmail[normalizedEmail] ?? fixedDemoOtp;
    if (token != expected && token != fixedDemoOtp) {
      return const AuthActionResult(
        success: false,
        message: 'Invalid OTP code. Use demo OTP 123456.',
      );
    }

    final record = _localUsers[normalizedEmail];
    if (record == null) {
      return const AuthActionResult(success: false, message: 'Account not found.');
    }

    _pendingOtpByEmail.remove(normalizedEmail);
    record.account.emailVerified = true;
    currentAccount = record.account;
    ownedShopId = record.ownedShopId;
    if (ownedShopId != null) {
      activeShopId = ownedShopId!;
    }
    updateUserIdentity(
      area: record.account.areaColony,
      phone: record.account.phone,
      name: record.account.fullName,
    );
    _schedulePersist();
    notifyListeners();
    return const AuthActionResult(success: true);
  }

  Future<AuthActionResult> sendForgotPasswordOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (SupabaseConfig.isConfigured) {
      try {
        await _supabase.sendPasswordResetOtp(normalizedEmail);
        return AuthActionResult(
          success: true,
          requiresOtp: true,
          message: 'Password recovery OTP sent to $normalizedEmail.',
        );
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    if (!_localUsers.containsKey(normalizedEmail)) {
      return const AuthActionResult(
        success: false,
        message: 'No account is registered with that email address.',
      );
    }
    final otp = _generateDemoOtp();
    _pendingOtpByEmail[normalizedEmail] = otp;
    return AuthActionResult(
      success: true,
      requiresOtp: true,
      demoOtpCode: otp,
      message: 'Password reset OTP sent to $normalizedEmail.',
    );
  }

  Future<AuthActionResult> resetPasswordWithOtp({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final token = code.trim();
    if (SupabaseConfig.isConfigured) {
      try {
        await _supabase.verifyRecoveryOtpAndSetPassword(
          email: normalizedEmail,
          token: token,
          newPassword: newPassword,
        );
        await _hydrateSupabaseSession();
        return const AuthActionResult(
          success: true,
          message: 'Password updated successfully.',
        );
      } catch (e) {
        return AuthActionResult(success: false, message: e.toString());
      }
    }

    final expected = _pendingOtpByEmail[normalizedEmail] ?? fixedDemoOtp;
    if (token != expected && token != fixedDemoOtp) {
      return const AuthActionResult(
        success: false,
        message: 'Invalid OTP code. Use demo OTP 123456.',
      );
    }
    final record = _localUsers[normalizedEmail];
    if (record == null) {
      return const AuthActionResult(success: false, message: 'Account not found.');
    }

    _pendingOtpByEmail.remove(normalizedEmail);
    record.password = newPassword;
    record.account.emailVerified = true;
    _schedulePersist();
    notifyListeners();
    return const AuthActionResult(
      success: true,
      message: 'Password reset! You can now sign in with your new password.',
    );
  }

  Future<void> signOut() async {
    if (SupabaseConfig.isConfigured) {
      await _supabase.signOut();
    }
    currentAccount = null;
    ownedShopId = null;
    _schedulePersist();
    notifyListeners();
  }

  void switchRole(UserRole nextRole) {
    if (currentAccount == null) return;
    currentAccount!.role = nextRole;
    _schedulePersist();
    notifyListeners();
  }

  Future<void> _hydrateSupabaseSession({UserRole? fallbackRole}) async {
    final user = _supabase.currentUser;
    if (user == null) return;
    final profile = await _supabase.fetchMyProfile();
    final roleStr = (profile?['role'] as String?) ??
        (user.userMetadata?['role'] as String?) ??
        (fallbackRole?.name ?? 'customer');
    final parsedRole =
        roleStr == 'shopkeeper' ? UserRole.shopkeeper : UserRole.customer;

    final fullName = (profile?['full_name'] as String?) ??
        (user.userMetadata?['full_name'] as String?) ??
        customerName;
    final phone = (profile?['phone'] as String?) ??
        (user.userMetadata?['phone'] as String?) ??
        customerPhone;
    final area = (profile?['area_colony'] as String?) ??
        (user.userMetadata?['area_colony'] as String?) ??
        areaColony;

    currentAccount = AuthAccount(
      id: user.id,
      email: user.email ?? '',
      fullName: fullName,
      phone: phone,
      areaColony: area,
      role: parsedRole,
      emailVerified: user.emailConfirmedAt != null,
    );
    updateUserIdentity(area: area, phone: phone, name: fullName);

    final reqRow = await _supabase.fetchMyShopOnboardingRequest();
    if (reqRow != null) {
      _onboardingByOwnerId[user.id] = ShopOnboardingRequest(
        id: reqRow['id'] as String,
        ownerId: user.id,
        ownerEmail: (reqRow['owner_email'] as String?) ?? (user.email ?? ''),
        shopName: reqRow['shop_name'] as String,
        ownerName: reqRow['owner_name'] as String,
        phone: reqRow['phone'] as String,
        streetLandmark: reqRow['street_landmark'] as String,
        areaColony: reqRow['area_colony'] as String,
        openTime: (reqRow['open_time'] as String?) ?? '7:00 AM',
        closeTime: (reqRow['close_time'] as String?) ?? '10:00 PM',
        minOrderAmount: ((reqRow['min_order_amount'] as num?) ?? 0).toDouble(),
        categories: List<String>.from(reqRow['categories'] ?? const []),
        latitude: (reqRow['latitude'] as num?)?.toDouble(),
        longitude: (reqRow['longitude'] as num?)?.toDouble(),
        businessNotes: (reqRow['business_notes'] as String?) ?? '',
        status: ShopOnboardingStatusLabel.fromDb(reqRow['status'] as String?),
        adminNotes: reqRow['admin_notes'] as String?,
        submittedAt: DateTime.tryParse('${reqRow['created_at']}') ?? DateTime.now(),
        reviewedAt: reqRow['reviewed_at'] != null
            ? DateTime.tryParse('${reqRow['reviewed_at']}')
            : null,
      );
    }

    final approvedShop = await _supabase.fetchMyApprovedShop();
    if (approvedShop != null) {
      ownedShopId = approvedShop['id'] as String;
      activeShopId = ownedShopId!;
    } else {
      ownedShopId = null;
    }
    _schedulePersist();
    notifyListeners();
  }

  void setUserLocation(UserLocation location) {
    userLocation = location;
    areaColony = location.areaColony;
    _schedulePersist();
    notifyListeners();
  }

  void setSearchRadiusKm(double radiusKm) {
    maxRadiusKm = radiusKm;
    _schedulePersist();
    notifyListeners();
  }

  /// Returns registered shops filtered by radius and sorted nearest-first
  /// from the customer's active location (GPS or manual pin).
  List<KiranaShop> get nearbyShopsSorted {
    final withDist = shops.map((shop) {
      final km = shop.distanceKmFrom(userLocation.latitude, userLocation.longitude);
      return (shop: shop, km: km);
    }).where((entry) {
      if (maxRadiusKm <= 0) return true;
      if (entry.km == null) return true;
      return entry.km! <= maxRadiusKm;
    }).toList();

    withDist.sort((a, b) {
      if (a.km == null && b.km == null) return 0;
      if (a.km == null) return 1;
      if (b.km == null) return -1;
      return a.km!.compareTo(b.km!);
    });
    return withDist.map((e) => e.shop).toList();
  }

  void addAddress({
    required String label,
    required String houseFlat,
    required String landmark,
    bool makeDefault = true,
  }) {
    if (makeDefault) {
      for (final a in addresses) {
        a.isDefault = false;
      }
    }
    addresses.add(
      SavedAddress(
        id: generateUuidV4(),
        label: label,
        houseFlat: houseFlat,
        landmark: landmark,
        areaColony: areaColony,
        isDefault: makeDefault || addresses.isEmpty,
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void setDefaultAddress(String addressId) {
    for (final a in addresses) {
      a.isDefault = a.id == addressId;
    }
    _schedulePersist();
    notifyListeners();
  }

  void setCartQuantity(String shopId, String productId, int quantity) {
    if (quantity <= 0) {
      final shopCart = cartsByShop[shopId];
      if (shopCart == null) return;
      shopCart.remove(productId);
      if (shopCart.isEmpty) cartsByShop.remove(shopId);
      _schedulePersist();
      notifyListeners();
      return;
    }
    if (!shops.any((s) => s.id == shopId)) return;
    final inv = inventoryForShop(shopId);
    if (!inv.any((i) => i.product.id == productId)) return;
    final shopCart = cartsByShop.putIfAbsent(shopId, () => {});
    shopCart[productId] = quantity;
    _schedulePersist();
    notifyListeners();
  }

  void clearCart({String? shopId}) {
    if (shopId == null) {
      cartsByShop.clear();
    } else {
      cartsByShop.remove(shopId);
    }
    _schedulePersist();
    notifyListeners();
  }

  Future<ShopOnboardingRequest> submitShopOnboardingRequest({
    required String shopName,
    required String ownerName,
    required String phone,
    required String streetLandmark,
    required String area,
    required String openTime,
    required String closeTime,
    required double minOrderAmount,
    required List<String> categories,
    double? latitude,
    double? longitude,
    String businessNotes = '',
  }) async {
    final account = currentAccount;
    final ownerId = account?.id ?? 'usr-guest';
    final ownerEmail = account?.email ?? 'owner@purchoony.in';
    final shopLat = latitude ?? userLocation.latitude;
    final shopLng = longitude ?? userLocation.longitude;

    if (SupabaseConfig.isConfigured && account != null) {
      final row = await _supabase.submitShopOnboardingRequest(
        ownerEmail: ownerEmail,
        shopName: shopName,
        ownerName: ownerName,
        phone: phone,
        streetLandmark: streetLandmark,
        areaColony: area,
        openTime: openTime,
        closeTime: closeTime,
        minOrderAmount: minOrderAmount,
        categories: categories,
        latitude: shopLat,
        longitude: shopLng,
        businessNotes: businessNotes,
      );
      final req = ShopOnboardingRequest(
        id: row['id'] as String,
        ownerId: ownerId,
        ownerEmail: ownerEmail,
        shopName: shopName.trim(),
        ownerName: ownerName.trim(),
        phone: phone.trim(),
        streetLandmark: streetLandmark.trim(),
        areaColony: area.trim(),
        openTime: openTime.trim(),
        closeTime: closeTime.trim(),
        minOrderAmount: minOrderAmount,
        categories: List<String>.from(categories),
        latitude: shopLat,
        longitude: shopLng,
        businessNotes: businessNotes.trim(),
        status: ShopOnboardingStatus.pendingApproval,
        submittedAt: DateTime.now(),
      );
      _onboardingByOwnerId[ownerId] = req;
      _schedulePersist();
      notifyListeners();
      return req;
    }

    final existing = _onboardingByOwnerId[ownerId];
    final req = ShopOnboardingRequest(
      id: existing?.id ?? generateUuidV4(),
      ownerId: ownerId,
      ownerEmail: ownerEmail,
      shopName: shopName.trim(),
      ownerName: ownerName.trim(),
      phone: phone.trim(),
      streetLandmark: streetLandmark.trim(),
      areaColony: area.trim(),
      openTime: openTime.trim(),
      closeTime: closeTime.trim(),
      minOrderAmount: minOrderAmount,
      categories: List<String>.from(categories),
      latitude: shopLat,
      longitude: shopLng,
      businessNotes: businessNotes.trim(),
      status: ShopOnboardingStatus.pendingApproval,
      submittedAt: DateTime.now(),
    );
    _onboardingByOwnerId[ownerId] = req;
    ownedShopId = null;
    pushNotification(
      title: 'Shop onboarding request submitted',
      body: '${req.shopName} is awaiting admin verification before going live.',
    );
    _schedulePersist();
    notifyListeners();
    return req;
  }

  Future<ShopOnboardingStatus> refreshShopOnboardingStatus() async {
    if (SupabaseConfig.isConfigured) {
      await _hydrateSupabaseSession();
    }
    return onboardingStatus;
  }

  /// Preview helper (for local testing before Admin app is built):
  /// simulates background admin approval so the shop goes live immediately.
  KiranaShop? simulateAdminApprovalForDemo() {
    final req = currentOnboardingRequest;
    if (req == null || currentAccount == null) return null;
    if (req.status == ShopOnboardingStatus.approved && ownedShopId != null) {
      final existing = shops.where((s) => s.id == ownedShopId);
      if (existing.isNotEmpty) return existing.first;
    }
    final normalizedEmail = currentAccount!.email.toLowerCase();
    final record = _localUsers[normalizedEmail];
    if (record?.ownedShopId != null) {
      final existing = shops.where((s) => s.id == record!.ownedShopId);
      if (existing.isNotEmpty) {
        ownedShopId = existing.first.id;
        req.status = ShopOnboardingStatus.approved;
        return existing.first;
      }
    }
    final shop = registerShop(
      name: req.shopName,
      ownerName: req.ownerName,
      phone: req.phone,
      streetLandmark: req.streetLandmark,
      area: req.areaColony,
      openTime: req.openTime,
      closeTime: req.closeTime,
      minOrderAmount: req.minOrderAmount,
      categories: req.categories,
      latitude: req.latitude,
      longitude: req.longitude,
    );
    req.status = ShopOnboardingStatus.approved;
    req.reviewedAt = DateTime.now();
    req.adminNotes = 'Approved in background review.';
    ownedShopId = shop.id;
    if (record != null) {
      record.ownedShopId = shop.id;
    }
    pushNotification(
      title: '${shop.name} approved & onboarded',
      body: 'Your store is now live for nearby customers in ${shop.areaColony}.',
    );
    _schedulePersist();
    notifyListeners();
    return shop;
  }

  List<ShopOnboardingRequest> get allOnboardingRequests =>
      _onboardingByOwnerId.values.toList();

  Future<void> adminApproveShopRequest(String requestId, {String? adminNotes}) async {
    ShopOnboardingRequest? targetReq;
    for (final req in _onboardingByOwnerId.values) {
      if (req.id == requestId) {
        targetReq = req;
        break;
      }
    }
    if (targetReq == null) return;
    if (targetReq.status == ShopOnboardingStatus.approved) return;

    LocalUserRecord? ownerRecord;
    for (final record in _localUsers.values) {
      if (record.account.id == targetReq.ownerId) {
        ownerRecord = record;
        break;
      }
    }
    if (ownerRecord?.ownedShopId != null &&
        shops.any((s) => s.id == ownerRecord!.ownedShopId)) {
      targetReq.status = ShopOnboardingStatus.approved;
      targetReq.reviewedAt ??= DateTime.now();
      targetReq.adminNotes ??= adminNotes ?? 'Approved via Local Admin Panel.';
      _schedulePersist();
      notifyListeners();
      return;
    }

    final shop = registerShop(
      name: targetReq.shopName,
      ownerName: targetReq.ownerName,
      phone: targetReq.phone,
      streetLandmark: targetReq.streetLandmark,
      area: targetReq.areaColony,
      openTime: targetReq.openTime,
      closeTime: targetReq.closeTime,
      minOrderAmount: targetReq.minOrderAmount,
      categories: targetReq.categories,
      latitude: targetReq.latitude,
      longitude: targetReq.longitude,
    );

    targetReq.status = ShopOnboardingStatus.approved;
    targetReq.reviewedAt = DateTime.now();
    targetReq.adminNotes = adminNotes ?? 'Approved via Local Admin Panel.';

    if (ownerRecord != null) {
      ownerRecord.ownedShopId = shop.id;
    }

    pushNotification(
      title: '${shop.name} approved & now live',
      body: 'Admin approved ${targetReq.shopName} in ${targetReq.areaColony}.',
    );
    _schedulePersist();
    notifyListeners();
  }

  Future<void> adminRejectShopRequest(String requestId, {String? notes}) async {
    ShopOnboardingRequest? targetReq;
    for (final req in _onboardingByOwnerId.values) {
      if (req.id == requestId) {
        targetReq = req;
        break;
      }
    }
    if (targetReq == null) return;
    if (targetReq.status == ShopOnboardingStatus.approved) return;

    targetReq.status = ShopOnboardingStatus.rejected;
    targetReq.reviewedAt = DateTime.now();
    targetReq.adminNotes = notes ?? 'Application rejected. Please update details.';

    pushNotification(
      title: '${targetReq.shopName} application rejected',
      body: notes ?? 'Please review requested changes and resubmit.',
    );
    _schedulePersist();
    notifyListeners();
  }

  KiranaShop registerShop({
    required String name,
    required String ownerName,
    required String phone,
    required String streetLandmark,
    String? area,
    required String openTime,
    required String closeTime,
    required double minOrderAmount,
    required List<String> categories,
    double? latitude,
    double? longitude,
  }) {
    final id = generateUuidV4();
    final shopLat = latitude ?? userLocation.latitude;
    final shopLng = longitude ?? userLocation.longitude;
    final shop = KiranaShop(
      id: id,
      name: name,
      ownerName: ownerName,
      phone: phone,
      streetLandmark: streetLandmark,
      areaColony: (area != null && area.trim().isNotEmpty) ? area.trim() : areaColony,
      walkDistanceLabel: 'Location saved',
      openTime: openTime,
      closeTime: closeTime,
      minOrderAmount: minOrderAmount,
      categories: categories,
      latitude: shopLat,
      longitude: shopLng,
    );
    shops.insert(0, shop);
    _inventories[id] = masterProducts
        .map(
          (p) => ShopInventoryItem(
            shopId: id,
            product: p,
            price: p.referencePrice,
            isStocked: categories.contains(p.category),
          ),
        )
        .toList();
    activeShopId = id;
    _schedulePersist();
    notifyListeners();
    return shop;
  }

  int get loadedLiveProductCount =>
      masterProducts.where((p) => p.isLiveCatalogItem).length;

  /// Loads active rows from `public.master_products` (`is_active = true`) in a
  /// strictly read-only, paginated way, falling back to local demo items if
  /// offline or blocked by permissions/RLS.
  Future<void> loadLiveCatalog({bool reset = false, int pageSize = 20}) async {
    if (isCatalogLoading) return;
    if (reset) {
      _liveCatalogOffset = 0;
    }

    isCatalogLoading = true;
    if (reset && catalogMode != CatalogSourceMode.liveSupabase) {
      catalogMode = CatalogSourceMode.loading;
    }
    if (!_disposed) notifyListeners();

    final result = await _catalogDataSource.fetchActiveProducts(
      limit: pageSize,
      offset: _liveCatalogOffset,
    );
    if (_disposed) return;

    isCatalogLoading = false;
    if (result.fromLiveSource) {
      final merged = _mergeCatalogProducts(result.items);
      _liveCatalogOffset += result.items.length;
      hasMoreLiveCatalog = result.hasMore;
      liveCatalogTotalCount = result.totalCount;
      catalogMode = CatalogSourceMode.liveSupabase;
      catalogDiagnosticMessage = null;
      if (merged) {
        _schedulePersist();
      }
    } else {
      catalogMode = CatalogSourceMode.localFallback;
      hasMoreLiveCatalog = false;
      catalogDiagnosticMessage =
          result.errorMessage ?? 'Using offline demo master catalogue.';
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> loadMoreLiveCatalog({int pageSize = 20}) async {
    if (!hasMoreLiveCatalog || isCatalogLoading) return;
    await loadLiveCatalog(reset: false, pageSize: pageSize);
  }

  /// Queries `public.master_products` server-side so large catalogues remain
  /// searchable without downloading the full table to mobile memory.
  Future<void> searchLiveCatalog(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || trimmed == _lastServerSearch) return;
    _lastServerSearch = trimmed;

    final result = await _catalogDataSource.fetchActiveProducts(
      limit: 25,
      offset: 0,
      query: trimmed,
    );
    if (_disposed) return;
    if (result.fromLiveSource && result.items.isNotEmpty) {
      final merged = _mergeCatalogProducts(result.items);
      catalogMode = CatalogSourceMode.liveSupabase;
      catalogDiagnosticMessage = null;
      if (merged) {
        _schedulePersist();
      }
      if (!_disposed) notifyListeners();
    }
  }

  bool _mergeCatalogProducts(List<MasterProduct> incoming) {
    if (incoming.isEmpty) return false;
    bool changed = false;

    for (final rawProduct in incoming) {
      final existingIdx = masterProducts.indexWhere((p) => p.id == rawProduct.id);
      final existingBarcode =
          existingIdx != -1 ? masterProducts[existingIdx].barcode : null;
      final product = (rawProduct.barcode == null || rawProduct.barcode!.isEmpty) &&
              existingBarcode != null &&
              existingBarcode.isNotEmpty
          ? rawProduct.copyWith(barcode: existingBarcode)
          : rawProduct;

      if (existingIdx == -1) {
        masterProducts.add(product);
        changed = true;
      } else {
        masterProducts[existingIdx] = product;
        changed = true;
      }

      for (final shop in shops) {
        final shopInv = _inventories.putIfAbsent(shop.id, () => []);
        final invIdx = shopInv.indexWhere((i) => i.product.id == product.id);
        if (invIdx == -1) {
          final defaultStocked = _defaultStockedForLiveProduct(shop, product);
          shopInv.add(
            ShopInventoryItem(
              shopId: shop.id,
              product: product,
              price: product.referencePrice,
              isStocked: defaultStocked,
            ),
          );
          changed = true;
        } else {
          // Refresh read-only product metadata while preserving shop price/stock
          // and any locally linked barcode.
          final existing = shopInv[invIdx];
          final invBarcode = existing.product.barcode;
          final mergedForShop =
              (product.barcode == null || product.barcode!.isEmpty) &&
                      invBarcode != null &&
                      invBarcode.isNotEmpty
                  ? product.copyWith(barcode: invBarcode)
                  : product;
          shopInv[invIdx] = ShopInventoryItem(
            shopId: existing.shopId,
            product: mergedForShop,
            price: existing.price,
            isStocked: existing.isStocked,
            isLowStock: existing.isLowStock,
            isLooseWeight: existing.isLooseWeight,
          );
        }
      }
    }
    return changed;
  }

  bool _defaultStockedForLiveProduct(KiranaShop shop, MasterProduct product) {
    if (shop.id == 'shop-2') {
      final cat = product.category.toLowerCase();
      return cat.contains('dairy') ||
          cat.contains('snack') ||
          cat.contains('biscuit') ||
          cat.contains('chips') ||
          cat.contains('drink');
    }
    if (shop.id == 'shop-1' || shop.id == 'shop-3') {
      return true;
    }
    return shop.categories.contains(product.category);
  }

  void updateStockItem({
    required String shopId,
    required String productId,
    bool? isStocked,
    double? price,
  }) {
    final list = _inventories[shopId];
    if (list == null) return;
    final idx = list.indexWhere((i) => i.product.id == productId);
    if (idx == -1) return;
    if (isStocked != null) list[idx].isStocked = isStocked;
    if (price != null && price.isFinite && price > 0) list[idx].price = price;
    _schedulePersist();
    notifyListeners();
  }

  PurchoonyOrder placeOrder({
    required KiranaShop shop,
    required String deliveryAddress,
    required String deliveryNote,
    DeliverySlot deliverySlot = DeliverySlot.deliverNow,
    PaymentMethod paymentMethod = PaymentMethod.cod,
    String voiceOrListNote = '',
    String? slipPhotoPath,
  }) {
    // Enforce strict Cash on Delivery (COD) only
    final effectivePayment = PaymentMethod.cod;

    final shopMatches = shops.where((s) => s.id == shop.id);
    if (shopMatches.isEmpty) {
      throw ArgumentError('Shop does not exist.');
    }
    final canonicalShop = shopMatches.first;
    if (!canonicalShop.isOpen) {
      throw StateError('Shop is currently closed and not accepting orders.');
    }

    final inv = inventoryForShop(canonicalShop.id);
    final shopCart = cartForShop(canonicalShop.id);
    if (shopCart.isEmpty && voiceOrListNote.trim().isEmpty) {
      throw StateError('Cart is empty.');
    }

    final items = <OrderItem>[];
    shopCart.forEach((productId, qty) {
      if (qty <= 0) return;
      final match = inv.where(
        (i) => i.shopId == canonicalShop.id && i.product.id == productId,
      );
      if (match.isEmpty) {
        throw StateError('Product $productId does not belong to shop inventory.');
      }
      final invItem = match.first;
      if (!invItem.isStocked) {
        throw StateError('Product ${invItem.product.name} is out of stock.');
      }
      if (!invItem.price.isFinite || invItem.price <= 0) {
        throw StateError('Invalid product price for ${invItem.product.name}.');
      }

      items.add(
        OrderItem(
          id: generateUuidV4(),
          productId: productId,
          productName: invItem.product.name,
          packSize: invItem.product.packSize,
          unitPrice: invItem.price,
          quantity: qty,
          barcode: invItem.product.barcode,
          isLooseWeight: invItem.isLooseWeight,
          finalWeightKg: invItem.isLooseWeight ? qty.toDouble() : null,
        ),
      );
    });

    // Prevent duplicate order creation on rapid identical retries within 3 seconds
    final now = DateTime.now();
    String itemSignature(List<OrderItem> list) {
      final parts = list.map((i) => '${i.productId}:${i.quantity}').toList()
        ..sort();
      return parts.join('|');
    }

    final currentSig = itemSignature(items);
    final normalizedAddress = deliveryAddress.trim();
    final normalizedListNote = voiceOrListNote.trim();
    if (orders.isNotEmpty) {
      final lastOrder = orders.first;
      if (lastOrder.shopId == canonicalShop.id &&
          now.difference(lastOrder.placedAt).inSeconds < 3 &&
          lastOrder.deliveryAddress.trim() == normalizedAddress &&
          lastOrder.voiceOrListNote.trim() == normalizedListNote &&
          itemSignature(lastOrder.items) == currentSig) {
        return lastOrder;
      }
    }

    final order = PurchoonyOrder(
      id: generateUuidV4(),
      orderCode: 'PC-$_orderSeq',
      shopId: canonicalShop.id,
      shopName: canonicalShop.name,
      shopPhone: canonicalShop.phone,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      deliveryNote: deliveryNote,
      items: items,
      status: OrderStatus.placed,
      placedAt: now,
      deliverySlot: deliverySlot,
      paymentMethod: effectivePayment,
      voiceOrListNote: voiceOrListNote,
      slipPhotoPath: slipPhotoPath,
      logs: [
        OrderStatusLog(
          status: OrderStatus.placed,
          note:
              'Order sent to ${canonicalShop.name} (${deliverySlot.label} · Cash on Delivery).',
          timestamp: now,
        ),
      ],
    );
    _orderSeq++;
    orders.insert(0, order);
    pushNotification(
      title: 'New order #${order.orderCode} arrived',
      body: '$customerName · ${deliverySlot.label} · Cash on Delivery',
    );
    playIncomingOrderAlertSound(enabled: incomingAlertSoundEnabled);
    clearCart(shopId: canonicalShop.id);
    _schedulePersist();
    notifyListeners();
    return order;
  }

  void shopReviewSubmit({
    required String orderId,
    required bool sendMissingAlert,
  }) {
    final order = _findOrder(orderId);
    if (order == null ||
        (order.status != OrderStatus.placed &&
            order.status != OrderStatus.reviewing &&
            order.status != OrderStatus.missingItemAlert)) {
      return;
    }
    final now = DateTime.now();

    if (sendMissingAlert && order.missingCount > 0) {
      order.status = OrderStatus.missingItemAlert;
      order.logs.add(
        OrderStatusLog(
          status: OrderStatus.missingItemAlert,
          note:
              '${order.missingCount} item(s) unavailable. Waiting for customer confirmation.',
          timestamp: now,
        ),
      );
    } else {
      // Do not allow an order awaiting customer approval to proceed directly to packing from review
      if (order.status == OrderStatus.missingItemAlert) return;

      for (final item in order.items) {
        if (item.availability == ItemAvailability.pending) {
          item.availability = ItemAvailability.available;
        }
      }
      order.status = OrderStatus.packing;
      order.logs.add(
        OrderStatusLog(
          status: OrderStatus.packing,
          note: 'All items confirmed. Packing started.',
          timestamp: now,
        ),
      );
    }
    _schedulePersist();
    notifyListeners();
  }

  /// Handles mid-packing stockout: moves order back to customer approval
  /// and optionally flips the item off inside `My Shop Stock`.
  void reportMissingDuringPacking({
    required String orderId,
    required String orderItemId,
    required bool markOutOfStockInShop,
    String? substituteName,
    double? substitutePrice,
  }) {
    final order = _findOrder(orderId);
    if (order == null ||
        (order.status != OrderStatus.placed &&
            order.status != OrderStatus.reviewing &&
            order.status != OrderStatus.packing)) {
      return;
    }
    final itemMatches = order.items.where((i) => i.id == orderItemId);
    if (itemMatches.isEmpty) return;
    final item = itemMatches.first;
    item.availability = ItemAvailability.missing;
    item.missingStage = MissingStage.packing;
    item.substituteName = substituteName;
    item.substitutePrice = (substitutePrice != null &&
            substitutePrice.isFinite &&
            substitutePrice >= 0)
        ? substitutePrice
        : null;
    item.customerChoice = CustomerMissingChoice.pending;

    if (markOutOfStockInShop) {
      updateStockItem(
        shopId: order.shopId,
        productId: item.productId,
        isStocked: false,
      );
    }

    order.status = OrderStatus.missingItemAlert;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.missingItemAlert,
        note: '${item.productName} ran out while packing. Customer notified.',
        timestamp: DateTime.now(),
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void customerApproveMissingUpdate({
    required String orderId,
    required bool acceptSubstitutes,
  }) {
    final order = _findOrder(orderId);
    if (order == null || order.status != OrderStatus.missingItemAlert) {
      return;
    }

    for (final item in order.items) {
      if (item.availability == ItemAvailability.missing) {
        if (acceptSubstitutes && item.substituteName != null) {
          item.customerChoice = CustomerMissingChoice.acceptedSubstitute;
        } else {
          item.customerChoice = CustomerMissingChoice.removed;
        }
      } else {
        item.availability = ItemAvailability.available;
      }
    }

    order.status = OrderStatus.packing;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.packing,
        note: 'Customer approved updated order. Continuing packing.',
        timestamp: DateTime.now(),
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void cancelOrder(String orderId, {String note = 'Order cancelled.'}) {
    final order = _findOrder(orderId);
    if (order == null ||
        order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.closed ||
        order.status == OrderStatus.delivered) {
      return;
    }
    final now = DateTime.now();
    final chargedAmount = order.adjustedTotal;
    order.status = OrderStatus.cancelled;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.cancelled,
        note: note,
        timestamp: now,
      ),
    );
    if (order.paymentMethod == PaymentMethod.khata && chargedAmount > 0) {
      khataEntries.insert(
        0,
        KhataEntry(
          id: generateUuidV4(),
          dateLabel: 'Today',
          description: 'Order #${order.orderCode} cancelled (Khata reversed)',
          amount: -chargedAmount,
        ),
      );
    }
    pushNotification(
      title: 'Order #${order.orderCode} cancelled',
      body: note,
    );
    _schedulePersist();
    notifyListeners();
  }

  void markOutForDelivery(String orderId) {
    final order = _findOrder(orderId);
    if (order == null || order.status != OrderStatus.packing) return;
    order.status = OrderStatus.outForDelivery;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.outForDelivery,
        note: 'Bag packed and out for local delivery (${order.assignedHelper}).',
        timestamp: DateTime.now(),
      ),
    );
    pushNotification(
      title: 'Order #${order.orderCode} out for delivery',
      body: '${order.assignedHelper} is carrying your order.',
    );
    _schedulePersist();
    notifyListeners();
  }

  void markDelivered(String orderId) {
    final order = _findOrder(orderId);
    if (order == null || order.status != OrderStatus.outForDelivery) return;
    final now = DateTime.now();
    order.status = OrderStatus.delivered;
    order.deliveredAt = now;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.delivered,
        note: 'Marked delivered by shopkeeper. Waiting for customer closure.',
        timestamp: now,
      ),
    );
    pushNotification(
      title: 'Order #${order.orderCode} delivered',
      body: 'Please verify received items and close the order.',
    );
    _schedulePersist();
    notifyListeners();
  }

  void customerCloseOrder(String orderId, {int? rating}) {
    final order = _findOrder(orderId);
    if (order == null || order.status != OrderStatus.delivered) {
      return;
    }
    final safeRating =
        (rating != null && rating >= 1 && rating <= 5) ? rating : null;
    final now = DateTime.now();
    order.status = OrderStatus.closed;
    order.deliveryRating = safeRating;
    order.closedAt = now;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.closed,
        note: 'Customer confirmed receipt and closed the order.',
        timestamp: now,
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void reportOrderIssue({
    required String orderId,
    required String itemName,
    required IssueReason reason,
    required String note,
  }) {
    if (_findOrder(orderId) == null) return;
    issues.insert(
      0,
      OrderIssue(
        id: generateUuidV4(),
        orderId: orderId,
        itemName: itemName,
        reason: reason,
        note: note,
        createdAt: DateTime.now(),
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void reorderToCart(PurchoonyOrder pastOrder) {
    final targetCart = <String, int>{};
    final inv = inventoryForShop(pastOrder.shopId);
    for (final item in pastOrder.items) {
      final available = inv.where((i) => i.product.id == item.productId && i.isStocked);
      if (available.isNotEmpty) {
        targetCart[item.productId] = item.quantity;
      }
    }
    if (targetCart.isNotEmpty) {
      cartsByShop[pastOrder.shopId] = targetCart;
      _schedulePersist();
    }
    notifyListeners();
  }

  PurchoonyOrder? findOrder(String id) => _findOrder(id);

  PurchoonyOrder? _findOrder(String id) {
    final match = orders.where((o) => o.id == id);
    return match.isEmpty ? null : match.first;
  }

  /// Looks up a packaged shop inventory item by its EAN-13/UPC barcode.
  ShopInventoryItem? findInventoryItemByBarcode(String shopId, String rawBarcode) {
    final code = rawBarcode.trim();
    if (code.isEmpty) return null;
    final inv = inventoryForShop(shopId);
    final match = inv.where((i) => i.product.barcode == code);
    return match.isEmpty ? null : match.first;
  }

  /// Links a newly scanned barcode to an existing master product across shops
  /// and switches the active shop's item ON for quick onboarding.
  void assignBarcodeToProduct({
    required String shopId,
    required String productId,
    required String barcode,
  }) {
    final code = barcode.trim();
    if (code.isEmpty) return;

    final masterIdx = masterProducts.indexWhere((p) => p.id == productId);
    if (masterIdx != -1) {
      final updated = masterProducts[masterIdx].copyWith(barcode: code);
      masterProducts[masterIdx] = updated;

      for (final list in _inventories.values) {
        for (var i = 0; i < list.length; i++) {
          if (list[i].product.id == productId) {
            list[i] = ShopInventoryItem(
              shopId: list[i].shopId,
              product: updated,
              price: list[i].price,
              isStocked: list[i].shopId == shopId ? true : list[i].isStocked,
              isLowStock: list[i].isLowStock,
              isLooseWeight: list[i].isLooseWeight,
            );
          }
        }
      }
      _schedulePersist();
      notifyListeners();
    }
  }

  void loadBasketToCart(SavedBasket basket, KiranaShop shop) {
    final targetCart = <String, int>{};
    final inv = inventoryForShop(shop.id);
    for (final item in basket.items) {
      final stocked = inv.where((i) => i.product.id == item.productId && i.isStocked);
      if (stocked.isNotEmpty) {
        targetCart[item.productId] = item.quantity;
      }
    }
    if (targetCart.isNotEmpty) {
      cartsByShop[shop.id] = targetCart;
      _schedulePersist();
    }
    notifyListeners();
  }

  void saveCurrentCartAsBasket(String name, {String? shopId}) {
    final targetShopId = shopId ?? (activeCartShopIds.isNotEmpty ? activeCartShopIds.first : null);
    if (targetShopId == null) return;
    final shopCart = cartForShop(targetShopId);
    if (shopCart.isEmpty) return;
    final inv = inventoryForShop(targetShopId);
    final items = <SavedBasketItem>[];
    shopCart.forEach((productId, qty) {
      final hit = inv.where((i) => i.product.id == productId);
      if (hit.isNotEmpty) {
        items.add(
          SavedBasketItem(
            productId: productId,
            productName: hit.first.product.name,
            packSize: hit.first.product.packSize,
            quantity: qty,
            price: hit.first.price,
          ),
        );
      }
    });
    if (items.isEmpty) return;
    savedBaskets.insert(
      0,
      SavedBasket(
        id: generateUuidV4(),
        name: name.trim(),
        items: items,
      ),
    );
    _schedulePersist();
    notifyListeners();
  }

  void settleKhataPayment(double amount, {String note = 'Cash settled at shop counter'}) {
    if (amount <= 0) return;
    khataEntries.insert(
      0,
      KhataEntry(
        id: generateUuidV4(),
        dateLabel: 'Today',
        description: note,
        amount: -amount,
      ),
    );
    pushNotification(
      title: 'Khata payment recorded',
      body: '₹${amount.round()} settled against your monthly credit tab.',
    );
    _schedulePersist();
    notifyListeners();
  }

  void setLooseItemWeight({
    required String orderId,
    required String orderItemId,
    required double finalWeightKg,
  }) {
    final order = _findOrder(orderId);
    if (order == null ||
        order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.closed ||
        !finalWeightKg.isFinite ||
        finalWeightKg <= 0) {
      return;
    }
    final match = order.items.where((i) => i.id == orderItemId);
    if (match.isEmpty) return;
    match.first.finalWeightKg = finalWeightKg;
    _schedulePersist();
    notifyListeners();
  }

  void assignDeliveryHelper(String orderId, String helper) {
    final order = _findOrder(orderId);
    if (order == null ||
        order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.closed) {
      return;
    }
    order.assignedHelper = helper;
    _schedulePersist();
    notifyListeners();
  }

  void markHelperCashSettled(String orderId) {
    final order = _findOrder(orderId);
    if (order == null || order.status == OrderStatus.cancelled) return;
    order.cashCollected = true;
    _schedulePersist();
    notifyListeners();
  }

  void setLowStockFlag({
    required String shopId,
    required String productId,
    required bool isLowStock,
  }) {
    final inv = inventoryForShop(shopId);
    final idx = inv.indexWhere((i) => i.product.id == productId);
    if (idx == -1) return;
    inv[idx].isLowStock = isLowStock;
    _schedulePersist();
    notifyListeners();
  }

  int bulkUpdatePrices({
    required String shopId,
    required bool byCategory,
    required String filterValue,
    required bool isPercent,
    required double amount,
  }) {
    if (!amount.isFinite) return 0;
    final inv = inventoryForShop(shopId);
    int updated = 0;
    for (final item in inv) {
      final matches = byCategory
          ? item.product.category == filterValue
          : item.product.brand == filterValue;
      if (!matches) continue;
      final next = isPercent ? item.price * (1 + amount / 100.0) : item.price + amount;
      if (!next.isFinite) continue;
      item.price = next < 1 ? 1 : next.roundToDouble();
      updated++;
    }
    if (updated > 0) {
      _schedulePersist();
    }
    notifyListeners();
    return updated;
  }

  void pushNotification({required String title, required String body}) {
    notifications.insert(
      0,
      AppNotification(
        id: generateUuidV4(),
        title: title,
        body: body,
        createdAt: DateTime.now(),
      ),
    );
    _schedulePersist();
  }

  void markAllNotificationsRead() {
    for (final n in notifications) {
      n.read = true;
    }
    _schedulePersist();
    notifyListeners();
  }

  void toggleIncomingAlertSound(bool enabled) {
    incomingAlertSoundEnabled = enabled;
    _schedulePersist();
    notifyListeners();
  }

  String buildDailyCashSummaryCsv(String shopId) {
    final shopOrders = orders.where((o) => o.shopId == shopId).toList();
    final closedCod = shopOrders
        .where((o) => o.status == OrderStatus.closed && o.paymentMethod == PaymentMethod.cod)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);
    final closedKhata = shopOrders
        .where((o) => o.status == OrderStatus.closed && o.paymentMethod == PaymentMethod.khata)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);
    final pendingHelperCash = shopOrders
        .where((o) =>
            (o.status == OrderStatus.outForDelivery || o.status == OrderStatus.delivered) &&
            o.paymentMethod == PaymentMethod.cod &&
            !o.cashCollected)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);

    final buf = StringBuffer()
      ..writeln('Order,Customer,Status,Payment,Slot,Helper,Total (INR),Cash Settled');
    for (final o in shopOrders) {
      buf.writeln(
        '${o.orderCode},"${o.customerName}",${o.status.dbValue},${o.paymentMethod.name},${o.deliverySlot.name},"${o.assignedHelper}",${o.adjustedTotal.round()},${o.cashCollected ? "Yes" : "No"}',
      );
    }
    buf
      ..writeln()
      ..writeln('Total COD Collected,${closedCod.round()}')
      ..writeln('Monthly Khata Posted,${closedKhata.round()}')
      ..writeln('Pending Helper Cash,${pendingHelperCash.round()}');
    return buf.toString();
  }

  void _seedDemoData() {
    addresses.addAll([
      SavedAddress(
        id: 'addr-1',
        label: 'Home',
        houseFlat: 'Flat 204, Green Residency',
        landmark: 'Opposite Ganesh Temple',
        areaColony: areaColony,
        isDefault: true,
      ),
      SavedAddress(
        id: 'addr-2',
        label: 'Parents House',
        houseFlat: '12th Main, 2nd Cross',
        landmark: 'Near Colony Park',
        areaColony: areaColony,
      ),
    ]);

    masterProducts.addAll(LocalDemoCatalogDataSource.seededDemoProducts);

    shops.addAll([
      KiranaShop(
        id: 'shop-1',
        name: 'Sri Lakshmi Provision Store',
        ownerName: 'Venkatesh Rao',
        phone: '+919845067890',
        streetLandmark: '4th Block Main Road, Near Bus Stop',
        areaColony: areaColony,
        walkDistanceLabel: '180 m · 2 min walk',
        openTime: '7:00 AM',
        closeTime: '10:00 PM',
        minOrderAmount: 100,
        categories: ['Atta & Rice', 'Dal & Pulses', 'Oil & Ghee', 'Dairy', 'Spices & Staples'],
        latitude: 12.9729,
        longitude: 77.6424,
        storefrontPhoto: 'assets/products/oil.jpg',
      ),
      KiranaShop(
        id: 'shop-2',
        name: 'Gupta General & Dairy',
        ownerName: 'Mahesh Gupta',
        phone: '+919900112233',
        streetLandmark: '3rd Cross, Behind Post Office',
        areaColony: areaColony,
        walkDistanceLabel: '300 m · 4 min walk',
        openTime: '6:30 AM',
        closeTime: '9:30 PM',
        minOrderAmount: 50,
        categories: ['Dairy', 'Snacks', 'Spices & Staples'],
        latitude: 12.9742,
        longitude: 77.6395,
        storefrontPhoto: 'assets/products/butter.jpg',
      ),
      KiranaShop(
        id: 'shop-3',
        name: 'Annapurna Kirana Mart',
        ownerName: 'Savitri Devi',
        phone: '+919740044556',
        streetLandmark: '6th Main Corner, Near Park',
        areaColony: areaColony,
        walkDistanceLabel: '450 m · 6 min walk',
        openTime: '7:30 AM',
        closeTime: '10:30 PM',
        minOrderAmount: 150,
        categories: ['Atta & Rice', 'Dal & Pulses', 'Oil & Ghee', 'Dairy', 'Spices & Staples', 'Snacks'],
        latitude: 12.9688,
        longitude: 77.6441,
        storefrontPhoto: 'assets/products/rice.jpg',
      ),
    ]);

    // Give each shop realistic partial inventory, low-stock flags, and loose-weight items
    final lowStockIds = {'p1', 'p3', 'p7', 'p11'};
    final looseIds = {'p2', 'p3', 'p10'};
    _inventories['shop-1'] = masterProducts.map((p) {
      final stocked = !['p5', 'p12'].contains(p.id); // Does not keep Fortune Oil or Parle-G
      return ShopInventoryItem(
        shopId: 'shop-1',
        product: p,
        price: p.mrp,
        isStocked: stocked,
        isLowStock: lowStockIds.contains(p.id),
        isLooseWeight: looseIds.contains(p.id),
      );
    }).toList();

    _inventories['shop-2'] = masterProducts.map((p) {
      final stocked = ['p7', 'p8', 'p9', 'p10', 'p11', 'p12'].contains(p.id);
      return ShopInventoryItem(
        shopId: 'shop-2',
        product: p,
        price: p.mrp,
        isStocked: stocked,
        isLowStock: p.id == 'p7',
        isLooseWeight: looseIds.contains(p.id),
      );
    }).toList();

    _inventories['shop-3'] = masterProducts.map((p) {
      return ShopInventoryItem(
        shopId: 'shop-3',
        product: p,
        price: p.mrp - (p.mrp > 100 ? 5 : 0),
        isStocked: true,
        isLowStock: p.id == 'p3',
        isLooseWeight: looseIds.contains(p.id),
      );
    }).toList();

    savedBaskets.addAll(const [
      SavedBasket(
        id: 'b-1',
        name: 'Monthly Family Essentials',
        items: [
          SavedBasketItem(productId: 'p1', productName: 'Aashirvaad Atta', packSize: '5 kg', quantity: 1, price: 245),
          SavedBasketItem(productId: 'p3', productName: 'Toor Dal', packSize: '1 kg', quantity: 1, price: 162),
          SavedBasketItem(productId: 'p7', productName: 'Nandini Milk', packSize: '500 ml', quantity: 2, price: 24),
          SavedBasketItem(productId: 'p9', productName: 'Tata Salt', packSize: '1 kg', quantity: 1, price: 28),
        ],
      ),
      SavedBasket(
        id: 'b-2',
        name: 'Weekly Morning Refill',
        items: [
          SavedBasketItem(productId: 'p7', productName: 'Nandini Milk', packSize: '500 ml', quantity: 3, price: 24),
          SavedBasketItem(productId: 'p8', productName: 'Amul Butter', packSize: '100 g', quantity: 1, price: 58),
        ],
      ),
    ]);

    khataEntries.addAll(const [
      KhataEntry(id: 'kh-1', dateLabel: 'Dec 24', description: 'Order #PC-1028 · Monthly ration', amount: 890),
      KhataEntry(id: 'kh-2', dateLabel: 'Dec 28', description: 'Order #PC-1035 · Dairy & staples', amount: 350),
      KhataEntry(id: 'kh-3', dateLabel: 'Dec 29', description: 'Cash settled at shop counter', amount: -500),
    ]);

    final now = DateTime.now();

    notifications.addAll([
      AppNotification(
        id: 'nt-1',
        title: 'New order #PC-1042 awaiting approval',
        body: 'Sona Masoori Rice is out of stock. Confirm revised COD total.',
        createdAt: now.subtract(const Duration(minutes: 12)),
      ),
      AppNotification(
        id: 'nt-2',
        title: 'Low stock reminder',
        body: 'Aashirvaad Atta, Toor Dal & Nandini Milk are flagged low.',
        createdAt: now.subtract(const Duration(minutes: 30)),
        read: true,
      ),
    ]);

    orders.addAll([
      // Active order needing customer missing-item reply
      PurchoonyOrder(
        id: 'ord-1042',
        orderCode: 'PC-1042',
        shopId: 'shop-1',
        shopName: 'Sri Lakshmi Provision Store',
        shopPhone: '+919845067890',
        customerName: customerName,
        customerPhone: customerPhone,
        deliveryAddress: 'Flat 204, Green Residency, Opposite Ganesh Temple',
        deliveryNote: 'Ring bell twice.',
        status: OrderStatus.missingItemAlert,
        placedAt: now.subtract(const Duration(minutes: 18)),
        items: [
          OrderItem(id: 'oi-1', productId: 'p1', productName: 'Aashirvaad Atta', packSize: '5 kg', unitPrice: 245, quantity: 1, availability: ItemAvailability.available),
          OrderItem(
            id: 'oi-2',
            productId: 'p2',
            productName: 'Sona Masoori Rice',
            packSize: '1 kg',
            unitPrice: 68,
            quantity: 1,
            availability: ItemAvailability.missing,
            missingStage: MissingStage.review,
          ),
          OrderItem(id: 'oi-3', productId: 'p7', productName: 'Nandini Milk', packSize: '500 ml', unitPrice: 24, quantity: 1, availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(status: OrderStatus.placed, note: 'Order sent to Sri Lakshmi Provision Store.', timestamp: now.subtract(const Duration(minutes: 18))),
          OrderStatusLog(status: OrderStatus.missingItemAlert, note: 'Sona Masoori Rice is out of stock. Waiting for your confirmation.', timestamp: now.subtract(const Duration(minutes: 12))),
        ],
      ),
      // Packing order for shopkeeper demo
      PurchoonyOrder(
        id: 'ord-1041',
        orderCode: 'PC-1041',
        shopId: 'shop-1',
        shopName: 'Sri Lakshmi Provision Store',
        shopPhone: '+919845067890',
        customerName: 'Meera Nair',
        customerPhone: '+919845099881',
        deliveryAddress: '5th Cross, Near School Gate',
        status: OrderStatus.packing,
        placedAt: now.subtract(const Duration(minutes: 30)),
        items: [
          OrderItem(id: 'oi-4', productId: 'p3', productName: 'Toor Dal', packSize: '1 kg', unitPrice: 162, quantity: 1, availability: ItemAvailability.available),
          OrderItem(id: 'oi-5', productId: 'p9', productName: 'Tata Salt', packSize: '1 kg', unitPrice: 28, quantity: 2, availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(status: OrderStatus.placed, note: 'Order placed.', timestamp: now.subtract(const Duration(minutes: 30))),
          OrderStatusLog(status: OrderStatus.packing, note: 'Accepted and packing started.', timestamp: now.subtract(const Duration(minutes: 22))),
        ],
      ),
      // Closed order for Cash History & Reorder demo
      PurchoonyOrder(
        id: 'ord-1039',
        orderCode: 'PC-1039',
        shopId: 'shop-1',
        shopName: 'Sri Lakshmi Provision Store',
        shopPhone: '+919845067890',
        customerName: 'Kavitha M.',
        customerPhone: '+919880011220',
        deliveryAddress: 'Flat 102, Lotus Enclave',
        status: OrderStatus.closed,
        placedAt: now.subtract(const Duration(hours: 2)),
        deliveredAt: now.subtract(const Duration(hours: 1, minutes: 35)),
        closedAt: now.subtract(const Duration(hours: 1, minutes: 28)),
        deliveryRating: 5,
        items: [
          OrderItem(id: 'oi-6', productId: 'p1', productName: 'Aashirvaad Atta', packSize: '5 kg', unitPrice: 245, quantity: 1, availability: ItemAvailability.available),
          OrderItem(id: 'oi-7', productId: 'p6', productName: 'Sunpure Sunflower Oil', packSize: '1 L', unitPrice: 142, quantity: 1, availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(status: OrderStatus.placed, note: 'Order placed.', timestamp: now.subtract(const Duration(hours: 2))),
          OrderStatusLog(status: OrderStatus.closed, note: 'Paid cash and closed by customer.', timestamp: now.subtract(const Duration(hours: 1, minutes: 28))),
        ],
      ),
    ]);
    for (final seeded in orders) {
      _acknowledgedShopOrderIds.add(seeded.id);
    }

    // Seed demo auth accounts for instant zero-config testing in Android Studio.
    _localUsers['ramesh@purchoony.in'] = LocalUserRecord(
      password: 'Password@1',
      account: AuthAccount(
        id: 'demo-customer-1',
        email: 'ramesh@purchoony.in',
        fullName: customerName,
        phone: customerPhone,
        areaColony: areaColony,
        role: UserRole.customer,
        emailVerified: true,
      ),
    );
    _localUsers['newshop@purchoony.in'] = LocalUserRecord(
      password: 'Password@1',
      account: AuthAccount(
        id: 'demo-shopkeeper-new',
        email: 'newshop@purchoony.in',
        fullName: 'Kiran Patel',
        phone: '+919845099112',
        areaColony: areaColony,
        role: UserRole.shopkeeper,
        emailVerified: true,
      ),
    );
    _localUsers['lakshmi@purchoony.in'] = LocalUserRecord(
      password: 'Password@1',
      ownedShopId: 'shop-1',
      account: AuthAccount(
        id: 'demo-shopkeeper-approved',
        email: 'lakshmi@purchoony.in',
        fullName: 'Venkatesh Rao',
        phone: '+919845067890',
        areaColony: areaColony,
        role: UserRole.shopkeeper,
        emailVerified: true,
      ),
    );
    _localUsers['admin@purchoony.in'] = LocalUserRecord(
      password: 'Password@1',
      account: AuthAccount(
        id: 'demo-admin-1',
        email: 'admin@purchoony.in',
        fullName: 'Purchoony Admin',
        phone: '+919999999999',
        areaColony: areaColony,
        role: UserRole.shopkeeper,
        emailVerified: true,
      ),
    );
    _onboardingByOwnerId['demo-shopkeeper-approved'] = ShopOnboardingRequest(
      id: 'REQ-1001',
      ownerId: 'demo-shopkeeper-approved',
      ownerEmail: 'lakshmi@purchoony.in',
      shopName: 'Sri Lakshmi Provision Store',
      ownerName: 'Venkatesh Rao',
      phone: '+919845067890',
      streetLandmark: '4th Block Main Road, Near Bus Stop',
      areaColony: areaColony,
      openTime: '7:00 AM',
      closeTime: '10:00 PM',
      minOrderAmount: 100,
      categories: const ['Atta & Rice', 'Dal & Pulses', 'Oil & Ghee', 'Dairy', 'Spices & Staples'],
      latitude: 12.9729,
      longitude: 77.6424,
      status: ShopOnboardingStatus.approved,
      submittedAt: now.subtract(const Duration(days: 7)),
      reviewedAt: now.subtract(const Duration(days: 6)),
    );
  }
}
