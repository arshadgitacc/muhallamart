import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';
import '../theme/purchoony_theme.dart';

String formatRupees(double amount) {
  final fmt = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  return fmt.format(amount);
}

String formatTime(DateTime dt) {
  return DateFormat('h:mm a').format(dt);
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
              style: const TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
