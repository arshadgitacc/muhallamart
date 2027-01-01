import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Ready-to-use Supabase auth & data service wired to `supabase_schema.sql`.
///
/// Enable by pasting your project URL & anon key inside
/// `lib/config/supabase_config.dart`.
class SupabaseService {
  SupabaseClient get _client => Supabase.instance.client;

  User? get currentUser => _client.auth.currentUser;

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async {
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'area_colony': areaColony.trim(),
        'role': role.name,
      },
    );
    return res;
  }

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> sendEmailSignInOtp(String email) {
    return _client.auth.signInWithOtp(
      email: email.trim(),
      shouldCreateUser: false,
    );
  }

  Future<AuthResponse> verifyEmailOtp({
    required String email,
    required String token,
    required OtpType type,
  }) {
    return _client.auth.verifyOTP(
      email: email.trim(),
      token: token.trim(),
      type: type,
    );
  }

  Future<void> resendEmailOtp({
    required String email,
    required OtpType type,
  }) async {
    await _client.auth.resend(
      type: type,
      email: email.trim(),
    );
  }

  Future<void> sendPasswordResetOtp(String email) {
    return _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<UserResponse> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    await _client.auth.verifyOTP(
      email: email.trim(),
      token: token.trim(),
      type: OtpType.recovery,
    );
    return _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<void> upsertProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from('profiles').upsert({
      'id': userId,
      'role': role.name,
      'full_name': fullName.trim(),
      'email': email.trim(),
      'email_verified': emailVerified,
      'phone': phone.trim(),
      'area_colony': areaColony.trim(),
    });
  }

  Future<Map<String, dynamic>?> fetchMyProfile() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    return row;
  }

  Future<Map<String, dynamic>> submitShopOnboardingRequest({
    required String ownerEmail,
    required String shopName,
    required String ownerName,
    required String phone,
    required String streetLandmark,
    required String areaColony,
    required String openTime,
    required String closeTime,
    required double minOrderAmount,
    required List<String> categories,
    double? latitude,
    double? longitude,
    String businessNotes = '',
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Sign in before submitting an onboarding request.');
    }
    final payload = {
      'owner_id': userId,
      'owner_email': ownerEmail.trim(),
      'shop_name': shopName.trim(),
      'owner_name': ownerName.trim(),
      'phone': phone.trim(),
      'street_landmark': streetLandmark.trim(),
      'area_colony': areaColony.trim(),
      'latitude': latitude,
      'longitude': longitude,
      'open_time': openTime.trim(),
      'close_time': closeTime.trim(),
      'min_order_amount': minOrderAmount,
      'categories': categories,
      'business_notes': businessNotes.trim(),
      'status': 'pending_approval',
      'updated_at': DateTime.now().toIso8601String(),
    };
    final row = await _client
        .from('shop_onboarding_requests')
        .upsert(payload, onConflict: 'owner_id')
        .select()
        .single();
    return Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>?> fetchMyShopOnboardingRequest() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final row = await _client
        .from('shop_onboarding_requests')
        .select()
        .eq('owner_id', userId)
        .maybeSingle();
    return row;
  }

  Future<Map<String, dynamic>?> fetchMyApprovedShop() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;
    final row = await _client
        .from('shops')
        .select()
        .eq('owner_id', userId)
        .eq('approval_status', 'approved')
        .maybeSingle();
    return row;
  }

  Future<List<Map<String, dynamic>>> fetchNearbyShops(String areaColony) async {
    final rows = await _client
        .from('shops')
        .select()
        .eq('approval_status', 'approved')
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
