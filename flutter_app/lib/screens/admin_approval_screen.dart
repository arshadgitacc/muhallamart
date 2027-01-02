import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/product_image_manager.dart';

/// Local / Demo Admin Approval Screen allowing authorized administrators
/// to view pending shop applications, review details, approve them,
/// or reject them with a custom reason.
class AdminApprovalScreen extends StatefulWidget {
  const AdminApprovalScreen({
    super.key,
    required this.repo,
    required this.onExitAdminMode,
  });

  final PurchoonyRepository repo;
  final VoidCallback onExitAdminMode;

  @override
  State<AdminApprovalScreen> createState() => _AdminApprovalScreenState();
}

class _AdminApprovalScreenState extends State<AdminApprovalScreen> {
  int _tabIndex = 0; // 0 = Pending, 1 = Approved, 2 = Rejected, 3 = Products
  final TextEditingController _productSearchCtrl = TextEditingController();
  String _productQuery = '';

  @override
  void dispose() {
    _productSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showRejectDialog(ShopOnboardingRequest req) async {
    final noteCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reject ${req.shopName}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Provide a reason for rejection or requested changes so the shop owner can update their submission.',
              style: TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason / Notes for Owner',
                hintText: 'e.g. Landmark unclear or FSSAI license photo required.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, noteCtrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            child: const Text('Reject Application'),
          ),
        ],
      ),
    );

    if (reason == null || !mounted) return;
    widget.repo.adminRejectShopRequest(req.id, notes: reason);
    messenger.showSnackBar(
      SnackBar(content: Text('Application for ${req.shopName} marked as rejected.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final allReqs = widget.repo.allOnboardingRequests;
        final pending = allReqs
            .where((r) => r.status == ShopOnboardingStatus.pendingApproval)
            .toList();
        final approved = allReqs
            .where((r) => r.status == ShopOnboardingStatus.approved)
            .toList();
        final rejected = allReqs
            .where((r) => r.status == ShopOnboardingStatus.rejected)
            .toList();

        final currentList = _tabIndex == 0
            ? pending
            : _tabIndex == 1
                ? approved
                : rejected;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF1E293B),
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.repo.isSupabaseAuthMode
                      ? 'Purchoony Admin Panel'
                      : 'Purchoony Local Admin Panel',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  widget.repo.isSupabaseAuthMode
                      ? 'Signed in as ${widget.repo.currentAccount?.email ?? "Admin"} (Verified Admin)'
                      : 'Signed in as ${widget.repo.currentAccount?.email ?? "Admin"} (Local/Demo)',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: widget.onExitAdminMode,
                icon: const Icon(Icons.exit_to_app_rounded, color: Color(0xFF86EFAC), size: 18),
                label: const Text(
                  'Exit Admin',
                  style: TextStyle(color: Color(0xFF86EFAC), fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: () => widget.repo.signOut(),
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Container(
                color: const Color(0xFF0F172A),
                child: Row(
                  children: [
                    Expanded(
                      child: _AdminTab(
                        label: 'Pending (${pending.length})',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                    ),
                    Expanded(
                      child: _AdminTab(
                        label: 'Approved (${approved.length})',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ),
                    Expanded(
                      child: _AdminTab(
                        label: 'Rejected (${rejected.length})',
                        selected: _tabIndex == 2,
                        onTap: () => setState(() => _tabIndex = 2),
                      ),
                    ),
                    Expanded(
                      child: _AdminTab(
                        label: 'Products (${widget.repo.masterProducts.length})',
                        selected: _tabIndex == 3,
                        onTap: () => setState(() => _tabIndex = 3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: _tabIndex == 3
              ? _buildProductsTab(context)
              : currentList.isEmpty
              ? EmptyStateView(
                  icon: _tabIndex == 0
                      ? Icons.task_alt_outlined
                      : _tabIndex == 1
                          ? Icons.storefront_outlined
                          : Icons.block_outlined,
                  title: _tabIndex == 0
                      ? 'No pending shop applications'
                      : _tabIndex == 1
                          ? 'No approved shops yet'
                          : 'No rejected applications',
                  subtitle: 'Shopkeeper onboarding submissions will appear here for review.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: currentList.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final req = currentList[idx];
                    final isPending = req.status == ShopOnboardingStatus.pendingApproval;
                    final isApproved = req.status == ShopOnboardingStatus.approved;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    req.shopName,
                                    style: const TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isApproved
                                        ? PurchoonyColors.brandGreenSoft
                                        : isPending
                                            ? const Color(0xFFFEF3C7)
                                            : const Color(0xFFFEF2F2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    req.status.label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isApproved
                                          ? PurchoonyColors.brandGreen
                                          : isPending
                                              ? const Color(0xFF92400E)
                                              : const Color(0xFF991B1B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _AdminDetailRow('Owner', '${req.ownerName} (${req.ownerEmail})'),
                            _AdminDetailRow('Phone', req.phone),
                            _AdminDetailRow('Address', '${req.streetLandmark}, ${req.areaColony}'),
                            _AdminDetailRow('Hours', '${req.openTime} – ${req.closeTime}'),
                            _AdminDetailRow('Min Order', '₹${req.minOrderAmount.round()}'),
                            _AdminDetailRow('Categories', req.categories.join(', ')),
                            if (req.latitude != null && req.longitude != null)
                              _AdminDetailRow(
                                'GPS',
                                '${req.latitude!.toStringAsFixed(4)}, ${req.longitude!.toStringAsFixed(4)}',
                              ),
                            if (req.businessNotes.isNotEmpty)
                              _AdminDetailRow('License / Notes', req.businessNotes),
                            if (req.adminNotes != null && req.adminNotes!.isNotEmpty)
                              _AdminDetailRow('Admin Review', req.adminNotes!),
                            const SizedBox(height: 14),
                            if (isPending) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        widget.repo.adminApproveShopRequest(req.id);
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('${req.shopName} approved & now live!'),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: PurchoonyColors.brandGreen,
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: const Icon(Icons.check_rounded, size: 18),
                                      label: const Text('Approve & Launch'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _showRejectDialog(req),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFB91C1C),
                                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                                      ),
                                      icon: const Icon(Icons.close_rounded, size: 18),
                                      label: const Text('Reject'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  Widget _buildProductsTab(BuildContext context) {
    final query = _productQuery.trim().toLowerCase();
    final filtered = widget.repo.masterProducts.where((p) {
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.brand.toLowerCase().contains(query) ||
          p.category.toLowerCase().contains(query) ||
          (p.barcode?.toLowerCase().contains(query) ?? false);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            controller: _productSearchCtrl,
            onChanged: (value) => setState(() => _productQuery = value),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search master products by name, brand, or barcode',
              suffixIcon: _productQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _productSearchCtrl.clear();
                        setState(() => _productQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyStateView(
                  icon: Icons.inventory_2_outlined,
                  title: 'No matching products',
                  subtitle: 'Adjust your search to manage master product images.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final product = filtered[idx];
                    final galleryCount = product.orderedImages.length;
                    final primary = product.primaryImage;
                    final demoBytes = primary != null
                        ? widget.repo.localPreviewBytesForImage(primary.imageUrl)
                        : null;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            demoBytes != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: Image.memory(
                                        demoBytes,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  )
                                : ProductThumbnail(
                                    name: product.name,
                                    imageUrl: product.primaryImageUrl,
                                    size: 52,
                                  ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${product.brand.isNotEmpty ? "${product.brand} · " : ""}${product.packSize}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PurchoonyColors.inkMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    galleryCount == 0
                                        ? (product.imageUrl != null
                                            ? 'Legacy cover only · 0 gallery photos'
                                            : 'No gallery photos')
                                        : '$galleryCount gallery photo(s)',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: PurchoonyColors.brandGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ProductImageManagerScreen(
                                      repo: widget.repo,
                                      productId: product.id,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.collections_outlined,
                                size: 16,
                              ),
                              label: const Text('Images'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _AdminTab extends StatelessWidget {
  const _AdminTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? const Color(0xFF38BDF8) : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}

class _AdminDetailRow extends StatelessWidget {
  const _AdminDetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
