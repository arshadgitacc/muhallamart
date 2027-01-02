import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';
import '../models/models.dart';

enum CatalogSourceMode { loading, liveSupabase, localFallback }

class CatalogPageResult {
  const CatalogPageResult({
    required this.items,
    required this.hasMore,
    required this.fromLiveSource,
    this.totalCount,
    this.errorMessage,
  });

  final List<MasterProduct> items;
  final int? totalCount;
  final bool hasMore;
  final bool fromLiveSource;
  final String? errorMessage;
}

/// Narrow repository boundary for reading the master product catalogue.
/// Phase 1 enforces strict read-only SELECT access (no INSERT/UPDATE/DELETE).
abstract class CatalogDataSource {
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  });

  Future<MasterProduct?> findByBarcode(String barcode);
}

/// Optional read-only capability interface for Phase 7.1 multi-image retrieval.
/// Kept separate from [CatalogDataSource] so existing fakes remain compatible.
abstract class ProductImageCatalogDataSource {
  Future<MasterProduct?> fetchProductById(String productId);
  Future<List<MasterProductImage>> fetchProductImages(String masterProductId);
  Future<MasterProductImage?> fetchPrimaryProductImage(String masterProductId);
}

/// Read-only PostgREST adapter for `public.master_products` (`is_active = true`)
/// and its Phase 7.1 child gallery `public.master_product_images`.
/// Uses paginated queries with server-side filtering and never mutates DB rows.
class SupabaseReadOnlyCatalogDataSource
    implements CatalogDataSource, ProductImageCatalogDataSource {
  SupabaseReadOnlyCatalogDataSource({
    String? baseUrl,
    String? publishableKey,
    http.Client? httpClient,
  })  : _baseUrl = baseUrl ?? SupabaseConfig.catalogueUrl,
        _publishableKey =
            publishableKey ?? SupabaseConfig.cataloguePublishableKey,
        _client = httpClient ?? http.Client();

  final String _baseUrl;
  final String _publishableKey;
  final http.Client _client;

  static const String _imageColumns =
      'id,master_product_id,image_url,display_order,is_primary,alt_text,'
      'created_at,updated_at';

  static const String _legacySelectColumns =
      'id,slug,sku,barcode_ean,category_id,brand_id,name,weight_label,'
      'net_weight_value,net_weight_unit,default_mrp,default_price,is_veg,'
      'tagline,description,ingredients,image_url,badge,is_featured,'
      'search_tags,is_active,categories(id,name),brands(id,name)';

  static const String _selectColumnsWithImages =
      '$_legacySelectColumns,master_product_images($_imageColumns)';

  Map<String, String> get _headers {
    final headers = <String, String>{
      'apikey': _publishableKey,
      'Accept': 'application/json',
      'Prefer': 'count=exact',
    };
    // Legacy Supabase anon keys are 3-part JWTs; newer `sb_publishable_*` keys
    // are opaque API keys and must not be sent as `Authorization: Bearer` JWTs.
    if (_publishableKey.split('.').length == 3) {
      headers['Authorization'] = 'Bearer $_publishableKey';
    }
    return headers;
  }

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    if (!SupabaseConfig.isCatalogueConfigured) {
      return const CatalogPageResult(
        items: [],
        hasMore: false,
        fromLiveSource: false,
        errorMessage: 'Catalogue Supabase credentials not configured.',
      );
    }

    final baseParams = <String, String>{
      'is_active': 'eq.true',
      'order': 'is_featured.desc,name.asc',
      'limit': '$limit',
      'offset': '$offset',
    };

    final trimmed = query?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      final safe = _sanitizePostgrestToken(trimmed);
      if (safe.isNotEmpty) {
        baseParams['or'] =
            '(name.ilike.*$safe*,weight_label.ilike.*$safe*,slug.ilike.*$safe*)';
      }
    }

    try {
      final response = await _getMasterProductsWithImageFallback(
        baseParams: baseParams,
        timeout: const Duration(seconds: 10),
      );

      if (response.statusCode != 200 && response.statusCode != 206) {
        return CatalogPageResult(
          items: const [],
          hasMore: false,
          fromLiveSource: false,
          errorMessage: _formatPostgrestError(response),
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const CatalogPageResult(
          items: [],
          hasMore: false,
          fromLiveSource: false,
          errorMessage: 'Unexpected response format from master_products.',
        );
      }

      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(MasterProduct.fromSupabaseJson)
          .where((p) => p.isActive)
          .toList();

      final totalCount = _parseTotalCount(response.headers['content-range']);
      final hasMore = totalCount != null
          ? (offset + items.length) < totalCount
          : items.length >= limit;

      return CatalogPageResult(
        items: items,
        totalCount: totalCount,
        hasMore: hasMore,
        fromLiveSource: true,
      );
    } catch (e) {
      return CatalogPageResult(
        items: const [],
        hasMore: false,
        fromLiveSource: false,
        errorMessage: 'Catalogue read failed: $e',
      );
    }
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty || !SupabaseConfig.isCatalogueConfigured) return null;

    try {
      final response = await _getMasterProductsWithImageFallback(
        baseParams: {
          'is_active': 'eq.true',
          'barcode_ean': 'eq.$code',
          'limit': '1',
        },
        timeout: const Duration(seconds: 8),
      );
      if (response.statusCode != 200 && response.statusCode != 206) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is List &&
          decoded.isNotEmpty &&
          decoded.first is Map<String, dynamic>) {
        return MasterProduct.fromSupabaseJson(
          decoded.first as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Preserve offline/local lookup on transient network failure.
    }
    return null;
  }

  @override
  Future<MasterProduct?> fetchProductById(String productId) async {
    final id = productId.trim();
    if (id.isEmpty || !SupabaseConfig.isCatalogueConfigured) return null;

    try {
      final response = await _getMasterProductsWithImageFallback(
        baseParams: {
          'id': 'eq.$id',
          'is_active': 'eq.true',
          'limit': '1',
        },
        timeout: const Duration(seconds: 8),
      );
      if (response.statusCode != 200 && response.statusCode != 206) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is List &&
          decoded.isNotEmpty &&
          decoded.first is Map<String, dynamic>) {
        return MasterProduct.fromSupabaseJson(
          decoded.first as Map<String, dynamic>,
        );
      }
    } catch (_) {
      // Preserve cached/offline product when network is unavailable.
    }
    return null;
  }

  @override
  Future<List<MasterProductImage>> fetchProductImages(
    String masterProductId,
  ) async {
    final id = masterProductId.trim();
    if (id.isEmpty || !SupabaseConfig.isCatalogueConfigured) return const [];

    final uri = Uri.parse('$_baseUrl/rest/v1/master_product_images').replace(
      queryParameters: {
        'select': _imageColumns,
        'master_product_id': 'eq.$id',
        'order': 'display_order.asc,is_primary.desc,created_at.asc,id.asc',
      },
    );

    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 && response.statusCode != 206) {
        return const [];
      }
      final decoded = jsonDecode(response.body);
      return MasterProductImage.parseSupabaseList(
        decoded,
        fallbackProductId: id,
      );
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<MasterProductImage?> fetchPrimaryProductImage(
    String masterProductId,
  ) async {
    final id = masterProductId.trim();
    if (id.isEmpty || !SupabaseConfig.isCatalogueConfigured) return null;

    final uri = Uri.parse('$_baseUrl/rest/v1/master_product_images').replace(
      queryParameters: {
        'select': _imageColumns,
        'master_product_id': 'eq.$id',
        'order': 'is_primary.desc,display_order.asc,created_at.asc,id.asc',
        'limit': '1',
      },
    );

    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 && response.statusCode != 206) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      final parsed = MasterProductImage.parseSupabaseList(
        decoded,
        fallbackProductId: id,
      );
      return parsed.isEmpty ? null : parsed.first;
    } catch (_) {
      return null;
    }
  }

  Future<http.Response> _getMasterProductsWithImageFallback({
    required Map<String, String> baseParams,
    required Duration timeout,
  }) async {
    final embedUri = Uri.parse('$_baseUrl/rest/v1/master_products').replace(
      queryParameters: {
        'select': _selectColumnsWithImages,
        ...baseParams,
      },
    );
    final response = await _client.get(embedUri, headers: _headers).timeout(timeout);
    if ((response.statusCode == 400 || response.statusCode == 404) &&
        _isMissingImageRelationError(response.body)) {
      final fallbackUri = Uri.parse('$_baseUrl/rest/v1/master_products').replace(
        queryParameters: {
          'select': _legacySelectColumns,
          ...baseParams,
        },
      );
      return _client.get(fallbackUri, headers: _headers).timeout(timeout);
    }
    return response;
  }

  bool _isMissingImageRelationError(String body) {
    final lower = body.toLowerCase();
    return lower.contains('master_product_images') &&
        (lower.contains('relationship') ||
            lower.contains('does not exist') ||
            lower.contains('schema cache') ||
            lower.contains('pgrst200') ||
            lower.contains('pgrst205'));
  }

  String _sanitizePostgrestToken(String input) {
    return input.replaceAll(RegExp(r'[,()*%]'), ' ').trim();
  }

  int? _parseTotalCount(String? contentRange) {
    if (contentRange == null) return null;
    final slashIdx = contentRange.indexOf('/');
    if (slashIdx == -1) return null;
    final totalPart = contentRange.substring(slashIdx + 1).trim();
    return int.tryParse(totalPart);
  }

  String _formatPostgrestError(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) {
        final msg = body['message'] ?? body['error'] ?? response.reasonPhrase;
        final hint = body['hint'];
        return hint != null
            ? 'HTTP ${response.statusCode}: $msg ($hint)'
            : 'HTTP ${response.statusCode}: $msg';
      }
    } catch (_) {
      // Fall through to generic status message.
    }
    return 'HTTP ${response.statusCode}: ${response.reasonPhrase ?? 'Access denied'}';
  }
}

/// Offline / fallback data source backed by the bundled local demo items.
class LocalDemoCatalogDataSource
    implements CatalogDataSource, ProductImageCatalogDataSource {
  const LocalDemoCatalogDataSource();

  static const List<MasterProduct> seededDemoProducts = [
    MasterProduct(
      id: 'p1',
      name: 'Aashirvaad Atta',
      brand: 'Aashirvaad',
      category: 'Atta & Rice',
      packSize: '5 kg',
      mrp: 245,
      defaultPrice: 245,
      barcode: '8901725121112',
      contents: '100% whole wheat flour',
    ),
    MasterProduct(
      id: 'p2',
      name: 'Sona Masoori Rice',
      brand: 'Local Select',
      category: 'Atta & Rice',
      packSize: '1 kg',
      mrp: 68,
      defaultPrice: 68,
      barcode: '8906009871024',
      contents: 'Aged raw white rice',
    ),
    MasterProduct(
      id: 'p3',
      name: 'Toor Dal',
      brand: 'Unpolished',
      category: 'Dal & Pulses',
      packSize: '1 kg',
      mrp: 162,
      defaultPrice: 162,
      barcode: '8904043902117',
      contents: 'Split pigeon peas',
    ),
    MasterProduct(
      id: 'p4',
      name: 'Moong Dal',
      brand: 'Local Select',
      category: 'Dal & Pulses',
      packSize: '500 g',
      mrp: 72,
      defaultPrice: 72,
      barcode: '8904043902186',
      contents: 'Yellow split moong',
    ),
    MasterProduct(
      id: 'p5',
      name: 'Fortune Sunflower Oil',
      brand: 'Fortune',
      category: 'Oil & Ghee',
      packSize: '1 L',
      mrp: 148,
      defaultPrice: 148,
      barcode: '8906007281014',
      contents: 'Refined sunflower oil',
    ),
    MasterProduct(
      id: 'p6',
      name: 'Sunpure Sunflower Oil',
      brand: 'Sunpure',
      category: 'Oil & Ghee',
      packSize: '1 L',
      mrp: 142,
      defaultPrice: 142,
      barcode: '8906010361026',
      contents: 'Refined sunflower oil',
    ),
    MasterProduct(
      id: 'p7',
      name: 'Nandini Milk',
      brand: 'Nandini',
      category: 'Dairy',
      packSize: '500 ml',
      mrp: 24,
      defaultPrice: 24,
      barcode: '8906017930019',
      contents: 'Toned fresh milk',
    ),
    MasterProduct(
      id: 'p8',
      name: 'Amul Butter',
      brand: 'Amul',
      category: 'Dairy',
      packSize: '100 g',
      mrp: 58,
      defaultPrice: 58,
      barcode: '8901262010016',
      contents: 'Pasteurised salted butter',
    ),
    MasterProduct(
      id: 'p9',
      name: 'Tata Salt',
      brand: 'Tata',
      category: 'Spices & Staples',
      packSize: '1 kg',
      mrp: 28,
      defaultPrice: 28,
      barcode: '8901491101837',
      contents: 'Vacuum evaporated iodised salt',
    ),
    MasterProduct(
      id: 'p10',
      name: 'Sugar (Loose)',
      brand: 'Standard',
      category: 'Spices & Staples',
      packSize: '1 kg',
      mrp: 44,
      defaultPrice: 44,
      contents: 'Medium crystal white sugar',
    ),
    MasterProduct(
      id: 'p11',
      name: 'Red Label Tea',
      brand: 'Brooke Bond',
      category: 'Spices & Staples',
      packSize: '250 g',
      mrp: 130,
      defaultPrice: 130,
      barcode: '8901030865237',
      contents: 'Assam leaf tea blend',
    ),
    MasterProduct(
      id: 'p12',
      name: 'Parle-G Gold Biscuits',
      brand: 'Parle',
      category: 'Snacks',
      packSize: '200 g',
      mrp: 30,
      defaultPrice: 30,
      barcode: '8901063010118',
      contents: 'Glucose biscuits',
    ),
  ];

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    final q = query?.trim().toLowerCase() ?? '';
    final filtered = q.isEmpty
        ? seededDemoProducts
        : seededDemoProducts
            .where((p) =>
                p.name.toLowerCase().contains(q) ||
                p.category.toLowerCase().contains(q) ||
                p.brand.toLowerCase().contains(q))
            .toList();

    final slice = filtered.skip(offset).take(limit).toList();
    return CatalogPageResult(
      items: slice,
      totalCount: filtered.length,
      hasMore: offset + slice.length < filtered.length,
      fromLiveSource: false,
    );
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return null;
    for (final item in seededDemoProducts) {
      if (item.barcode == code) return item;
    }
    return null;
  }

  @override
  Future<MasterProduct?> fetchProductById(String productId) async {
    final id = productId.trim();
    if (id.isEmpty) return null;
    for (final item in seededDemoProducts) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<MasterProductImage>> fetchProductImages(
    String masterProductId,
  ) async {
    final product = await fetchProductById(masterProductId);
    return product?.orderedImages ?? const [];
  }

  @override
  Future<MasterProductImage?> fetchPrimaryProductImage(
    String masterProductId,
  ) async {
    final product = await fetchProductById(masterProductId);
    return product?.primaryImage;
  }
}
