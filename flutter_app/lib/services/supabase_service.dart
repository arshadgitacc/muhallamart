import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Ready-to-use Supabase data service wired to `supabase_schema.sql`.
///
/// Enable by pasting your project URL & anon key inside
/// `lib/config/supabase_config.dart`.
class SupabaseService {
  SupabaseClient get _client => Supabase.instance.client;

  Future<List<Map<String, dynamic>>> fetchNearbyShops(String areaColony) async {
    final rows = await _client
        .from('shops')
        .select()
        .ilike('area_colony', '%$areaColony%')
        .order('name');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> fetchShopInventory(String shopId) async {
    final rows = await _client
        .from('shop_inventory')
        .select('id, price, is_stocked, master_products(*)')
        .eq('shop_id', shopId);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> toggleStock({
    required String shopId,
    required String productId,
    required bool isStocked,
    required double price,
  }) async {
    await _client.from('shop_inventory').upsert({
      'shop_id': shopId,
      'product_id': productId,
      'is_stocked': isStocked,
      'price': price,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<double> recalculateOrderTotal(String orderId) async {
    final result = await _client.rpc(
      'recalculate_order_total',
      params: {'p_order_id': orderId},
    );
    return (result as num).toDouble();
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus status,
    required String note,
  }) async {
    final userId = _client.auth.currentUser?.id;
    await _client.from('orders').update({
      'status': status.dbValue,
      'updated_at': DateTime.now().toIso8601String(),
      if (status == OrderStatus.delivered)
        'delivered_at': DateTime.now().toIso8601String(),
      if (status == OrderStatus.closed)
        'closed_at': DateTime.now().toIso8601String(),
    }).eq('id', orderId);

    await _client.from('order_status_logs').insert({
      'order_id': orderId,
      'status': status.dbValue,
      'note': note,
      'created_by': userId,
    });
  }

  /// Realtime stream for live customer/shopkeeper order updates.
  Stream<List<Map<String, dynamic>>> streamOrdersForShop(String shopId) {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('shop_id', shopId)
        .order('placed_at', ascending: false);
  }

  Stream<List<Map<String, dynamic>>> streamOrderDetail(String orderId) {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('id', orderId);
  }
}
