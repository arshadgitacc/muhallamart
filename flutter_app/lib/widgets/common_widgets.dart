import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../theme/purchoony_theme.dart';

String formatRupees(double amount) {
  final fmt =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  return fmt.format(amount);
}

String formatTime(DateTime dt) {
  return DateFormat('h:mm a').format(dt);
}

String formatDateTime(DateTime dt) {
  return DateFormat('d MMM y · h:mm a').format(dt);
}

/// Opens the device's normal phone dialer (free, no VoIP server needed).
Future<void> callPhoneNumber(BuildContext context, String rawPhone) async {
  final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
  final uri = Uri(scheme: 'tel', path: cleaned);
  final launched = await launchUrl(uri);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open dialer for $rawPhone')),
    );
  }
}

class StatusLabelText extends StatelessWidget {
  const StatusLabelText({super.key, required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    Color color = PurchoonyColors.brandGreen;
    if (status == OrderStatus.missingItemAlert) {
      color = PurchoonyColors.warningInk;
    } else if (status == OrderStatus.cancelled) {
      color = PurchoonyColors.inkMuted;
    }

    return Text(
      status.label,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: PurchoonyColors.inkSubtle),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: PurchoonyColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 13.5, color: PurchoonyColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resolves a bundled product thumbnail path by product ID or keyword match.
String? productAssetForName(String name) {
  final key = name.toLowerCase();
  if (key.contains('atta') || key.contains('wheat') || key.contains('flour')) {
    return 'assets/products/atta.jpg';
  }
  if (key.contains('rice') || key.contains('basmati') || key.contains('sona')) {
    return 'assets/products/rice.jpg';
  }
  if (key.contains('milk') || key.contains('dairy')) {
    return 'assets/products/milk.jpg';
  }
  if (key.contains('dal') || key.contains('lentil') || key.contains('pulse')) {
    return 'assets/products/dal.jpg';
  }
  if (key.contains('oil') || key.contains('ghee') || key.contains('sunpure')) {
    return 'assets/products/oil.jpg';
  }
  if (key.contains('salt')) {
    return 'assets/products/salt.jpg';
  }
  if (key.contains('turmeric') ||
      key.contains('haldi') ||
      key.contains('spice')) {
    return 'assets/products/turmeric.jpg';
  }
  if (key.contains('besan') || key.contains('gram')) {
    return 'assets/products/besan.jpg';
  }
  if (key.contains('butter')) {
    return 'assets/products/butter.jpg';
  }
  if (key.contains('sugar')) {
    return 'assets/products/sugar.jpg';
  }
  if (key.contains('tea') || key.contains('chai')) {
    return 'assets/products/tea.jpg';
  }
  if (key.contains('biscuit') ||
      key.contains('parle') ||
      key.contains('snack')) {
    return 'assets/products/biscuits.jpg';
  }
  return null;
}

/// Reusable square rounded product thumbnail used across catalog, cart,
/// orders, tracking, receipt, report issue, and shopkeeper screens.
class ProductThumbnail extends StatelessWidget {
  const ProductThumbnail({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 44,
    this.borderRadius = 10,
    this.dimmed = false,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final double borderRadius;
  final bool dimmed;

  Widget _fallbackWidget() {
    final asset = productAssetForName(name);
    if (asset != null) {
      return Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(
          Icons.inventory_2_outlined,
          size: size * 0.48,
          color: PurchoonyColors.inkSubtle,
        ),
      );
    }
    return Icon(
      Icons.inventory_2_outlined,
      size: size * 0.48,
      color: PurchoonyColors.inkSubtle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeRemoteUrl = MasterProduct.sanitizeImageUrl(imageUrl);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Opacity(
        opacity: dimmed ? 0.45 : 1.0,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F2),
            border: Border.all(color: const Color(0xFFE4E4E7)),
            borderRadius: BorderRadius.circular(borderRadius),
          ),
          child: safeRemoteUrl != null
              ? Image.network(
                  safeRemoteUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _fallbackWidget(),
                )
              : _fallbackWidget(),
        ),
      ),
    );
  }
}

String formatElapsedWait(DateTime since) {
  final diff = DateTime.now().difference(since);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min';
  final hrs = diff.inHours;
  final mins = diff.inMinutes % 60;
  return mins == 0 ? '$hrs hr' : '$hrs hr $mins min';
}

Future<String?> showShopkeeperCancelDialog(
  BuildContext context,
  PurchoonyOrder order, {
  bool awaitingCustomer = false,
}) async {
  final reasons = awaitingCustomer
      ? const [
          'No reply from customer after missing-item alert',
          'Customer asked to cancel on call',
          'Remaining items are out of stock',
          'Shop closing / delivery unavailable',
        ]
      : const [
          'Key items out of stock',
          'Shop is busy / closing soon',
          'Customer asked to cancel on call',
          'Delivery address outside area',
        ];

  var selectedReason = reasons.first;

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text('Cancel ${order.customerName}\'s Order?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a reason to share with ${order.customerName}. No COD cash or Khata charge will apply.',
                style: const TextStyle(
                    fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 12),
              ...reasons.map((reason) {
                final selected = selectedReason == reason;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setDialogState(() => selectedReason = reason),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 20,
                          color: selected
                              ? PurchoonyColors.brandGreen
                              : PurchoonyColors.inkSubtle,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            reason,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                              color: PurchoonyColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Keep Order'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, selectedReason),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            child: const Text('Cancel Order'),
          ),
        ],
      ),
    ),
  );
}
