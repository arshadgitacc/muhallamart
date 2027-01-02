import 'package:flutter/material.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';
import '../services/product_image_service.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import 'common_widgets.dart';

/// Full-screen wrapper around [ProductImageManagerView] for Admin navigation.
class ProductImageManagerScreen extends StatelessWidget {
  const ProductImageManagerScreen({
    super.key,
    required this.repo,
    required this.productId,
    this.picker,
  });

  final PurchoonyRepository repo;
  final String productId;
  final ProductImagePicker? picker;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final match = repo.masterProducts.where((p) => p.id == productId);
        final product = match.isNotEmpty ? match.first : null;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: PurchoonyColors.shopHeader,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Manage Product Images',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (product != null)
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
              ],
            ),
          ),
          body: product == null
              ? const EmptyStateView(
                  icon: Icons.inventory_2_outlined,
                  title: 'Product not found',
                  subtitle: 'This master product is no longer available in the loaded catalogue.',
                )
              : ProductImageManagerView(
                  repo: repo,
                  productId: productId,
                  picker: picker,
                ),
        );
      },
    );
  }
}

class _StagedImageEntry {
  _StagedImageEntry({
    required this.file,
    this.prepared,
    this.validationError,
  });

  final PickedProductImageFile file;
  final PreparedProductImage? prepared;
  final String? validationError;

  bool get isValid => validationError == null && prepared != null;
}

/// Focused, reusable component for uploading, previewing, ordering,
/// setting primary, and safely deleting master product photographs.
class ProductImageManagerView extends StatefulWidget {
  const ProductImageManagerView({
    super.key,
    required this.repo,
    required this.productId,
    this.picker,
  });

  final PurchoonyRepository repo;
  final String productId;
  final ProductImagePicker? picker;

  @override
  State<ProductImageManagerView> createState() =>
      _ProductImageManagerViewState();
}

class _ProductImageManagerViewState extends State<ProductImageManagerView> {
  late final ProductImagePicker _picker;
  final List<_StagedImageEntry> _staged = [];
  bool _busy = false;
  bool _isUploading = false;
  ProductImageUploadProgress? _uploadProgress;
  String? _bannerError;
  String? _bannerWarning;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _picker = widget.picker ?? DeviceProductImagePicker();
    _refreshGalleryFromSource();
  }

  Future<void> _refreshGalleryFromSource() async {
    if (!widget.repo.canManageMasterProductImages ||
        widget.repo.isProductImageDemoMode) {
      return;
    }
    setState(() => _refreshing = true);
    try {
      await widget.repo.fetchProductImages(widget.productId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not load latest images: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  MasterProduct? get _product {
    final idx = widget.repo.masterProducts
        .indexWhere((p) => p.id == widget.productId);
    return idx == -1 ? null : widget.repo.masterProducts[idx];
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Set<String> _existingHashPrefixes(List<MasterProductImage> existing) {
    final hashes = <String>{};
    for (final img in existing) {
      final prefix =
          ProductImageValidator.extractHashPrefixFromReference(img.imageUrl);
      if (prefix != null) hashes.add(prefix);
    }
    for (final entry in _staged) {
      if (entry.prepared != null) {
        hashes.add(entry.prepared!.sha256Hex.substring(0, 12));
      }
    }
    return hashes;
  }

  void _stagePickedFiles(List<PickedProductImageFile> picked) {
    if (picked.isEmpty) return;
    final product = _product;
    final existing = product?.orderedImages ?? const <MasterProductImage>[];
    final knownHashes = _existingHashPrefixes(existing);

    final additions = <_StagedImageEntry>[];
    for (final file in picked) {
      if (_staged.length + additions.length >=
          SupabaseConfig.maxImagesPerUploadBatch) {
        _bannerWarning =
            'Maximum ${SupabaseConfig.maxImagesPerUploadBatch} images can be queued per upload batch.';
        break;
      }
      try {
        final prepared = ProductImageValidator.validateAndPrepare(file);
        final prefix = prepared.sha256Hex.substring(0, 12);
        if (knownHashes.contains(prefix)) {
          additions.add(
            _StagedImageEntry(
              file: file,
              validationError: 'Duplicate photograph already added or uploaded.',
            ),
          );
        } else {
          knownHashes.add(prefix);
          additions.add(
            _StagedImageEntry(file: file, prepared: prepared),
          );
        }
      } catch (e) {
        additions.add(
          _StagedImageEntry(
            file: file,
            validationError: e.toString(),
          ),
        );
      }
    }

    setState(() {
      _bannerError = null;
      _staged.addAll(additions);
    });
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    try {
      final files = await _picker.pickMultipleFromGallery();
      if (!mounted) return;
      _stagePickedFiles(files);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not open gallery: $e';
      });
    }
  }

  Future<void> _capturePhoto() async {
    if (_busy) return;
    try {
      final file = await _picker.captureFromCamera();
      if (!mounted || file == null) return;
      _stagePickedFiles([file]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not capture photo from camera: $e';
      });
    }
  }

  Future<void> _uploadStaged() async {
    if (_busy) return;
    final validFiles = _staged
        .where((entry) => entry.isValid)
        .map((entry) => entry.file)
        .toList();
    if (validFiles.isEmpty) {
      setState(() {
        _bannerError = 'Select at least one valid JPEG, PNG, or WebP photo.';
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final product = _product;
    setState(() {
      _busy = true;
      _isUploading = true;
      _bannerError = null;
      _bannerWarning = null;
      _uploadProgress = ProductImageUploadProgress(
        currentIndex: 0,
        totalCount: validFiles.length,
        fileName: validFiles.first.name,
        statusMessage: 'Starting upload...',
      );
    });

    try {
      final result = await widget.repo.uploadProductImages(
        widget.productId,
        validFiles,
        altText: product?.name,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _uploadProgress = progress);
        },
      );
      if (!mounted) return;

      final failedMessages = result.results
          .where((r) => !r.succeeded)
          .map((r) => r.errorMessage ?? '${r.fileName} failed')
          .toList();

      setState(() {
        _staged.removeWhere((e) => e.isValid);
        if (result.hasAnyFailure) {
          _bannerError = failedMessages.join('\n');
        } else if (result.duplicateCount > 0) {
          _bannerWarning =
              'Skipped ${result.duplicateCount} duplicate photo(s).';
        }
      });

      final modeWord = result.isLocalDemo ? 'added locally (demo)' : 'uploaded';
      if (result.hasAnySuccess) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              result.hasAnyFailure
                  ? '${result.uploadedCount} photo(s) $modeWord, ${result.failedCount} failed.'
                  : '${result.uploadedCount} photo(s) $modeWord successfully.',
            ),
          ),
        );
      } else if (result.hasAnyFailure) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Upload failed for ${result.failedCount} photo(s).'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Upload error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _isUploading = false;
          _uploadProgress = null;
        });
      }
    }
  }

  Future<void> _setPrimary(MasterProductImage image) async {
    if (_busy || image.isPrimary) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _bannerError = null;
      _bannerWarning = null;
    });
    try {
      await widget.repo.setPrimaryProductImage(widget.productId, image.id);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Primary product image updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not set primary image: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _persistOrder(List<MasterProductImage> ordered) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _bannerError = null;
      _bannerWarning = null;
    });
    try {
      await widget.repo.reorderProductImages(
        widget.productId,
        ordered.map((i) => i.id).toList(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not save image order: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _moveImage(
    List<MasterProductImage> images,
    int oldIndex,
    int newIndex,
  ) async {
    if (newIndex < 0 || newIndex >= images.length || oldIndex == newIndex) {
      return;
    }
    final reordered = List<MasterProductImage>.from(images);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    await _persistOrder(reordered);
  }

  Future<void> _confirmAndDelete(
    MasterProductImage image,
    List<MasterProductImage> allImages,
  ) async {
    if (_busy) return;
    final willPromote = image.isPrimary && allImages.length > 1;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Product Photo?'),
        content: Text(
          willPromote
              ? 'This is the current primary photo. Removing it will automatically promote the next photo in order as primary.'
              : widget.repo.isProductImageDemoMode
                  ? 'Remove this demo preview photo from the gallery?'
                  : 'This removes the photo record and its stored image file from Supabase Storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: PurchoonyColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _bannerError = null;
      _bannerWarning = null;
    });

    try {
      final result = await widget.repo.deleteProductImage(
        widget.productId,
        image.id,
      );
      if (!mounted) return;
      if (result.storageCleanupFailed && result.warningMessage != null) {
        setState(() => _bannerWarning = result.warningMessage);
      }
      final msg = result.promotedPrimaryImageId != null
          ? 'Photo deleted. Another photo was promoted to primary.'
          : 'Photo deleted.';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Could not delete photo: $e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildImagePreview(MasterProductImage image, String productName) {
    final demoBytes = widget.repo.localPreviewBytesForImage(image.imageUrl);
    if (demoBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 68,
          height: 68,
          color: const Color(0xFFF3F4F2),
          child: Image.memory(
            demoBytes,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => ProductThumbnail(
              name: productName,
              size: 68,
            ),
          ),
        ),
      );
    }
    return ProductThumbnail(
      name: productName,
      imageUrl: image.networkUrl,
      size: 68,
      borderRadius: 10,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.repo.canManageMasterProductImages) {
      return const EmptyStateView(
        icon: Icons.lock_outline_rounded,
        title: 'Admin access required',
        subtitle:
            'Only verified master catalogue administrators can upload, reorder, or delete product images.',
      );
    }

    final product = _product;
    if (product == null) {
      return const EmptyStateView(
        icon: Icons.inventory_2_outlined,
        title: 'Product not found',
        subtitle: 'Select a valid master product from the Admin Catalogue tab.',
      );
    }

    final images = product.orderedImages;
    final isDemo = widget.repo.isProductImageDemoMode;
    final validStagedCount = _staged.where((s) => s.isValid).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Environment Mode Banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDemo
                ? PurchoonyColors.warningBg
                : PurchoonyColors.brandGreenSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDemo
                  ? PurchoonyColors.warningBorder
                  : const Color(0xFFBBF7D0),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isDemo
                    ? Icons.science_outlined
                    : Icons.cloud_done_outlined,
                size: 20,
                color: isDemo
                    ? PurchoonyColors.warningInk
                    : PurchoonyColors.brandGreen,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isDemo
                      ? 'Local demo mode — photos added here are in-memory previews only and are not uploaded to Supabase Storage.'
                      : 'Supabase Storage active (${SupabaseConfig.productImagesBucket}). Only JPEG, PNG, and WebP up to 5 MB are accepted.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDemo
                        ? PurchoonyColors.warningInk
                        : PurchoonyColors.brandGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Error / Warning Feedback
        if (_bannerError != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFCA5A5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: PurchoonyColors.danger,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _bannerError!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF991B1B),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _bannerError = null),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_bannerWarning != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: PurchoonyColors.warningBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: PurchoonyColors.warningBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: PurchoonyColors.warningInk,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _bannerWarning!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PurchoonyColors.warningInk,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _bannerWarning = null),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Add New Photos Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add Product Photographs',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Select multiple images from gallery or capture with the camera. Existing photos are preserved.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: PurchoonyColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _pickFromGallery,
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Gallery'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _capturePhoto,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Camera'),
                      ),
                    ),
                  ],
                ),

                // Staged Preview Grid
                if (_staged.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'Selected Previews (${_staged.length})',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _staged.clear()),
                        child: const Text('Clear all'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: List.generate(_staged.length, (idx) {
                      final entry = _staged[idx];
                      return SizedBox(
                        width: 106,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 106,
                                    height: 86,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF3F4F2),
                                      border: Border.all(
                                        color: entry.isValid
                                            ? PurchoonyColors.hairline
                                            : PurchoonyColors.danger,
                                        width: entry.isValid ? 1 : 1.5,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: entry.file.bytes.isNotEmpty
                                        ? Image.memory(
                                            entry.file.bytes,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const Icon(
                                              Icons.broken_image_outlined,
                                              color: PurchoonyColors.inkSubtle,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.broken_image_outlined,
                                            color: PurchoonyColors.inkSubtle,
                                          ),
                                  ),
                                ),
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: InkWell(
                                    onTap: _busy
                                        ? null
                                        : () => setState(
                                              () => _staged.removeAt(idx),
                                            ),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Color(0xCC18181B),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.close,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              entry.file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              entry.isValid
                                  ? _formatBytes(entry.file.bytes.length)
                                  : entry.validationError ?? 'Invalid file',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: entry.isValid
                                    ? PurchoonyColors.inkMuted
                                    : PurchoonyColors.danger,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed:
                          _busy || validStagedCount == 0 ? null : _uploadStaged,
                      icon: Icon(
                        isDemo
                            ? Icons.add_photo_alternate_outlined
                            : Icons.cloud_upload_outlined,
                        size: 18,
                      ),
                      label: Text(
                        isDemo
                            ? 'Add $validStagedCount Demo Preview(s)'
                            : 'Upload $validStagedCount Photo(s)',
                      ),
                    ),
                  ),
                ],

                // Upload Progress Indicator
                if (_isUploading && _uploadProgress != null) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: _uploadProgress!.fraction > 0
                        ? _uploadProgress!.fraction
                        : null,
                    backgroundColor: PurchoonyColors.hairline,
                    color: PurchoonyColors.brandGreen,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _uploadProgress!.statusMessage,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PurchoonyColors.inkMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Existing Gallery Header
        Row(
          children: [
            Text(
              'Product Gallery (${images.length})',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            if (_refreshing)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (!isDemo)
              IconButton(
                tooltip: 'Refresh gallery',
                onPressed: _busy ? null : _refreshGalleryFromSource,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
          ],
        ),
        if (images.length > 1)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Drag the handle or use arrows to reorder display sequence.',
              style: TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted),
            ),
          ),

        // Empty State or Reorderable Gallery List
        if (images.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Column(
                children: [
                  const Icon(
                    Icons.collections_outlined,
                    size: 40,
                    color: PurchoonyColors.inkSubtle,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No gallery photos yet',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product.imageUrl != null && product.imageUrl!.trim().isNotEmpty
                        ? 'A legacy cover image URL is still preserved. Add photos above to build a multi-image gallery.'
                        : 'Use Gallery or Camera above to add the first photograph for this product.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PurchoonyColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: images.length,
            onReorder: (oldIndex, newIndex) {
              if (_busy) return;
              if (newIndex > oldIndex) newIndex -= 1;
              _moveImage(images, oldIndex, newIndex);
            },
            itemBuilder: (context, index) {
              final img = images[index];
              final isLocalRef = img.imageUrl.startsWith('demo-local://');

              return Padding(
                key: ValueKey(img.id.isNotEmpty ? img.id : '${img.imageUrl}_$index'),
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              enabled: !_busy && images.length > 1,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: images.length > 1
                                      ? PurchoonyColors.inkMuted
                                      : PurchoonyColors.hairline,
                                ),
                              ),
                            ),
                            _buildImagePreview(img, product.name),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '#${index + 1}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: PurchoonyColors.ink,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (img.isPrimary)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PurchoonyColors.brandGreenSoft,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: const Color(0xFF86EFAC),
                                            ),
                                          ),
                                          child: const Text(
                                            'PRIMARY',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: PurchoonyColors.brandGreen,
                                            ),
                                          ),
                                        )
                                      else if (isLocalRef)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PurchoonyColors.warningBg,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'DEMO PREVIEW',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: PurchoonyColors.warningInk,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    (img.altText != null &&
                                            img.altText!.trim().isNotEmpty)
                                        ? img.altText!.trim()
                                        : img.imageUrl,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: PurchoonyColors.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete photo',
                              onPressed: _busy
                                  ? null
                                  : () => _confirmAndDelete(img, images),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: PurchoonyColors.danger,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (!img.isPrimary)
                              TextButton.icon(
                                onPressed: _busy ? null : () => _setPrimary(img),
                                icon: const Icon(Icons.star_outline_rounded, size: 18),
                                label: const Text('Set Primary'),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.star_rounded,
                                      size: 16,
                                      color: PurchoonyColors.brandGreen,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Primary photo',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: PurchoonyColors.brandGreen,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Move earlier',
                              visualDensity: VisualDensity.compact,
                              onPressed: _busy || index == 0
                                  ? null
                                  : () => _moveImage(images, index, index - 1),
                              icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Move later',
                              visualDensity: VisualDensity.compact,
                              onPressed: _busy || index == images.length - 1
                                  ? null
                                  : () => _moveImage(images, index, index + 1),
                              icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
