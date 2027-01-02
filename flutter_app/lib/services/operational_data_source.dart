import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Generates a stable UUID v4 identifier for newly created local entities
/// so future Supabase migration can preserve primary and foreign keys.
String generateUuidV4() {
  final rng = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-'
      '${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-'
      '${hex.substring(20, 32)}';
}

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Returns true when [value] matches canonical PostgreSQL/RFC-4122 UUID syntax.
bool isUuidFormat(String? value) {
  if (value == null) return false;
  return _uuidPattern.hasMatch(value.trim());
}

/// Local credential + profile record supporting both customer and shopkeeper roles.
class LocalUserRecord {
  LocalUserRecord({
    required this.account,
    required this.password,
    this.ownedShopId,
  });

  final AuthAccount account;
  String password;
  String? ownedShopId;

  Map<String, dynamic> toJson() => {
        'account': account.toJson(),
        'password': password,
        'owned_shop_id': ownedShopId,
      };

  factory LocalUserRecord.fromJson(Map<String, dynamic> json) {
    final accountMap = json['account'];
    if (accountMap is! Map<String, dynamic>) {
      throw const FormatException('Missing account map in user record');
    }
    return LocalUserRecord(
      account: AuthAccount.fromJson(accountMap),
      password: json['password'] as String? ?? '',
      ownedShopId: json['owned_shop_id'] as String?,
    );
  }
}

/// Versioned relational snapshot of all operational data persisted locally.
class OperationalSnapshot {
  const OperationalSnapshot({
    this.schemaVersion = currentSchemaVersion,
    required this.seededDemoInitialized,
    required this.nextOrderSeq,
    required this.activeShopId,
    required this.customerName,
    required this.customerPhone,
    required this.areaColony,
    required this.userLocation,
    required this.maxRadiusKm,
    this.currentAccountEmail,
    this.ownedShopId,
    required this.users,
    required this.onboardingRequests,
    required this.shops,
    required this.cachedProducts,
    required this.shopInventories,
    required this.addresses,
    required this.cartsByShop,
    required this.orders,
    required this.issues,
    required this.savedBaskets,
    required this.khataEntries,
    required this.notifications,
    required this.acknowledgedShopOrderIds,
    this.incomingAlertSoundEnabled = true,
    this.orderMelodyEnabled = true,
    this.pushNotificationsEnabled = true,
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final bool seededDemoInitialized;
  final int nextOrderSeq;
  final String activeShopId;
  final String customerName;
  final String customerPhone;
  final String areaColony;
  final UserLocation userLocation;
  final double maxRadiusKm;
  final String? currentAccountEmail;
  final String? ownedShopId;
  final List<LocalUserRecord> users;
  final List<ShopOnboardingRequest> onboardingRequests;
  final List<KiranaShop> shops;
  final Map<String, MasterProduct> cachedProducts;
  final Map<String, List<ShopInventoryItem>> shopInventories;
  final List<SavedAddress> addresses;
  final Map<String, Map<String, int>> cartsByShop;
  final List<PurchoonyOrder> orders;
  final List<OrderIssue> issues;
  final List<SavedBasket> savedBaskets;
  final List<KhataEntry> khataEntries;
  final List<AppNotification> notifications;
  final List<String> acknowledgedShopOrderIds;
  final bool incomingAlertSoundEnabled;
  final bool orderMelodyEnabled;
  final bool pushNotificationsEnabled;

  Map<String, dynamic> toJson() {
    final inventoryRows = <Map<String, dynamic>>[];
    shopInventories.forEach((shopId, items) {
      for (final item in items) {
        inventoryRows.add(item.toJson());
      }
    });

    final productsMap = <String, dynamic>{};
    cachedProducts.forEach((id, product) {
      productsMap[id] = product.toJson();
    });

    final serializedCarts = <String, dynamic>{};
    cartsByShop.forEach((shopId, items) {
      if (items.isNotEmpty) {
        serializedCarts[shopId] = Map<String, int>.from(items);
      }
    });

    return {
      'schema_version': schemaVersion,
      'seeded_demo_initialized': seededDemoInitialized,
      'saved_at': DateTime.now().toIso8601String(),
      'next_order_seq': nextOrderSeq,
      'active_shop_id': activeShopId,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'area_colony': areaColony,
      'user_location': userLocation.toJson(),
      'max_radius_km': maxRadiusKm,
      'current_account_email': currentAccountEmail,
      'owned_shop_id': ownedShopId,
      'incoming_alert_sound_enabled': incomingAlertSoundEnabled,
      'order_melody_enabled': orderMelodyEnabled,
      'push_notifications_enabled': pushNotificationsEnabled,
      'users': users.map((u) => u.toJson()).toList(),
      'onboarding_requests': onboardingRequests.map((r) => r.toJson()).toList(),
      'shops': shops.map((s) => s.toJson()).toList(),
      'cached_products': productsMap,
      'shop_inventories': inventoryRows,
      'addresses': addresses.map((a) => a.toJson()).toList(),
      'carts_by_shop': serializedCarts,
      'orders': orders.map((o) => o.toJson()).toList(),
      'issues': issues.map((i) => i.toJson()).toList(),
      'saved_baskets': savedBaskets.map((b) => b.toJson()).toList(),
      'khata_entries': khataEntries.map((k) => k.toJson()).toList(),
      'notifications': notifications.map((n) => n.toJson()).toList(),
      'acknowledged_shop_order_ids': acknowledgedShopOrderIds,
    };
  }

  factory OperationalSnapshot.fromJson(Map<String, dynamic> json) {
    final version = (json['schema_version'] as num?)?.toInt();
    if (version == null || version < 1) {
      throw const FormatException('Missing or unsupported schema_version');
    }

    final rawShops = json['shops'];
    final rawUsers = json['users'];
    if (rawShops is! List || rawUsers is! List) {
      throw const FormatException('Missing core operational collections');
    }

    final users = <LocalUserRecord>[];
    final seenUserIds = <String>{};
    final seenUserEmails = <String>{};
    for (final raw in rawUsers.whereType<Map<String, dynamic>>()) {
      final user = LocalUserRecord.fromJson(raw);
      final normalizedEmail = user.account.email.trim().toLowerCase();
      if (user.account.id.trim().isEmpty || normalizedEmail.isEmpty) {
        continue;
      }
      if (!seenUserIds.add(user.account.id) ||
          !seenUserEmails.add(normalizedEmail)) {
        continue;
      }
      users.add(user);
    }

    final onboardingByOwner = <String, ShopOnboardingRequest>{};
    for (final raw in (json['onboarding_requests'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final req = ShopOnboardingRequest.fromJson(raw);
      if (req.id.trim().isEmpty || req.ownerId.trim().isEmpty) continue;
      final existing = onboardingByOwner[req.ownerId];
      if (existing == null ||
          (req.reviewedAt ?? req.submittedAt)
              .isAfter(existing.reviewedAt ?? existing.submittedAt)) {
        onboardingByOwner[req.ownerId] = req;
      }
    }
    final onboarding = onboardingByOwner.values.toList();

    final shops = <KiranaShop>[];
    final shopIds = <String>{};
    for (final raw in rawShops.whereType<Map<String, dynamic>>()) {
      final shop = KiranaShop.fromJson(raw);
      if (shop.id.trim().isEmpty || !shopIds.add(shop.id)) continue;
      shops.add(shop);
    }

    final cachedProducts = <String, MasterProduct>{};
    final rawProducts = json['cached_products'];
    if (rawProducts is Map) {
      rawProducts.forEach((key, value) {
        if (key is String &&
            key.trim().isNotEmpty &&
            value is Map<String, dynamic>) {
          final parsed = MasterProduct.fromJson(value);
          if (parsed.id.trim().isNotEmpty) {
            cachedProducts[parsed.id] = parsed;
          }
        }
      });
    }

    final inventories = <String, List<ShopInventoryItem>>{};
    final seenInventoryKeys = <String>{};
    for (final s in shops) {
      inventories[s.id] = [];
    }

    final rawInventory = json['shop_inventories'];
    if (rawInventory is List) {
      for (final entry in rawInventory.whereType<Map<String, dynamic>>()) {
        final shopId = entry['shop_id'] as String?;
        final productId = entry['product_id'] as String?;
        if (shopId == null || productId == null || !shopIds.contains(shopId)) {
          continue;
        }
        final product = cachedProducts[productId];
        if (product == null) continue;
        final compositeKey = '$shopId::$productId';
        if (!seenInventoryKeys.add(compositeKey)) continue;
        final rawPrice = (entry['price'] as num?)?.toDouble();
        final safePrice =
            (rawPrice != null && rawPrice.isFinite && rawPrice > 0)
                ? rawPrice
                : (product.referencePrice.isFinite && product.referencePrice > 0
                    ? product.referencePrice
                    : 1.0);
        inventories.putIfAbsent(shopId, () => []).add(
              ShopInventoryItem(
                shopId: shopId,
                product: product,
                price: safePrice,
                isStocked: entry['is_stocked'] as bool? ?? false,
                isLowStock: entry['is_low_stock'] as bool? ?? false,
                isLooseWeight: entry['is_loose_weight'] as bool? ?? false,
              ),
            );
      }
    }

    final addresses = <SavedAddress>[];
    final seenAddressIds = <String>{};
    for (final raw in (json['addresses'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final addr = SavedAddress.fromJson(raw);
      if (addr.id.trim().isEmpty || !seenAddressIds.add(addr.id)) continue;
      addresses.add(addr);
    }

    final cartsByShop = <String, Map<String, int>>{};
    final rawCarts = json['carts_by_shop'];
    if (rawCarts is Map) {
      rawCarts.forEach((shopId, itemsMap) {
        if (shopId is String && shopIds.contains(shopId) && itemsMap is Map) {
          final invProductIds = (inventories[shopId] ?? const [])
              .map((i) => i.product.id)
              .toSet();
          final parsedItems = <String, int>{};
          itemsMap.forEach((productId, qty) {
            if (productId is String &&
                invProductIds.contains(productId) &&
                qty is num &&
                qty.toInt() > 0) {
              parsedItems[productId] = qty.toInt();
            }
          });
          if (parsedItems.isNotEmpty) {
            cartsByShop[shopId] = parsedItems;
          }
        }
      });
    }

    final orders = <PurchoonyOrder>[];
    final seenOrderIds = <String>{};
    final seenOrderCodes = <String>{};
    for (final raw in (json['orders'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final order = PurchoonyOrder.fromJson(raw);
      if (order.id.trim().isEmpty || !shopIds.contains(order.shopId)) continue;
      if (!seenOrderIds.add(order.id)) continue;
      if (order.orderCode.trim().isNotEmpty &&
          !seenOrderCodes.add(order.orderCode)) {
        continue;
      }
      orders.add(order);
    }

    final issues = <OrderIssue>[];
    final seenIssueIds = <String>{};
    for (final raw in (json['issues'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final issue = OrderIssue.fromJson(raw);
      if (issue.id.trim().isEmpty ||
          !seenOrderIds.contains(issue.orderId) ||
          !seenIssueIds.add(issue.id)) {
        continue;
      }
      issues.add(issue);
    }

    final savedBaskets = <SavedBasket>[];
    final seenBasketIds = <String>{};
    for (final raw in (json['saved_baskets'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final basket = SavedBasket.fromJson(raw);
      if (basket.id.trim().isEmpty || !seenBasketIds.add(basket.id)) continue;
      final validItems = basket.items
          .where((i) => i.productId.trim().isNotEmpty && i.quantity > 0)
          .toList();
      savedBaskets.add(
        SavedBasket(id: basket.id, name: basket.name, items: validItems),
      );
    }

    final khataEntries = <KhataEntry>[];
    final seenKhataIds = <String>{};
    for (final raw in (json['khata_entries'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final entry = KhataEntry.fromJson(raw);
      if (entry.id.trim().isEmpty ||
          !entry.amount.isFinite ||
          !seenKhataIds.add(entry.id)) {
        continue;
      }
      khataEntries.add(entry);
    }

    final notifications = <AppNotification>[];
    final seenNotificationIds = <String>{};
    for (final raw in (json['notifications'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()) {
      final n = AppNotification.fromJson(raw);
      if (n.id.trim().isEmpty || !seenNotificationIds.add(n.id)) continue;
      notifications.add(n);
    }

    final ackIds = <String>[];
    final seenAckIds = <String>{};
    for (final id in (json['acknowledged_shop_order_ids'] as List? ?? const [])
        .whereType<String>()) {
      if (id.trim().isNotEmpty && seenAckIds.add(id)) {
        ackIds.add(id);
      }
    }

    final rawLoc = json['user_location'];
    final location = rawLoc is Map<String, dynamic>
        ? UserLocation.fromJson(rawLoc)
        : const UserLocation(
            areaColony: 'Indiranagar, 4th Block',
            latitude: 12.9719,
            longitude: 77.6412,
            source: LocationSource.manual,
          );

    final parsedOrderSeq = (json['next_order_seq'] as num?)?.toInt() ?? 1043;
    final parsedRadius = (json['max_radius_km'] as num?)?.toDouble() ?? 3.0;

    return OperationalSnapshot(
      schemaVersion: version,
      seededDemoInitialized: json['seeded_demo_initialized'] as bool? ?? true,
      nextOrderSeq: parsedOrderSeq < 1 ? 1043 : parsedOrderSeq,
      activeShopId: json['active_shop_id'] as String? ??
          (shops.isNotEmpty ? shops.first.id : 'shop-1'),
      customerName: json['customer_name'] as String? ?? 'Ramesh Kumar',
      customerPhone: json['customer_phone'] as String? ?? '+919845012345',
      areaColony: json['area_colony'] as String? ?? 'Indiranagar, 4th Block',
      userLocation: location,
      maxRadiusKm:
          (parsedRadius.isFinite && parsedRadius > 0) ? parsedRadius : 3.0,
      currentAccountEmail: json['current_account_email'] as String?,
      ownedShopId: json['owned_shop_id'] as String?,
      users: users,
      onboardingRequests: onboarding,
      shops: shops,
      cachedProducts: cachedProducts,
      shopInventories: inventories,
      addresses: addresses,
      cartsByShop: cartsByShop,
      orders: orders,
      issues: issues,
      savedBaskets: savedBaskets,
      khataEntries: khataEntries,
      notifications: notifications,
      acknowledgedShopOrderIds: ackIds,
      incomingAlertSoundEnabled:
          json['incoming_alert_sound_enabled'] as bool? ?? true,
      orderMelodyEnabled: json['order_melody_enabled'] as bool? ?? true,
      pushNotificationsEnabled:
          json['push_notifications_enabled'] as bool? ?? true,
    );
  }
}

enum OperationalLoadStatus {
  empty,
  loaded,
  restoredFromBackup,
  corruptedUnrecoverable,
}

class OperationalLoadResult {
  const OperationalLoadResult({
    required this.status,
    this.snapshot,
    this.diagnosticMessage,
    this.quarantinedCorruptPayload,
  });

  final OperationalLoadStatus status;
  final OperationalSnapshot? snapshot;
  final String? diagnosticMessage;
  final String? quarantinedCorruptPayload;
}

class CsvImportResult {
  const CsvImportResult({
    required this.success,
    this.snapshot,
    this.errors = const [],
  });

  final bool success;
  final OperationalSnapshot? snapshot;
  final List<String> errors;
}

/// Platform key-value persistence abstraction (Android, iOS, Web, or test).
abstract class OperationalKeyValueStore {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
}

class SharedPreferencesKeyValueStore implements OperationalKeyValueStore {
  @override
  Future<String?> readString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> writeString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}

class InMemoryKeyValueStore implements OperationalKeyValueStore {
  final Map<String, String> _store = {};

  @override
  Future<String?> readString(String key) async => _store[key];

  @override
  Future<void> writeString(String key, String value) async {
    _store[key] = value;
  }

  String? debugRawValue(String key) => _store[key];
  void debugSeedRawValue(String key, String raw) {
    _store[key] = raw;
  }
}

/// Storage-agnostic operational persistence boundary so a future
/// `SupabaseOperationalDataSource` can replace local storage without
/// rewriting PurchoonyRepository business rules or Flutter screens.
abstract class OperationalDataSource {
  Future<OperationalLoadResult> loadOperationalState();
  Future<void> saveOperationalState(OperationalSnapshot snapshot);
  Map<String, String> exportCsvBundle(
    OperationalSnapshot snapshot, {
    bool includeLocalCredentials = true,
  });
  CsvImportResult importCsvBundle(
    Map<String, String> csvTables, {
    OperationalSnapshot? baseDefaults,
  });
}

/// Durable local implementation backed by SharedPreferences (Android/iOS/Web)
/// with backup-before-write protection, corruption quarantine, and lossless CSV
/// import/export for future Supabase migration.
class LocalOperationalDataSource implements OperationalDataSource {
  LocalOperationalDataSource({OperationalKeyValueStore? store})
      : _store = store ?? SharedPreferencesKeyValueStore();

  static const String primaryKey = 'purchoony_operational_state_v1';
  static const String backupKey = 'purchoony_operational_state_v1_backup';
  static const String corruptedKey = 'purchoony_operational_state_v1_corrupted';

  final OperationalKeyValueStore _store;

  OperationalSnapshot? _tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return OperationalSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<OperationalLoadResult> loadOperationalState() async {
    final primaryRaw = await _store.readString(primaryKey);
    if (primaryRaw == null || primaryRaw.trim().isEmpty) {
      return const OperationalLoadResult(status: OperationalLoadStatus.empty);
    }

    final parsedPrimary = _tryDecode(primaryRaw);
    if (parsedPrimary != null) {
      return OperationalLoadResult(
        status: OperationalLoadStatus.loaded,
        snapshot: parsedPrimary,
      );
    }

    // Preserve corrupted payload safely so user data is never silently wiped.
    final existingQuarantine = await _store.readString(corruptedKey);
    if (existingQuarantine != primaryRaw) {
      await _store.writeString(corruptedKey, primaryRaw);
    }

    final backupRaw = await _store.readString(backupKey);
    final parsedBackup = _tryDecode(backupRaw);
    if (parsedBackup != null) {
      return OperationalLoadResult(
        status: OperationalLoadStatus.restoredFromBackup,
        snapshot: parsedBackup,
        quarantinedCorruptPayload: primaryRaw,
        diagnosticMessage:
            'Primary local storage was damaged and has been quarantined. Restored from last valid backup.',
      );
    }

    return OperationalLoadResult(
      status: OperationalLoadStatus.corruptedUnrecoverable,
      quarantinedCorruptPayload: primaryRaw,
      diagnosticMessage:
          'Stored operational data is corrupted and was preserved in $corruptedKey without deletion.',
    );
  }

  @override
  Future<void> saveOperationalState(OperationalSnapshot snapshot) async {
    final existingPrimary = await _store.readString(primaryKey);
    if (_tryDecode(existingPrimary) != null && existingPrimary != null) {
      await _store.writeString(backupKey, existingPrimary);
    }
    final encoded = jsonEncode(snapshot.toJson());
    await _store.writeString(primaryKey, encoded);
  }

  @override
  Map<String, String> exportCsvBundle(
    OperationalSnapshot snapshot, {
    bool includeLocalCredentials = true,
  }) {
    return OperationalCsvCodec.exportBundle(
      snapshot,
      includeLocalCredentials: includeLocalCredentials,
    );
  }

  @override
  CsvImportResult importCsvBundle(
    Map<String, String> csvTables, {
    OperationalSnapshot? baseDefaults,
  }) {
    return OperationalCsvCodec.importBundle(
      csvTables,
      baseDefaults: baseDefaults,
    );
  }
}

/// Lossless RFC-4180 CSV encoder/decoder mapping each operational entity
/// to normalized relational CSV tables ready for future Supabase migration.
class OperationalCsvCodec {
  static Map<String, String> exportBundle(
    OperationalSnapshot snapshot, {
    bool includeLocalCredentials = true,
  }) {
    final out = <String, String>{};

    final profileHeaders = [
      'id',
      'email',
      'full_name',
      'phone',
      'area_colony',
      'role',
      'app_role',
      'auth_source',
      'email_verified',
      'owned_shop_id',
      if (includeLocalCredentials) 'local_password',
    ];
    out['profiles.csv'] = _encodeTable(
      profileHeaders,
      snapshot.users.map((u) => [
            u.account.id,
            u.account.email,
            u.account.fullName,
            u.account.phone,
            u.account.areaColony,
            u.account.role.name,
            u.account.appRole.dbValue,
            u.account.authSource.dbValue,
            '${u.account.emailVerified}',
            u.ownedShopId ?? '',
            if (includeLocalCredentials) u.password,
          ]),
    );

    out['shop_onboarding_requests.csv'] = _encodeTable(
      [
        'id',
        'owner_id',
        'owner_email',
        'shop_name',
        'owner_name',
        'phone',
        'street_landmark',
        'area_colony',
        'open_time',
        'close_time',
        'min_order_amount',
        'categories_json',
        'latitude',
        'longitude',
        'business_notes',
        'status',
        'admin_notes',
        'approved_shop_id',
        'submitted_at',
        'reviewed_at',
      ],
      snapshot.onboardingRequests.map((r) => [
            r.id,
            r.ownerId,
            r.ownerEmail,
            r.shopName,
            r.ownerName,
            r.phone,
            r.streetLandmark,
            r.areaColony,
            r.openTime,
            r.closeTime,
            '${r.minOrderAmount}',
            jsonEncode(r.categories),
            r.latitude == null ? '' : '${r.latitude}',
            r.longitude == null ? '' : '${r.longitude}',
            r.businessNotes,
            r.status.dbValue,
            r.adminNotes ?? '',
            r.approvedShopId ?? '',
            r.submittedAt.toIso8601String(),
            r.reviewedAt?.toIso8601String() ?? '',
          ]),
    );

    out['shops.csv'] = _encodeTable(
      [
        'id',
        'name',
        'owner_name',
        'phone',
        'street_landmark',
        'area_colony',
        'walk_distance_label',
        'open_time',
        'close_time',
        'min_order_amount',
        'categories_json',
        'latitude',
        'longitude',
        'is_open',
        'delivery_radius_km',
        'eta_minutes',
        'storefront_photo',
      ],
      snapshot.shops.map((s) => [
            s.id,
            s.name,
            s.ownerName,
            s.phone,
            s.streetLandmark,
            s.areaColony,
            s.walkDistanceLabel,
            s.openTime,
            s.closeTime,
            '${s.minOrderAmount}',
            jsonEncode(s.categories),
            s.latitude == null ? '' : '${s.latitude}',
            s.longitude == null ? '' : '${s.longitude}',
            '${s.isOpen}',
            '${s.deliveryRadiusKm}',
            '${s.etaMinutes}',
            s.storefrontPhoto,
          ]),
    );

    final invRows = <List<String>>[];
    snapshot.shopInventories.forEach((shopId, items) {
      for (final item in items) {
        invRows.add([
          shopId,
          item.product.id,
          '${item.price}',
          '${item.isStocked}',
          '${item.isLowStock}',
          '${item.isLooseWeight}',
          item.product.name,
          item.product.brand,
          item.product.category,
          item.product.packSize,
          '${item.product.mrp}',
          '${item.product.referencePrice}',
          item.product.barcode ?? '',
          '${item.product.isLiveCatalogItem}',
        ]);
      }
    });
    out['shop_inventory.csv'] = _encodeTable(
      [
        'shop_id',
        'product_id',
        'price',
        'is_stocked',
        'is_low_stock',
        'is_loose_weight',
        'product_name',
        'product_brand',
        'product_category',
        'pack_size',
        'mrp',
        'default_price',
        'barcode_ean',
        'is_live_catalog_item',
      ],
      invRows,
    );

    out['customer_addresses.csv'] = _encodeTable(
      [
        'id',
        'label',
        'house_flat',
        'landmark',
        'area_colony',
        'latitude',
        'longitude',
        'is_default',
      ],
      snapshot.addresses.map((a) => [
            a.id,
            a.label,
            a.houseFlat,
            a.landmark,
            a.areaColony,
            a.latitude == null ? '' : '${a.latitude}',
            a.longitude == null ? '' : '${a.longitude}',
            '${a.isDefault}',
          ]),
    );

    final cartRows = <List<String>>[];
    snapshot.cartsByShop.forEach((shopId, items) {
      items.forEach((productId, qty) {
        cartRows.add([shopId, productId, '$qty']);
      });
    });
    out['cart_items.csv'] =
        _encodeTable(['shop_id', 'product_id', 'quantity'], cartRows);

    out['orders.csv'] = _encodeTable(
      [
        'id',
        'order_code',
        'shop_id',
        'shop_name',
        'shop_phone',
        'customer_name',
        'customer_phone',
        'delivery_address',
        'delivery_note',
        'status',
        'placed_at',
        'delivery_rating',
        'delivered_at',
        'closed_at',
        'delivery_slot',
        'payment_method',
        'voice_or_list_note',
        'slip_photo_path',
        'assigned_helper',
        'cash_collected',
      ],
      snapshot.orders.map((o) => [
            o.id,
            o.orderCode,
            o.shopId,
            o.shopName,
            o.shopPhone,
            o.customerName,
            o.customerPhone,
            o.deliveryAddress,
            o.deliveryNote,
            o.status.dbValue,
            o.placedAt.toIso8601String(),
            o.deliveryRating == null ? '' : '${o.deliveryRating}',
            o.deliveredAt?.toIso8601String() ?? '',
            o.closedAt?.toIso8601String() ?? '',
            o.deliverySlot.name,
            o.paymentMethod.name,
            o.voiceOrListNote,
            o.slipPhotoPath ?? '',
            o.assignedHelper,
            '${o.cashCollected}',
          ]),
    );

    final orderItemRows = <List<String>>[];
    final orderLogRows = <List<String>>[];
    for (final order in snapshot.orders) {
      for (final item in order.items) {
        orderItemRows.add([
          item.id,
          order.id,
          item.productId,
          item.productName,
          item.packSize,
          '${item.unitPrice}',
          '${item.quantity}',
          item.barcode ?? '',
          '${item.isLooseWeight}',
          item.finalWeightKg == null ? '' : '${item.finalWeightKg}',
          item.availability.name,
          item.missingStage?.name ?? '',
          item.substituteName ?? '',
          item.substitutePrice == null ? '' : '${item.substitutePrice}',
          item.customerChoice.name,
        ]);
      }
      for (final log in order.logs) {
        orderLogRows.add([
          order.id,
          log.status.dbValue,
          log.note,
          log.timestamp.toIso8601String(),
        ]);
      }
    }
    out['order_items.csv'] = _encodeTable(
      [
        'id',
        'order_id',
        'product_id',
        'product_name',
        'pack_size',
        'unit_price',
        'quantity',
        'barcode',
        'is_loose_weight',
        'final_weight_kg',
        'availability',
        'missing_stage',
        'substitute_name',
        'substitute_price',
        'customer_choice',
      ],
      orderItemRows,
    );
    out['order_status_logs.csv'] =
        _encodeTable(['order_id', 'status', 'note', 'timestamp'], orderLogRows);

    out['order_issues.csv'] = _encodeTable(
      ['id', 'order_id', 'item_name', 'reason', 'note', 'created_at'],
      snapshot.issues.map((i) => [
            i.id,
            i.orderId,
            i.itemName,
            i.reason.name,
            i.note,
            i.createdAt.toIso8601String(),
          ]),
    );

    out['notifications.csv'] = _encodeTable(
      ['id', 'title', 'body', 'created_at', 'read'],
      snapshot.notifications.map((n) => [
            n.id,
            n.title,
            n.body,
            n.createdAt.toIso8601String(),
            '${n.read}',
          ]),
    );

    out['saved_baskets.csv'] = _encodeTable(
      ['id', 'name'],
      snapshot.savedBaskets.map((b) => [b.id, b.name]),
    );

    final basketItemRows = <List<String>>[];
    for (final basket in snapshot.savedBaskets) {
      for (final item in basket.items) {
        basketItemRows.add([
          basket.id,
          item.productId,
          item.productName,
          item.packSize,
          '${item.quantity}',
          '${item.price}',
        ]);
      }
    }
    out['saved_basket_items.csv'] = _encodeTable(
      [
        'basket_id',
        'product_id',
        'product_name',
        'pack_size',
        'quantity',
        'price'
      ],
      basketItemRows,
    );

    out['khata_entries.csv'] = _encodeTable(
      ['id', 'date_label', 'description', 'amount'],
      snapshot.khataEntries.map((k) => [
            k.id,
            k.dateLabel,
            k.description,
            '${k.amount}',
          ]),
    );

    out['master_products.csv'] = _encodeTable(
      [
        'id',
        'slug',
        'sku',
        'barcode_ean',
        'category_id',
        'brand_id',
        'name',
        'brand',
        'category',
        'weight_label',
        'net_weight_value',
        'net_weight_unit',
        'default_mrp',
        'default_price',
        'is_veg',
        'tagline',
        'description',
        'ingredients',
        'badge',
        'image_url',
        'images_json',
        'search_tags_json',
        'is_active',
        'is_live_catalog_item',
      ],
      snapshot.cachedProducts.values.map((p) => [
            p.id,
            p.slug ?? '',
            p.sku ?? '',
            p.barcode ?? '',
            p.categoryId ?? '',
            p.brandId ?? '',
            p.name,
            p.brand,
            p.category,
            p.packSize,
            p.netWeightValue == null ? '' : '${p.netWeightValue}',
            p.netWeightUnit ?? '',
            '${p.mrp}',
            '${p.referencePrice}',
            '${p.isVeg}',
            p.tagline ?? '',
            p.contents,
            p.ingredients ?? '',
            p.badge ?? '',
            p.imageUrl ?? '',
            jsonEncode(p.orderedImages.map((i) => i.toJson()).toList()),
            jsonEncode(p.searchTags),
            '${p.isActive}',
            '${p.isLiveCatalogItem}',
          ]),
    );

    out['metadata.csv'] = _encodeTable(
      [
        'schema_version',
        'seeded_demo_initialized',
        'next_order_seq',
        'active_shop_id',
        'customer_name',
        'customer_phone',
        'area_colony',
        'user_location_json',
        'max_radius_km',
        'current_account_email',
        'owned_shop_id',
        'acknowledged_shop_order_ids_json',
        'incoming_alert_sound_enabled',
        'order_melody_enabled',
        'push_notifications_enabled',
      ],
      [
        [
          '${snapshot.schemaVersion}',
          '${snapshot.seededDemoInitialized}',
          '${snapshot.nextOrderSeq}',
          snapshot.activeShopId,
          snapshot.customerName,
          snapshot.customerPhone,
          snapshot.areaColony,
          jsonEncode(snapshot.userLocation.toJson()),
          '${snapshot.maxRadiusKm}',
          snapshot.currentAccountEmail ?? '',
          snapshot.ownedShopId ?? '',
          jsonEncode(snapshot.acknowledgedShopOrderIds),
          '${snapshot.incomingAlertSoundEnabled}',
          '${snapshot.orderMelodyEnabled}',
          '${snapshot.pushNotificationsEnabled}',
        ],
      ],
    );

    return out;
  }

  static const Set<String> _validOrderStatuses = {
    'placed',
    'reviewing',
    'missing_item_alert',
    'packing',
    'out_for_delivery',
    'delivered',
    'closed',
    'cancelled',
  };

  static const Set<String> _validOnboardingStatuses = {
    'none',
    'pending_approval',
    'approved',
    'rejected',
  };

  static const Set<String> _validPaymentMethods = {'cod', 'khata'};

  static CsvImportResult importBundle(
    Map<String, String> csvTables, {
    OperationalSnapshot? baseDefaults,
  }) {
    final errors = <String>[];

    List<Map<String, String>> readRows(String key) {
      final raw = csvTables[key];
      if (raw == null || raw.trim().isEmpty) return const [];
      try {
        return _decodeTable(raw);
      } catch (e) {
        errors.add('$key: $e');
        return const [];
      }
    }

    final metadataRows = readRows('metadata.csv');
    final masterProductRows = readRows('master_products.csv');
    final profileRows = readRows('profiles.csv');
    final onboardingRows = readRows('shop_onboarding_requests.csv');
    final shopRows = readRows('shops.csv');
    final invRows = readRows('shop_inventory.csv');
    final addressRows = readRows('customer_addresses.csv');
    final cartRows = readRows('cart_items.csv');
    final orderRows = readRows('orders.csv');
    final orderItemRows = readRows('order_items.csv');
    final orderLogRows = readRows('order_status_logs.csv');
    final issueRows = readRows('order_issues.csv');
    final notificationRows = readRows('notifications.csv');
    final basketRows = readRows('saved_baskets.csv');
    final basketItemRows = readRows('saved_basket_items.csv');
    final khataRows = readRows('khata_entries.csv');

    if (errors.isNotEmpty) {
      return CsvImportResult(success: false, errors: errors);
    }

    final cachedProducts = <String, MasterProduct>{
      ...?baseDefaults?.cachedProducts,
    };
    final seenMasterProductIds = <String>{};
    for (final row in masterProductRows) {
      final id = (row['id'] ?? '').trim();
      if (id.isEmpty) {
        errors.add('master_products.csv: row missing id');
        continue;
      }
      if (!seenMasterProductIds.add(id)) {
        errors.add('master_products.csv: duplicate product id $id');
        continue;
      }
      final mrp = double.tryParse(row['default_mrp'] ?? '');
      if (mrp == null || !mrp.isFinite || mrp < 0) {
        errors.add('master_products.csv: invalid default_mrp for $id');
        continue;
      }
      final defaultPrice = double.tryParse(row['default_price'] ?? '') ?? mrp;
      if (!defaultPrice.isFinite || defaultPrice < 0) {
        errors.add('master_products.csv: invalid default_price for $id');
        continue;
      }
      cachedProducts[id] = MasterProduct(
        id: id,
        slug: (row['slug'] ?? '').isEmpty ? null : row['slug'],
        sku: (row['sku'] ?? '').isEmpty ? null : row['sku'],
        barcode: (row['barcode_ean'] ?? '').isEmpty ? null : row['barcode_ean'],
        categoryId:
            (row['category_id'] ?? '').isEmpty ? null : row['category_id'],
        brandId: (row['brand_id'] ?? '').isEmpty ? null : row['brand_id'],
        name: row['name'] ?? 'Product',
        brand: row['brand'] ?? '',
        category: row['category'] ?? 'Groceries',
        packSize: row['weight_label'] ?? '',
        netWeightValue: double.tryParse(row['net_weight_value'] ?? ''),
        netWeightUnit: (row['net_weight_unit'] ?? '').isEmpty
            ? null
            : row['net_weight_unit'],
        mrp: mrp,
        defaultPrice: defaultPrice,
        isVeg: (row['is_veg'] ?? 'true') == 'true',
        tagline: (row['tagline'] ?? '').isEmpty ? null : row['tagline'],
        contents: row['description'] ?? '',
        ingredients:
            (row['ingredients'] ?? '').isEmpty ? null : row['ingredients'],
        badge: (row['badge'] ?? '').isEmpty ? null : row['badge'],
        imageUrl: MasterProduct.sanitizeImageUrl(row['image_url']),
        images: _parseProductImagesJson(row['images_json']),
        searchTags: _parseStringListJson(row['search_tags_json']),
        isActive: (row['is_active'] ?? 'true') == 'true',
        isLiveCatalogItem: row['is_live_catalog_item'] == 'true',
      );
    }

    final shops = <KiranaShop>[];
    final shopIds = <String>{};
    for (final row in shopRows) {
      final id = (row['id'] ?? '').trim();
      if (id.isEmpty) {
        errors.add('shops.csv: row missing id');
        continue;
      }
      if (!shopIds.add(id)) {
        errors.add('shops.csv: duplicate shop id $id');
        continue;
      }
      final minOrder = double.tryParse(row['min_order_amount'] ?? '') ?? 0;
      if (!minOrder.isFinite || minOrder < 0) {
        errors.add('shops.csv: invalid min_order_amount for $id');
        continue;
      }
      final deliveryRadius =
          double.tryParse(row['delivery_radius_km'] ?? '') ?? 2.0;
      if (!deliveryRadius.isFinite || deliveryRadius <= 0) {
        errors.add('shops.csv: invalid delivery_radius_km for $id');
        continue;
      }
      shops.add(
        KiranaShop(
          id: id,
          name: row['name'] ?? '',
          ownerName: row['owner_name'] ?? '',
          phone: row['phone'] ?? '',
          streetLandmark: row['street_landmark'] ?? '',
          areaColony: row['area_colony'] ?? '',
          walkDistanceLabel: row['walk_distance_label'] ?? '',
          openTime: row['open_time'] ?? '7:00 AM',
          closeTime: row['close_time'] ?? '10:00 PM',
          minOrderAmount: minOrder,
          categories: _parseStringListJson(row['categories_json']),
          latitude: double.tryParse(row['latitude'] ?? ''),
          longitude: double.tryParse(row['longitude'] ?? ''),
          isOpen: (row['is_open'] ?? 'true') == 'true',
          deliveryRadiusKm: deliveryRadius,
          etaMinutes: int.tryParse(row['eta_minutes'] ?? '') ?? 15,
          storefrontPhoto: row['storefront_photo'] ?? 'assets/products/oil.jpg',
        ),
      );
    }

    final users = <LocalUserRecord>[];
    final seenUserIds = <String>{};
    final seenUserEmails = <String>{};
    for (final row in profileRows) {
      final id = (row['id'] ?? '').trim();
      final email = (row['email'] ?? '').trim();
      final normalizedEmail = email.toLowerCase();
      if (id.isEmpty || normalizedEmail.isEmpty) {
        errors.add('profiles.csv: missing id or email');
        continue;
      }
      if (!seenUserIds.add(id)) {
        errors.add('profiles.csv: duplicate profile id $id');
        continue;
      }
      if (!seenUserEmails.add(normalizedEmail)) {
        errors.add('profiles.csv: duplicate email $email');
        continue;
      }
      final owned = (row['owned_shop_id'] ?? '').trim();
      if (owned.isNotEmpty && !shopIds.contains(owned)) {
        errors.add('profiles.csv: unknown owned_shop_id $owned');
        continue;
      }
      final roleRaw = (row['role'] ?? 'customer').trim();
      if (roleRaw != 'customer' && roleRaw != 'shopkeeper') {
        errors.add('profiles.csv: invalid role "$roleRaw" for $id');
        continue;
      }
      final authSource = AccountAuthSourceCodec.fromDb(row['auth_source']);
      final appRoleRaw = (row['app_role'] ?? '').trim().toLowerCase();
      if (appRoleRaw == 'admin' &&
          authSource == AccountAuthSource.supabaseAuth) {
        errors.add(
          'profiles.csv: admin role cannot be imported for supabase_auth user $id',
        );
        continue;
      }
      final baseRole =
          roleRaw == 'shopkeeper' ? UserRole.shopkeeper : UserRole.customer;
      final parsedAppRole = appRoleRaw.isEmpty
          ? (baseRole == UserRole.shopkeeper
              ? AppUserRole.shopkeeper
              : AppUserRole.customer)
          : AppUserRoleCodec.fromDb(appRoleRaw, fallback: baseRole);
      users.add(
        LocalUserRecord(
          account: AuthAccount(
            id: id,
            email: email,
            fullName: row['full_name'] ?? '',
            phone: row['phone'] ?? '',
            areaColony: row['area_colony'] ?? '',
            role: baseRole,
            appRole: parsedAppRole,
            authSource: authSource,
            emailVerified: row['email_verified'] == 'true',
            isBackendVerifiedAdmin: false,
          ),
          password: row['local_password'] ?? '',
          ownedShopId: owned.isEmpty ? null : owned,
        ),
      );
    }

    final onboarding = <ShopOnboardingRequest>[];
    final seenOnboardingIds = <String>{};
    final seenOnboardingOwners = <String>{};
    for (final row in onboardingRows) {
      final id = (row['id'] ?? '').trim();
      final ownerId = (row['owner_id'] ?? '').trim();
      if (id.isEmpty || ownerId.isEmpty) {
        errors.add('shop_onboarding_requests.csv: missing id or owner_id');
        continue;
      }
      if (!seenOnboardingIds.add(id)) {
        errors.add('shop_onboarding_requests.csv: duplicate id $id');
        continue;
      }
      if (!seenOnboardingOwners.add(ownerId)) {
        errors.add(
          'shop_onboarding_requests.csv: duplicate request for owner_id $ownerId',
        );
        continue;
      }
      if (profileRows.isNotEmpty && !seenUserIds.contains(ownerId)) {
        errors.add(
          'shop_onboarding_requests.csv: unknown owner_id $ownerId',
        );
        continue;
      }
      final statusRaw = (row['status'] ?? 'pending_approval').trim();
      if (!_validOnboardingStatuses.contains(statusRaw)) {
        errors.add(
          'shop_onboarding_requests.csv: invalid status "$statusRaw" for $id',
        );
        continue;
      }
      final minOrder = double.tryParse(row['min_order_amount'] ?? '') ?? 0;
      if (!minOrder.isFinite || minOrder < 0) {
        errors.add(
          'shop_onboarding_requests.csv: invalid min_order_amount for $id',
        );
        continue;
      }
      onboarding.add(
        ShopOnboardingRequest(
          id: id,
          ownerId: ownerId,
          ownerEmail: row['owner_email'] ?? '',
          shopName: row['shop_name'] ?? '',
          ownerName: row['owner_name'] ?? '',
          phone: row['phone'] ?? '',
          streetLandmark: row['street_landmark'] ?? '',
          areaColony: row['area_colony'] ?? '',
          openTime: row['open_time'] ?? '7:00 AM',
          closeTime: row['close_time'] ?? '10:00 PM',
          minOrderAmount: minOrder,
          categories: _parseStringListJson(row['categories_json']),
          latitude: double.tryParse(row['latitude'] ?? ''),
          longitude: double.tryParse(row['longitude'] ?? ''),
          businessNotes: row['business_notes'] ?? '',
          status: ShopOnboardingStatusLabel.fromDb(statusRaw),
          adminNotes:
              (row['admin_notes'] ?? '').isEmpty ? null : row['admin_notes'],
          approvedShopId: (row['approved_shop_id'] ?? '').isEmpty
              ? null
              : row['approved_shop_id'],
          submittedAt:
              DateTime.tryParse(row['submitted_at'] ?? '') ?? DateTime.now(),
          reviewedAt: (row['reviewed_at'] ?? '').isEmpty
              ? null
              : DateTime.tryParse(row['reviewed_at']!),
        ),
      );
    }

    final shopInventories = <String, List<ShopInventoryItem>>{};
    final seenInventoryPairs = <String>{};
    for (final s in shops) {
      shopInventories[s.id] = [];
    }
    for (final row in invRows) {
      final shopId = (row['shop_id'] ?? '').trim();
      final productId = (row['product_id'] ?? '').trim();
      if (!shopIds.contains(shopId) || productId.isEmpty) {
        errors.add(
          'shop_inventory.csv: invalid shop_id ($shopId) or product_id ($productId)',
        );
        continue;
      }
      final pairKey = '$shopId::$productId';
      if (!seenInventoryPairs.add(pairKey)) {
        errors.add(
          'shop_inventory.csv: duplicate inventory row for $shopId/$productId',
        );
        continue;
      }
      final price = double.tryParse(row['price'] ?? '');
      if (price == null || !price.isFinite || price <= 0) {
        errors.add('shop_inventory.csv: invalid price for $shopId/$productId');
        continue;
      }
      final product = cachedProducts[productId] ??
          MasterProduct(
            id: productId,
            name: row['product_name'] ?? 'Product',
            brand: row['product_brand'] ?? '',
            category: row['product_category'] ?? 'Groceries',
            packSize: row['pack_size'] ?? '',
            mrp: double.tryParse(row['mrp'] ?? '') ?? price,
            defaultPrice: double.tryParse(row['default_price'] ?? '') ?? price,
            barcode:
                (row['barcode_ean'] ?? '').isEmpty ? null : row['barcode_ean'],
            isLiveCatalogItem: row['is_live_catalog_item'] == 'true',
          );
      cachedProducts[productId] = product;
      shopInventories[shopId]!.add(
        ShopInventoryItem(
          shopId: shopId,
          product: product,
          price: price,
          isStocked: row['is_stocked'] == 'true',
          isLowStock: row['is_low_stock'] == 'true',
          isLooseWeight: row['is_loose_weight'] == 'true',
        ),
      );
    }

    final addresses = <SavedAddress>[];
    final seenAddressIds = <String>{};
    for (final row in addressRows) {
      final id = (row['id'] ?? '').trim();
      if (id.isEmpty) {
        errors.add('customer_addresses.csv: missing id');
        continue;
      }
      if (!seenAddressIds.add(id)) {
        errors.add('customer_addresses.csv: duplicate id $id');
        continue;
      }
      addresses.add(
        SavedAddress(
          id: id,
          label: row['label'] ?? 'Home',
          houseFlat: row['house_flat'] ?? '',
          landmark: row['landmark'] ?? '',
          areaColony: row['area_colony'] ?? '',
          latitude: double.tryParse(row['latitude'] ?? ''),
          longitude: double.tryParse(row['longitude'] ?? ''),
          isDefault: row['is_default'] == 'true',
        ),
      );
    }

    final cartsByShop = <String, Map<String, int>>{};
    final seenCartPairs = <String>{};
    for (final row in cartRows) {
      final shopId = (row['shop_id'] ?? '').trim();
      final productId = (row['product_id'] ?? '').trim();
      final qty = int.tryParse(row['quantity'] ?? '');
      if (!shopIds.contains(shopId) ||
          productId.isEmpty ||
          qty == null ||
          qty <= 0) {
        errors.add('cart_items.csv: invalid cart row $shopId/$productId');
        continue;
      }
      final pairKey = '$shopId::$productId';
      if (!seenCartPairs.add(pairKey)) {
        errors.add(
          'cart_items.csv: duplicate cart entry for $shopId/$productId',
        );
        continue;
      }
      final invHasProduct = (shopInventories[shopId] ?? const [])
          .any((i) => i.product.id == productId);
      if (!invHasProduct) {
        errors.add(
          'cart_items.csv: product $productId missing in shop $shopId inventory',
        );
        continue;
      }
      cartsByShop.putIfAbsent(shopId, () => {})[productId] = qty;
    }

    final orderIdsFromOrders = <String>{};
    final orderCodesFromOrders = <String>{};
    for (final row in orderRows) {
      final id = (row['id'] ?? '').trim();
      final code = (row['order_code'] ?? '').trim();
      if (id.isNotEmpty) {
        if (!orderIdsFromOrders.add(id)) {
          errors.add('orders.csv: duplicate order id $id');
        }
      }
      if (code.isNotEmpty) {
        if (!orderCodesFromOrders.add(code)) {
          errors.add('orders.csv: duplicate order_code $code');
        }
      }
    }

    final orderItemsByOrder = <String, List<OrderItem>>{};
    final seenOrderItemIds = <String>{};
    for (final row in orderItemRows) {
      final orderId = (row['order_id'] ?? '').trim();
      final id = (row['id'] ?? '').trim();
      final productId = (row['product_id'] ?? '').trim();
      if (id.isEmpty ||
          !orderIdsFromOrders.contains(orderId) ||
          productId.isEmpty) {
        errors.add(
            'order_items.csv: dangling order_id $orderId or missing id/product_id');
        continue;
      }
      if (!seenOrderItemIds.add(id)) {
        errors.add('order_items.csv: duplicate item id $id');
        continue;
      }
      final unitPrice = double.tryParse(row['unit_price'] ?? '');
      final qty = int.tryParse(row['quantity'] ?? '');
      if (unitPrice == null || !unitPrice.isFinite || unitPrice < 0) {
        errors.add('order_items.csv: invalid unit_price for item $id');
        continue;
      }
      if (qty == null || qty <= 0) {
        errors.add('order_items.csv: invalid quantity for item $id');
        continue;
      }
      final subPriceRaw = (row['substitute_price'] ?? '').trim();
      double? subPrice;
      if (subPriceRaw.isNotEmpty) {
        subPrice = double.tryParse(subPriceRaw);
        if (subPrice == null || !subPrice.isFinite || subPrice < 0) {
          errors.add('order_items.csv: invalid substitute_price for item $id');
          continue;
        }
      }
      orderItemsByOrder.putIfAbsent(orderId, () => []).add(
            OrderItem(
              id: id,
              productId: productId,
              productName: row['product_name'] ?? '',
              packSize: row['pack_size'] ?? '',
              unitPrice: unitPrice,
              quantity: qty,
              barcode: (row['barcode'] ?? '').isEmpty ? null : row['barcode'],
              isLooseWeight: row['is_loose_weight'] == 'true',
              finalWeightKg: double.tryParse(row['final_weight_kg'] ?? ''),
              availability: ItemAvailability.values.firstWhere(
                (e) => e.name == row['availability'],
                orElse: () => ItemAvailability.pending,
              ),
              missingStage: (row['missing_stage'] ?? '').isEmpty
                  ? null
                  : MissingStage.values.firstWhere(
                      (e) => e.name == row['missing_stage'],
                      orElse: () => MissingStage.review,
                    ),
              substituteName: (row['substitute_name'] ?? '').isEmpty
                  ? null
                  : row['substitute_name'],
              substitutePrice: subPrice,
              customerChoice: CustomerMissingChoice.values.firstWhere(
                (e) => e.name == row['customer_choice'],
                orElse: () => CustomerMissingChoice.pending,
              ),
            ),
          );
    }

    final logsByOrder = <String, List<OrderStatusLog>>{};
    for (final row in orderLogRows) {
      final orderId = (row['order_id'] ?? '').trim();
      if (!orderIdsFromOrders.contains(orderId)) {
        errors.add('order_status_logs.csv: dangling order_id $orderId');
        continue;
      }
      final statusRaw = (row['status'] ?? '').trim();
      if (!_validOrderStatuses.contains(statusRaw)) {
        errors.add(
            'order_status_logs.csv: invalid status "$statusRaw" for $orderId');
        continue;
      }
      logsByOrder.putIfAbsent(orderId, () => []).add(
            OrderStatusLog(
              status: OrderStatusLabel.fromDb(statusRaw),
              note: row['note'] ?? '',
              timestamp:
                  DateTime.tryParse(row['timestamp'] ?? '') ?? DateTime.now(),
            ),
          );
    }

    final orders = <PurchoonyOrder>[];
    for (final row in orderRows) {
      final id = (row['id'] ?? '').trim();
      final shopId = (row['shop_id'] ?? '').trim();
      if (id.isEmpty || !shopIds.contains(shopId)) {
        errors.add('orders.csv: invalid id ($id) or shop_id ($shopId)');
        continue;
      }
      final statusRaw = (row['status'] ?? '').trim();
      if (!_validOrderStatuses.contains(statusRaw)) {
        errors.add('orders.csv: invalid status "$statusRaw" for $id');
        continue;
      }
      final paymentRaw = (row['payment_method'] ?? 'cod').trim();
      if (!_validPaymentMethods.contains(paymentRaw)) {
        errors.add('orders.csv: invalid payment_method "$paymentRaw" for $id');
        continue;
      }
      final ratingRaw = (row['delivery_rating'] ?? '').trim();
      int? rating;
      if (ratingRaw.isNotEmpty) {
        rating = int.tryParse(ratingRaw);
        if (rating == null || rating < 1 || rating > 5) {
          errors
              .add('orders.csv: invalid delivery_rating "$ratingRaw" for $id');
          continue;
        }
      }
      orders.add(
        PurchoonyOrder(
          id: id,
          orderCode: row['order_code'] ?? '',
          shopId: shopId,
          shopName: row['shop_name'] ?? '',
          shopPhone: row['shop_phone'] ?? '',
          customerName: row['customer_name'] ?? '',
          customerPhone: row['customer_phone'] ?? '',
          deliveryAddress: row['delivery_address'] ?? '',
          deliveryNote: row['delivery_note'] ?? '',
          items: orderItemsByOrder[id] ?? <OrderItem>[],
          status: OrderStatusLabel.fromDb(statusRaw),
          placedAt: DateTime.tryParse(row['placed_at'] ?? '') ?? DateTime.now(),
          logs: logsByOrder[id] ?? <OrderStatusLog>[],
          deliveryRating: rating,
          deliveredAt: (row['delivered_at'] ?? '').isEmpty
              ? null
              : DateTime.tryParse(row['delivered_at']!),
          closedAt: (row['closed_at'] ?? '').isEmpty
              ? null
              : DateTime.tryParse(row['closed_at']!),
          deliverySlot: DeliverySlot.values.firstWhere(
            (e) => e.name == row['delivery_slot'],
            orElse: () => DeliverySlot.deliverNow,
          ),
          paymentMethod:
              paymentRaw == 'khata' ? PaymentMethod.khata : PaymentMethod.cod,
          voiceOrListNote: row['voice_or_list_note'] ?? '',
          slipPhotoPath: (row['slip_photo_path'] ?? '').isEmpty
              ? null
              : row['slip_photo_path'],
          assignedHelper: row['assigned_helper'] ?? 'Owner (Self)',
          cashCollected: row['cash_collected'] == 'true',
        ),
      );
    }

    final issues = <OrderIssue>[];
    final seenIssueIds = <String>{};
    for (final row in issueRows) {
      final id = (row['id'] ?? '').trim();
      final orderId = (row['order_id'] ?? '').trim();
      if (id.isEmpty || !orderIdsFromOrders.contains(orderId)) {
        errors.add('order_issues.csv: invalid issue id or order_id $orderId');
        continue;
      }
      if (!seenIssueIds.add(id)) {
        errors.add('order_issues.csv: duplicate issue id $id');
        continue;
      }
      issues.add(
        OrderIssue(
          id: id,
          orderId: orderId,
          itemName: row['item_name'] ?? '',
          reason: IssueReason.values.firstWhere(
            (e) => e.name == row['reason'],
            orElse: () => IssueReason.other,
          ),
          note: row['note'] ?? '',
          createdAt:
              DateTime.tryParse(row['created_at'] ?? '') ?? DateTime.now(),
        ),
      );
    }

    final notifications = <AppNotification>[];
    final seenNotificationIds = <String>{};
    for (final r in notificationRows) {
      final id = (r['id'] ?? '').trim();
      if (id.isEmpty) {
        errors.add('notifications.csv: row missing id');
        continue;
      }
      if (!seenNotificationIds.add(id)) {
        errors.add('notifications.csv: duplicate id $id');
        continue;
      }
      notifications.add(
        AppNotification(
          id: id,
          title: r['title'] ?? '',
          body: r['body'] ?? '',
          createdAt: DateTime.tryParse(r['created_at'] ?? '') ?? DateTime.now(),
          read: r['read'] == 'true',
        ),
      );
    }

    final basketIds = <String>{};
    final savedBaskets = <SavedBasket>[];
    final basketItemsById = <String, List<SavedBasketItem>>{};
    for (final r in basketRows) {
      final id = (r['id'] ?? '').trim();
      if (id.isEmpty) {
        errors.add('saved_baskets.csv: row missing id');
        continue;
      }
      if (!basketIds.add(id)) {
        errors.add('saved_baskets.csv: duplicate id $id');
        continue;
      }
    }
    for (final row in basketItemRows) {
      final basketId = (row['basket_id'] ?? '').trim();
      final productId = (row['product_id'] ?? '').trim();
      if (!basketIds.contains(basketId) || productId.isEmpty) {
        errors.add('saved_basket_items.csv: dangling basket_id $basketId');
        continue;
      }
      final qty = int.tryParse(row['quantity'] ?? '');
      final price = double.tryParse(row['price'] ?? '') ?? 0;
      if (qty == null || qty <= 0) {
        errors.add(
            'saved_basket_items.csv: invalid quantity for $basketId/$productId');
        continue;
      }
      if (!price.isFinite || price < 0) {
        errors.add(
            'saved_basket_items.csv: invalid price for $basketId/$productId');
        continue;
      }
      basketItemsById.putIfAbsent(basketId, () => []).add(
            SavedBasketItem(
              productId: productId,
              productName: row['product_name'] ?? '',
              packSize: row['pack_size'] ?? '',
              quantity: qty,
              price: price,
            ),
          );
    }
    for (final r in basketRows) {
      final id = (r['id'] ?? '').trim();
      if (id.isEmpty || !basketIds.contains(id)) continue;
      savedBaskets.add(
        SavedBasket(
          id: id,
          name: r['name'] ?? '',
          items: basketItemsById[id] ?? const [],
        ),
      );
    }

    final khataEntries = <KhataEntry>[];
    if (csvTables.containsKey('khata_entries.csv')) {
      final seenKhataIds = <String>{};
      for (final row in khataRows) {
        final id = (row['id'] ?? '').trim();
        if (id.isEmpty) {
          errors.add('khata_entries.csv: row missing id');
          continue;
        }
        if (!seenKhataIds.add(id)) {
          errors.add('khata_entries.csv: duplicate id $id');
          continue;
        }
        final amount = double.tryParse(row['amount'] ?? '');
        if (amount == null || !amount.isFinite) {
          errors.add('khata_entries.csv: invalid amount for $id');
          continue;
        }
        khataEntries.add(
          KhataEntry(
            id: id,
            dateLabel: row['date_label'] ?? '',
            description: row['description'] ?? '',
            amount: amount,
          ),
        );
      }
    } else if (baseDefaults != null) {
      khataEntries.addAll(baseDefaults.khataEntries);
    }

    if (errors.isNotEmpty) {
      return CsvImportResult(success: false, errors: errors);
    }

    final meta =
        metadataRows.isNotEmpty ? metadataRows.first : const <String, String>{};
    UserLocation parsedLocation = baseDefaults?.userLocation ??
        const UserLocation(
          areaColony: 'Indiranagar, 4th Block',
          latitude: 12.9719,
          longitude: 77.6412,
          source: LocationSource.manual,
        );
    final rawLocJson = meta['user_location_json'] ?? '';
    if (rawLocJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLocJson);
        if (decoded is Map<String, dynamic>) {
          parsedLocation = UserLocation.fromJson(decoded);
        }
      } catch (_) {
        // Keep fallback location if optional metadata JSON is malformed.
      }
    }

    final parsedAckIds =
        (meta['acknowledged_shop_order_ids_json'] ?? '').isNotEmpty
            ? _parseStringListJson(meta['acknowledged_shop_order_ids_json'])
            : orders.map((o) => o.id).toList();

    final metaNextSeq = int.tryParse(meta['next_order_seq'] ?? '');
    final metaActiveShopId = (meta['active_shop_id'] ?? '').trim();
    final metaRadius = double.tryParse(meta['max_radius_km'] ?? '');
    final metaAccountEmail = (meta['current_account_email'] ?? '').trim();
    final metaOwnedShopId = (meta['owned_shop_id'] ?? '').trim();

    return CsvImportResult(
      success: true,
      snapshot: OperationalSnapshot(
        schemaVersion: int.tryParse(meta['schema_version'] ?? '') ??
            OperationalSnapshot.currentSchemaVersion,
        seededDemoInitialized: meta.containsKey('seeded_demo_initialized')
            ? meta['seeded_demo_initialized'] == 'true'
            : true,
        nextOrderSeq: (metaNextSeq != null && metaNextSeq >= 1)
            ? metaNextSeq
            : (baseDefaults?.nextOrderSeq ?? (1043 + orders.length)),
        activeShopId: shopIds.contains(metaActiveShopId)
            ? metaActiveShopId
            : (baseDefaults?.activeShopId ??
                (shops.isNotEmpty ? shops.first.id : 'shop-1')),
        customerName: (meta['customer_name'] ?? '').isNotEmpty
            ? meta['customer_name']!
            : (baseDefaults?.customerName ?? 'Ramesh Kumar'),
        customerPhone: (meta['customer_phone'] ?? '').isNotEmpty
            ? meta['customer_phone']!
            : (baseDefaults?.customerPhone ?? '+919845012345'),
        areaColony: (meta['area_colony'] ?? '').isNotEmpty
            ? meta['area_colony']!
            : (baseDefaults?.areaColony ?? 'Indiranagar, 4th Block'),
        userLocation: parsedLocation,
        maxRadiusKm:
            (metaRadius != null && metaRadius.isFinite && metaRadius > 0)
                ? metaRadius
                : (baseDefaults?.maxRadiusKm ?? 3.0),
        currentAccountEmail: meta.containsKey('current_account_email')
            ? (metaAccountEmail.isEmpty ? null : metaAccountEmail)
            : baseDefaults?.currentAccountEmail,
        ownedShopId: meta.containsKey('owned_shop_id')
            ? (metaOwnedShopId.isEmpty ? null : metaOwnedShopId)
            : baseDefaults?.ownedShopId,
        users: users,
        onboardingRequests: onboarding,
        shops: shops,
        cachedProducts: cachedProducts,
        shopInventories: shopInventories,
        addresses: addresses,
        cartsByShop: cartsByShop,
        orders: orders,
        issues: issues,
        savedBaskets: savedBaskets,
        khataEntries: khataEntries,
        notifications: notifications,
        acknowledgedShopOrderIds: parsedAckIds,
        incomingAlertSoundEnabled:
            meta.containsKey('incoming_alert_sound_enabled')
                ? meta['incoming_alert_sound_enabled'] == 'true'
                : (baseDefaults?.incomingAlertSoundEnabled ?? true),
        orderMelodyEnabled: meta.containsKey('order_melody_enabled')
            ? meta['order_melody_enabled'] == 'true'
            : (baseDefaults?.orderMelodyEnabled ?? true),
        pushNotificationsEnabled: meta.containsKey('push_notifications_enabled')
            ? meta['push_notifications_enabled'] == 'true'
            : (baseDefaults?.pushNotificationsEnabled ?? true),
      ),
    );
  }

  static List<String> _parseStringListJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.whereType<String>().toList();
    } catch (_) {
      // Fallback for plain comma-separated categories.
    }
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static List<MasterProductImage> _parseProductImagesJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return MasterProductImage.normalizeList(
          decoded
              .whereType<Map<String, dynamic>>()
              .map(MasterProductImage.fromJson),
        );
      }
    } catch (_) {
      // Ignore malformed optional gallery column to preserve backward compatibility.
    }
    return const [];
  }

  static String _encodeTable(
    List<String> headers,
    Iterable<List<String>> rows,
  ) {
    final buf = StringBuffer()..writeln(headers.map(_escapeCsv).join(','));
    for (final row in rows) {
      buf.writeln(row.map(_escapeCsv).join(','));
    }
    return buf.toString();
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  static List<Map<String, String>> _decodeTable(String raw) {
    final records = <List<String>>[];
    final currentRow = <String>[];
    final currentField = StringBuffer();
    bool inQuotes = false;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < raw.length && raw[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(currentField.toString());
          currentField.clear();
        } else if (ch == '\r') {
          if (i + 1 < raw.length && raw[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          records.add(List<String>.from(currentRow));
          currentRow.clear();
        } else if (ch == '\n') {
          currentRow.add(currentField.toString());
          currentField.clear();
          records.add(List<String>.from(currentRow));
          currentRow.clear();
        } else {
          currentField.write(ch);
        }
      }
    }

    if (inQuotes) {
      throw const FormatException('Unterminated quoted CSV field');
    }

    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      records.add(List<String>.from(currentRow));
    }

    final nonEmpty = records
        .where((r) => !(r.length == 1 && r.first.trim().isEmpty))
        .toList();
    if (nonEmpty.isEmpty) return const [];

    final headers = nonEmpty.first;
    final result = <Map<String, String>>[];
    for (var r = 1; r < nonEmpty.length; r++) {
      final row = nonEmpty[r];
      if (row.length != headers.length) {
        throw FormatException(
          'Row ${r + 1} column count ${row.length} != header count ${headers.length}',
        );
      }
      final map = <String, String>{};
      for (var c = 0; c < headers.length; c++) {
        map[headers[c]] = row[c];
      }
      result.add(map);
    }
    return result;
  }
}
