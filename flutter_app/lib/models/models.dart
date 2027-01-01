import 'dart:math' as math;

enum UserRole { customer, shopkeeper }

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
  });

  final String id;
  final String email;
  String fullName;
  String phone;
  String areaColony;
  UserRole role;
  bool emailVerified;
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
  DateTime submittedAt;
  DateTime? reviewedAt;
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

  bool get isActive => this != OrderStatus.closed && this != OrderStatus.cancelled;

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

  double get total => items.fold<double>(0, (sum, i) => sum + i.price * i.quantity);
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
  final String? imageUrl;
  final List<String> searchTags;
  final bool isActive;
  final bool isLiveCatalogItem;

  String? get barcodeEan => barcode;
  String get weightLabel => packSize;
  double get defaultMrp => mrp;
  double get referencePrice => defaultPrice ?? mrp;
  String get description => contents;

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

    return MasterProduct(
      id: json['id'] as String,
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
      searchTags: rawTags is List
          ? rawTags.whereType<String>().toList()
          : const [],
      isActive: json['is_active'] as bool? ?? true,
      isLiveCatalogItem: true,
    );
  }

  MasterProduct copyWith({String? barcode}) {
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
      imageUrl: imageUrl,
      searchTags: searchTags,
      isActive: isActive,
      isLiveCatalogItem: isLiveCatalogItem,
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
    if (availability == ItemAvailability.missing) {
      if (customerChoice == CustomerMissingChoice.acceptedSubstitute &&
          substitutePrice != null) {
        return substitutePrice! * quantity;
      }
      return 0;
    }
    if (isLooseWeight && finalWeightKg != null && finalWeightKg! > 0) {
      return (unitPrice * finalWeightKg!).roundToDouble();
    }
    return unitPrice * quantity;
  }

  double get originalLineTotal => unitPrice * quantity;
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
}
