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

    final users = rawUsers
        .whereType<Map<String, dynamic>>()
        .map(LocalUserRecord.fromJson)
        .toList();

    final onboarding = (json['onboarding_requests'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ShopOnboardingRequest.fromJson)
        .toList();

    final shops = rawShops
        .whereType<Map<String, dynamic>>()
        .map(KiranaShop.fromJson)
        .toList();

    final cachedProducts = <String, MasterProduct>{};
    final rawProducts = json['cached_products'];
    if (rawProducts is Map) {
      rawProducts.forEach((key, value) {
        if (key is String && value is Map<String, dynamic>) {
          cachedProducts[key] = MasterProduct.fromJson(value);
        }
      });
    }

    final shopIds = shops.map((s) => s.id).toSet();
    final inventories = <String, List<ShopInventoryItem>>{};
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
        inventories.putIfAbsent(shopId, () => []).add(
              ShopInventoryItem(
                shopId: shopId,
                product: product,
                price: (entry['price'] as num?)?.toDouble() ??
                    product.referencePrice,
                isStocked: entry['is_stocked'] as bool? ?? false,
                isLowStock: entry['is_low_stock'] as bool? ?? false,
                isLooseWeight: entry['is_loose_weight'] as bool? ?? false,
              ),
            );
      }
    }

    final addresses = (json['addresses'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SavedAddress.fromJson)
        .toList();

    final cartsByShop = <String, Map<String, int>>{};
    final rawCarts = json['carts_by_shop'];
    if (rawCarts is Map) {
      rawCarts.forEach((shopId, itemsMap) {
        if (shopId is String && shopIds.contains(shopId) && itemsMap is Map) {
          final parsedItems = <String, int>{};
          itemsMap.forEach((productId, qty) {
            if (productId is String && qty is num && qty.toInt() > 0) {
              parsedItems[productId] = qty.toInt();
            }
          });
          if (parsedItems.isNotEmpty) {
            cartsByShop[shopId] = parsedItems;
          }
        }
      });
    }

    final orders = (json['orders'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PurchoonyOrder.fromJson)
        .toList();

    final issues = (json['issues'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(OrderIssue.fromJson)
        .toList();

    final savedBaskets = (json['saved_baskets'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SavedBasket.fromJson)
        .toList();

    final khataEntries = (json['khata_entries'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(KhataEntry.fromJson)
        .toList();

    final notifications = (json['notifications'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList();

    final ackIds = (json['acknowledged_shop_order_ids'] as List? ?? const [])
        .whereType<String>()
        .toList();

    final rawLoc = json['user_location'];
    final location = rawLoc is Map<String, dynamic>
        ? UserLocation.fromJson(rawLoc)
        : const UserLocation(
            areaColony: 'Indiranagar, 4th Block',
            latitude: 12.9719,
            longitude: 77.6412,
            source: LocationSource.manual,
          );

    return OperationalSnapshot(
      schemaVersion: version,
      seededDemoInitialized:
          json['seeded_demo_initialized'] as bool? ?? true,
      nextOrderSeq: (json['next_order_seq'] as num?)?.toInt() ?? 1043,
      activeShopId: json['active_shop_id'] as String? ??
          (shops.isNotEmpty ? shops.first.id : 'shop-1'),
      customerName: json['customer_name'] as String? ?? 'Ramesh Kumar',
      customerPhone: json['customer_phone'] as String? ?? '+919845012345',
      areaColony: json['area_colony'] as String? ?? 'Indiranagar, 4th Block',
      userLocation: location,
      maxRadiusKm: (json['max_radius_km'] as num?)?.toDouble() ?? 3.0,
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
  Map<String, String> exportCsvBundle(OperationalSnapshot snapshot);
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
    await _store.writeString(corruptedKey, primaryRaw);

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
  Map<String, String> exportCsvBundle(OperationalSnapshot snapshot) {
    return OperationalCsvCodec.exportBundle(snapshot);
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
  static Map<String, String> exportBundle(OperationalSnapshot snapshot) {
    final out = <String, String>{};

    out['profiles.csv'] = _encodeTable(
      [
        'id',
        'email',
        'full_name',
        'phone',
        'area_colony',
        'role',
        'email_verified',
        'owned_shop_id',
        'local_password',
      ],
      snapshot.users.map((u) => [
            u.account.id,
            u.account.email,
            u.account.fullName,
            u.account.phone,
            u.account.areaColony,
            u.account.role.name,
            '${u.account.emailVerified}',
            u.ownedShopId ?? '',
            u.password,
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
      ['basket_id', 'product_id', 'product_name', 'pack_size', 'quantity', 'price'],
      basketItemRows,
    );

    return out;
  }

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

    if (errors.isNotEmpty) {
      return CsvImportResult(success: false, errors: errors);
    }

    final shops = <KiranaShop>[];
    final shopIds = <String>{};
    for (final row in shopRows) {
      final id = row['id'] ?? '';
      if (id.isEmpty) {
        errors.add('shops.csv: row missing id');
        continue;
      }
      if (!shopIds.add(id)) {
        errors.add('shops.csv: duplicate shop id $id');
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
          minOrderAmount: double.tryParse(row['min_order_amount'] ?? '') ?? 0,
          categories: _parseStringListJson(row['categories_json']),
          latitude: double.tryParse(row['latitude'] ?? ''),
          longitude: double.tryParse(row['longitude'] ?? ''),
          isOpen: (row['is_open'] ?? 'true') == 'true',
          deliveryRadiusKm:
              double.tryParse(row['delivery_radius_km'] ?? '') ?? 2.0,
          etaMinutes: int.tryParse(row['eta_minutes'] ?? '') ?? 15,
          storefrontPhoto:
              row['storefront_photo'] ?? 'assets/products/oil.jpg',
        ),
      );
    }

    final users = <LocalUserRecord>[];
    for (final row in profileRows) {
      final id = row['id'] ?? '';
      final email = row['email'] ?? '';
      if (id.isEmpty || email.isEmpty) {
        errors.add('profiles.csv: missing id or email');
        continue;
      }
      final owned = (row['owned_shop_id'] ?? '').trim();
      if (owned.isNotEmpty && !shopIds.contains(owned)) {
        errors.add('profiles.csv: unknown owned_shop_id $owned');
        continue;
      }
      users.add(
        LocalUserRecord(
          account: AuthAccount(
            id: id,
            email: email,
            fullName: row['full_name'] ?? '',
            phone: row['phone'] ?? '',
            areaColony: row['area_colony'] ?? '',
            role: row['role'] == 'shopkeeper'
                ? UserRole.shopkeeper
                : UserRole.customer,
            emailVerified: row['email_verified'] == 'true',
          ),
          password: row['local_password'] ?? '',
          ownedShopId: owned.isEmpty ? null : owned,
        ),
      );
    }

    final onboarding = <ShopOnboardingRequest>[];
    for (final row in onboardingRows) {
      final id = row['id'] ?? '';
      final ownerId = row['owner_id'] ?? '';
      if (id.isEmpty || ownerId.isEmpty) {
        errors.add('shop_onboarding_requests.csv: missing id or owner_id');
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
          minOrderAmount: double.tryParse(row['min_order_amount'] ?? '') ?? 0,
          categories: _parseStringListJson(row['categories_json']),
          latitude: double.tryParse(row['latitude'] ?? ''),
          longitude: double.tryParse(row['longitude'] ?? ''),
          businessNotes: row['business_notes'] ?? '',
          status: ShopOnboardingStatusLabel.fromDb(row['status']),
          adminNotes: (row['admin_notes'] ?? '').isEmpty
              ? null
              : row['admin_notes'],
          submittedAt: DateTime.tryParse(row['submitted_at'] ?? '') ??
              DateTime.now(),
          reviewedAt: (row['reviewed_at'] ?? '').isEmpty
              ? null
              : DateTime.tryParse(row['reviewed_at']!),
        ),
      );
    }

    final cachedProducts = <String, MasterProduct>{
      ...?baseDefaults?.cachedProducts,
    };
    final shopInventories = <String, List<ShopInventoryItem>>{};
    for (final s in shops) {
      shopInventories[s.id] = [];
    }
    for (final row in invRows) {
      final shopId = row['shop_id'] ?? '';
      final productId = row['product_id'] ?? '';
      if (!shopIds.contains(shopId) || productId.isEmpty) {
        errors.add(
          'shop_inventory.csv: invalid shop_id ($shopId) or product_id ($productId)',
        );
        continue;
      }
      final price = double.tryParse(row['price'] ?? '');
      if (price == null || price <= 0) {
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
            barcode: (row['barcode_ean'] ?? '').isEmpty
                ? null
                : row['barcode_ean'],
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
    for (final row in addressRows) {
      final id = row['id'] ?? '';
      if (id.isEmpty) {
        errors.add('customer_addresses.csv: missing id');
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
    for (final row in cartRows) {
      final shopId = row['shop_id'] ?? '';
      final productId = row['product_id'] ?? '';
      final qty = int.tryParse(row['quantity'] ?? '');
      if (!shopIds.contains(shopId) ||
          productId.isEmpty ||
          qty == null ||
          qty <= 0) {
        errors.add('cart_items.csv: invalid cart row $shopId/$productId');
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

    final orderItemsByOrder = <String, List<OrderItem>>{};
    final orderIdsFromOrders = orderRows.map((r) => r['id'] ?? '').toSet();
    for (final row in orderItemRows) {
      final orderId = row['order_id'] ?? '';
      final id = row['id'] ?? '';
      final productId = row['product_id'] ?? '';
      if (id.isEmpty || !orderIdsFromOrders.contains(orderId) || productId.isEmpty) {
        errors.add('order_items.csv: dangling order_id $orderId');
        continue;
      }
      orderItemsByOrder.putIfAbsent(orderId, () => []).add(
            OrderItem(
              id: id,
              productId: productId,
              productName: row['product_name'] ?? '',
              packSize: row['pack_size'] ?? '',
              unitPrice: double.tryParse(row['unit_price'] ?? '') ?? 0,
              quantity: int.tryParse(row['quantity'] ?? '') ?? 1,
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
              substitutePrice: double.tryParse(row['substitute_price'] ?? ''),
              customerChoice: CustomerMissingChoice.values.firstWhere(
                (e) => e.name == row['customer_choice'],
                orElse: () => CustomerMissingChoice.pending,
              ),
            ),
          );
    }

    final logsByOrder = <String, List<OrderStatusLog>>{};
    for (final row in orderLogRows) {
      final orderId = row['order_id'] ?? '';
      if (!orderIdsFromOrders.contains(orderId)) {
        errors.add('order_status_logs.csv: dangling order_id $orderId');
        continue;
      }
      logsByOrder.putIfAbsent(orderId, () => []).add(
            OrderStatusLog(
              status: OrderStatusLabel.fromDb(row['status']),
              note: row['note'] ?? '',
              timestamp: DateTime.tryParse(row['timestamp'] ?? '') ??
                  DateTime.now(),
            ),
          );
    }

    final orders = <PurchoonyOrder>[];
    for (final row in orderRows) {
      final id = row['id'] ?? '';
      final shopId = row['shop_id'] ?? '';
      if (id.isEmpty || !shopIds.contains(shopId)) {
        errors.add('orders.csv: invalid id ($id) or shop_id ($shopId)');
        continue;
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
          status: OrderStatusLabel.fromDb(row['status']),
          placedAt:
              DateTime.tryParse(row['placed_at'] ?? '') ?? DateTime.now(),
          logs: logsByOrder[id] ?? <OrderStatusLog>[],
          deliveryRating: int.tryParse(row['delivery_rating'] ?? ''),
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
          paymentMethod: PaymentMethod.values.firstWhere(
            (e) => e.name == row['payment_method'],
            orElse: () => PaymentMethod.cod,
          ),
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
    for (final row in issueRows) {
      final id = row['id'] ?? '';
      final orderId = row['order_id'] ?? '';
      if (id.isEmpty || !orderIdsFromOrders.contains(orderId)) {
        errors.add('order_issues.csv: invalid issue id or order_id $orderId');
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

    final notifications = notificationRows
        .where((r) => (r['id'] ?? '').isNotEmpty)
        .map(
          (r) => AppNotification(
            id: r['id']!,
            title: r['title'] ?? '',
            body: r['body'] ?? '',
            createdAt: DateTime.tryParse(r['created_at'] ?? '') ??
                DateTime.now(),
            read: r['read'] == 'true',
          ),
        )
        .toList();

    final basketIds = basketRows.map((r) => r['id'] ?? '').toSet();
    final basketItemsById = <String, List<SavedBasketItem>>{};
    for (final row in basketItemRows) {
      final basketId = row['basket_id'] ?? '';
      final productId = row['product_id'] ?? '';
      if (!basketIds.contains(basketId) || productId.isEmpty) {
        errors.add('saved_basket_items.csv: dangling basket_id $basketId');
        continue;
      }
      basketItemsById.putIfAbsent(basketId, () => []).add(
            SavedBasketItem(
              productId: productId,
              productName: row['product_name'] ?? '',
              packSize: row['pack_size'] ?? '',
              quantity: int.tryParse(row['quantity'] ?? '') ?? 1,
              price: double.tryParse(row['price'] ?? '') ?? 0,
            ),
          );
    }

    final savedBaskets = basketRows
        .where((r) => (r['id'] ?? '').isNotEmpty)
        .map(
          (r) => SavedBasket(
            id: r['id']!,
            name: r['name'] ?? '',
            items: basketItemsById[r['id']!] ?? const [],
          ),
        )
        .toList();

    if (errors.isNotEmpty) {
      return CsvImportResult(success: false, errors: errors);
    }

    return CsvImportResult(
      success: true,
      snapshot: OperationalSnapshot(
        seededDemoInitialized: true,
        nextOrderSeq: baseDefaults?.nextOrderSeq ?? (1043 + orders.length),
        activeShopId: baseDefaults?.activeShopId ??
            (shops.isNotEmpty ? shops.first.id : 'shop-1'),
        customerName: baseDefaults?.customerName ?? 'Ramesh Kumar',
        customerPhone: baseDefaults?.customerPhone ?? '+919845012345',
        areaColony: baseDefaults?.areaColony ?? 'Indiranagar, 4th Block',
        userLocation: baseDefaults?.userLocation ??
            const UserLocation(
              areaColony: 'Indiranagar, 4th Block',
              latitude: 12.9719,
              longitude: 77.6412,
              source: LocationSource.manual,
            ),
        maxRadiusKm: baseDefaults?.maxRadiusKm ?? 3.0,
        currentAccountEmail: baseDefaults?.currentAccountEmail,
        ownedShopId: baseDefaults?.ownedShopId,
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
        khataEntries: baseDefaults?.khataEntries ?? const [],
        notifications: notifications,
        acknowledgedShopOrderIds: orders.map((o) => o.id).toList(),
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
