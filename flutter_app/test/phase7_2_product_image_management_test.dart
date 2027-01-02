import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchoony/config/supabase_config.dart';
import 'package:purchoony/models/models.dart';
import 'package:purchoony/services/catalog_data_source.dart';
import 'package:purchoony/services/operational_data_source.dart';
import 'package:purchoony/services/product_image_service.dart';
import 'package:purchoony/services/purchoony_repository.dart';
import 'package:purchoony/widgets/product_image_manager.dart';

/// Minimal valid 1x1 JPEG bytes starting with FF D8 FF.
Uint8List _jpegBytes(int seed) {
  return Uint8List.fromList([
    0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46,
    0x49, 0x46, 0x00, 0x01, 0x01, 0x01, 0x00, 0x48,
    0x00, 0x48, 0x00, 0x00, seed & 0xFF, (seed >> 8) & 0xFF,
    0xFF, 0xD9,
  ]);
}

/// Minimal valid PNG header bytes.
Uint8List _pngBytes(int seed) {
  return Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    seed & 0xFF, 0x01, 0x02, 0x03,
  ]);
}

/// Minimal valid WebP RIFF header bytes.
Uint8List _webpBytes(int seed) {
  return Uint8List.fromList([
    0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00,
    0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x20,
    seed & 0xFF, 0x04, 0x05, 0x06,
  ]);
}

class _FakeStorageGateway implements ProductImageStorageGateway {
  @override
  final String bucket = 'product-images';

  final Map<String, Uint8List> storedObjects = {};
  final List<MasterProductImage> dbRows = [];
  final List<String> removedPaths = [];
  int _nextId = 1;

  bool failUpload = false;
  bool failInsert = false;
  bool failRemove = false;
  bool failSetPrimary = false;
  bool failReorder = false;
  bool failDeleteRow = false;
  String? failUploadForFileContaining;
  String? failInsertForUrlContaining;

  @override
  Future<String> uploadObject({
    required String objectPath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (failUpload ||
        (failUploadForFileContaining != null &&
            objectPath.contains(failUploadForFileContaining!))) {
      throw Exception('Network timeout during storage upload');
    }
    storedObjects[objectPath] = bytes;
    return 'https://example.supabase.co/storage/v1/object/public/$bucket/$objectPath';
  }

  @override
  Future<void> removeObject(String objectPath) async {
    if (failRemove) {
      throw Exception('Storage delete failed (503)');
    }
    removedPaths.add(objectPath);
    storedObjects.remove(objectPath);
  }

  @override
  Future<List<MasterProductImage>> fetchImages(String masterProductId) async {
    return MasterProductImage.normalizeList(
      dbRows.where((r) => r.masterProductId == masterProductId),
    );
  }

  @override
  Future<MasterProductImage> insertImageRow({
    required String masterProductId,
    required String imageUrl,
    required int displayOrder,
    required bool isPrimary,
    String? altText,
  }) async {
    if (failInsert ||
        (failInsertForUrlContaining != null &&
            imageUrl.contains(failInsertForUrlContaining!))) {
      throw Exception('DB insert rejected (RLS or constraint)');
    }
    final now = DateTime.utc(2027, 1, 2, 10, _nextId);
    final row = MasterProductImage(
      id: 'img-${_nextId++}',
      masterProductId: masterProductId,
      imageUrl: imageUrl,
      displayOrder: displayOrder,
      isPrimary: isPrimary,
      altText: altText,
      createdAt: now,
      updatedAt: now,
    );
    dbRows.add(row);
    return row;
  }

  @override
  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
  }) async {
    if (failSetPrimary) {
      throw Exception('Primary switch RPC failed');
    }
    for (int i = 0; i < dbRows.length; i++) {
      final row = dbRows[i];
      if (row.masterProductId == masterProductId) {
        dbRows[i] = row.copyWith(isPrimary: row.id == imageId);
      }
    }
    return fetchImages(masterProductId);
  }

  @override
  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
  }) async {
    if (failReorder) {
      throw Exception('Reorder RPC failed');
    }
    for (int order = 0; order < orderedImageIds.length; order++) {
      final idx = dbRows.indexWhere(
        (r) =>
            r.masterProductId == masterProductId &&
            r.id == orderedImageIds[order],
      );
      if (idx != -1) {
        dbRows[idx] = dbRows[idx].copyWith(displayOrder: order);
      }
    }
    return fetchImages(masterProductId);
  }

  @override
  Future<({String deletedImageUrl, bool wasPrimary, String? promotedPrimaryId})>
      deleteImageRow({
    required String masterProductId,
    required String imageId,
  }) async {
    if (failDeleteRow) {
      throw Exception('Delete RPC network error');
    }
    final idx = dbRows.indexWhere(
      (r) => r.masterProductId == masterProductId && r.id == imageId,
    );
    if (idx == -1) {
      throw StateError('Image does not belong to product.');
    }
    final removed = dbRows.removeAt(idx);
    String? promotedId;
    if (removed.isPrimary) {
      final remaining = await fetchImages(masterProductId);
      if (remaining.isNotEmpty) {
        final next = remaining.first;
        final nextIdx = dbRows.indexWhere((r) => r.id == next.id);
        dbRows[nextIdx] = dbRows[nextIdx].copyWith(isPrimary: true);
        promotedId = next.id;
      }
    }
    return (
      deletedImageUrl: removed.imageUrl,
      wasPrimary: removed.isPrimary,
      promotedPrimaryId: promotedId,
    );
  }
}

class _FakePicker implements ProductImagePicker {
  _FakePicker({this.gallery = const [], this.camera});

  List<PickedProductImageFile> gallery;
  PickedProductImageFile? camera;

  @override
  Future<List<PickedProductImageFile>> pickMultipleFromGallery() async => gallery;

  @override
  Future<PickedProductImageFile?> captureFromCamera() async => camera;
}

class _MemoryKvStore implements OperationalKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> readString(String key) async => _data[key];

  @override
  Future<void> writeString(String key, String value) async {
    _data[key] = value;
  }
}

OperationalDataSource _memoryOps() =>
    LocalOperationalDataSource(store: _MemoryKvStore());

class _FakeCatalog implements CatalogDataSource {
  _FakeCatalog(this.items);
  final List<MasterProduct> items;

  @override
  Future<CatalogPageResult> fetchActiveProducts({
    int limit = 20,
    int offset = 0,
    String? query,
  }) async {
    return CatalogPageResult(
      items: items,
      hasMore: false,
      fromLiveSource: true,
      totalCount: items.length,
    );
  }

  @override
  Future<MasterProduct?> findByBarcode(String barcode) async {
    for (final p in items) {
      if (p.barcode == barcode) return p;
    }
    return null;
  }
}

class _FakeAuthDataSource implements AuthDataSource {
  _FakeAuthDataSource({this.mode = AuthMode.supabaseAuth, this.identity});

  @override
  final AuthMode mode;
  final AuthIdentity? identity;

  @override
  AuthIdentity? get currentIdentity => identity;

  @override
  bool get hasActiveSession => identity != null;

  @override
  bool get isSessionExpired => false;

  @override
  Stream<AuthEvent> get authEvents => const Stream<AuthEvent>.empty();

  @override
  Future<AuthIdentity?> restoreSession() async => identity;

  @override
  Future<AuthOperationResult> signUpWithPassword({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String areaColony,
    required UserRole role,
  }) async =>
      const AuthOperationResult(success: true, requiresOtp: true);

  @override
  Future<AuthOperationResult> signInWithPassword({
    required String email,
    required String password,
  }) async =>
      AuthOperationResult(success: true, identity: identity);

  @override
  Future<AuthOperationResult> sendEmailOtp({
    required String email,
    bool shouldCreateUser = true,
    Map<String, dynamic>? data,
  }) async =>
      const AuthOperationResult(success: true, requiresOtp: true);

  @override
  Future<AuthOperationResult> verifyEmailOtp({
    required String email,
    required String code,
    required EmailOtpPurpose purpose,
  }) async =>
      AuthOperationResult(success: true, identity: identity);

  @override
  Future<AuthOperationResult> resendEmailOtp({
    required String email,
    required EmailOtpPurpose purpose,
  }) async =>
      const AuthOperationResult(success: true, requiresOtp: true);

  @override
  Future<AuthOperationResult> sendPasswordReset(String email) async =>
      const AuthOperationResult(success: true, requiresOtp: true);

  @override
  Future<AuthOperationResult> verifyRecoveryOtpAndSetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async =>
      const AuthOperationResult(success: true);

  @override
  Future<AuthOperationResult> updatePassword(String newPassword) async =>
      const AuthOperationResult(success: true);

  @override
  Future<bool> checkIsAdmin() async => false;

  @override
  Future<void> signOut() async {}

  @override
  Future<Map<String, dynamic>?> fetchVerifiedProfile() async => null;

  @override
  Future<void> upsertNonAdminProfile({
    required String fullName,
    required String email,
    required String phone,
    required String areaColony,
    required UserRole role,
    bool emailVerified = true,
  }) async {}

  @override
  void dispose() {}
}

void main() {
  const prodId = '11111111-1111-4111-8111-111111111111';
  const otherProdId = '22222222-2222-4222-8222-222222222222';

  group('Phase 7.2 — Validation, paths & SHA-256 deduplication', () {
    test('computes exact SHA-256 hex digest for empty and "abc"', () {
      expect(
        ProductImageValidator.computeSha256Hex(const []),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        ProductImageValidator.computeSha256Hex('abc'.codeUnits),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('accepts valid JPEG, PNG, and WebP magic bytes and rejects invalid files', () {
      final jpg = ProductImageValidator.validateAndPrepare(
        PickedProductImageFile(name: 'front.jpg', bytes: _jpegBytes(1)),
      );
      expect(jpg.mimeType, 'image/jpeg');
      expect(jpg.extension, 'jpg');

      final png = ProductImageValidator.validateAndPrepare(
        PickedProductImageFile(name: 'back.png', bytes: _pngBytes(2)),
      );
      expect(png.mimeType, 'image/png');
      expect(png.extension, 'png');

      final webp = ProductImageValidator.validateAndPrepare(
        PickedProductImageFile(name: 'side.webp', bytes: _webpBytes(3)),
      );
      expect(webp.mimeType, 'image/webp');
      expect(webp.extension, 'webp');

      expect(
        () => ProductImageValidator.validateAndPrepare(
          PickedProductImageFile(name: 'empty.jpg', bytes: Uint8List(0)),
        ),
        throwsA(isA<ProductImageValidationException>()),
      );

      expect(
        () => ProductImageValidator.validateAndPrepare(
          PickedProductImageFile(
            name: 'fake.jpg',
            bytes: Uint8List.fromList('not an image'.codeUnits),
          ),
        ),
        throwsA(isA<ProductImageValidationException>()),
      );

      expect(
        () => ProductImageValidator.validateAndPrepare(
          PickedProductImageFile(
            name: 'script.exe',
            bytes: _jpegBytes(4),
          ),
        ),
        throwsA(isA<ProductImageValidationException>()),
      );

      final oversized = Uint8List(SupabaseConfig.maxProductImageBytes + 1);
      oversized[0] = 0xFF;
      oversized[1] = 0xD8;
      oversized[2] = 0xFF;
      expect(
        () => ProductImageValidator.validateAndPrepare(
          PickedProductImageFile(name: 'huge.jpg', bytes: oversized),
        ),
        throwsA(isA<ProductImageValidationException>()),
      );
    });

    test('builds predictable paths and strictly guards cross-product/traversal deletes', () {
      final path = ProductImageValidator.buildStorageObjectPath(
        masterProductId: prodId,
        sha256Hex: 'abcdef0123456789abcdef',
        extension: 'jpg',
        sequence: 2,
        timestamp: DateTime.fromMillisecondsSinceEpoch(1735780000000, isUtc: true),
      );
      expect(path, '$prodId/1735780000000_2_abcdef012345.jpg');

      // Managed URL for same product extracts cleanly.
      final sameUrl =
          'https://bddhcxathvqkucyzrxmi.supabase.co/storage/v1/object/public/product-images/$path';
      expect(
        ProductImageValidator.extractManagedStorageObjectPath(
          sameUrl,
          expectedProductId: prodId,
          bucket: 'product-images',
        ),
        path,
      );

      // URL owned by ANOTHER product must return null (never delete!).
      final otherUrl =
          'https://bddhcxathvqkucyzrxmi.supabase.co/storage/v1/object/public/product-images/$otherProdId/1735780000000_0_abcdef012345.jpg';
      expect(
        ProductImageValidator.extractManagedStorageObjectPath(
          otherUrl,
          expectedProductId: prodId,
          bucket: 'product-images',
        ),
        isNull,
      );

      // Path traversal must return null.
      final traversalUrl =
          'https://bddhcxathvqkucyzrxmi.supabase.co/storage/v1/object/public/product-images/$prodId/../$otherProdId/secret.jpg';
      expect(
        ProductImageValidator.extractManagedStorageObjectPath(
          traversalUrl,
          expectedProductId: prodId,
          bucket: 'product-images',
        ),
        isNull,
      );

      // External CDN URL must return null.
      expect(
        ProductImageValidator.extractManagedStorageObjectPath(
          'https://cdn.example.com/product/front.jpg',
          expectedProductId: prodId,
          bucket: 'product-images',
        ),
        isNull,
      );
    });
  });

  group('Phase 7.2 — SupabaseProductImageManagerService lifecycle & resilience', () {
    test('uploads single and multiple images with progress and duplicate prevention', () async {
      final gw = _FakeStorageGateway();
      final service = SupabaseProductImageManagerService(gateway: gw);
      final progressUpdates = <ProductImageUploadProgress>[];

      // Upload 1 image
      final single = await service.uploadImages(
        masterProductId: prodId,
        files: [PickedProductImageFile(name: 'first.jpg', bytes: _jpegBytes(10))],
        existingImages: const [],
        altText: 'Tata Salt',
        onProgress: progressUpdates.add,
      );
      expect(single.uploadedCount, 1);
      expect(single.failedCount, 0);
      expect(single.updatedGallery.first.isPrimary, isTrue);
      expect(gw.storedObjects.length, 1);
      expect(progressUpdates.isNotEmpty, isTrue);

      // Upload multiple images including 1 duplicate of first.jpg and 1 duplicate in-batch
      final multi = await service.uploadImages(
        masterProductId: prodId,
        files: [
          PickedProductImageFile(name: 'first_again.jpg', bytes: _jpegBytes(10)),
          PickedProductImageFile(name: 'second.png', bytes: _pngBytes(20)),
          PickedProductImageFile(name: 'third.webp', bytes: _webpBytes(30)),
          PickedProductImageFile(name: 'third_dup.webp', bytes: _webpBytes(30)),
        ],
        existingImages: single.updatedGallery,
        altText: 'Tata Salt',
      );
      expect(multi.uploadedCount, 2);
      expect(multi.duplicateCount, 2);
      expect(multi.failedCount, 0);
      expect(multi.updatedGallery.length, 3);
      expect(multi.updatedGallery.where((i) => i.isPrimary).length, 1);
    });

    test('sets primary image and reorders deterministically', () async {
      final gw = _FakeStorageGateway();
      final service = SupabaseProductImageManagerService(gateway: gw);
      final uploaded = await service.uploadImages(
        masterProductId: prodId,
        files: [
          PickedProductImageFile(name: 'a.jpg', bytes: _jpegBytes(1)),
          PickedProductImageFile(name: 'b.jpg', bytes: _jpegBytes(2)),
          PickedProductImageFile(name: 'c.jpg', bytes: _jpegBytes(3)),
        ],
        existingImages: const [],
      );

      final imgA = uploaded.updatedGallery[0];
      final imgB = uploaded.updatedGallery[1];
      final imgC = uploaded.updatedGallery[2];

      final afterPrimary = await service.setPrimaryImage(
        masterProductId: prodId,
        imageId: imgC.id,
        existingImages: uploaded.updatedGallery,
      );
      expect(afterPrimary.where((i) => i.isPrimary).single.id, imgC.id);

      final reordered = await service.reorderImages(
        masterProductId: prodId,
        orderedImageIds: [imgC.id, imgA.id, imgB.id],
        existingImages: afterPrimary,
      );
      expect(reordered.map((i) => i.id).toList(), [imgC.id, imgA.id, imgB.id]);
      expect(reordered.map((i) => i.displayOrder).toList(), [0, 1, 2]);
    });

    test('deletes secondary image and deletes primary image with promotion', () async {
      final gw = _FakeStorageGateway();
      final service = SupabaseProductImageManagerService(gateway: gw);
      final uploaded = await service.uploadImages(
        masterProductId: prodId,
        files: [
          PickedProductImageFile(name: 'a.jpg', bytes: _jpegBytes(11)),
          PickedProductImageFile(name: 'b.jpg', bytes: _jpegBytes(22)),
          PickedProductImageFile(name: 'c.jpg', bytes: _jpegBytes(33)),
        ],
        existingImages: const [],
      );

      final first = uploaded.updatedGallery[0]; // primary
      final second = uploaded.updatedGallery[1];
      final third = uploaded.updatedGallery[2];

      // Delete secondary
      final delSecondary = await service.deleteImage(
        masterProductId: prodId,
        imageId: second.id,
        existingImages: uploaded.updatedGallery,
      );
      expect(delSecondary.storageObjectRemoved, isTrue);
      expect(delSecondary.promotedPrimaryImageId, isNull);
      expect(delSecondary.updatedGallery.map((i) => i.id).toList(), [first.id, third.id]);

      // Delete primary -> third promoted
      final delPrimary = await service.deleteImage(
        masterProductId: prodId,
        imageId: first.id,
        existingImages: delSecondary.updatedGallery,
      );
      expect(delPrimary.storageObjectRemoved, isTrue);
      expect(delPrimary.promotedPrimaryImageId, third.id);
      expect(delPrimary.updatedGallery.single.isPrimary, isTrue);
      expect(gw.storedObjects.length, 1);
    });

    test('cleans up orphaned storage object if DB insert fails after upload', () async {
      final gw = _FakeStorageGateway()..failInsert = true;
      final service = SupabaseProductImageManagerService(gateway: gw);

      final result = await service.uploadImages(
        masterProductId: prodId,
        files: [PickedProductImageFile(name: 'orphan.jpg', bytes: _jpegBytes(55))],
        existingImages: const [],
      );
      expect(result.uploadedCount, 0);
      expect(result.failedCount, 1);
      expect(result.results.single.orphanCleanupAttempted, isTrue);
      expect(result.results.single.orphanCleanupSucceeded, isTrue);
      expect(gw.storedObjects, isEmpty);
      expect(gw.removedPaths.length, 1);
    });

    test('handles upload failure and storage cleanup failure gracefully', () async {
      final gw = _FakeStorageGateway()..failUpload = true;
      final service = SupabaseProductImageManagerService(gateway: gw);

      final failedUpload = await service.uploadImages(
        masterProductId: prodId,
        files: [PickedProductImageFile(name: 'net_fail.jpg', bytes: _jpegBytes(77))],
        existingImages: const [],
      );
      expect(failedUpload.failedCount, 1);
      expect(failedUpload.results.single.errorMessage, contains('Network timeout'));

      // Successful upload followed by delete where storage removal fails
      gw.failUpload = false;
      final ok = await service.uploadImages(
        masterProductId: prodId,
        files: [PickedProductImageFile(name: 'ok.jpg', bytes: _jpegBytes(88))],
        existingImages: const [],
      );
      gw.failRemove = true;
      final del = await service.deleteImage(
        masterProductId: prodId,
        imageId: ok.updatedGallery.single.id,
        existingImages: ok.updatedGallery,
      );
      expect(del.storageCleanupFailed, isTrue);
      expect(del.warningMessage, isNotNull);
      expect(del.updatedGallery, isEmpty);
    });
  });

  group('Phase 7.2 — Repository authorization, demo mode & compatibility', () {
    test('blocks customers and shopkeepers in Supabase Auth mode', () async {
      final product = const MasterProduct(
        id: prodId,
        name: 'Tata Salt',
        brand: 'Tata',
        category: 'Staples',
        packSize: '1 kg',
        mrp: 28,
        imageUrl: 'https://cdn.example.com/legacy-salt.jpg',
        isLiveCatalogItem: true,
      );
      final gw = _FakeStorageGateway();
      final repo = PurchoonyRepository(
        authMode: AuthMode.supabaseAuth,
        authDataSource: _FakeAuthDataSource(mode: AuthMode.supabaseAuth),
        catalogDataSource: _FakeCatalog([product]),
        operationalDataSource: _memoryOps(),
        productImageManagerService: SupabaseProductImageManagerService(gateway: gw),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      await repo.loadLiveCatalog(reset: true);

      // Shopkeeper (non-admin) must be denied.
      repo.currentAccount = AuthAccount(
        id: 'shop-owner-1',
        fullName: 'Shop Owner',
        email: 'owner@example.com',
        phone: '9876543210',
        areaColony: 'Indiranagar',
        role: UserRole.shopkeeper,
        appRole: AppUserRole.shopkeeper,
        authSource: AccountAuthSource.supabaseAuth,
        emailVerified: true,
        isBackendVerifiedAdmin: false,
      );
      expect(repo.canManageMasterProductImages, isFalse);
      await expectLater(
        () => repo.uploadProductImages(
          prodId,
          [PickedProductImageFile(name: 'hack.jpg', bytes: _jpegBytes(9))],
        ),
        throwsA(isA<ProductImageUnauthorizedException>()),
      );
      expect(gw.storedObjects, isEmpty);

      // Backend-verified admin is allowed; shop prices and legacy imageUrl stay preserved.
      repo.currentAccount = AuthAccount(
        id: 'admin-1',
        fullName: 'Verified Admin',
        email: 'admin@example.com',
        phone: '9876543211',
        areaColony: 'Bengaluru',
        role: UserRole.customer,
        appRole: AppUserRole.admin,
        authSource: AccountAuthSource.supabaseAuth,
        emailVerified: true,
        isBackendVerifiedAdmin: true,
      );
      expect(repo.canManageMasterProductImages, isTrue);

      final shopId = repo.shops.first.id;
      repo.updateStockItem(shopId: shopId, productId: prodId, price: 25);

      final res = await repo.uploadProductImages(
        prodId,
        [PickedProductImageFile(name: 'cover.jpg', bytes: _jpegBytes(99))],
      );
      expect(res.uploadedCount, 1);
      final updatedProduct = repo.masterProducts.firstWhere((p) => p.id == prodId);
      expect(updatedProduct.imageUrl, 'https://cdn.example.com/legacy-salt.jpg');
      final invItem =
          repo.inventoryForShop(shopId).firstWhere((i) => i.product.id == prodId);
      expect(invItem.price, 25);
    });

    test('local demo mode supports add, primary, reorder, and delete in memory', () async {
      final repo = PurchoonyRepository(
        authMode: AuthMode.localDemo,
        allowLocalDemoAuth: true,
        operationalDataSource: _memoryOps(),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      repo.currentAccount = AuthAccount(
        id: 'demo-admin',
        fullName: 'Demo Admin',
        email: 'admin@demo.local',
        phone: '9999999999',
        areaColony: 'Demo',
        role: UserRole.customer,
        appRole: AppUserRole.admin,
        authSource: AccountAuthSource.localDemo,
        emailVerified: true,
      );

      final productId = repo.masterProducts.first.id;
      expect(repo.isProductImageDemoMode, isTrue);

      final upload = await repo.uploadProductImages(productId, [
        PickedProductImageFile(name: 'demo1.jpg', bytes: _jpegBytes(41)),
        PickedProductImageFile(name: 'demo2.png', bytes: _pngBytes(42)),
      ]);
      expect(upload.isLocalDemo, isTrue);
      expect(upload.uploadedCount, 2);
      final firstRef = upload.updatedGallery.first.imageUrl;
      expect(repo.localPreviewBytesForImage(firstRef), isNotNull);

      final secondId = upload.updatedGallery[1].id;
      final afterPrimary = await repo.setPrimaryProductImage(productId, secondId);
      expect(afterPrimary.where((i) => i.isPrimary).single.id, secondId);

      final reordered = await repo.reorderProductImages(
        productId,
        [secondId, upload.updatedGallery[0].id],
      );
      expect(reordered.first.id, secondId);

      final deleted = await repo.deleteProductImage(productId, secondId);
      expect(deleted.promotedPrimaryImageId, upload.updatedGallery[0].id);
    });
  });

  group('Phase 7.2 — ProductImageManagerView widget tests', () {
    testWidgets('shows unauthorized lock screen when opened by non-admin', (tester) async {
      final repo = PurchoonyRepository(
        authMode: AuthMode.localDemo,
        allowLocalDemoAuth: true,
        operationalDataSource: _memoryOps(),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      repo.currentAccount = AuthAccount(
        id: 'cust-1',
        fullName: 'Customer',
        email: 'c@example.com',
        phone: '9876543210',
        areaColony: 'Demo',
        role: UserRole.customer,
        appRole: AppUserRole.customer,
        authSource: AccountAuthSource.localDemo,
        emailVerified: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductImageManagerView(
              repo: repo,
              productId: repo.masterProducts.first.id,
              picker: _FakePicker(),
            ),
          ),
        ),
      );
      expect(find.text('Admin access required'), findsOneWidget);
    });

    testWidgets('shows demo banner, empty gallery state, and gallery upload flow', (tester) async {
      final repo = PurchoonyRepository(
        authMode: AuthMode.localDemo,
        allowLocalDemoAuth: true,
        operationalDataSource: _memoryOps(),
        autoLoadLiveCatalog: false,
      );
      await repo.initialize();
      repo.currentAccount = AuthAccount(
        id: 'demo-admin',
        fullName: 'Demo Admin',
        email: 'admin@demo.local',
        phone: '9999999999',
        areaColony: 'Demo',
        role: UserRole.customer,
        appRole: AppUserRole.admin,
        authSource: AccountAuthSource.localDemo,
        emailVerified: true,
      );

      final fakePicker = _FakePicker(
        gallery: [PickedProductImageFile(name: 'front.jpg', bytes: _jpegBytes(101))],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProductImageManagerView(
              repo: repo,
              productId: repo.masterProducts.first.id,
              picker: fakePicker,
            ),
          ),
        ),
      );

      expect(find.textContaining('Local demo mode'), findsOneWidget);
      expect(find.text('No gallery photos yet'), findsOneWidget);

      await tester.tap(find.text('Gallery'));
      await tester.pumpAndSettle();
      expect(find.text('Selected Previews (1)'), findsOneWidget);

      await tester.tap(find.text('Add 1 Demo Preview(s)'));
      await tester.pumpAndSettle();
      expect(find.text('PRIMARY'), findsOneWidget);
      expect(find.text('Product Gallery (1)'), findsOneWidget);
    });
  });
}
