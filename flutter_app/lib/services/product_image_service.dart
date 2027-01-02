import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';

/// Thrown when a non-admin caller attempts to upload, reorder, switch primary,
/// or delete master product images.
class ProductImageUnauthorizedException implements Exception {
  ProductImageUnauthorizedException([
    this.message = 'Admin authorization is required to manage master product images.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when a selected file fails type, size, or safety validation.
class ProductImageValidationException implements Exception {
  ProductImageValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Raw image picked from the device gallery or camera (or injected in tests).
class PickedProductImageFile {
  const PickedProductImageFile({
    required this.name,
    required this.bytes,
    this.mimeType,
  });

  final String name;
  final Uint8List bytes;
  final String? mimeType;
}

/// Validated image ready to upload to Supabase Storage (or demo preview).
class PreparedProductImage {
  const PreparedProductImage({
    required this.originalName,
    required this.bytes,
    required this.mimeType,
    required this.extension,
    required this.sha256Hex,
  });

  final String originalName;
  final Uint8List bytes;
  final String mimeType;
  final String extension;
  final String sha256Hex;

  int get sizeBytes => bytes.length;
}

/// Describes upload progress for a single item within a multi-image batch.
class ProductImageUploadProgress {
  const ProductImageUploadProgress({
    required this.currentIndex,
    required this.totalCount,
    required this.fileName,
    required this.statusMessage,
  });

  /// 1-based index of the file currently being processed.
  final int currentIndex;
  final int totalCount;
  final String fileName;
  final String statusMessage;

  double get fraction => totalCount <= 0 ? 0 : currentIndex / totalCount;
}

class ProductImageUploadItemResult {
  const ProductImageUploadItemResult({
    required this.fileName,
    required this.succeeded,
    this.image,
    this.storagePath,
    this.errorMessage,
    this.skippedDuplicate = false,
    this.orphanCleanupAttempted = false,
    this.orphanCleanupSucceeded = false,
  });

  final String fileName;
  final bool succeeded;
  final MasterProductImage? image;
  final String? storagePath;
  final String? errorMessage;
  final bool skippedDuplicate;
  final bool orphanCleanupAttempted;
  final bool orphanCleanupSucceeded;
}

class ProductImageBatchUploadResult {
  const ProductImageBatchUploadResult({
    required this.results,
    required this.updatedGallery,
    required this.isLocalDemo,
  });

  final List<ProductImageUploadItemResult> results;
  final List<MasterProductImage> updatedGallery;
  final bool isLocalDemo;

  int get uploadedCount => results.where((r) => r.succeeded).length;
  int get duplicateCount => results.where((r) => r.skippedDuplicate).length;
  int get failedCount =>
      results.where((r) => !r.succeeded && !r.skippedDuplicate).length;

  bool get hasAnySuccess => uploadedCount > 0;
  bool get hasAnyFailure => failedCount > 0;
}

class ProductImageDeleteResult {
  const ProductImageDeleteResult({
    required this.deletedImageId,
    required this.updatedGallery,
    this.promotedPrimaryImageId,
    this.storageObjectRemoved = false,
    this.storageCleanupFailed = false,
    this.warningMessage,
    this.isLocalDemo = false,
  });

  final String deletedImageId;
  final List<MasterProductImage> updatedGallery;
  final String? promotedPrimaryImageId;
  final bool storageObjectRemoved;
  final bool storageCleanupFailed;
  final String? warningMessage;
  final bool isLocalDemo;
}

/// Validates file size, magic bytes, extension, and computes a deterministic
/// SHA-256 content fingerprint (pure Dart, zero extra dependencies).
class ProductImageValidator {
  ProductImageValidator._();

  static const Set<String> _allowedExtensions = <String>{'jpg', 'jpeg', 'png', 'webp'};

  /// Sniffs actual image format from file header magic bytes.
  static ({String mimeType, String extension})? detectFormatFromBytes(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return (mimeType: 'image/jpeg', extension: 'jpg');
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return (mimeType: 'image/png', extension: 'png');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 && // R
        bytes[1] == 0x49 && // I
        bytes[2] == 0x46 && // F
        bytes[3] == 0x46 && // F
        bytes[8] == 0x57 && // W
        bytes[9] == 0x45 && // E
        bytes[10] == 0x42 && // B
        bytes[11] == 0x50) { // P
      return (mimeType: 'image/webp', extension: 'webp');
    }
    return null;
  }

  static String? _extensionFromName(String fileName) {
    final trimmed = fileName.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot < 0 || dot == trimmed.length - 1) return null;
    final ext = trimmed.substring(dot + 1).toLowerCase();
    return ext == 'jpeg' ? 'jpg' : ext;
  }

  static String _normalizeMime(String? mime) {
    final lower = (mime ?? '').trim().toLowerCase();
    if (lower == 'image/jpg') return 'image/jpeg';
    return lower;
  }

  /// Validates and prepares a picked image file for upload.
  static PreparedProductImage validateAndPrepare(
    PickedProductImageFile file, {
    int maxBytes = SupabaseConfig.maxProductImageBytes,
  }) {
    final safeName = file.name.trim().isEmpty ? 'image.jpg' : file.name.trim();
    if (file.bytes.isEmpty) {
      throw ProductImageValidationException('$safeName is empty.');
    }
    if (file.bytes.length > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).toStringAsFixed(1);
      final actualMb = (file.bytes.length / (1024 * 1024)).toStringAsFixed(1);
      throw ProductImageValidationException(
        '$safeName ($actualMb MB) exceeds the $maxMb MB limit.',
      );
    }

    final detected = detectFormatFromBytes(file.bytes);
    if (detected == null) {
      throw ProductImageValidationException(
        '$safeName is not a valid JPEG, PNG, or WebP image.',
      );
    }

    final declaredMime = _normalizeMime(file.mimeType);
    if (declaredMime.isNotEmpty &&
        !SupabaseConfig.allowedProductImageMimeTypes.contains(declaredMime)) {
      throw ProductImageValidationException(
        '$safeName has unsupported content type "$declaredMime".',
      );
    }

    final ext = _extensionFromName(safeName);
    if (ext != null && !_allowedExtensions.contains(ext)) {
      throw ProductImageValidationException(
        '$safeName has unsupported file extension ".$ext". Use JPG, PNG, or WebP.',
      );
    }

    final hash = computeSha256Hex(file.bytes);
    return PreparedProductImage(
      originalName: safeName,
      bytes: file.bytes,
      mimeType: detected.mimeType,
      extension: detected.extension,
      sha256Hex: hash,
    );
  }

  /// Validates that a product ID is safe for use as a storage folder segment.
  static String sanitizeProductFolder(String masterProductId) {
    final trimmed = masterProductId.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('/') ||
        trimmed.contains('\\') ||
        trimmed.contains('..') ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(trimmed)) {
      throw ProductImageValidationException(
        'Invalid product identifier for storage path.',
      );
    }
    return trimmed;
  }

  /// Builds predictable storage path inside bucket `product-images`:
  /// `{master_product_id}/{timestamp_ms}_{seq}_{hash12}.{ext}`.
  static String buildStorageObjectPath({
    required String masterProductId,
    required String sha256Hex,
    required String extension,
    required int sequence,
    DateTime? timestamp,
  }) {
    final folder = sanitizeProductFolder(masterProductId);
    final safeExt = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final normalizedExt = safeExt == 'jpeg' ? 'jpg' : safeExt;
    if (!_allowedExtensions.contains(normalizedExt)) {
      throw ProductImageValidationException('Unsupported image extension.');
    }
    final ts = (timestamp ?? DateTime.now().toUtc()).millisecondsSinceEpoch;
    final shortHash = sha256Hex.length >= 12 ? sha256Hex.substring(0, 12) : sha256Hex;
    return '$folder/${ts}_${sequence}_$shortHash.$normalizedExt';
  }

  /// Extracts a managed object path ONLY when [imageUrl] belongs to [bucket]
  /// AND strictly starts with `{expectedProductId}/` (with no traversal).
  /// Returns `null` for external CDN URLs or paths owned by another product.
  static String? extractManagedStorageObjectPath(
    String imageUrl, {
    required String expectedProductId,
    String bucket = SupabaseConfig.productImagesBucket,
  }) {
    final trimmed = imageUrl.trim();
    if (trimmed.isEmpty || expectedProductId.trim().isEmpty) return null;
    final folder = expectedProductId.trim();
    if (folder.contains('/') || folder.contains('\\') || folder.contains('..')) {
      return null;
    }

    String? candidate;
    final lower = trimmed.toLowerCase();
    final bucketLower = bucket.toLowerCase();

    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null) return null;
      final segments = uri.pathSegments;
      // Match Supabase Storage public/authenticated/sign URL formats:
      // /storage/v1/object/{public|authenticated|sign}/{bucket}/{folder}/{file}
      final objectIdx = segments.indexOf('object');
      if (objectIdx != -1 && segments.length > objectIdx + 3) {
        final mode = segments[objectIdx + 1].toLowerCase();
        final urlBucket = segments[objectIdx + 2].toLowerCase();
        if ((mode == 'public' || mode == 'authenticated' || mode == 'sign') &&
            urlBucket == bucketLower) {
          candidate = segments.sublist(objectIdx + 3).join('/');
        }
      }
    } else if (lower.startsWith('demo-local://$bucketLower/')) {
      candidate = trimmed.substring('demo-local://$bucket/'.length);
    } else if (trimmed.startsWith('$bucket/')) {
      candidate = trimmed.substring(bucket.length + 1);
    } else if (trimmed.startsWith('$folder/')) {
      candidate = trimmed;
    }

    if (candidate == null || candidate.isEmpty) return null;
    String decoded;
    try {
      decoded = Uri.decodeComponent(candidate);
    } catch (_) {
      return null;
    }
    if (decoded.contains('\\') ||
        decoded.contains('..') ||
        decoded.startsWith('/')) {
      return null;
    }
    if (!decoded.startsWith('$folder/')) return null;
    final remainder = decoded.substring(folder.length + 1);
    if (remainder.isEmpty) return null;
    return decoded;
  }

  /// Extracts a short hash fingerprint from our predictable filename pattern
  /// `{ts}_{seq}_{hash12}.{ext}` so duplicate uploads can be detected across
  /// sessions without adding extra database columns.
  static String? extractHashPrefixFromReference(String imageUrl) {
    final match = RegExp(r'/\d+_\d+_([a-f0-9]{12})\.(jpg|jpeg|png|webp)(?:\?|$)', caseSensitive: false)
        .firstMatch(imageUrl);
    return match?.group(1)?.toLowerCase();
  }

  /// Pure-Dart FIPS 180-4 SHA-256 hex digest (no external crypto dependency).
  static String computeSha256Hex(List<int> data) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    int h0 = 0x6a09e667;
    int h1 = 0xbb67ae85;
    int h2 = 0x3c6ef372;
    int h3 = 0xa54ff53a;
    int h4 = 0x510e527f;
    int h5 = 0x9b05688c;
    int h6 = 0x1f83d9ab;
    int h7 = 0x5be0cd19;

    int rotr(int x, int n) =>
        ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

    final bitLen = data.length * 8;
    final padLen = ((56 - ((data.length + 1) % 64)) + 64) % 64;
    final totalLen = data.length + 1 + padLen + 8;
    final padded = Uint8List(totalLen);
    padded.setRange(0, data.length, data);
    padded[data.length] = 0x80;
    final bd = ByteData.sublistView(padded);
    bd.setUint32(totalLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
    bd.setUint32(totalLen - 4, bitLen & 0xffffffff, Endian.big);

    final w = List<int>.filled(64, 0);
    for (int offset = 0; offset < totalLen; offset += 64) {
      for (int i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4, Endian.big);
      }
      for (int i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ ((w[i - 15] & 0xffffffff) >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ ((w[i - 2] & 0xffffffff) >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h0;
      int b = h1;
      int c = h2;
      int d = h3;
      int e = h4;
      int f = h5;
      int g = h6;
      int h = h7;

      for (int i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final buf = StringBuffer();
    for (final v in [h0, h1, h2, h3, h4, h5, h6, h7]) {
      buf.write(v.toRadixString(16).padLeft(8, '0'));
    }
    return buf.toString();
  }
}

/// Abstract picker so widgets and services remain testable without device channels.
abstract class ProductImagePicker {
  Future<List<PickedProductImageFile>> pickMultipleFromGallery();
  Future<PickedProductImageFile?> captureFromCamera();
}

/// Device implementation powered by `image_picker` (Android Photo Picker / iOS / Web).
class DeviceProductImagePicker implements ProductImagePicker {
  DeviceProductImagePicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<PickedProductImageFile>> pickMultipleFromGallery() async {
    final files = await _picker.pickMultiImage(imageQuality: 90);
    final results = <PickedProductImageFile>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      results.add(
        PickedProductImageFile(
          name: file.name,
          bytes: bytes,
          mimeType: file.mimeType,
        ),
      );
    }
    return results;
  }

  @override
  Future<PickedProductImageFile?> captureFromCamera() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return PickedProductImageFile(
      name: file.name,
      bytes: bytes,
      mimeType: file.mimeType,
    );
  }
}

/// Low-level gateway abstracting Supabase Storage + `master_product_images` writes.
abstract class ProductImageStorageGateway {
  String get bucket;

  Future<String> uploadObject({
    required String objectPath,
    required Uint8List bytes,
    required String contentType,
  });

  Future<void> removeObject(String objectPath);

  Future<List<MasterProductImage>> fetchImages(String masterProductId);

  Future<MasterProductImage> insertImageRow({
    required String masterProductId,
    required String imageUrl,
    required int displayOrder,
    required bool isPrimary,
    String? altText,
  });

  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
  });

  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
  });

  Future<({String deletedImageUrl, bool wasPrimary, String? promotedPrimaryId})>
      deleteImageRow({
    required String masterProductId,
    required String imageId,
  });
}

/// Production gateway backed by Supabase Storage bucket `product-images`,
/// `public.master_product_images`, and Phase 7.2 atomic RPCs.
class SupabaseProductImageStorageGateway implements ProductImageStorageGateway {
  SupabaseProductImageStorageGateway({
    SupabaseClient? client,
    String? bucket,
  })  : _clientOverride = client,
        bucket = bucket ?? SupabaseConfig.productImagesBucket;

  final SupabaseClient? _clientOverride;

  @override
  final String bucket;

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static const String _columns =
      'id,master_product_id,image_url,display_order,is_primary,alt_text,'
      'created_at,updated_at';

  bool _isMissingRpcError(Object error, String rpcName) {
    final lower = error.toString().toLowerCase();
    return lower.contains(rpcName.toLowerCase()) &&
        (lower.contains('could not find the function') ||
            lower.contains('does not exist') ||
            lower.contains('pgrst202'));
  }

  @override
  Future<String> uploadObject({
    required String objectPath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    await _client.storage.from(bucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
            cacheControl: '31536000',
          ),
        );
    return _client.storage.from(bucket).getPublicUrl(objectPath);
  }

  @override
  Future<void> removeObject(String objectPath) async {
    await _client.storage.from(bucket).remove([objectPath]);
  }

  @override
  Future<List<MasterProductImage>> fetchImages(String masterProductId) async {
    final rows = await _client
        .from('master_product_images')
        .select(_columns)
        .eq('master_product_id', masterProductId)
        .order('display_order', ascending: true)
        .order('is_primary', ascending: false)
        .order('created_at', ascending: true)
        .order('id', ascending: true);
    return MasterProductImage.parseSupabaseList(
      rows,
      fallbackProductId: masterProductId,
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
    final row = await _client
        .from('master_product_images')
        .insert({
          'master_product_id': masterProductId,
          'image_url': imageUrl,
          'display_order': displayOrder,
          'is_primary': isPrimary,
          'alt_text': (altText ?? '').trim().isEmpty ? null : altText!.trim(),
        })
        .select(_columns)
        .single();
    final parsed = MasterProductImage.fromSupabaseJson(
      Map<String, dynamic>.from(row),
      fallbackProductId: masterProductId,
    );
    if (parsed == null) {
      throw StateError('Inserted image row returned an invalid image_url.');
    }
    return parsed;
  }

  @override
  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
  }) async {
    try {
      final rows = await _client.rpc(
        'set_primary_master_product_image',
        params: {
          'p_master_product_id': masterProductId,
          'p_image_id': imageId,
        },
      );
      if (rows is List) {
        return MasterProductImage.parseSupabaseList(
          rows,
          fallbackProductId: masterProductId,
        );
      }
      return fetchImages(masterProductId);
    } catch (e) {
      if (!_isMissingRpcError(e, 'set_primary_master_product_image')) rethrow;
      // Guarded fallback when Phase 7.2 RPC has not been installed yet:
      // remember previous primary and restore it if promoting the new one fails.
      final current = await fetchImages(masterProductId);
      final targetExists = current.any((i) => i.id == imageId);
      if (!targetExists) {
        throw StateError('Selected image does not belong to this product.');
      }
      final prevPrimary = current.where((i) => i.isPrimary).toList();
      if (prevPrimary.length == 1 && prevPrimary.first.id == imageId) {
        return current;
      }
      for (final prev in prevPrimary) {
        await _client
            .from('master_product_images')
            .update({'is_primary': false})
            .eq('id', prev.id)
            .eq('master_product_id', masterProductId);
      }
      try {
        await _client
            .from('master_product_images')
            .update({'is_primary': true})
            .eq('id', imageId)
            .eq('master_product_id', masterProductId);
      } catch (promoteError) {
        if (prevPrimary.isNotEmpty) {
          try {
            await _client
                .from('master_product_images')
                .update({'is_primary': true})
                .eq('id', prevPrimary.first.id)
                .eq('master_product_id', masterProductId);
          } catch (_) {
            // Best-effort rollback only; rethrow original error.
          }
        }
        rethrow;
      }
      return fetchImages(masterProductId);
    }
  }

  @override
  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
  }) async {
    try {
      final rows = await _client.rpc(
        'reorder_master_product_images',
        params: {
          'p_master_product_id': masterProductId,
          'p_ordered_image_ids': orderedImageIds,
        },
      );
      if (rows is List) {
        return MasterProductImage.parseSupabaseList(
          rows,
          fallbackProductId: masterProductId,
        );
      }
      return fetchImages(masterProductId);
    } catch (e) {
      if (!_isMissingRpcError(e, 'reorder_master_product_images')) rethrow;
      final previous = await fetchImages(masterProductId);
      final validIds = previous.map((i) => i.id).toSet();
      for (final id in orderedImageIds) {
        if (!validIds.contains(id)) {
          throw StateError('One or more image IDs do not belong to this product.');
        }
      }
      try {
        for (int i = 0; i < orderedImageIds.length; i++) {
          await _client
              .from('master_product_images')
              .update({'display_order': i})
              .eq('id', orderedImageIds[i])
              .eq('master_product_id', masterProductId);
        }
      } catch (_) {
        for (final prev in previous) {
          try {
            await _client
                .from('master_product_images')
                .update({'display_order': prev.displayOrder})
                .eq('id', prev.id)
                .eq('master_product_id', masterProductId);
          } catch (_) {
            // Best-effort rollback.
          }
        }
        rethrow;
      }
      return fetchImages(masterProductId);
    }
  }

  @override
  Future<({String deletedImageUrl, bool wasPrimary, String? promotedPrimaryId})>
      deleteImageRow({
    required String masterProductId,
    required String imageId,
  }) async {
    try {
      final rows = await _client.rpc(
        'delete_master_product_image_safe',
        params: {
          'p_master_product_id': masterProductId,
          'p_image_id': imageId,
        },
      );
      if (rows is List && rows.isNotEmpty) {
        final row = Map<String, dynamic>.from(rows.first as Map);
        return (
          deletedImageUrl: '${row['deleted_image_url'] ?? ''}',
          wasPrimary: row['was_primary'] as bool? ?? false,
          promotedPrimaryId: row['promoted_primary_id'] as String?,
        );
      }
      throw StateError('Image deletion RPC returned no result.');
    } catch (e) {
      if (!_isMissingRpcError(e, 'delete_master_product_image_safe')) rethrow;
      final current = await fetchImages(masterProductId);
      final targetIdx = current.indexWhere((i) => i.id == imageId);
      if (targetIdx == -1) {
        throw StateError('Image does not belong to this product.');
      }
      final target = current[targetIdx];
      await _client
          .from('master_product_images')
          .delete()
          .eq('id', imageId)
          .eq('master_product_id', masterProductId);

      String? promotedId;
      if (target.isPrimary) {
        final remaining = current.where((i) => i.id != imageId).toList();
        if (remaining.isNotEmpty) {
          final nextPrimary = remaining.first;
          await _client
              .from('master_product_images')
              .update({'is_primary': true})
              .eq('id', nextPrimary.id)
              .eq('master_product_id', masterProductId);
          promotedId = nextPrimary.id;
        }
      }
      return (
        deletedImageUrl: target.imageUrl,
        wasPrimary: target.isPrimary,
        promotedPrimaryId: promotedId,
      );
    }
  }
}

/// High-level contract consumed by `PurchoonyRepository`.
abstract class ProductImageManagerService {
  bool get isLocalDemo;

  Uint8List? previewBytesForReference(String imageUrl);

  Future<ProductImageBatchUploadResult> uploadImages({
    required String masterProductId,
    required List<PickedProductImageFile> files,
    required List<MasterProductImage> existingImages,
    String? altText,
    void Function(ProductImageUploadProgress progress)? onProgress,
  });

  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  });

  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
    required List<MasterProductImage> existingImages,
  });

  Future<ProductImageDeleteResult> deleteImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  });
}

/// Production service orchestrating validation, duplicate detection, upload,
/// DB insertion, orphan cleanup, atomic primary/reorder updates, and safe delete.
class SupabaseProductImageManagerService implements ProductImageManagerService {
  SupabaseProductImageManagerService({
    ProductImageStorageGateway? gateway,
    int maxBytes = SupabaseConfig.maxProductImageBytes,
    int maxBatchCount = SupabaseConfig.maxImagesPerUploadBatch,
  })  : _gateway = gateway ?? SupabaseProductImageStorageGateway(),
        _maxBytes = maxBytes,
        _maxBatchCount = maxBatchCount;

  final ProductImageStorageGateway _gateway;
  final int _maxBytes;
  final int _maxBatchCount;

  @override
  bool get isLocalDemo => false;

  @override
  Uint8List? previewBytesForReference(String imageUrl) => null;

  @override
  Future<ProductImageBatchUploadResult> uploadImages({
    required String masterProductId,
    required List<PickedProductImageFile> files,
    required List<MasterProductImage> existingImages,
    String? altText,
    void Function(ProductImageUploadProgress progress)? onProgress,
  }) async {
    final folder = ProductImageValidator.sanitizeProductFolder(masterProductId);
    if (files.isEmpty) {
      return ProductImageBatchUploadResult(
        results: const [],
        updatedGallery: MasterProductImage.normalizeList(existingImages),
        isLocalDemo: false,
      );
    }
    if (files.length > _maxBatchCount) {
      throw ProductImageValidationException(
        'Please upload at most $_maxBatchCount images at a time.',
      );
    }

    final workingGallery = List<MasterProductImage>.from(
      MasterProductImage.normalizeList(existingImages),
    );
    final knownHashes = <String>{
      for (final img in workingGallery)
        if (ProductImageValidator.extractHashPrefixFromReference(img.imageUrl) != null)
          ProductImageValidator.extractHashPrefixFromReference(img.imageUrl)!,
    };
    final batchFullHashes = <String>{};

    var nextOrder = workingGallery.isEmpty
        ? 0
        : workingGallery
                .map((i) => i.displayOrder)
                .reduce((a, b) => a > b ? a : b) +
            1;
    var hasPrimary = workingGallery.any((i) => i.isPrimary);

    final results = <ProductImageUploadItemResult>[];
    for (int i = 0; i < files.length; i++) {
      final raw = files[i];
      final fileName = raw.name.trim().isEmpty ? 'image_${i + 1}.jpg' : raw.name.trim();
      onProgress?.call(
        ProductImageUploadProgress(
          currentIndex: i + 1,
          totalCount: files.length,
          fileName: fileName,
          statusMessage: 'Validating $fileName (${i + 1} of ${files.length})...',
        ),
      );

      PreparedProductImage prepared;
      try {
        prepared = ProductImageValidator.validateAndPrepare(
          raw,
          maxBytes: _maxBytes,
        );
      } catch (e) {
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            errorMessage: e.toString(),
          ),
        );
        continue;
      }

      final hashPrefix = prepared.sha256Hex.substring(0, 12);
      if (batchFullHashes.contains(prepared.sha256Hex) ||
          knownHashes.contains(hashPrefix)) {
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            skippedDuplicate: true,
            errorMessage: 'Skipped duplicate photograph: $fileName.',
          ),
        );
        continue;
      }

      final objectPath = ProductImageValidator.buildStorageObjectPath(
        masterProductId: folder,
        sha256Hex: prepared.sha256Hex,
        extension: prepared.extension,
        sequence: i,
      );

      onProgress?.call(
        ProductImageUploadProgress(
          currentIndex: i + 1,
          totalCount: files.length,
          fileName: fileName,
          statusMessage: 'Uploading $fileName (${i + 1} of ${files.length})...',
        ),
      );

      String publicUrl;
      try {
        publicUrl = await _gateway.uploadObject(
          objectPath: objectPath,
          bytes: prepared.bytes,
          contentType: prepared.mimeType,
        );
      } catch (e) {
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            storagePath: objectPath,
            errorMessage: 'Upload failed for $fileName: $e',
          ),
        );
        continue;
      }

      onProgress?.call(
        ProductImageUploadProgress(
          currentIndex: i + 1,
          totalCount: files.length,
          fileName: fileName,
          statusMessage: 'Saving $fileName record (${i + 1} of ${files.length})...',
        ),
      );

      try {
        final inserted = await _gateway.insertImageRow(
          masterProductId: folder,
          imageUrl: publicUrl,
          displayOrder: nextOrder,
          isPrimary: !hasPrimary,
          altText: altText,
        );
        nextOrder++;
        if (inserted.isPrimary) hasPrimary = true;
        batchFullHashes.add(prepared.sha256Hex);
        knownHashes.add(hashPrefix);
        workingGallery.add(inserted);
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: true,
            image: inserted,
            storagePath: objectPath,
          ),
        );
      } catch (dbError) {
        // DB insert failed after upload succeeded: clean up orphaned Storage object.
        var cleanupOk = false;
        try {
          await _gateway.removeObject(objectPath);
          cleanupOk = true;
        } catch (_) {
          cleanupOk = false;
        }
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            storagePath: objectPath,
            orphanCleanupAttempted: true,
            orphanCleanupSucceeded: cleanupOk,
            errorMessage: cleanupOk
                ? 'Could not save $fileName record (uploaded file cleaned up): $dbError'
                : 'Could not save $fileName record and storage cleanup failed ($objectPath): $dbError',
          ),
        );
      }
    }

    final normalized = MasterProductImage.normalizeList(workingGallery);
    return ProductImageBatchUploadResult(
      results: results,
      updatedGallery: normalized,
      isLocalDemo: false,
    );
  }

  @override
  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  }) async {
    final folder = ProductImageValidator.sanitizeProductFolder(masterProductId);
    final updated = await _gateway.setPrimaryImage(
      masterProductId: folder,
      imageId: imageId.trim(),
    );
    return MasterProductImage.normalizeList(updated);
  }

  @override
  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
    required List<MasterProductImage> existingImages,
  }) async {
    final folder = ProductImageValidator.sanitizeProductFolder(masterProductId);
    final cleaned = orderedImageIds.map((id) => id.trim()).toList();
    if (cleaned.isEmpty) {
      throw ProductImageValidationException('Image order cannot be empty.');
    }
    if (cleaned.toSet().length != cleaned.length) {
      throw ProductImageValidationException('Duplicate image IDs in reorder list.');
    }
    final updated = await _gateway.reorderImages(
      masterProductId: folder,
      orderedImageIds: cleaned,
    );
    return MasterProductImage.normalizeList(updated);
  }

  @override
  Future<ProductImageDeleteResult> deleteImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  }) async {
    final folder = ProductImageValidator.sanitizeProductFolder(masterProductId);
    final deleted = await _gateway.deleteImageRow(
      masterProductId: folder,
      imageId: imageId.trim(),
    );

    final objectPath = ProductImageValidator.extractManagedStorageObjectPath(
      deleted.deletedImageUrl,
      expectedProductId: folder,
      bucket: _gateway.bucket,
    );

    var storageRemoved = false;
    var cleanupFailed = false;
    String? warning;
    if (objectPath != null) {
      try {
        await _gateway.removeObject(objectPath);
        storageRemoved = true;
      } catch (e) {
        cleanupFailed = true;
        warning =
            'Image record deleted, but the stored file could not be removed ($objectPath): $e';
      }
    }

    final refreshed = await _gateway.fetchImages(folder);
    return ProductImageDeleteResult(
      deletedImageId: imageId.trim(),
      updatedGallery: MasterProductImage.normalizeList(refreshed),
      promotedPrimaryImageId: deleted.promotedPrimaryId,
      storageObjectRemoved: storageRemoved,
      storageCleanupFailed: cleanupFailed,
      warningMessage: warning,
      isLocalDemo: false,
    );
  }
}

/// Offline local demonstration service.
/// Keeps preview bytes strictly in memory (never pretends files were uploaded
/// to Supabase Storage and never writes binary blobs to localStorage/DB).
class LocalDemoProductImageManagerService implements ProductImageManagerService {
  LocalDemoProductImageManagerService({
    int maxBytes = SupabaseConfig.maxProductImageBytes,
    int maxBatchCount = SupabaseConfig.maxImagesPerUploadBatch,
    String bucket = SupabaseConfig.productImagesBucket,
  })  : _maxBytes = maxBytes,
        _maxBatchCount = maxBatchCount,
        _bucket = bucket;

  final int _maxBytes;
  final int _maxBatchCount;
  final String _bucket;
  final Map<String, Uint8List> _previewBytesByRef = {};
  final Map<String, Set<String>> _demoHashesByProduct = {};
  int _seq = 1;

  @override
  bool get isLocalDemo => true;

  @override
  Uint8List? previewBytesForReference(String imageUrl) =>
      _previewBytesByRef[imageUrl];

  @override
  Future<ProductImageBatchUploadResult> uploadImages({
    required String masterProductId,
    required List<PickedProductImageFile> files,
    required List<MasterProductImage> existingImages,
    String? altText,
    void Function(ProductImageUploadProgress progress)? onProgress,
  }) async {
    final folder = ProductImageValidator.sanitizeProductFolder(masterProductId);
    if (files.isEmpty) {
      return ProductImageBatchUploadResult(
        results: const [],
        updatedGallery: MasterProductImage.normalizeList(existingImages),
        isLocalDemo: true,
      );
    }
    if (files.length > _maxBatchCount) {
      throw ProductImageValidationException(
        'Please select at most $_maxBatchCount images at a time.',
      );
    }

    final working = List<MasterProductImage>.from(
      MasterProductImage.normalizeList(existingImages),
    );
    final knownHashes = _demoHashesByProduct.putIfAbsent(folder, () => <String>{});
    for (final img in working) {
      final hashPrefix =
          ProductImageValidator.extractHashPrefixFromReference(img.imageUrl);
      if (hashPrefix != null) knownHashes.add(hashPrefix);
    }

    var nextOrder = working.isEmpty
        ? 0
        : working.map((i) => i.displayOrder).reduce((a, b) => a > b ? a : b) + 1;
    var hasPrimary = working.any((i) => i.isPrimary);

    final results = <ProductImageUploadItemResult>[];
    for (int i = 0; i < files.length; i++) {
      final raw = files[i];
      final fileName = raw.name.trim().isEmpty ? 'image_${i + 1}.jpg' : raw.name.trim();
      onProgress?.call(
        ProductImageUploadProgress(
          currentIndex: i + 1,
          totalCount: files.length,
          fileName: fileName,
          statusMessage: 'Preparing local demo preview (${i + 1} of ${files.length})...',
        ),
      );

      PreparedProductImage prepared;
      try {
        prepared = ProductImageValidator.validateAndPrepare(
          raw,
          maxBytes: _maxBytes,
        );
      } catch (e) {
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            errorMessage: e.toString(),
          ),
        );
        continue;
      }

      final hashPrefix = prepared.sha256Hex.substring(0, 12);
      if (knownHashes.contains(hashPrefix)) {
        results.add(
          ProductImageUploadItemResult(
            fileName: fileName,
            succeeded: false,
            skippedDuplicate: true,
            errorMessage: 'Skipped duplicate photograph: $fileName.',
          ),
        );
        continue;
      }

      final objectPath = ProductImageValidator.buildStorageObjectPath(
        masterProductId: folder,
        sha256Hex: prepared.sha256Hex,
        extension: prepared.extension,
        sequence: i,
      );
      final demoRef = 'demo-local://$_bucket/$objectPath';
      final now = DateTime.now().toUtc();
      final record = MasterProductImage(
        id: 'demo-img-${now.microsecondsSinceEpoch}-${_seq++}',
        masterProductId: folder,
        imageUrl: demoRef,
        displayOrder: nextOrder++,
        isPrimary: !hasPrimary,
        altText: (altText ?? '').trim().isEmpty ? fileName : altText!.trim(),
        createdAt: now,
        updatedAt: now,
      );
      if (record.isPrimary) hasPrimary = true;
      _previewBytesByRef[demoRef] = prepared.bytes;
      knownHashes.add(hashPrefix);
      working.add(record);
      results.add(
        ProductImageUploadItemResult(
          fileName: fileName,
          succeeded: true,
          image: record,
          storagePath: objectPath,
        ),
      );
    }

    return ProductImageBatchUploadResult(
      results: results,
      updatedGallery: MasterProductImage.normalizeList(working),
      isLocalDemo: true,
    );
  }

  @override
  Future<List<MasterProductImage>> setPrimaryImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  }) async {
    final normalized = MasterProductImage.normalizeList(existingImages);
    if (!normalized.any((i) => i.id == imageId && i.masterProductId == masterProductId)) {
      throw StateError('Selected image does not belong to this product.');
    }
    final now = DateTime.now().toUtc();
    return MasterProductImage.normalizeList(
      normalized.map(
        (img) => img.copyWith(
          isPrimary: img.id == imageId,
          updatedAt: now,
        ),
      ),
    );
  }

  @override
  Future<List<MasterProductImage>> reorderImages({
    required String masterProductId,
    required List<String> orderedImageIds,
    required List<MasterProductImage> existingImages,
  }) async {
    final byId = {
      for (final img in MasterProductImage.normalizeList(existingImages))
        if (img.masterProductId == masterProductId) img.id: img,
    };
    if (orderedImageIds.isEmpty ||
        orderedImageIds.toSet().length != orderedImageIds.length) {
      throw ProductImageValidationException('Invalid image order list.');
    }
    for (final id in orderedImageIds) {
      if (!byId.containsKey(id)) {
        throw StateError('Image $id does not belong to this product.');
      }
    }
    final now = DateTime.now().toUtc();
    final reordered = <MasterProductImage>[];
    for (int i = 0; i < orderedImageIds.length; i++) {
      reordered.add(
        byId[orderedImageIds[i]]!.copyWith(displayOrder: i, updatedAt: now),
      );
    }
    return MasterProductImage.normalizeList(reordered);
  }

  @override
  Future<ProductImageDeleteResult> deleteImage({
    required String masterProductId,
    required String imageId,
    required List<MasterProductImage> existingImages,
  }) async {
    final normalized = MasterProductImage.normalizeList(existingImages);
    final idx = normalized.indexWhere(
      (i) => i.id == imageId && i.masterProductId == masterProductId,
    );
    if (idx == -1) {
      throw StateError('Image does not belong to this product.');
    }
    final target = normalized[idx];
    final remaining = normalized.where((i) => i.id != imageId).toList();
    String? promotedId;
    final now = DateTime.now().toUtc();
    final updated = <MasterProductImage>[];
    for (int i = 0; i < remaining.length; i++) {
      final shouldPromote = target.isPrimary && i == 0;
      if (shouldPromote) promotedId = remaining[i].id;
      updated.add(
        remaining[i].copyWith(
          displayOrder: i,
          isPrimary: shouldPromote ? true : remaining[i].isPrimary,
          updatedAt: now,
        ),
      );
    }
    final hashPrefix =
        ProductImageValidator.extractHashPrefixFromReference(target.imageUrl);
    if (hashPrefix != null) {
      _demoHashesByProduct[masterProductId]?.remove(hashPrefix);
    }
    _previewBytesByRef.remove(target.imageUrl);

    return ProductImageDeleteResult(
      deletedImageId: imageId,
      updatedGallery: MasterProductImage.normalizeList(updated),
      promotedPrimaryImageId: promotedId,
      storageObjectRemoved: false,
      storageCleanupFailed: false,
      isLocalDemo: true,
    );
  }
}
