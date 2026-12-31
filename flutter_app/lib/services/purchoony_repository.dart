import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Unified state repository powering both Customer Mode and Shopkeeper Mode
/// with zero-setup local demo data so the app runs immediately in Android Studio.
class PurchoonyRepository extends ChangeNotifier {
  PurchoonyRepository() {
    _seedDemoData();
  }

  String customerName = 'Ramesh Kumar';
  String customerPhone = '+919845012345';
  String areaColony = 'Indiranagar, 4th Block';
  String activeShopId = 'shop-1';

  final List<SavedAddress> addresses = [];
  final List<KiranaShop> shops = [];
  final List<MasterProduct> masterProducts = [];
  final Map<String, List<ShopInventoryItem>> _inventories = {};
  final List<PurchoonyOrder> orders = [];
  final List<OrderIssue> issues = [];

  /// Draft cart keyed by productId for a single selected shop
  String? cartShopId;
  final Map<String, int> cartQuantities = {};

  int _orderSeq = 1043;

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

  int get cartItemCount =>
      cartQuantities.values.fold<int>(0, (sum, qty) => sum + qty);

  double cartTotalForShop(String shopId) {
    final inv = inventoryForShop(shopId);
    double total = 0;
    cartQuantities.forEach((productId, qty) {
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
  }) {
    areaColony = area;
    customerPhone = phone;
    notifyListeners();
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
        id: 'addr-${DateTime.now().millisecondsSinceEpoch}',
        label: label,
        houseFlat: houseFlat,
        landmark: landmark,
        areaColony: areaColony,
        isDefault: makeDefault || addresses.isEmpty,
      ),
    );
    notifyListeners();
  }

  void setDefaultAddress(String addressId) {
    for (final a in addresses) {
      a.isDefault = a.id == addressId;
    }
    notifyListeners();
  }

  void setCartQuantity(String shopId, String productId, int quantity) {
    if (cartShopId != null && cartShopId != shopId) {
      cartQuantities.clear();
    }
    cartShopId = shopId;
    if (quantity <= 0) {
      cartQuantities.remove(productId);
      if (cartQuantities.isEmpty) cartShopId = null;
    } else {
      cartQuantities[productId] = quantity;
    }
    notifyListeners();
  }

  void clearCart() {
    cartQuantities.clear();
    cartShopId = null;
    notifyListeners();
  }

  KiranaShop registerShop({
    required String name,
    required String ownerName,
    required String phone,
    required String streetLandmark,
    required String openTime,
    required String closeTime,
    required double minOrderAmount,
    required List<String> categories,
  }) {
    final id = 'shop-${DateTime.now().millisecondsSinceEpoch}';
    final shop = KiranaShop(
      id: id,
      name: name,
      ownerName: ownerName,
      phone: phone,
      streetLandmark: streetLandmark,
      areaColony: areaColony,
      walkDistanceLabel: '120 m · 1 min walk',
      openTime: openTime,
      closeTime: closeTime,
      minOrderAmount: minOrderAmount,
      categories: categories,
    );
    shops.insert(0, shop);
    _inventories[id] = masterProducts
        .map(
          (p) => ShopInventoryItem(
            shopId: id,
            product: p,
            price: p.mrp,
            isStocked: categories.contains(p.category),
          ),
        )
        .toList();
    activeShopId = id;
    notifyListeners();
    return shop;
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
    if (price != null && price > 0) list[idx].price = price;
    notifyListeners();
  }

  PurchoonyOrder placeOrder({
    required KiranaShop shop,
    required String deliveryAddress,
    required String deliveryNote,
  }) {
    final inv = inventoryForShop(shop.id);
    final items = <OrderItem>[];
    cartQuantities.forEach((productId, qty) {
      final invItem = inv.firstWhere((i) => i.product.id == productId);
      items.add(
        OrderItem(
          id: 'oi-${DateTime.now().microsecondsSinceEpoch}-$productId',
          productId: productId,
          productName: invItem.product.name,
          packSize: invItem.product.packSize,
          unitPrice: invItem.price,
          quantity: qty,
        ),
      );
    });

    final now = DateTime.now();
    final order = PurchoonyOrder(
      id: 'ord-$_orderSeq',
      orderCode: 'PC-$_orderSeq',
      shopId: shop.id,
      shopName: shop.name,
      shopPhone: shop.phone,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      deliveryNote: deliveryNote,
      items: items,
      status: OrderStatus.placed,
      placedAt: now,
      logs: [
        OrderStatusLog(
          status: OrderStatus.placed,
          note: 'Order sent to ${shop.name} (Cash on Delivery).',
          timestamp: now,
        ),
      ],
    );
    _orderSeq++;
    orders.insert(0, order);
    clearCart();
    notifyListeners();
    return order;
  }

  void shopReviewSubmit({
    required String orderId,
    required bool sendMissingAlert,
  }) {
    final order = _findOrder(orderId);
    if (order == null) return;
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
    if (order == null) return;
    final item = order.items.firstWhere((i) => i.id == orderItemId);
    item.availability = ItemAvailability.missing;
    item.missingStage = MissingStage.packing;
    item.substituteName = substituteName;
    item.substitutePrice = substitutePrice;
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
    notifyListeners();
  }

  void customerApproveMissingUpdate({
    required String orderId,
    required bool acceptSubstitutes,
  }) {
    final order = _findOrder(orderId);
    if (order == null) return;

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
    notifyListeners();
  }

  void cancelOrder(String orderId, {String note = 'Order cancelled.'}) {
    final order = _findOrder(orderId);
    if (order == null) return;
    order.status = OrderStatus.cancelled;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.cancelled,
        note: note,
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  void markOutForDelivery(String orderId) {
    final order = _findOrder(orderId);
    if (order == null) return;
    order.status = OrderStatus.outForDelivery;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.outForDelivery,
        note: 'Bag packed and out for local delivery.',
        timestamp: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  void markDelivered(String orderId) {
    final order = _findOrder(orderId);
    if (order == null) return;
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
    notifyListeners();
  }

  void customerCloseOrder(String orderId, {int? rating}) {
    final order = _findOrder(orderId);
    if (order == null) return;
    final now = DateTime.now();
    order.status = OrderStatus.closed;
    order.deliveryRating = rating;
    order.closedAt = now;
    order.logs.add(
      OrderStatusLog(
        status: OrderStatus.closed,
        note: 'Customer confirmed receipt and closed the order.',
        timestamp: now,
      ),
    );
    notifyListeners();
  }

  void reportOrderIssue({
    required String orderId,
    required String itemName,
    required IssueReason reason,
    required String note,
  }) {
    issues.insert(
      0,
      OrderIssue(
        id: 'iss-${DateTime.now().millisecondsSinceEpoch}',
        orderId: orderId,
        itemName: itemName,
        reason: reason,
        note: note,
        createdAt: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  void reorderToCart(PurchoonyOrder pastOrder) {
    cartQuantities.clear();
    cartShopId = pastOrder.shopId;
    final inv = inventoryForShop(pastOrder.shopId);
    for (final item in pastOrder.items) {
      final available = inv.where((i) => i.product.id == item.productId && i.isStocked);
      if (available.isNotEmpty) {
        cartQuantities[item.productId] = item.quantity;
      }
    }
    notifyListeners();
  }

  PurchoonyOrder? findOrder(String id) => _findOrder(id);

  PurchoonyOrder? _findOrder(String id) {
    final match = orders.where((o) => o.id == id);
    return match.isEmpty ? null : match.first;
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

    masterProducts.addAll(const [
      MasterProduct(id: 'p1', name: 'Aashirvaad Atta', brand: 'Aashirvaad', category: 'Atta & Rice', packSize: '5 kg', mrp: 245, contents: '100% whole wheat flour'),
      MasterProduct(id: 'p2', name: 'Sona Masoori Rice', brand: 'Local Select', category: 'Atta & Rice', packSize: '1 kg', mrp: 68, contents: 'Aged raw white rice'),
      MasterProduct(id: 'p3', name: 'Toor Dal', brand: 'Unpolished', category: 'Dal & Pulses', packSize: '1 kg', mrp: 162, contents: 'Split pigeon peas'),
      MasterProduct(id: 'p4', name: 'Moong Dal', brand: 'Local Select', category: 'Dal & Pulses', packSize: '500 g', mrp: 72, contents: 'Yellow split moong'),
      MasterProduct(id: 'p5', name: 'Fortune Sunflower Oil', brand: 'Fortune', category: 'Oil & Ghee', packSize: '1 L', mrp: 148, contents: 'Refined sunflower oil'),
      MasterProduct(id: 'p6', name: 'Sunpure Sunflower Oil', brand: 'Sunpure', category: 'Oil & Ghee', packSize: '1 L', mrp: 142, contents: 'Refined sunflower oil'),
      MasterProduct(id: 'p7', name: 'Nandini Milk', brand: 'Nandini', category: 'Dairy', packSize: '500 ml', mrp: 24, contents: 'Toned fresh milk'),
      MasterProduct(id: 'p8', name: 'Amul Butter', brand: 'Amul', category: 'Dairy', packSize: '100 g', mrp: 58, contents: 'Pasteurised salted butter'),
      MasterProduct(id: 'p9', name: 'Tata Salt', brand: 'Tata', category: 'Spices & Staples', packSize: '1 kg', mrp: 28, contents: 'Vacuum evaporated iodised salt'),
      MasterProduct(id: 'p10', name: 'Sugar (Loose)', brand: 'Standard', category: 'Spices & Staples', packSize: '1 kg', mrp: 44, contents: 'Medium crystal white sugar'),
      MasterProduct(id: 'p11', name: 'Red Label Tea', brand: 'Brooke Bond', category: 'Spices & Staples', packSize: '250 g', mrp: 130, contents: 'Assam leaf tea blend'),
      MasterProduct(id: 'p12', name: 'Parle-G Gold Biscuits', brand: 'Parle', category: 'Snacks', packSize: '200 g', mrp: 30, contents: 'Glucose biscuits'),
    ]);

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
      ),
    ]);

    // Give each shop realistic partial inventory
    _inventories['shop-1'] = masterProducts.map((p) {
      final stocked = !['p5', 'p12'].contains(p.id); // Does not keep Fortune Oil or Parle-G
      return ShopInventoryItem(shopId: 'shop-1', product: p, price: p.mrp, isStocked: stocked);
    }).toList();

    _inventories['shop-2'] = masterProducts.map((p) {
      final stocked = ['p7', 'p8', 'p9', 'p10', 'p11', 'p12'].contains(p.id);
      return ShopInventoryItem(shopId: 'shop-2', product: p, price: p.mrp, isStocked: stocked);
    }).toList();

    _inventories['shop-3'] = masterProducts.map((p) {
      return ShopInventoryItem(shopId: 'shop-3', product: p, price: p.mrp - (p.mrp > 100 ? 5 : 0), isStocked: true);
    }).toList();

    final now = DateTime.now();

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
  }
}
