import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';
import 'auth_data_source.dart';
import 'catalog_data_source.dart';
import 'operational_data_source.dart';
import 'product_image_service.dart';
import 'scan_feedback.dart';
import 'supabase_service.dart';

export 'auth_data_source.dart'
    show
        AuthDataSource,
        AuthEvent,
        AuthEventType,
        AuthIdentity,
        AuthMode,
        EmailOtpPurpose,
        LocalDemoAuthDataSource,
        SupabaseAuthDataSource,
        SupabaseAuthGateway,
        isValidAuthEmail,
        validateAuthPasswordStrength;

class AuthActionResult {
  const AuthActionResult({
    required this.success,
    this.requiresOtp = false,
    this.requiresEmailVerification = false,
    this.demoOtpCode,
    this.message,
  });

  final bool success;
  final bool requiresOtp;
  final bool requiresEmailVerification;
  final String? demoOtpCode;
  final String? message;
}

/// Filter options for the Shopkeeper All Orders view.
/// Reuses [OrderStatus] directly rather than duplicating status definitions.
enum ShopkeeperOrderFilter {
  all,
  active,
  closed,
  cancelled,
  placed,
  reviewing,
  missingItemAlert,
  packing,
  outForDelivery,
  delivered,
}

extension ShopkeeperOrderFilterX on ShopkeeperOrderFilter {
  String get label {
    switch (this) {
      case ShopkeeperOrderFilter.all:
        return 'All';
      case ShopkeeperOrderFilter.active:
        return 'Active / Current';
      case ShopkeeperOrderFilter.closed:
        return 'Closed';
      case ShopkeeperOrderFilter.cancelled:
        return 'Cancelled';
      case ShopkeeperOrderFilter.placed:
        return 'Placed';
      case ShopkeeperOrderFilter.reviewing:
        return 'Reviewing';
      case ShopkeeperOrderFilter.missingItemAlert:
        return 'Missing Item Alert';
      case ShopkeeperOrderFilter.packing:
        return 'Packing';
      case ShopkeeperOrderFilter.outForDelivery:
        return 'Out for Delivery';
      case ShopkeeperOrderFilter.delivered:
        return 'Delivered';
    }
  }

  bool get isPrimaryGroup =>
      this == ShopkeeperOrderFilter.all ||
      this == ShopkeeperOrderFilter.active ||
      this == ShopkeeperOrderFilter.closed ||
      this == ShopkeeperOrderFilter.cancelled;

  bool matches(PurchoonyOrder order) {
    switch (this) {
      case ShopkeeperOrderFilter.all:
        return true;
      case ShopkeeperOrderFilter.active:
        return order.status.isActive;
      case ShopkeeperOrderFilter.closed:
        return order.status == OrderStatus.closed;
      case ShopkeeperOrderFilter.cancelled:
        return order.status == OrderStatus.cancelled;
      case ShopkeeperOrderFilter.placed:
        return order.status == OrderStatus.placed;
      case ShopkeeperOrderFilter.reviewing:
        return order.status == OrderStatus.reviewing;
      case ShopkeeperOrderFilter.missingItemAlert:
        return order.status == OrderStatus.missingItemAlert;
      case ShopkeeperOrderFilter.packing:
        return order.status == OrderStatus.packing;
      case ShopkeeperOrderFilter.outForDelivery:
        return order.status == OrderStatus.outForDelivery;
      case ShopkeeperOrderFilter.delivered:
        return order.status == OrderStatus.delivered;
    }
  }
}

/// Verified shop financial summary computed from unique orders of a single shop.
///
/// Distinctions enforced:
/// - Only `OrderStatus.closed` orders qualify as [totalCompletedSales].
/// - `OrderStatus.delivered` orders awaiting customer confirmation are tracked
///   separately in [deliveredAwaitingClosureCount] / [deliveredAwaitingClosureTotal].
/// - `OrderStatus.cancelled` orders are excluded from all sales/collection totals.
/// - Only `PaymentMethod.cod` orders with `cashCollected == true` count toward
///   [totalCodCashCollected]; uncollected COD orders remain in [pendingCodCollection].
/// - `PaymentMethod.khata` sales are tracked separately in [totalKhataSales].
/// - Adjusted totals (`order.adjustedTotal`) are used consistently.
class ShopIncomeSummary {
  const ShopIncomeSummary({
    required this.totalCompletedSales,
    required this.totalCodCashCollected,
    required this.totalKhataSales,
    required this.pendingCodCollection,
    required this.completedOrderCount,
    required this.cancelledOrderCount,
    required this.activeOrderCount,
    required this.deliveredAwaitingClosureCount,
    required this.deliveredAwaitingClosureTotal,
    required this.totalOrdersCount,
  });

  final double totalCompletedSales;
  final double totalCodCashCollected;
  final double totalKhataSales;
  final double pendingCodCollection;
  final int completedOrderCount;
  final int cancelledOrderCount;
  final int activeOrderCount;
  final int deliveredAwaitingClosureCount;
  final double deliveredAwaitingClosureTotal;
  final int totalOrdersCount;
}

/// Unified state repository powering both Customer Mode and Shopkeeper Mode
/// with durable local operational persistence and read-only Supabase master
/// product catalogue integration.
class PurchoonyRepository extends ChangeNotifier {
  PurchoonyRepository({
    CatalogDataSource? catalogDataSource,
    OperationalDataSource? operationalDataSource,
    AuthDataSource? authDataSource,
    ProductImageManagerService? productImageManagerService,
    AuthMode? authMode,
    bool? allowLocalDemoAuth,
    bool autoLoadLiveCatalog = true,
  })  : _authMode = authMode ??
            authDataSource?.mode ??
            (SupabaseConfig.shouldUseSupabaseAuth
                ? AuthMode.supabaseAuth
                : AuthMode.localDemo),
        _allowLocalDemoAuth = allowLocalDemoAuth ??
            ((authMode ??
                        authDataSource?.mode ??
                        (SupabaseConfig.shouldUseSupabaseAuth
                            ? AuthMode.supabaseAuth
                            : AuthMode.localDemo)) ==
                    AuthMode.localDemo &&
                !kReleaseMode),
        _authDataSource = authDataSource ??
            ((authMode ??
                        (SupabaseConfig.shouldUseSupabaseAuth
                            ? AuthMode.supabaseAuth
                            : AuthMode.localDemo)) ==
                    AuthMode.supabaseAuth
                ? SupabaseAuthDataSource()
                : LocalDemoAuthDataSource()),
        _catalogDataSource = catalogDataSource ??
            PurchoonyRepository._createDefaultCatalogDataSource(),
        _operationalDataSource =
            operationalDataSource ?? LocalOperationalDataSource(),
        _productImageManagerService = productImageManagerService ??
            ((authMode ??
                        authDataSource?.mode ??
                        (SupabaseConfig.shouldUseSupabaseAuth
                            ? AuthMode.supabaseAuth
                            : AuthMode.localDemo)) ==
                    AuthMode.supabaseAuth
                ? SupabaseProductImageManagerService()
                : LocalDemoProductImageManagerService()) {
    _seedDemoData();
    _subscribeToAuthEvents();
    if (autoLoadLiveCatalog) {
      loadLiveCatalog(reset: true);
    }
  }

  final AuthMode _authMode;
  final bool _allowLocalDemoAuth;
  final AuthDataSource _authDataSource;
  final SupabaseService _supabase = SupabaseService();
  final CatalogDataSource _catalogDataSource;
  final OperationalDataSource _operationalDataSource;
  final ProductImageManagerService _productImageManagerService;
  StreamSubscription<AuthEvent>? _authSubscription;

  static CatalogDataSource _createDefaultCatalogDataSource() {
    if (SupabaseConfig.isCatalogueConfigured) {
      return SupabaseReadOnlyCatalogDataSource();
    }
    return const LocalDemoCatalogDataSource();
  }

  bool _initialized = false;
  bool _seededDemoInitialized = false;
  String? persistenceWarning;
  String? authNoticeMessage;
  bool isPasswordRecoveryPending = false;
  Map<String, dynamic>? _pendingSupabaseSignUpMetadata;
  bool _suppressAutoHydrateDuringPortalCheck = false;
  Future<void> _persistQueue = Future<void>.value();

  AuthMode get authMode => _authMode;
  bool get isSupabaseAuthMode => _authMode == AuthMode.supabaseAuth;
  bool get isLocalDemoAuthAllowed =>
      !isSupabaseAuthMode && _allowLocalDemoAuth && !kReleaseMode;
  bool get isLocalDemoAccountActive =>
      currentAccount?.authSource == AccountAuthSource.localDemo;
  bool get canSwitchRole =>
      !isSupabaseAuthMode && currentAccount?.appRole != AppUserRole.admin;

  void clearAuthNotice() {
    if (authNoticeMessage == null) return;
    authNoticeMessage = null;
    notifyListeners();
  }

  void _subscribeToAuthEvents() {
    if (!isSupabaseAuthMode) return;
    _authSubscription = _authDataSource.authEvents.listen(
      (event) async {
        if (_disposed) return;
        switch (event.type) {
          case AuthEventType.signedOut:
            currentAccount = null;
            ownedShopId = null;
            isPasswordRecoveryPending = false;
            _pendingSupabaseSignUpMetadata = null;
            notifyListeners();
            break;
          case AuthEventType.sessionExpired:
            currentAccount = null;
            ownedShopId = null;
            isPasswordRecoveryPending = false;
            _pendingSupabaseSignUpMetadata = null;
            authNoticeMessage =
                event.message ?? 'Your session expired. Please sign in again.';
            notifyListeners();
            break;
          case AuthEventType.passwordRecovery:
            isPasswordRecoveryPending = true;
            authNoticeMessage = event.message ??
                'Set a new password to finish recovering your account.';
            notifyListeners();
            break;
          case AuthEventType.initialSession:
          case AuthEventType.signedIn:
          case AuthEventType.tokenRefreshed:
          case AuthEventType.userUpdated:
            if (isPasswordRecoveryPending ||
                _suppressAutoHydrateDuringPortalCheck) {
              break;
            }
            final identity = event.identity;
            if (identity != null && identity.emailVerified) {
              if (currentAccount?.id != identity.id) {
                ownedShopId = null;
              }
              await _hydrateSupabaseIdentity(identity);
            }
            break;
        }
      },
      onError: (_) {},
    );
  }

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
    _authSubscription?.cancel();
    _authDataSource.dispose();
    super.dispose();
  }

  final List<PurchoonyOrder> orders = [];
  List<PurchoonyOrder> get customerOrders {
    final phoneDigits = customerPhone.replaceAll(RegExp(r'\D'), '');
    if (phoneDigits.isEmpty) return [];

    final result = orders
        .where(
          (order) =>
              order.customerPhone.replaceAll(RegExp(r'\D'), '') == phoneDigits,
        )
        .toList();
    result.sort((a, b) => b.placedAt.compareTo(a.placedAt));
    return result;
  }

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

  /// Strictly gates Admin UI access:
  /// - In Supabase Auth mode: requires backend-verified `admin` role + verified email.
  /// - In Local Demo mode (dev only): requires `appRole == admin` on a local demo account.
  /// Never relies on hardcoded email checks in production builds.
  bool get canAccessAdminPanel {
    final account = currentAccount;
    if (account == null || !account.emailVerified) return false;
    if (isSupabaseAuthMode) {
      return account.authSource == AccountAuthSource.supabaseAuth &&
          account.appRole == AppUserRole.admin &&
          account.isBackendVerifiedAdmin;
    }
    return isLocalDemoAuthAllowed &&
        account.authSource == AccountAuthSource.localDemo &&
        account.appRole == AppUserRole.admin;
  }

  ShopOnboardingRequest? get currentOnboardingRequest =>
      currentAccount == null ? null : _onboardingByOwnerId[currentAccount!.id];

  ShopOnboardingStatus get onboardingStatus {
    if (ownedShopId != null) return ShopOnboardingStatus.approved;
    return currentOnboardingRequest?.status ?? ShopOnboardingStatus.none;
  }

  String? _resolveLocalApprovedShopId(ShopOnboardingRequest? request) {
    if (request == null || request.status != ShopOnboardingStatus.approved) {
      return null;
    }

    final savedShopId = request.approvedShopId;
    if (savedShopId != null && shops.any((shop) => shop.id == savedShopId)) {
      return savedShopId;
    }

    final normalized = (String value) => value.trim().toLowerCase();
    final matches = shops.where((shop) =>
        normalized(shop.name) == normalized(request.shopName) &&
        normalized(shop.phone) == normalized(request.phone) &&
        normalized(shop.streetLandmark) == normalized(request.streetLandmark) &&
        normalized(shop.areaColony) == normalized(request.areaColony));
    if (matches.length != 1) return null;

    request.approvedShopId = matches.single.id;
    _schedulePersist();
    return request.approvedShopId;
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

    if (isSupabaseAuthMode && !_disposed) {
      // Never restore a local demo account session in Supabase Auth mode.
      currentAccount = null;
      ownedShopId = null;
      final restored = await _authDataSource.restoreSession();
      if (_disposed) return;
      if (restored != null) {
        if (restored.isExpiredAt(DateTime.now().toUtc())) {
          await _authDataSource.signOut();
          authNoticeMessage =
              'Your session expired. Please sign in again with email OTP.';
        } else {
          await _hydrateSupabaseIdentity(restored);
        }
      } else if (_authDataSource.isSessionExpired) {
        await _authDataSource.signOut();
        authNoticeMessage =
            'Your session expired. Please sign in again with email OTP.';
      }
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
      currentAccountEmail:
          currentAccount?.authSource == AccountAuthSource.localDemo
              ? currentAccount?.email.toLowerCase()
              : null,
      ownedShopId: currentAccount?.authSource == AccountAuthSource.localDemo
          ? ownedShopId
          : null,
      users: _localUsers.values
          .where((u) => u.account.authSource == AccountAuthSource.localDemo)
          .toList(),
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
    if (!isSupabaseAuthMode &&
        !SupabaseConfig.isConfigured &&
        seededDemoAdmin != null) {
      _localUsers.putIfAbsent('admin@purchoony.in', () => seededDemoAdmin);
    }
    // Upgrade legacy Phase 1-5B seeded demo admin record in local dev mode only.
    if (!isSupabaseAuthMode && isLocalDemoAuthAllowed) {
      final legacyDemoAdmin = _localUsers['admin@purchoony.in'];
      if (legacyDemoAdmin != null &&
          legacyDemoAdmin.account.id == 'demo-admin-1' &&
          legacyDemoAdmin.account.authSource == AccountAuthSource.localDemo) {
        legacyDemoAdmin.account.appRole = AppUserRole.admin;
      }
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

    if (isSupabaseAuthMode) {
      // Never auto-restore or auto-link a local demo session when Supabase Auth is active.
      return;
    }

    final email = snapshot.currentAccountEmail?.toLowerCase();
    final matchedUser = email == null ? null : _localUsers[email];
    if (matchedUser != null && isLocalDemoAuthAllowed) {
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

  Map<String, String> exportOperationalCsvBundle({
    bool? includeLocalCredentials,
  }) =>
      _operationalDataSource.exportCsvBundle(
        buildOperationalSnapshot(),
        includeLocalCredentials:
            includeLocalCredentials ?? (!isSupabaseAuthMode && !kReleaseMode),
      );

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
    return addresses.firstWhere((a) => a.isDefault,
        orElse: () => addresses.first);
  }

  List<ShopInventoryItem> inventoryForShop(String shopId) =>
      _inventories[shopId] ?? [];

  int stockedCountForShop(String shopId) =>
      inventoryForShop(shopId).where((i) => i.isStocked).length;

  Map<String, int> cartForShop(String shopId) =>
      cartsByShop[shopId] ?? const {};

  List<String> get activeCartShopIds => cartsByShop.entries
      .where((e) => e.value.isNotEmpty)
      .map((e) => e.key)
      .toList();

  int cartItemCountForShop(String shopId) =>
      cartForShop(shopId).values.fold<int>(0, (sum, qty) => sum + qty);

  int get totalCartItemCount => cartsByShop.values.fold<int>(
        0,
        (total, shopCart) =>
            total + shopCart.values.fold<int>(0, (sum, qty) => sum + qty),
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

  /// Sends a passwordless Email OTP (Supabase Auth mode primary flow).
  /// Never exposes demo OTPs or allows self-registering as `admin`.
  Future<AuthActionResult> sendPasswordlessEmailOtp({
    required String email,
    String? fullName,
    String? phone,
    String? areaColony,
    UserRole role = UserRole.customer,
    bool shouldCreateUser = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    authNoticeMessage = null;

    if (isSupabaseAuthMode) {
      final metadata = <String, dynamic>{
        'role': role == UserRole.shopkeeper ? 'shopkeeper' : 'customer',
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (areaColony != null && areaColony.trim().isNotEmpty)
          'area_colony': areaColony.trim(),
      };
      _pendingSupabaseSignUpMetadata = metadata;
      final result = await _authDataSource.sendEmailOtp(
        email: normalizedEmail,
        shouldCreateUser: shouldCreateUser,
        data: metadata,
      );
      notifyListeners();
      return AuthActionResult(
        success: result.success,
        requiresOtp: result.requiresOtp,
        message: result.message,
      );
    }

    return sendEmailLoginOtp(normalizedEmail);
  }

  Future<AuthActionResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    authNoticeMessage = null;

    if (!isValidAuthEmail(normalizedEmail)) {
      return const AuthActionResult(
        success: false,
        message: 'Enter a valid email address.',
      );
    }
    final pwdError = validateAuthPasswordStrength(password);
    if (pwdError != null) {
      return AuthActionResult(success: false, message: pwdError);
    }

    if (isSupabaseAuthMode) {
      final safeRole = role == UserRole.shopkeeper ? 'shopkeeper' : 'customer';
      final metadata = <String, dynamic>{
        'role': safeRole,
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'area_colony': areaColony.trim(),
      };
      _pendingSupabaseSignUpMetadata = metadata;
      final result = await _authDataSource.signUpWithPassword(
        email: normalizedEmail,
        password: password,
        fullName: fullName.trim(),
        phone: phone.trim(),
        areaColony: areaColony.trim(),
        role: role,
      );
      if (!result.success) {
        _pendingSupabaseSignUpMetadata = null;
        notifyListeners();
        return AuthActionResult(success: false, message: result.message);
      }
      if (!result.requiresOtp && result.identity != null) {
        final pendingMeta = _pendingSupabaseSignUpMetadata;
        _pendingSupabaseSignUpMetadata = null;
        await _hydrateSupabaseIdentity(
          result.identity!,
          pendingProfileMeta: pendingMeta,
        );
        return AuthActionResult(
          success: true,
          requiresOtp: false,
          message: result.message,
        );
      }
      notifyListeners();
      return AuthActionResult(
        success: true,
        requiresOtp: true,
        requiresEmailVerification: true,
        message: result.message,
      );
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
      appRole: role == UserRole.shopkeeper
          ? AppUserRole.shopkeeper
          : AppUserRole.customer,
      authSource: AccountAuthSource.localDemo,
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
      requiresEmailVerification: true,
      demoOtpCode: otp,
      message: 'Verification OTP sent to $normalizedEmail.',
    );
  }

  String? _portalMismatchMessage(
    AuthAccount account,
    AppUserRole expectedPortal,
  ) {
    if (expectedPortal == AppUserRole.admin) {
      final isVerifiedAdmin = account.emailVerified &&
          account.appRole == AppUserRole.admin &&
          (!isSupabaseAuthMode || account.isBackendVerifiedAdmin);
      if (!isVerifiedAdmin) {
        return 'This account is not authorised for Administrator access.';
      }
      return null;
    }

    if (account.appRole == AppUserRole.admin) {
      return 'This is an Administrator account. Please sign in using Admin Login.';
    }
    if (expectedPortal == AppUserRole.shopkeeper &&
        account.appRole != AppUserRole.shopkeeper) {
      return 'This account is registered as a Customer. Please use Customer Login.';
    }
    if (expectedPortal == AppUserRole.customer &&
        account.appRole != AppUserRole.customer) {
      return 'This account is registered as a Shopkeeper. Please use Shopkeeper Login.';
    }
    return null;
  }

  Future<AuthActionResult> loginWithEmail({
    required String email,
    required String password,
    UserRole? preferredRole,
    AppUserRole? expectedLoginPortal,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    authNoticeMessage = null;

    if (isSupabaseAuthMode) {
      _suppressAutoHydrateDuringPortalCheck = true;
      try {
        final result = await _authDataSource.signInWithPassword(
          email: normalizedEmail,
          password: password,
        );
        if (!result.success || result.identity == null) {
          if (result.requiresEmailVerification) {
            notifyListeners();
            return AuthActionResult(
              success: false,
              requiresOtp: true,
              requiresEmailVerification: true,
              message: result.message,
            );
          }
          notifyListeners();
          return AuthActionResult(
            success: false,
            message: result.message ?? 'Could not sign in. Please try again.',
          );
        }

        final identity = result.identity!;
        if (!identity.emailVerified) {
          await _authDataSource.signOut();
          currentAccount = null;
          ownedShopId = null;
          notifyListeners();
          return AuthActionResult(
            success: false,
            requiresOtp: true,
            requiresEmailVerification: true,
            message:
                'Please verify your email address ($normalizedEmail) before signing in.',
          );
        }

        if (currentAccount?.id != identity.id) {
          ownedShopId = null;
        }
        isPasswordRecoveryPending = false;
        final hydrated = await _hydrateSupabaseIdentity(
          identity,
          notify: expectedLoginPortal == null,
          assignCurrentAccount: expectedLoginPortal == null,
        );

        if (expectedLoginPortal != null) {
          final mismatch =
              _portalMismatchMessage(hydrated, expectedLoginPortal);
          if (mismatch != null) {
            await _authDataSource.signOut();
            currentAccount = null;
            ownedShopId = null;
            notifyListeners();
            return AuthActionResult(success: false, message: mismatch);
          }
          currentAccount = hydrated;
          notifyListeners();
        }

        return const AuthActionResult(success: true);
      } finally {
        _suppressAutoHydrateDuringPortalCheck = false;
      }
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
    }

    final record = _localUsers[normalizedEmail];
    if (record == null) {
      return const AuthActionResult(
        success: false,
        message:
            'No account found for this email. Try Sign Up or use a demo login.',
      );
    }
    if (record.password != password) {
      return const AuthActionResult(
        success: false,
        message: 'Incorrect password. Use Forgot Password if needed.',
      );
    }

    if (expectedLoginPortal != null) {
      final mismatch =
          _portalMismatchMessage(record.account, expectedLoginPortal);
      if (mismatch != null) {
        return AuthActionResult(success: false, message: mismatch);
      }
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
        requiresEmailVerification: true,
        demoOtpCode: otp,
        message:
            'Email not verified yet. Enter the OTP sent to $normalizedEmail.',
      );
    }
    _schedulePersist();
    notifyListeners();
    return const AuthActionResult(success: true);
  }

  Future<AuthActionResult> sendEmailLoginOtp(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    authNoticeMessage = null;

    if (isSupabaseAuthMode) {
      final result = await _authDataSource.sendEmailOtp(
        email: normalizedEmail,
        shouldCreateUser: true,
      );
      notifyListeners();
      return AuthActionResult(
        success: result.success,
        requiresOtp: result.requiresOtp,
        message: result.message,
      );
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
    if (isSupabaseAuthMode) {
      final result = await _authDataSource.resendEmailOtp(
        email: normalizedEmail,
        purpose: purpose,
      );
      return AuthActionResult(
        success: result.success,
        requiresOtp: result.requiresOtp,
        message: result.message,
      );
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
    authNoticeMessage = null;

    if (isSupabaseAuthMode) {
      final result = await _authDataSource.verifyEmailOtp(
        email: normalizedEmail,
        code: token,
        purpose: purpose,
      );
      if (!result.success || result.identity == null) {
        return AuthActionResult(
          success: false,
          message: result.message ?? 'Invalid or expired OTP code.',
        );
      }
      final identity = result.identity!;
      // Isolate account switches: never carry previous user's shop ownership.
      if (currentAccount?.id != identity.id) {
        ownedShopId = null;
      }

      // Sync optional signup metadata to non-admin profile only when no role conflict exists.
      final pendingMeta = _pendingSupabaseSignUpMetadata;
      _pendingSupabaseSignUpMetadata = null;
      await _hydrateSupabaseIdentity(
        identity,
        pendingProfileMeta: pendingMeta,
      );
      return const AuthActionResult(success: true);
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
      return const AuthActionResult(
          success: false, message: 'Account not found.');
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
    if (isSupabaseAuthMode) {
      final result = await _authDataSource.sendPasswordReset(normalizedEmail);
      notifyListeners();
      return AuthActionResult(
        success: result.success,
        requiresOtp: result.requiresOtp,
        message: result.message,
      );
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
    final pwdError = validateAuthPasswordStrength(newPassword);
    if (pwdError != null) {
      return AuthActionResult(success: false, message: pwdError);
    }

    if (isSupabaseAuthMode) {
      final result = await _authDataSource.verifyRecoveryOtpAndSetPassword(
        email: normalizedEmail,
        code: token,
        newPassword: newPassword,
      );
      if (result.success) {
        isPasswordRecoveryPending = false;
        await signOut();
      }
      return AuthActionResult(
        success: result.success,
        message: result.message,
      );
    }

    if (!isLocalDemoAuthAllowed) {
      return const AuthActionResult(
        success: false,
        message: 'Local demo authentication is disabled in this build.',
      );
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
      return const AuthActionResult(
          success: false, message: 'Account not found.');
    }

    _pendingOtpByEmail.remove(normalizedEmail);
    record.password = newPassword;
    record.account.emailVerified = true;
    isPasswordRecoveryPending = false;
    _schedulePersist();
    notifyListeners();
    return const AuthActionResult(
      success: true,
      message: 'Password reset! You can now sign in with your new password.',
    );
  }

  Future<AuthActionResult> completePasswordRecovery(String newPassword) async {
    final pwdError = validateAuthPasswordStrength(newPassword);
    if (pwdError != null) {
      return AuthActionResult(success: false, message: pwdError);
    }

    if (isSupabaseAuthMode) {
      final result = await _authDataSource.updatePassword(newPassword);
      if (!result.success) {
        return AuthActionResult(success: false, message: result.message);
      }
      isPasswordRecoveryPending = false;
      authNoticeMessage = null;
      await signOut();
      return AuthActionResult(
        success: true,
        message: result.message ??
            'Password updated! Please sign in with your new password.',
      );
    }

    isPasswordRecoveryPending = false;
    authNoticeMessage = null;
    notifyListeners();
    return const AuthActionResult(
      success: true,
      message: 'Password updated! Please sign in with your new password.',
    );
  }

  Future<void> cancelPasswordRecovery() async {
    isPasswordRecoveryPending = false;
    authNoticeMessage = null;
    if (isSupabaseAuthMode && _authDataSource.hasActiveSession) {
      await signOut();
      return;
    }
    notifyListeners();
  }

  Future<void> signOut() async {
    if (isSupabaseAuthMode) {
      await _authDataSource.signOut();
    }
    // Preserve all local operational data (orders, carts, addresses, shops).
    currentAccount = null;
    ownedShopId = null;
    isPasswordRecoveryPending = false;
    _pendingOtpByEmail.clear();
    _pendingSupabaseSignUpMetadata = null;
    if (!isSupabaseAuthMode) {
      _schedulePersist();
    }
    notifyListeners();
  }

  void switchRole(UserRole nextRole) {
    final account = currentAccount;
    if (account == null) return;
    // Admins cannot silently switch role; in Supabase Auth mode, roles are
    // server-authoritative and cannot be changed client-side.
    if (account.appRole == AppUserRole.admin || isSupabaseAuthMode) return;
    account.role = nextRole;
    account.appRole = nextRole == UserRole.shopkeeper
        ? AppUserRole.shopkeeper
        : AppUserRole.customer;
    _schedulePersist();
    notifyListeners();
  }

  /// Hydrates a real Supabase Auth identity using the Supabase Auth UUID.
  /// Never looks up or auto-links `_localUsers` demo accounts by email.
  Future<AuthAccount> _hydrateSupabaseIdentity(
    AuthIdentity identity, {
    Map<String, dynamic>? pendingProfileMeta,
    bool notify = true,
    bool assignCurrentAccount = true,
  }) async {
    Map<String, dynamic>? profile;
    try {
      profile = await _authDataSource.fetchVerifiedProfile();
    } catch (_) {
      profile = null;
    }

    bool rpcIsAdmin = false;
    try {
      rpcIsAdmin = await _authDataSource.checkIsAdmin();
    } catch (_) {
      rpcIsAdmin = false;
    }

    final hasBackendProfile = profile != null;
    // Authoritative role resolution:
    // ONLY server-side `public.is_admin()` RPC or `profiles.role == 'admin'`
    // grants Admin access. Client metadata / email / cached JSON can NEVER grant Admin.
    final serverRoleRaw = (profile?['role'] as String?)?.trim().toLowerCase();
    final isBackendAdmin = rpcIsAdmin || serverRoleRaw == 'admin';

    final AppUserRole resolvedAppRole;
    if (isBackendAdmin) {
      resolvedAppRole = AppUserRole.admin;
    } else if (serverRoleRaw == 'shopkeeper') {
      resolvedAppRole = AppUserRole.shopkeeper;
    } else if (serverRoleRaw == 'customer') {
      resolvedAppRole = AppUserRole.customer;
    } else {
      final metaRole = ((identity.userMetadata['role'] as String?) ??
              (pendingProfileMeta?['role'] as String?) ??
              'customer')
          .trim()
          .toLowerCase();
      // Never honor 'admin' from user_metadata.
      resolvedAppRole = metaRole == 'shopkeeper'
          ? AppUserRole.shopkeeper
          : AppUserRole.customer;
    }

    final fullName = (profile?['full_name'] as String?) ??
        (identity.userMetadata['full_name'] as String?) ??
        (pendingProfileMeta?['full_name'] as String?) ??
        '';
    final phone = (profile?['phone'] as String?) ??
        (identity.userMetadata['phone'] as String?) ??
        (pendingProfileMeta?['phone'] as String?) ??
        '';
    final area = (profile?['area_colony'] as String?) ??
        (identity.userMetadata['area_colony'] as String?) ??
        (pendingProfileMeta?['area_colony'] as String?) ??
        areaColony;

    // Create initial non-admin profile row if missing after email verification.
    if (!hasBackendProfile &&
        !isBackendAdmin &&
        resolvedAppRole != AppUserRole.admin &&
        identity.emailVerified) {
      try {
        await _authDataSource.upsertNonAdminProfile(
          fullName: fullName,
          email: identity.email,
          phone: phone,
          areaColony: area,
          role: resolvedAppRole.toUserRole(),
          emailVerified: true,
        );
      } catch (_) {
        // Defer safely if `profiles` table isn't deployed yet.
      }
    }

    final account = AuthAccount(
      id: identity.id,
      email: identity.email,
      fullName:
          fullName.isNotEmpty ? fullName : identity.email.split('@').first,
      phone: phone,
      areaColony: area,
      role: resolvedAppRole.toUserRole(),
      appRole: resolvedAppRole,
      authSource: AccountAuthSource.supabaseAuth,
      emailVerified: identity.emailVerified,
      isBackendVerifiedAdmin: isBackendAdmin,
    );
    if (assignCurrentAccount) {
      currentAccount = account;
    }

    // Never link local demo shops to real Supabase Auth UUIDs by email or name.
    ownedShopId = null;

    if (!SupabaseConfig.isConfigured) {
      final localShopId =
          _resolveLocalApprovedShopId(_onboardingByOwnerId[identity.id]);
      if (localShopId != null) {
        ownedShopId = localShopId;
        activeShopId = localShopId;
      }
    }

    if (SupabaseConfig.isConfigured) {
      try {
        final reqRow = await _supabase.fetchMyShopOnboardingRequest();
        if (reqRow != null) {
          _onboardingByOwnerId[identity.id] = ShopOnboardingRequest(
            id: reqRow['id'] as String,
            ownerId: identity.id,
            ownerEmail: (reqRow['owner_email'] as String?) ?? identity.email,
            shopName: reqRow['shop_name'] as String,
            ownerName: reqRow['owner_name'] as String,
            phone: reqRow['phone'] as String,
            streetLandmark: reqRow['street_landmark'] as String,
            areaColony: reqRow['area_colony'] as String,
            openTime: (reqRow['open_time'] as String?) ?? '7:00 AM',
            closeTime: (reqRow['close_time'] as String?) ?? '10:00 PM',
            minOrderAmount:
                ((reqRow['min_order_amount'] as num?) ?? 0).toDouble(),
            categories: List<String>.from(reqRow['categories'] ?? const []),
            latitude: (reqRow['latitude'] as num?)?.toDouble(),
            longitude: (reqRow['longitude'] as num?)?.toDouble(),
            businessNotes: (reqRow['business_notes'] as String?) ?? '',
            status:
                ShopOnboardingStatusLabel.fromDb(reqRow['status'] as String?),
            adminNotes: reqRow['admin_notes'] as String?,
            submittedAt:
                DateTime.tryParse('${reqRow['created_at']}') ?? DateTime.now(),
            reviewedAt: reqRow['reviewed_at'] != null
                ? DateTime.tryParse('${reqRow['reviewed_at']}')
                : null,
          );
        }
        final approvedShop = await _supabase.fetchMyApprovedShop();
        if (approvedShop != null) {
          ownedShopId = approvedShop['id'] as String;
          activeShopId = ownedShopId!;
        }
      } catch (_) {}
    }

    if (notify && !_disposed) {
      notifyListeners();
    }
    return account;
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
      final km =
          shop.distanceKmFrom(userLocation.latitude, userLocation.longitude);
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
    if (isSupabaseAuthMode) {
      final restored = await _authDataSource.restoreSession();
      if (restored != null && !restored.isExpiredAt(DateTime.now().toUtc())) {
        await _hydrateSupabaseIdentity(restored);
      } else if (_authDataSource.isSessionExpired) {
        await _authDataSource.signOut();
        currentAccount = null;
        ownedShopId = null;
        authNoticeMessage =
            'Your session expired. Please sign in again with email OTP.';
        notifyListeners();
      }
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
        req.approvedShopId = existing.first.id;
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
    req.approvedShopId = shop.id;
    req.status = ShopOnboardingStatus.approved;
    req.reviewedAt = DateTime.now();
    req.adminNotes = 'Approved in background review.';
    ownedShopId = shop.id;
    if (record != null) {
      record.ownedShopId = shop.id;
    }
    pushNotification(
      title: '${shop.name} approved & onboarded',
      body:
          'Your store is now live for nearby customers in ${shop.areaColony}.',
    );
    _schedulePersist();
    notifyListeners();
    return shop;
  }

  List<ShopOnboardingRequest> get allOnboardingRequests =>
      _onboardingByOwnerId.values.toList();

  Future<void> adminApproveShopRequest(String requestId,
      {String? adminNotes}) async {
    if (isSupabaseAuthMode && !canAccessAdminPanel) {
      throw StateError(
          'Admin authorization required to approve shop requests.');
    }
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
      targetReq.approvedShopId = ownerRecord!.ownedShopId;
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

    targetReq.approvedShopId = shop.id;
    targetReq.status = ShopOnboardingStatus.approved;
    targetReq.reviewedAt = DateTime.now();
    targetReq.adminNotes = adminNotes ?? 'Approved via Local Admin Panel.';

    if (ownerRecord != null) {
      ownerRecord.ownedShopId = shop.id;
    }
    if (currentAccount?.id == targetReq.ownerId) {
      ownedShopId = shop.id;
      activeShopId = shop.id;
    }

    pushNotification(
      title: '${shop.name} approved & now live',
      body: 'Admin approved ${targetReq.shopName} in ${targetReq.areaColony}.',
    );
    _schedulePersist();
    notifyListeners();
  }

  Future<void> adminRejectShopRequest(String requestId, {String? notes}) async {
    if (isSupabaseAuthMode && !canAccessAdminPanel) {
      throw StateError('Admin authorization required to reject shop requests.');
    }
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
    targetReq.adminNotes =
        notes ?? 'Application rejected. Please update details.';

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
      areaColony:
          (area != null && area.trim().isNotEmpty) ? area.trim() : areaColony,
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

  /// Returns all cached images for [productId] in deterministic display order.
  List<MasterProductImage> imagesForProduct(String productId) {
    final idx = masterProducts.indexWhere((p) => p.id == productId);
    if (idx == -1) return const [];
    return masterProducts[idx].orderedImages;
  }

  /// Returns the cached primary image for [productId], or `null` if none exist.
  MasterProductImage? primaryImageForProduct(String productId) {
    final idx = masterProducts.indexWhere((p) => p.id == productId);
    if (idx == -1) return null;
    return masterProducts[idx].primaryImage;
  }

  /// Fetches a single master product together with its ordered gallery images
  /// and refreshes local cache while preserving shop-specific prices/stock.
  Future<MasterProduct?> fetchProductWithImages(String productId) async {
    final id = productId.trim();
    if (id.isEmpty) return null;
    final source = _catalogDataSource;
    if (source is ProductImageCatalogDataSource) {
      final imageSource = source as ProductImageCatalogDataSource;
      final fetched = await imageSource.fetchProductById(id);
      if (_disposed) return fetched;
      if (fetched != null) {
        final merged = _mergeCatalogProducts([fetched]);
        if (merged) {
          _schedulePersist();
        }
        notifyListeners();
      }
      return fetched;
    }
    final idx = masterProducts.indexWhere((p) => p.id == id);
    return idx == -1 ? null : masterProducts[idx];
  }

  /// Fetches all images for [productId] in deterministic display order and
  /// updates the cached product record in memory and operational snapshot.
  Future<List<MasterProductImage>> fetchProductImages(String productId) async {
    final id = productId.trim();
    if (id.isEmpty) return const [];
    final source = _catalogDataSource;
    if (source is ProductImageCatalogDataSource) {
      final imageSource = source as ProductImageCatalogDataSource;
      final images = await imageSource.fetchProductImages(id);
      if (_disposed) return images;
      final normalized = MasterProductImage.normalizeList(images);
      if (_replaceCachedProductImages(id, normalized)) {
        _schedulePersist();
        notifyListeners();
      }
      return normalized;
    }
    return imagesForProduct(id);
  }

  /// Efficiently retrieves the primary image for [productId] (single row).
  Future<MasterProductImage?> fetchPrimaryProductImage(String productId) async {
    final id = productId.trim();
    if (id.isEmpty) return null;
    final source = _catalogDataSource;
    if (source is ProductImageCatalogDataSource) {
      final imageSource = source as ProductImageCatalogDataSource;
      return imageSource.fetchPrimaryProductImage(id);
    }
    return primaryImageForProduct(id);
  }

  // ---------------------------------------------------------------------------
  // Phase 7.2 — Admin-only Master Product Image Upload & Management
  // ---------------------------------------------------------------------------

  /// Strictly enforces that only verified platform admins (or dev-only local
  /// demo admins) may manage master product images. Customers and shopkeepers
  /// are always denied.
  bool get canManageMasterProductImages => canAccessAdminPanel;

  /// True when image uploads run as in-memory local demo previews instead of
  /// uploading to Supabase Storage.
  bool get isProductImageDemoMode => _productImageManagerService.isLocalDemo;

  Uint8List? localPreviewBytesForImage(String imageUrl) =>
      _productImageManagerService.previewBytesForReference(imageUrl);

  void _requireProductImageAdmin() {
    if (!canManageMasterProductImages) {
      throw ProductImageUnauthorizedException();
    }
  }

  Future<ProductImageBatchUploadResult> uploadProductImages(
    String productId,
    List<PickedProductImageFile> files, {
    String? altText,
    void Function(ProductImageUploadProgress progress)? onProgress,
  }) async {
    _requireProductImageAdmin();
    final id = productId.trim();
    final idx = masterProducts.indexWhere((p) => p.id == id);
    if (idx == -1) {
      throw StateError('Master product not found: $id');
    }
    final result = await _productImageManagerService.uploadImages(
      masterProductId: id,
      files: files,
      existingImages: masterProducts[idx].orderedImages,
      altText: altText ?? masterProducts[idx].name,
      onProgress: onProgress,
    );
    if (_disposed) return result;
    if (_replaceCachedProductImages(id, result.updatedGallery)) {
      if (!result.isLocalDemo) {
        _schedulePersist();
      }
      notifyListeners();
    }
    return result;
  }

  Future<List<MasterProductImage>> setPrimaryProductImage(
    String productId,
    String imageId,
  ) async {
    _requireProductImageAdmin();
    final id = productId.trim();
    final idx = masterProducts.indexWhere((p) => p.id == id);
    if (idx == -1) {
      throw StateError('Master product not found: $id');
    }
    final updated = await _productImageManagerService.setPrimaryImage(
      masterProductId: id,
      imageId: imageId,
      existingImages: masterProducts[idx].orderedImages,
    );
    if (_disposed) return updated;
    if (_replaceCachedProductImages(id, updated)) {
      if (!isProductImageDemoMode) {
        _schedulePersist();
      }
      notifyListeners();
    }
    return updated;
  }

  Future<List<MasterProductImage>> reorderProductImages(
    String productId,
    List<String> orderedImageIds,
  ) async {
    _requireProductImageAdmin();
    final id = productId.trim();
    final idx = masterProducts.indexWhere((p) => p.id == id);
    if (idx == -1) {
      throw StateError('Master product not found: $id');
    }
    final updated = await _productImageManagerService.reorderImages(
      masterProductId: id,
      orderedImageIds: orderedImageIds,
      existingImages: masterProducts[idx].orderedImages,
    );
    if (_disposed) return updated;
    if (_replaceCachedProductImages(id, updated)) {
      if (!isProductImageDemoMode) {
        _schedulePersist();
      }
      notifyListeners();
    }
    return updated;
  }

  Future<ProductImageDeleteResult> deleteProductImage(
    String productId,
    String imageId,
  ) async {
    _requireProductImageAdmin();
    final id = productId.trim();
    final idx = masterProducts.indexWhere((p) => p.id == id);
    if (idx == -1) {
      throw StateError('Master product not found: $id');
    }
    final result = await _productImageManagerService.deleteImage(
      masterProductId: id,
      imageId: imageId,
      existingImages: masterProducts[idx].orderedImages,
    );
    if (_disposed) return result;
    if (_replaceCachedProductImages(id, result.updatedGallery)) {
      if (!result.isLocalDemo) {
        _schedulePersist();
      }
      notifyListeners();
    }
    return result;
  }

  bool _replaceCachedProductImages(
    String productId,
    List<MasterProductImage> images,
  ) {
    bool changed = false;
    final masterIdx = masterProducts.indexWhere((p) => p.id == productId);
    if (masterIdx != -1) {
      masterProducts[masterIdx] = masterProducts[masterIdx].copyWith(
        images: images,
      );
      changed = true;
    }
    _inventories.forEach((_, list) {
      final invIdx = list.indexWhere((i) => i.product.id == productId);
      if (invIdx != -1) {
        final existing = list[invIdx];
        list[invIdx] = ShopInventoryItem(
          shopId: existing.shopId,
          product: existing.product.copyWith(images: images),
          price: existing.price,
          isStocked: existing.isStocked,
          isLowStock: existing.isLowStock,
          isLooseWeight: existing.isLooseWeight,
        );
        changed = true;
      }
    });
    return changed;
  }

  bool _mergeCatalogProducts(List<MasterProduct> incoming) {
    if (incoming.isEmpty) return false;
    bool changed = false;

    for (final rawProduct in incoming) {
      final existingIdx =
          masterProducts.indexWhere((p) => p.id == rawProduct.id);
      final existing = existingIdx != -1 ? masterProducts[existingIdx] : null;
      final existingBarcode = existing?.barcode;
      final existingImages = existing?.images ?? const <MasterProductImage>[];
      final preserveImages =
          rawProduct.images.isEmpty && existingImages.isNotEmpty;
      final product = ((rawProduct.barcode == null ||
                      rawProduct.barcode!.isEmpty) &&
                  existingBarcode != null &&
                  existingBarcode.isNotEmpty) ||
              preserveImages
          ? rawProduct.copyWith(
              barcode:
                  (rawProduct.barcode == null || rawProduct.barcode!.isEmpty)
                      ? existingBarcode
                      : rawProduct.barcode,
              images: preserveImages ? existingImages : null,
            )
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
          // and any locally linked barcode or gallery images.
          final invItem = shopInv[invIdx];
          final invBarcode = invItem.product.barcode;
          final invImages = invItem.product.images;
          final keepInvImages = product.images.isEmpty && invImages.isNotEmpty;
          final mergedForShop = ((product.barcode == null ||
                          product.barcode!.isEmpty) &&
                      invBarcode != null &&
                      invBarcode.isNotEmpty) ||
                  keepInvImages
              ? product.copyWith(
                  barcode: (product.barcode == null || product.barcode!.isEmpty)
                      ? invBarcode
                      : product.barcode,
                  images: keepInvImages ? invImages : null,
                )
              : product;
          shopInv[invIdx] = ShopInventoryItem(
            shopId: invItem.shopId,
            product: mergedForShop,
            price: invItem.price,
            isStocked: invItem.isStocked,
            isLowStock: invItem.isLowStock,
            isLooseWeight: invItem.isLooseWeight,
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
        throw StateError(
            'Product $productId does not belong to shop inventory.');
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
        note:
            'Bag packed and out for local delivery (${order.assignedHelper}).',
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
      final available =
          inv.where((i) => i.product.id == item.productId && i.isStocked);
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

  /// Returns all unique orders belonging to [shopId], sorted newest-first.
  List<PurchoonyOrder> ordersForShop(String shopId) {
    final seenIds = <String>{};
    final result = <PurchoonyOrder>[];
    for (final order in orders) {
      if (order.shopId != shopId) continue;
      if (!seenIds.add(order.id)) continue;
      result.add(order);
    }
    result.sort((a, b) => b.placedAt.compareTo(a.placedAt));
    return result;
  }

  /// Returns orders for [shopId] matching [filter] without mutating order state.
  List<PurchoonyOrder> filterOrdersForShop(
    String shopId,
    ShopkeeperOrderFilter filter,
  ) {
    return ordersForShop(shopId).where(filter.matches).toList();
  }

  /// Computes exact order counts for every [ShopkeeperOrderFilter] for [shopId].
  Map<ShopkeeperOrderFilter, int> orderFilterCountsForShop(String shopId) {
    final shopOrders = ordersForShop(shopId);
    final counts = <ShopkeeperOrderFilter, int>{};
    for (final filter in ShopkeeperOrderFilter.values) {
      counts[filter] = shopOrders.where(filter.matches).length;
    }
    return counts;
  }

  /// Computes accurate shop income totals for [shopId] without double-counting.
  ShopIncomeSummary shopIncomeSummary(String shopId) {
    final uniqueOrders = ordersForShop(shopId);
    double totalCompletedSales = 0;
    double totalCodCashCollected = 0;
    double totalKhataSales = 0;
    double pendingCodCollection = 0;
    double deliveredAwaitingClosureTotal = 0;
    int completedOrderCount = 0;
    int cancelledOrderCount = 0;
    int activeOrderCount = 0;
    int deliveredAwaitingClosureCount = 0;

    for (final order in uniqueOrders) {
      final rawTotal = order.adjustedTotal;
      final total = (rawTotal.isFinite && rawTotal > 0) ? rawTotal : 0.0;

      if (order.status == OrderStatus.cancelled) {
        cancelledOrderCount++;
        continue;
      }

      if (order.status.isActive) {
        activeOrderCount++;
      }

      if (order.status == OrderStatus.closed) {
        completedOrderCount++;
        totalCompletedSales += total;
        if (order.paymentMethod == PaymentMethod.khata) {
          totalKhataSales += total;
        } else if (order.cashCollected) {
          totalCodCashCollected += total;
        } else {
          pendingCodCollection += total;
        }
        continue;
      }

      if (order.status == OrderStatus.delivered) {
        deliveredAwaitingClosureCount++;
        deliveredAwaitingClosureTotal += total;
      }

      if (order.paymentMethod == PaymentMethod.cod) {
        if (order.cashCollected) {
          totalCodCashCollected += total;
        } else if (order.status == OrderStatus.outForDelivery ||
            order.status == OrderStatus.delivered) {
          pendingCodCollection += total;
        }
      }
    }

    return ShopIncomeSummary(
      totalCompletedSales: totalCompletedSales,
      totalCodCashCollected: totalCodCashCollected,
      totalKhataSales: totalKhataSales,
      pendingCodCollection: pendingCodCollection,
      completedOrderCount: completedOrderCount,
      cancelledOrderCount: cancelledOrderCount,
      activeOrderCount: activeOrderCount,
      deliveredAwaitingClosureCount: deliveredAwaitingClosureCount,
      deliveredAwaitingClosureTotal: deliveredAwaitingClosureTotal,
      totalOrdersCount: uniqueOrders.length,
    );
  }

  /// Returns reported issues strictly linked to [orderId].
  List<OrderIssue> issuesForOrder(String orderId) {
    return issues.where((issue) => issue.orderId == orderId).toList();
  }

  /// Returns reported issues strictly linked to orders belonging to [shopId].
  List<OrderIssue> issuesForShop(String shopId) {
    final shopOrderIds = ordersForShop(shopId).map((o) => o.id).toSet();
    return issues
        .where((issue) => shopOrderIds.contains(issue.orderId))
        .toList();
  }

  /// Resolves the best cached image URL for a master product, if available.
  String? imageUrlForProductId(String productId) {
    final idx = masterProducts.indexWhere((p) => p.id == productId);
    if (idx == -1) return null;
    final product = masterProducts[idx];
    return product.primaryImage?.imageUrl ?? product.imageUrl;
  }

  /// Looks up a packaged shop inventory item by its EAN-13/UPC barcode.
  ShopInventoryItem? findInventoryItemByBarcode(
      String shopId, String rawBarcode) {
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
      final stocked =
          inv.where((i) => i.product.id == item.productId && i.isStocked);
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
    final targetShopId = shopId ??
        (activeCartShopIds.isNotEmpty ? activeCartShopIds.first : null);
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

  void settleKhataPayment(double amount,
      {String note = 'Cash settled at shop counter'}) {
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
      final next =
          isPercent ? item.price * (1 + amount / 100.0) : item.price + amount;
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
        .where((o) =>
            o.status == OrderStatus.closed &&
            o.paymentMethod == PaymentMethod.cod)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);
    final closedKhata = shopOrders
        .where((o) =>
            o.status == OrderStatus.closed &&
            o.paymentMethod == PaymentMethod.khata)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);
    final pendingHelperCash = shopOrders
        .where((o) =>
            (o.status == OrderStatus.outForDelivery ||
                o.status == OrderStatus.delivered) &&
            o.paymentMethod == PaymentMethod.cod &&
            !o.cashCollected)
        .fold<double>(0, (s, o) => s + o.adjustedTotal);

    final buf = StringBuffer()
      ..writeln(
          'Order,Customer,Status,Payment,Slot,Helper,Total (INR),Cash Settled');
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
        categories: [
          'Atta & Rice',
          'Dal & Pulses',
          'Oil & Ghee',
          'Dairy',
          'Spices & Staples'
        ],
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
        categories: [
          'Atta & Rice',
          'Dal & Pulses',
          'Oil & Ghee',
          'Dairy',
          'Spices & Staples',
          'Snacks'
        ],
        latitude: 12.9688,
        longitude: 77.6441,
        storefrontPhoto: 'assets/products/rice.jpg',
      ),
    ]);

    // Give each shop realistic partial inventory, low-stock flags, and loose-weight items
    final lowStockIds = {'p1', 'p3', 'p7', 'p11'};
    final looseIds = {'p2', 'p3', 'p10'};
    _inventories['shop-1'] = masterProducts.map((p) {
      final stocked =
          !['p5', 'p12'].contains(p.id); // Does not keep Fortune Oil or Parle-G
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
          SavedBasketItem(
              productId: 'p1',
              productName: 'Aashirvaad Atta',
              packSize: '5 kg',
              quantity: 1,
              price: 245),
          SavedBasketItem(
              productId: 'p3',
              productName: 'Toor Dal',
              packSize: '1 kg',
              quantity: 1,
              price: 162),
          SavedBasketItem(
              productId: 'p7',
              productName: 'Nandini Milk',
              packSize: '500 ml',
              quantity: 2,
              price: 24),
          SavedBasketItem(
              productId: 'p9',
              productName: 'Tata Salt',
              packSize: '1 kg',
              quantity: 1,
              price: 28),
        ],
      ),
      SavedBasket(
        id: 'b-2',
        name: 'Weekly Morning Refill',
        items: [
          SavedBasketItem(
              productId: 'p7',
              productName: 'Nandini Milk',
              packSize: '500 ml',
              quantity: 3,
              price: 24),
          SavedBasketItem(
              productId: 'p8',
              productName: 'Amul Butter',
              packSize: '100 g',
              quantity: 1,
              price: 58),
        ],
      ),
    ]);

    khataEntries.addAll(const [
      KhataEntry(
          id: 'kh-1',
          dateLabel: 'Dec 24',
          description: 'Order #PC-1028 · Monthly ration',
          amount: 890),
      KhataEntry(
          id: 'kh-2',
          dateLabel: 'Dec 28',
          description: 'Order #PC-1035 · Dairy & staples',
          amount: 350),
      KhataEntry(
          id: 'kh-3',
          dateLabel: 'Dec 29',
          description: 'Cash settled at shop counter',
          amount: -500),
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
          OrderItem(
              id: 'oi-1',
              productId: 'p1',
              productName: 'Aashirvaad Atta',
              packSize: '5 kg',
              unitPrice: 245,
              quantity: 1,
              availability: ItemAvailability.available),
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
          OrderItem(
              id: 'oi-3',
              productId: 'p7',
              productName: 'Nandini Milk',
              packSize: '500 ml',
              unitPrice: 24,
              quantity: 1,
              availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(
              status: OrderStatus.placed,
              note: 'Order sent to Sri Lakshmi Provision Store.',
              timestamp: now.subtract(const Duration(minutes: 18))),
          OrderStatusLog(
              status: OrderStatus.missingItemAlert,
              note:
                  'Sona Masoori Rice is out of stock. Waiting for your confirmation.',
              timestamp: now.subtract(const Duration(minutes: 12))),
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
          OrderItem(
              id: 'oi-4',
              productId: 'p3',
              productName: 'Toor Dal',
              packSize: '1 kg',
              unitPrice: 162,
              quantity: 1,
              availability: ItemAvailability.available),
          OrderItem(
              id: 'oi-5',
              productId: 'p9',
              productName: 'Tata Salt',
              packSize: '1 kg',
              unitPrice: 28,
              quantity: 2,
              availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(
              status: OrderStatus.placed,
              note: 'Order placed.',
              timestamp: now.subtract(const Duration(minutes: 30))),
          OrderStatusLog(
              status: OrderStatus.packing,
              note: 'Accepted and packing started.',
              timestamp: now.subtract(const Duration(minutes: 22))),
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
          OrderItem(
              id: 'oi-6',
              productId: 'p1',
              productName: 'Aashirvaad Atta',
              packSize: '5 kg',
              unitPrice: 245,
              quantity: 1,
              availability: ItemAvailability.available),
          OrderItem(
              id: 'oi-7',
              productId: 'p6',
              productName: 'Sunpure Sunflower Oil',
              packSize: '1 L',
              unitPrice: 142,
              quantity: 1,
              availability: ItemAvailability.available),
        ],
        logs: [
          OrderStatusLog(
              status: OrderStatus.placed,
              note: 'Order placed.',
              timestamp: now.subtract(const Duration(hours: 2))),
          OrderStatusLog(
              status: OrderStatus.closed,
              note: 'Paid cash and closed by customer.',
              timestamp: now.subtract(const Duration(hours: 1, minutes: 28))),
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
        appRole: AppUserRole.admin,
        authSource: AccountAuthSource.localDemo,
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
      categories: const [
        'Atta & Rice',
        'Dal & Pulses',
        'Oil & Ghee',
        'Dairy',
        'Spices & Staples'
      ],
      latitude: 12.9729,
      longitude: 77.6424,
      status: ShopOnboardingStatus.approved,
      submittedAt: now.subtract(const Duration(days: 7)),
      reviewedAt: now.subtract(const Duration(days: 6)),
    );
  }
}
