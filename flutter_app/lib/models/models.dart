import 'dart:math' as math;

enum UserRole { customer, shopkeeper }

/// Canonical authorization role including `admin`.
/// `UserRole` is preserved for existing Customer/Shopkeeper UI compatibility.
enum AppUserRole { customer, shopkeeper, admin }

extension AppUserRoleCodec on AppUserRole {
  String get dbValue => name;

  UserRole toUserRole() {
    switch (this) {
      case AppUserRole.shopkeeper:
        return UserRole.shopkeeper;
      case AppUserRole.admin:
        return UserRole.shopkeeper;
      case AppUserRole.customer:
        return UserRole.customer;
    }
  }

  static AppUserRole fromDb(String? raw,
      {UserRole fallback = UserRole.customer}) {
    switch (raw?.trim().toLowerCase()) {
      case 'admin':
        return AppUserRole.admin;
      case 'shopkeeper':
        return AppUserRole.shopkeeper;
      case 'customer':
        return AppUserRole.customer;
      default:
        return fallback == UserRole.shopkeeper
            ? AppUserRole.shopkeeper
            : AppUserRole.customer;
    }
  }
}

/// Identifies where an authenticated identity originated so local demo accounts
/// are never confused with or auto-linked to real Supabase Auth users.
enum AccountAuthSource { localDemo, supabaseAuth }

extension AccountAuthSourceCodec on AccountAuthSource {
  String get dbValue {
    switch (this) {
      case AccountAuthSource.supabaseAuth:
        return 'supabase_auth';
      case AccountAuthSource.localDemo:
        return 'local_demo';
    }
  }

  static AccountAuthSource fromDb(String? raw) {
    if (raw == 'supabase_auth') return AccountAuthSource.supabaseAuth;
    return AccountAuthSource.localDemo;
  }
}

enum ShopOnboardingStatus { none, pendingApproval, approved, rejected }

extension ShopOnboardingStatusLabel on ShopOnboardingStatus {
  String get label {
    switch (this) {
      case ShopOnboardingStatus.none:
        return 'Not Submitted';
      case ShopOnboardingStatus.pendingApproval:
        return 'Pending Admin Approval';
      case ShopOnboardingStatus.approved:
        return 'Approved & Live';
      case ShopOnboardingStatus.rejected:
        return 'Changes Requested';
    }
  }

  String get dbValue {
    switch (this) {
      case ShopOnboardingStatus.none:
        return 'none';
      case ShopOnboardingStatus.pendingApproval:
        return 'pending_approval';
      case ShopOnboardingStatus.approved:
        return 'approved';
      case ShopOnboardingStatus.rejected:
        return 'rejected';
    }
  }

  static ShopOnboardingStatus fromDb(String? raw) {
    switch (raw) {
      case 'pending_approval':
        return ShopOnboardingStatus.pendingApproval;
      case 'approved':
        return ShopOnboardingStatus.approved;
      case 'rejected':
        return ShopOnboardingStatus.rejected;
      default:
        return ShopOnboardingStatus.none;
    }
  }
}

class AuthAccount {
  AuthAccount({
    required this.id,
    required this.email,
    required this.fullName,
    required this.phone,
    required this.areaColony,
    required this.role,
    this.emailVerified = false,
    AppUserRole? appRole,
    this.authSource = AccountAuthSource.localDemo,
    this.isBackendVerifiedAdmin = false,
  }) : appRole = appRole ??
            (role == UserRole.shopkeeper
                ? AppUserRole.shopkeeper
                : AppUserRole.customer);

  final String id;
  final String email;
  String fullName;
  String phone;
  String areaColony;
  UserRole role;
  bool emailVerified;
  AppUserRole appRole;
  final AccountAuthSource authSource;

  /// True ONLY when confirmed from the server-side `profiles` / `user_roles`
  /// record in Supabase Auth mode. Never trusted from local storage alone.
  final bool isBackendVerifiedAdmin;

  bool get isAdmin => appRole == AppUserRole.admin;

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'full_name': fullName,
        'phone': phone,
        'area_colony': areaColony,
        'role': role.name,
        'app_role': appRole.dbValue,
        'auth_source': authSource.dbValue,
        'email_verified': emailVerified,
      };

  factory AuthAccount.fromJson(Map<String, dynamic> json) {
    final baseRole = (json['role'] as String?) == 'shopkeeper'
        ? UserRole.shopkeeper
        : UserRole.customer;
    final authSource =
        AccountAuthSourceCodec.fromDb(json['auth_source'] as String?);
    final parsedAppRole = AppUserRoleCodec.fromDb(
      json['app_role'] as String?,
      fallback: baseRole,
    );
    // Never trust a cached admin flag from local storage for Supabase accounts;
    // backend verification must re-confirm admin authority on every session load.
    final safeAppRole = (authSource == AccountAuthSource.supabaseAuth &&
            parsedAppRole == AppUserRole.admin)
        ? AppUserRole.customer
        : parsedAppRole;
    return AuthAccount(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      areaColony: json['area_colony'] as String? ?? '',
      role: baseRole,
      emailVerified: json['email_verified'] as bool? ?? false,
      appRole: safeAppRole,
      authSource: authSource,
      isBackendVerifiedAdmin: false,
    );
  }
}

class ShopOnboardingRequest {
  ShopOnboardingRequest({
    required this.id,
    required this.ownerId,
    required this.ownerEmail,
    required this.shopName,
    required this.ownerName,
    required this.phone,
    required this.streetLandmark,
    required this.areaColony,
    required this.openTime,
    required this.closeTime,
    required this.minOrderAmount,
    required this.categories,
    this.latitude,
    this.longitude,
    this.businessNotes = '',
    this.status = ShopOnboardingStatus.pendingApproval,
    this.adminNotes,
    this.approvedShopId,
    required this.submittedAt,
    this.reviewedAt,
  });

  final String id;
  final String ownerId;
  final String ownerEmail;
  String shopName;
  String ownerName;
  String phone;
  String streetLandmark;
  String areaColony;
  String openTime;
  String closeTime;
  double minOrderAmount;
  List<String> categories;
  double? latitude;
  double? longitude;
  String businessNotes;
  ShopOnboardingStatus status;
  String? adminNotes;
  String? approvedShopId;
  DateTime submittedAt;
  DateTime? reviewedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner_id': ownerId,
        'owner_email': ownerEmail,
        'shop_name': shopName,
        'owner_name': ownerName,
        'phone': phone,
        'street_landmark': streetLandmark,
        'area_colony': areaColony,
        'open_time': openTime,
        'close_time': closeTime,
        'min_order_amount': minOrderAmount,
        'categories': categories,
        'latitude': latitude,
        'longitude': longitude,
        'business_notes': businessNotes,
        'status': status.dbValue,
        'admin_notes': adminNotes,
        'approved_shop_id': approvedShopId,
        'submitted_at': submittedAt.toIso8601String(),
        'reviewed_at': reviewedAt?.toIso8601String(),
      };

  factory ShopOnboardingRequest.fromJson(Map<String, dynamic> json) =>
      ShopOnboardingRequest(
        id: json['id'] as String,
        ownerId: json['owner_id'] as String,
        ownerEmail: json['owner_email'] as String? ?? '',
        shopName: json['shop_name'] as String? ?? '',
        ownerName: json['owner_name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        streetLandmark: json['street_landmark'] as String? ?? '',
        areaColony: json['area_colony'] as String? ?? '',
        openTime: json['open_time'] as String? ?? '7:00 AM',
        closeTime: json['close_time'] as String? ?? '10:00 PM',
        minOrderAmount: (json['min_order_amount'] as num?)?.toDouble() ?? 0,
        categories:
            (json['categories'] as List?)?.whereType<String>().toList() ??
                const [],
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        businessNotes: json['business_notes'] as String? ?? '',
        status: ShopOnboardingStatusLabel.fromDb(json['status'] as String?),
        adminNotes: json['admin_notes'] as String?,
        approvedShopId: json['approved_shop_id'] as String?,
        submittedAt:
            DateTime.tryParse('${json['submitted_at']}') ?? DateTime.now(),
        reviewedAt: json['reviewed_at'] != null
            ? DateTime.tryParse('${json['reviewed_at']}')
            : null,
      );
}

enum OrderStatus {
  placed,
  reviewing,
  missingItemAlert,
  packing,
  outForDelivery,
  delivered,
  closed,
  cancelled,
}

extension OrderStatusLabel on OrderStatus {
  String get label {
    switch (this) {
      case OrderStatus.placed:
        return 'Order Placed';
      case OrderStatus.reviewing:
        return 'Shop Reviewing';
      case OrderStatus.missingItemAlert:
        return 'Action Needed · Item Missing';
      case OrderStatus.packing:
        return 'Packing';
      case OrderStatus.outForDelivery:
        return 'Out for Delivery';
      case OrderStatus.delivered:
        return 'Delivered';
      case OrderStatus.closed:
        return 'Closed';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  bool get isActive =>
      this != OrderStatus.closed && this != OrderStatus.cancelled;

  String get dbValue {
    switch (this) {
      case OrderStatus.placed:
        return 'placed';
      case OrderStatus.reviewing:
        return 'reviewing';
      case OrderStatus.missingItemAlert:
        return 'missing_item_alert';
      case OrderStatus.packing:
        return 'packing';
      case OrderStatus.outForDelivery:
        return 'out_for_delivery';
      case OrderStatus.delivered:
        return 'delivered';
      case OrderStatus.closed:
        return 'closed';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }

  static OrderStatus fromDb(String? raw) {
    for (final value in OrderStatus.values) {
      if (value.dbValue == raw || value.name == raw) return value;
    }
    return OrderStatus.placed;
  }
}

enum ItemAvailability { pending, available, missing }

enum CustomerMissingChoice { pending, removed, acceptedSubstitute }

enum MissingStage { review, packing }

enum IssueReason { missing, damaged, wrongPack, other }

extension IssueReasonLabel on IssueReason {
  String get label {
    switch (this) {
      case IssueReason.missing:
        return 'Item missing';
      case IssueReason.damaged:
        return 'Damaged / leaked';
      case IssueReason.wrongPack:
        return 'Wrong pack size';
      case IssueReason.other:
        return 'Other issue';
    }
  }
}

enum LocationSource { gps, manual }

enum DeliverySlot { deliverNow, eveningSlot, pickupAtShop }

extension DeliverySlotLabel on DeliverySlot {
  String get label {
    switch (this) {
      case DeliverySlot.deliverNow:
        return 'Deliver now (20–30 min)';
      case DeliverySlot.eveningSlot:
        return 'Evening slot (6–8 PM)';
      case DeliverySlot.pickupAtShop:
        return 'Pick up at shop';
    }
  }
}

enum PaymentMethod { cod, khata }

extension PaymentMethodLabel on PaymentMethod {
  String get label {
    switch (this) {
      case PaymentMethod.cod:
        return 'Cash on Delivery';
      case PaymentMethod.khata:
        return 'Monthly Khata (Credit)';
    }
  }
}

class SavedBasketItem {
  const SavedBasketItem({
    required this.productId,
    required this.productName,
    required this.packSize,
    required this.quantity,
    required this.price,
  });

  final String productId;
  final String productName;
  final String packSize;
  final int quantity;
  final double price;

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'product_name': productName,
        'pack_size': packSize,
        'quantity': quantity,
        'price': price,
      };

  factory SavedBasketItem.fromJson(Map<String, dynamic> json) =>
      SavedBasketItem(
        productId: json['product_id'] as String,
        productName: json['product_name'] as String? ?? '',
        packSize: json['pack_size'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        price: (json['price'] as num?)?.toDouble() ?? 0,
      );
}

class SavedBasket {
  const SavedBasket({
    required this.id,
    required this.name,
    required this.items,
  });

  final String id;
  final String name;
  final List<SavedBasketItem> items;

  double get total =>
      items.fold<double>(0, (sum, i) => sum + i.price * i.quantity);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((i) => i.toJson()).toList(),
      };

  factory SavedBasket.fromJson(Map<String, dynamic> json) => SavedBasket(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        items: (json['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(SavedBasketItem.fromJson)
            .toList(),
      );
}

class KhataEntry {
  const KhataEntry({
    required this.id,
    required this.dateLabel,
    required this.description,
    required this.amount,
  });

  final String id;
  final String dateLabel;
  final String description;
  final double amount; // positive = credit charge, negative = payment received

  Map<String, dynamic> toJson() => {
        'id': id,
        'date_label': dateLabel,
        'description': description,
        'amount': amount,
      };

  factory KhataEntry.fromJson(Map<String, dynamic> json) => KhataEntry(
        id: json['id'] as String,
        dateLabel: json['date_label'] as String? ?? '',
        description: json['description'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
      );
}

class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
  });

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'created_at': createdAt.toIso8601String(),
        'read': read,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        createdAt: DateTime.tryParse('${json['created_at']}') ?? DateTime.now(),
        read: json['read'] as bool? ?? false,
      );
}

class UserLocation {
  const UserLocation({
    required this.areaColony,
    required this.latitude,
    required this.longitude,
    required this.source,
    this.accuracyMeters,
  });

  final String areaColony;
  final double latitude;
  final double longitude;
  final LocationSource source;
  final double? accuracyMeters;

  Map<String, dynamic> toJson() => {
        'area_colony': areaColony,
        'latitude': latitude,
        'longitude': longitude,
        'source': source.name,
        'accuracy_meters': accuracyMeters,
      };

  factory UserLocation.fromJson(Map<String, dynamic> json) => UserLocation(
        areaColony: json['area_colony'] as String? ?? 'Indiranagar, 4th Block',
        latitude: (json['latitude'] as num?)?.toDouble() ?? 12.9719,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 77.6412,
        source: (json['source'] as String?) == LocationSource.gps.name
            ? LocationSource.gps
            : LocationSource.manual,
        accuracyMeters: (json['accuracy_meters'] as num?)?.toDouble(),
      );
}

class SavedAddress {
  SavedAddress({
    required this.id,
    required this.label,
    required this.houseFlat,
    required this.landmark,
    required this.areaColony,
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String houseFlat;
  final String landmark;
  final String areaColony;
  final double? latitude;
  final double? longitude;
  bool isDefault;

  String get fullLine => '$houseFlat, $landmark';

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'house_flat': houseFlat,
        'landmark': landmark,
        'area_colony': areaColony,
        'latitude': latitude,
        'longitude': longitude,
        'is_default': isDefault,
      };

  factory SavedAddress.fromJson(Map<String, dynamic> json) => SavedAddress(
        id: json['id'] as String,
        label: json['label'] as String? ?? 'Home',
        houseFlat: json['house_flat'] as String? ?? '',
        landmark: json['landmark'] as String? ?? '',
        areaColony: json['area_colony'] as String? ?? '',
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        isDefault: json['is_default'] as bool? ?? false,
      );
}

class KiranaShop {
  KiranaShop({
    required this.id,
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.streetLandmark,
    required this.areaColony,
    required this.walkDistanceLabel,
    required this.openTime,
    required this.closeTime,
    required this.minOrderAmount,
    required this.categories,
    this.latitude,
    this.longitude,
    this.isOpen = true,
    this.deliveryRadiusKm = 2.0,
    this.etaMinutes = 15,
    this.storefrontPhoto = 'assets/products/oil.jpg',
  });

  final String id;
  final String name;
  final String ownerName;
  final String phone;
  final String streetLandmark;
  final String areaColony;
  final String walkDistanceLabel;
  final String openTime;
  final String closeTime;
  final double minOrderAmount;
  final List<String> categories;
  final double? latitude;
  final double? longitude;
  bool isOpen;
  final double deliveryRadiusKm;
  final int etaMinutes;
  final String storefrontPhoto;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'owner_name': ownerName,
        'phone': phone,
        'street_landmark': streetLandmark,
        'area_colony': areaColony,
        'walk_distance_label': walkDistanceLabel,
        'open_time': openTime,
        'close_time': closeTime,
        'min_order_amount': minOrderAmount,
        'categories': categories,
        'latitude': latitude,
        'longitude': longitude,
        'is_open': isOpen,
        'delivery_radius_km': deliveryRadiusKm,
        'eta_minutes': etaMinutes,
        'storefront_photo': storefrontPhoto,
      };

  factory KiranaShop.fromJson(Map<String, dynamic> json) => KiranaShop(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        ownerName: json['owner_name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        streetLandmark: json['street_landmark'] as String? ?? '',
        areaColony: json['area_colony'] as String? ?? '',
        walkDistanceLabel: json['walk_distance_label'] as String? ?? '',
        openTime: json['open_time'] as String? ?? '7:00 AM',
        closeTime: json['close_time'] as String? ?? '10:00 PM',
        minOrderAmount: (json['min_order_amount'] as num?)?.toDouble() ?? 0,
        categories:
            (json['categories'] as List?)?.whereType<String>().toList() ??
                const [],
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        isOpen: json['is_open'] as bool? ?? true,
        deliveryRadiusKm:
            (json['delivery_radius_km'] as num?)?.toDouble() ?? 2.0,
        etaMinutes: (json['eta_minutes'] as num?)?.toInt() ?? 15,
        storefrontPhoto:
            json['storefront_photo'] as String? ?? 'assets/products/oil.jpg',
      );

  String get openStatusText =>
      isOpen ? 'Open · Closes $closeTime' : 'Closed · Opens $openTime';

  /// Returns straight-line distance in kilometers from the customer's location
  /// using the Haversine formula, or null if shop coordinates are missing.
  double? distanceKmFrom(double userLat, double userLng) {
    if (latitude == null || longitude == null) return null;
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(latitude! - userLat);
    final dLng = _degToRad(longitude! - userLng);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(userLat)) *
            math.cos(_degToRad(latitude!)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  String distanceLabelFrom(double userLat, double userLng) {
    final km = distanceKmFrom(userLat, userLng);
    if (km == null) return walkDistanceLabel;
    final meters = (km * 1000).round();
    if (meters < 1000) {
      final walkMins = math.max(1, (meters / 80).round());
      return '$meters m · $walkMins min walk';
    }
    return '${km.toStringAsFixed(1)} km away';
  }
}

double _degToRad(double deg) => deg * (math.pi / 180.0);

/// Represents a single photograph record from `public.master_product_images`.
/// Supports both full HTTP(S) URLs and relative storage object references.
class MasterProductImage {
  const MasterProductImage({
    required this.id,
    required this.masterProductId,
    required this.imageUrl,
    this.displayOrder = 0,
    this.isPrimary = false,
    this.altText,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String masterProductId;
  final String imageUrl;
  final int displayOrder;
  final bool isPrimary;
  final String? altText;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Sanitizes either an HTTP(S) image URL or a relative storage reference
  /// (rejecting empty strings, placeholder tokens, and unsafe URI schemes).
  static String? sanitizeUrlOrReference(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('YOUR_PROJECT_REF')) return null;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('data:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('file:')) {
      return null;
    }
    return trimmed;
  }

  /// Returns a validated HTTP(S) URL suitable for `Image.network`, or `null`
  /// when [imageUrl] is a storage reference or invalid URL.
  String? get networkUrl => MasterProduct.sanitizeImageUrl(imageUrl);

  /// Deterministic gallery comparator matching the DB index order:
  /// `display_order ASC, is_primary DESC, created_at ASC, id ASC`.
  static int compareDeterministic(MasterProductImage a, MasterProductImage b) {
    final orderCmp = a.displayOrder.compareTo(b.displayOrder);
    if (orderCmp != 0) return orderCmp;
    if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
    if (a.createdAt != null && b.createdAt != null) {
      final tsCmp = a.createdAt!.compareTo(b.createdAt!);
      if (tsCmp != 0) return tsCmp;
    } else if (a.createdAt != null) {
      return -1;
    } else if (b.createdAt != null) {
      return 1;
    }
    return a.id.compareTo(b.id);
  }

  /// Filters out invalid image references, sorts deterministically, and
  /// defensively enforces at most one primary image (matching the DB constraint).
  static List<MasterProductImage> normalizeList(
    Iterable<MasterProductImage> rawImages,
  ) {
    final valid = <MasterProductImage>[];
    for (final img in rawImages) {
      final safe = sanitizeUrlOrReference(img.imageUrl);
      if (safe == null) continue;
      valid.add(
        safe == img.imageUrl ? img : img.copyWith(imageUrl: safe),
      );
    }
    valid.sort(compareDeterministic);

    bool primarySeen = false;
    final normalized = <MasterProductImage>[];
    for (final img in valid) {
      if (img.isPrimary) {
        if (!primarySeen) {
          primarySeen = true;
          normalized.add(img);
        } else {
          normalized.add(img.copyWith(isPrimary: false));
        }
      } else {
        normalized.add(img);
      }
    }
    return List.unmodifiable(normalized);
  }

  static List<MasterProductImage> parseSupabaseList(
    dynamic raw, {
    String fallbackProductId = '',
  }) {
    if (raw is! List) return const [];
    final parsed = <MasterProductImage>[];
    for (final entry in raw) {
      if (entry is Map<String, dynamic>) {
        final item = MasterProductImage.fromSupabaseJson(
          entry,
          fallbackProductId: fallbackProductId,
        );
        if (item != null) parsed.add(item);
      }
    }
    return normalizeList(parsed);
  }

  static MasterProductImage? fromSupabaseJson(
    Map<String, dynamic> json, {
    String fallbackProductId = '',
  }) {
    final safeUrl = sanitizeUrlOrReference(json['image_url'] as String?);
    if (safeUrl == null) return null;
    final rawOrder = (json['display_order'] as num?)?.toInt() ?? 0;
    return MasterProductImage(
      id: (json['id'] as String?)?.trim() ?? '',
      masterProductId:
          (json['master_product_id'] as String?)?.trim().isNotEmpty == true
              ? (json['master_product_id'] as String).trim()
              : fallbackProductId,
      imageUrl: safeUrl,
      displayOrder: rawOrder < 0 ? 0 : rawOrder,
      isPrimary: json['is_primary'] as bool? ?? false,
      altText: (json['alt_text'] as String?)?.trim().isEmpty == true
          ? null
          : (json['alt_text'] as String?)?.trim(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse('${json['created_at']}')
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse('${json['updated_at']}')
          : null,
    );
  }

  factory MasterProductImage.fromJson(Map<String, dynamic> json) {
    final safeUrl = sanitizeUrlOrReference(json['image_url'] as String?) ?? '';
    final rawOrder = (json['display_order'] as num?)?.toInt() ?? 0;
    return MasterProductImage(
      id: json['id'] as String? ?? '',
      masterProductId: json['master_product_id'] as String? ?? '',
      imageUrl: safeUrl,
      displayOrder: rawOrder < 0 ? 0 : rawOrder,
      isPrimary: json['is_primary'] as bool? ?? false,
      altText: json['alt_text'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse('${json['created_at']}')
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse('${json['updated_at']}')
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'master_product_id': masterProductId,
        'image_url': imageUrl,
        'display_order': displayOrder,
        'is_primary': isPrimary,
        'alt_text': altText,
        'created_at': createdAt?.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
      };

  MasterProductImage copyWith({
    String? id,
    String? masterProductId,
    String? imageUrl,
    int? displayOrder,
    bool? isPrimary,
    String? altText,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MasterProductImage(
      id: id ?? this.id,
      masterProductId: masterProductId ?? this.masterProductId,
      imageUrl: imageUrl ?? this.imageUrl,
      displayOrder: displayOrder ?? this.displayOrder,
      isPrimary: isPrimary ?? this.isPrimary,
      altText: altText ?? this.altText,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class MasterProduct {
  const MasterProduct({
    required this.id,
    required this.name,
    required this.brand,
    required this.category,
    required this.packSize,
    required this.mrp,
    this.barcode,
    this.contents = '',
    this.slug,
    this.sku,
    this.categoryId,
    this.brandId,
    this.defaultPrice,
    this.netWeightValue,
    this.netWeightUnit,
    this.isVeg = true,
    this.tagline,
    this.ingredients,
    this.badge,
    this.imageUrl,
    this.images = const [],
    this.searchTags = const [],
    this.isActive = true,
    this.isLiveCatalogItem = false,
  });

  final String id;
  final String name;
  final String brand;
  final String category;
  final String packSize;
  final double mrp;
  final String? barcode;
  final String contents;

  // Extended fields matching live `public.master_products` schema.
  final String? slug;
  final String? sku;
  final String? categoryId;
  final String? brandId;
  final double? defaultPrice;
  final double? netWeightValue;
  final String? netWeightUnit;
  final bool isVeg;
  final String? tagline;
  final String? ingredients;
  final String? badge;

  /// Legacy single cover image URL retained for full backward compatibility.
  final String? imageUrl;

  /// Phase 7.1 relational image gallery from `public.master_product_images`.
  final List<MasterProductImage> images;

  final List<String> searchTags;
  final bool isActive;
  final bool isLiveCatalogItem;

  String? get barcodeEan => barcode;
  String get weightLabel => packSize;
  double get defaultMrp => mrp;
  double get referencePrice => defaultPrice ?? mrp;
  String get description => contents;

  /// All valid product images ordered deterministically by `display_order ASC`.
  List<MasterProductImage> get orderedImages =>
      images.isEmpty ? const [] : MasterProductImage.normalizeList(images);

  /// Designated primary image record (falls back to first ordered image, or null).
  MasterProductImage? get primaryImage {
    final sorted = orderedImages;
    if (sorted.isEmpty) return null;
    for (final img in sorted) {
      if (img.isPrimary) return img;
    }
    return sorted.first;
  }

  /// Primary HTTP(S) image URL suitable for rendering, falling back to the
  /// legacy `master_products.image_url` column when gallery records are absent.
  String? get primaryImageUrl =>
      primaryImage?.networkUrl ?? sanitizeImageUrl(imageUrl);

  /// All sanitized HTTP(S) image URLs in display order (falls back to legacy
  /// [imageUrl] when [images] is empty).
  List<String> get imageUrls {
    final urls = <String>[];
    for (final img in orderedImages) {
      final safe = img.networkUrl;
      if (safe != null) urls.add(safe);
    }
    if (urls.isNotEmpty) return List.unmodifiable(urls);
    final legacy = sanitizeImageUrl(imageUrl);
    return legacy == null ? const [] : List.unmodifiable([legacy]);
  }

  bool get hasImages =>
      orderedImages.isNotEmpty || sanitizeImageUrl(imageUrl) != null;

  static String? sanitizeImageUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('YOUR_PROJECT_REF')) return null;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return null;
    }
    return trimmed;
  }

  factory MasterProduct.fromSupabaseJson(Map<String, dynamic> json) {
    final categoryObj = json['categories'];
    final brandObj = json['brands'];

    final categoryName = categoryObj is Map<String, dynamic>
        ? (categoryObj['name'] as String? ?? 'Groceries')
        : (json['category'] as String? ?? 'Groceries');
    final brandName = brandObj is Map<String, dynamic>
        ? (brandObj['name'] as String? ?? '')
        : (json['brand'] as String? ?? '');

    final mrpVal = (json['default_mrp'] as num?)?.toDouble() ?? 0;
    final priceVal = (json['default_price'] as num?)?.toDouble() ?? mrpVal;
    final rawTags = json['search_tags'];
    final productId = json['id'] as String;
    final parsedImages = MasterProductImage.parseSupabaseList(
      json['master_product_images'] ?? json['images'],
      fallbackProductId: productId,
    );

    return MasterProduct(
      id: productId,
      slug: json['slug'] as String?,
      sku: json['sku'] as String?,
      barcode: json['barcode_ean'] as String?,
      categoryId: json['category_id'] as String?,
      brandId: json['brand_id'] as String?,
      name: json['name'] as String? ?? 'Unnamed Product',
      brand: brandName,
      category: categoryName,
      packSize: json['weight_label'] as String? ?? '',
      netWeightValue: (json['net_weight_value'] as num?)?.toDouble(),
      netWeightUnit: json['net_weight_unit'] as String?,
      mrp: mrpVal,
      defaultPrice: priceVal,
      isVeg: json['is_veg'] as bool? ?? true,
      tagline: json['tagline'] as String?,
      contents: (json['description'] as String?) ??
          (json['tagline'] as String?) ??
          '',
      ingredients: json['ingredients'] as String?,
      badge: json['badge'] as String?,
      imageUrl: sanitizeImageUrl(json['image_url'] as String?),
      images: parsedImages,
      searchTags:
          rawTags is List ? rawTags.whereType<String>().toList() : const [],
      isActive: json['is_active'] as bool? ?? true,
      isLiveCatalogItem: true,
    );
  }

  MasterProduct copyWith({
    String? barcode,
    String? imageUrl,
    List<MasterProductImage>? images,
  }) {
    return MasterProduct(
      id: id,
      name: name,
      brand: brand,
      category: category,
      packSize: packSize,
      mrp: mrp,
      barcode: barcode ?? this.barcode,
      contents: contents,
      slug: slug,
      sku: sku,
      categoryId: categoryId,
      brandId: brandId,
      defaultPrice: defaultPrice,
      netWeightValue: netWeightValue,
      netWeightUnit: netWeightUnit,
      isVeg: isVeg,
      tagline: tagline,
      ingredients: ingredients,
      badge: badge,
      imageUrl: imageUrl ?? this.imageUrl,
      images: images != null
          ? MasterProductImage.normalizeList(images)
          : this.images,
      searchTags: searchTags,
      isActive: isActive,
      isLiveCatalogItem: isLiveCatalogItem,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'sku': sku,
        'barcode_ean': barcode,
        'category_id': categoryId,
        'brand_id': brandId,
        'name': name,
        'brand': brand,
        'category': category,
        'weight_label': packSize,
        'net_weight_value': netWeightValue,
        'net_weight_unit': netWeightUnit,
        'default_mrp': mrp,
        'default_price': defaultPrice ?? mrp,
        'is_veg': isVeg,
        'tagline': tagline,
        'description': contents,
        'ingredients': ingredients,
        'badge': badge,
        'image_url': imageUrl,
        'images': orderedImages.map((i) => i.toJson()).toList(),
        'search_tags': searchTags,
        'is_active': isActive,
        'is_live_catalog_item': isLiveCatalogItem,
      };

  factory MasterProduct.fromJson(Map<String, dynamic> json) {
    final productId = json['id'] as String;
    final rawImages = json['images'] ?? json['master_product_images'];
    final parsedImages = rawImages is List
        ? MasterProductImage.normalizeList(
            rawImages
                .whereType<Map<String, dynamic>>()
                .map(MasterProductImage.fromJson),
          )
        : const <MasterProductImage>[];
    return MasterProduct(
      id: productId,
      slug: json['slug'] as String?,
      sku: json['sku'] as String?,
      barcode: json['barcode_ean'] as String?,
      categoryId: json['category_id'] as String?,
      brandId: json['brand_id'] as String?,
      name: json['name'] as String? ?? 'Unnamed Product',
      brand: json['brand'] as String? ?? '',
      category: json['category'] as String? ?? 'Groceries',
      packSize: json['weight_label'] as String? ?? '',
      netWeightValue: (json['net_weight_value'] as num?)?.toDouble(),
      netWeightUnit: json['net_weight_unit'] as String?,
      mrp: (json['default_mrp'] as num?)?.toDouble() ?? 0,
      defaultPrice: (json['default_price'] as num?)?.toDouble(),
      isVeg: json['is_veg'] as bool? ?? true,
      tagline: json['tagline'] as String?,
      contents: json['description'] as String? ?? '',
      ingredients: json['ingredients'] as String?,
      badge: json['badge'] as String?,
      imageUrl: sanitizeImageUrl(json['image_url'] as String?),
      images: parsedImages,
      searchTags:
          (json['search_tags'] as List?)?.whereType<String>().toList() ??
              const [],
      isActive: json['is_active'] as bool? ?? true,
      isLiveCatalogItem: json['is_live_catalog_item'] as bool? ?? false,
    );
  }
}

class ShopInventoryItem {
  ShopInventoryItem({
    required this.shopId,
    required this.product,
    required this.price,
    required this.isStocked,
    this.isLowStock = false,
    this.isLooseWeight = false,
  });

  final String shopId;
  final MasterProduct product;
  double price;
  bool isStocked;
  bool isLowStock;
  bool isLooseWeight;

  Map<String, dynamic> toJson() => {
        'shop_id': shopId,
        'product_id': product.id,
        'price': price,
        'is_stocked': isStocked,
        'is_low_stock': isLowStock,
        'is_loose_weight': isLooseWeight,
      };
}

class OrderItem {
  OrderItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.packSize,
    required this.unitPrice,
    required this.quantity,
    this.barcode,
    this.isLooseWeight = false,
    this.finalWeightKg,
    this.availability = ItemAvailability.pending,
    this.missingStage,
    this.substituteName,
    this.substitutePrice,
    this.customerChoice = CustomerMissingChoice.pending,
  });

  final String id;
  final String productId;
  final String productName;
  final String packSize;
  final double unitPrice;
  final int quantity;
  final String? barcode;
  final bool isLooseWeight;
  double? finalWeightKg;
  ItemAvailability availability;
  MissingStage? missingStage;
  String? substituteName;
  double? substitutePrice;
  CustomerMissingChoice customerChoice;

  double get lineTotal {
    if (quantity <= 0) return 0;
    if (availability == ItemAvailability.missing) {
      if (customerChoice == CustomerMissingChoice.acceptedSubstitute &&
          substitutePrice != null &&
          substitutePrice!.isFinite &&
          substitutePrice! >= 0) {
        return substitutePrice! * quantity;
      }
      return 0;
    }
    if (!unitPrice.isFinite || unitPrice < 0) return 0;
    if (isLooseWeight &&
        finalWeightKg != null &&
        finalWeightKg!.isFinite &&
        finalWeightKg! > 0) {
      return (unitPrice * finalWeightKg!).roundToDouble();
    }
    return unitPrice * quantity;
  }

  double get originalLineTotal {
    if (quantity <= 0 || !unitPrice.isFinite || unitPrice < 0) return 0;
    return unitPrice * quantity;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'product_name': productName,
        'pack_size': packSize,
        'unit_price': unitPrice,
        'quantity': quantity,
        'barcode': barcode,
        'is_loose_weight': isLooseWeight,
        'final_weight_kg': finalWeightKg,
        'availability': availability.name,
        'missing_stage': missingStage?.name,
        'substitute_name': substituteName,
        'substitute_price': substitutePrice,
        'customer_choice': customerChoice.name,
      };

  factory OrderItem.fromJson(Map<String, dynamic> json) => OrderItem(
        id: json['id'] as String,
        productId: json['product_id'] as String,
        productName: json['product_name'] as String? ?? '',
        packSize: json['pack_size'] as String? ?? '',
        unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0,
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        barcode: json['barcode'] as String?,
        isLooseWeight: json['is_loose_weight'] as bool? ?? false,
        finalWeightKg: (json['final_weight_kg'] as num?)?.toDouble(),
        availability: ItemAvailability.values.firstWhere(
          (e) => e.name == json['availability'],
          orElse: () => ItemAvailability.pending,
        ),
        missingStage: json['missing_stage'] == null
            ? null
            : MissingStage.values.firstWhere(
                (e) => e.name == json['missing_stage'],
                orElse: () => MissingStage.review,
              ),
        substituteName: json['substitute_name'] as String?,
        substitutePrice: (json['substitute_price'] as num?)?.toDouble(),
        customerChoice: CustomerMissingChoice.values.firstWhere(
          (e) => e.name == json['customer_choice'],
          orElse: () => CustomerMissingChoice.pending,
        ),
      );
}

class OrderStatusLog {
  const OrderStatusLog({
    required this.status,
    required this.note,
    required this.timestamp,
  });

  final OrderStatus status;
  final String note;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'status': status.dbValue,
        'note': note,
        'timestamp': timestamp.toIso8601String(),
      };

  factory OrderStatusLog.fromJson(Map<String, dynamic> json) => OrderStatusLog(
        status: OrderStatusLabel.fromDb(json['status'] as String?),
        note: json['note'] as String? ?? '',
        timestamp: DateTime.tryParse('${json['timestamp']}') ?? DateTime.now(),
      );
}

class OrderIssue {
  const OrderIssue({
    required this.id,
    required this.orderId,
    required this.itemName,
    required this.reason,
    required this.note,
    required this.createdAt,
  });

  final String id;
  final String orderId;
  final String itemName;
  final IssueReason reason;
  final String note;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'order_id': orderId,
        'item_name': itemName,
        'reason': reason.name,
        'note': note,
        'created_at': createdAt.toIso8601String(),
      };

  factory OrderIssue.fromJson(Map<String, dynamic> json) => OrderIssue(
        id: json['id'] as String,
        orderId: json['order_id'] as String,
        itemName: json['item_name'] as String? ?? '',
        reason: IssueReason.values.firstWhere(
          (e) => e.name == json['reason'],
          orElse: () => IssueReason.other,
        ),
        note: json['note'] as String? ?? '',
        createdAt: DateTime.tryParse('${json['created_at']}') ?? DateTime.now(),
      );
}

class PurchoonyOrder {
  PurchoonyOrder({
    required this.id,
    required this.orderCode,
    required this.shopId,
    required this.shopName,
    required this.shopPhone,
    required this.customerName,
    required this.customerPhone,
    required this.deliveryAddress,
    this.deliveryNote = '',
    required this.items,
    required this.status,
    required this.placedAt,
    required this.logs,
    this.deliveryRating,
    this.deliveredAt,
    this.closedAt,
    this.deliverySlot = DeliverySlot.deliverNow,
    this.paymentMethod = PaymentMethod.cod,
    this.voiceOrListNote = '',
    this.slipPhotoPath,
    this.assignedHelper = 'Owner (Self)',
    this.cashCollected = false,
  });

  final String id;
  final String orderCode;
  final String shopId;
  final String shopName;
  final String shopPhone;
  final String customerName;
  final String customerPhone;
  final String deliveryAddress;
  final String deliveryNote;
  final List<OrderItem> items;
  OrderStatus status;
  final DateTime placedAt;
  final List<OrderStatusLog> logs;
  int? deliveryRating;
  DateTime? deliveredAt;
  DateTime? closedAt;
  DeliverySlot deliverySlot;
  PaymentMethod paymentMethod;
  final String voiceOrListNote;
  final String? slipPhotoPath;
  String assignedHelper;
  bool cashCollected;

  double get originalTotal =>
      items.fold<double>(0, (sum, item) => sum + item.originalLineTotal);

  double get adjustedTotal =>
      items.fold<double>(0, (sum, item) => sum + item.lineTotal);

  int get missingCount =>
      items.where((i) => i.availability == ItemAvailability.missing).length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'order_code': orderCode,
        'shop_id': shopId,
        'shop_name': shopName,
        'shop_phone': shopPhone,
        'customer_name': customerName,
        'customer_phone': customerPhone,
        'delivery_address': deliveryAddress,
        'delivery_note': deliveryNote,
        'items': items.map((i) => i.toJson()).toList(),
        'status': status.dbValue,
        'placed_at': placedAt.toIso8601String(),
        'logs': logs.map((l) => l.toJson()).toList(),
        'delivery_rating': deliveryRating,
        'delivered_at': deliveredAt?.toIso8601String(),
        'closed_at': closedAt?.toIso8601String(),
        'delivery_slot': deliverySlot.name,
        'payment_method': paymentMethod.name,
        'voice_or_list_note': voiceOrListNote,
        'slip_photo_path': slipPhotoPath,
        'assigned_helper': assignedHelper,
        'cash_collected': cashCollected,
      };

  factory PurchoonyOrder.fromJson(Map<String, dynamic> json) => PurchoonyOrder(
        id: json['id'] as String,
        orderCode: json['order_code'] as String? ?? '',
        shopId: json['shop_id'] as String,
        shopName: json['shop_name'] as String? ?? '',
        shopPhone: json['shop_phone'] as String? ?? '',
        customerName: json['customer_name'] as String? ?? '',
        customerPhone: json['customer_phone'] as String? ?? '',
        deliveryAddress: json['delivery_address'] as String? ?? '',
        deliveryNote: json['delivery_note'] as String? ?? '',
        items: (json['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OrderItem.fromJson)
            .toList(),
        status: OrderStatusLabel.fromDb(json['status'] as String?),
        placedAt: DateTime.tryParse('${json['placed_at']}') ?? DateTime.now(),
        logs: (json['logs'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OrderStatusLog.fromJson)
            .toList(),
        deliveryRating: (json['delivery_rating'] as num?)?.toInt(),
        deliveredAt: json['delivered_at'] != null
            ? DateTime.tryParse('${json['delivered_at']}')
            : null,
        closedAt: json['closed_at'] != null
            ? DateTime.tryParse('${json['closed_at']}')
            : null,
        deliverySlot: DeliverySlot.values.firstWhere(
          (e) => e.name == json['delivery_slot'],
          orElse: () => DeliverySlot.deliverNow,
        ),
        paymentMethod: PaymentMethod.values.firstWhere(
          (e) => e.name == json['payment_method'],
          orElse: () => PaymentMethod.cod,
        ),
        voiceOrListNote: json['voice_or_list_note'] as String? ?? '',
        slipPhotoPath: json['slip_photo_path'] as String?,
        assignedHelper: json['assigned_helper'] as String? ?? 'Owner (Self)',
        cashCollected: json['cash_collected'] as bool? ?? false,
      );
}
