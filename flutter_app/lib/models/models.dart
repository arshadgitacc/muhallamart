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

class SavedAddress {
  SavedAddress({
    required this.id,
    required this.label,
    required this.houseFlat,
    required this.landmark,
    required this.areaColony,
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String houseFlat;
  final String landmark;
  final String areaColony;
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
    this.isOpen = true,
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
  bool isOpen;
}

class MasterProduct {
  const MasterProduct({
    required this.id,
    required this.name,
    required this.brand,
    required this.category,
    required this.packSize,
    required this.mrp,
    this.contents = '',
  });

  final String id;
  final String name;
  final String brand;
  final String category;
  final String packSize;
  final double mrp;
  final String contents;
}

class ShopInventoryItem {
  ShopInventoryItem({
    required this.shopId,
    required this.product,
    required this.price,
    required this.isStocked,
  });

  final String shopId;
  final MasterProduct product;
  double price;
  bool isStocked;
}

class OrderItem {
  OrderItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.packSize,
    required this.unitPrice,
    required this.quantity,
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

  double get originalTotal =>
      items.fold<double>(0, (sum, item) => sum + item.originalLineTotal);

  double get adjustedTotal =>
      items.fold<double>(0, (sum, item) => sum + item.lineTotal);

  int get missingCount =>
      items.where((i) => i.availability == ItemAvailability.missing).length;
}
