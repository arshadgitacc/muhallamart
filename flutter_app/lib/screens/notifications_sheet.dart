import 'package:flutter/material.dart';

import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Opens the in-app Push Notifications & alert sound preferences sheet.
Future<void> showNotificationsSheet(BuildContext context, PurchoonyRepository repo) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => AnimatedBuilder(
      animation: repo,
      builder: (ctx, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Order Alerts & Notifications',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: repo.markAllNotificationsRead,
                    child: const Text('Mark read'),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: repo.incomingAlertSoundEnabled,
                activeThumbColor: Colors.white,
                activeTrackColor: PurchoonyColors.brandGreen,
                title: const Text('Incoming order alert chime', style: TextStyle(fontSize: 14)),
                onChanged: repo.toggleIncomingAlertSound,
              ),
              const Divider(height: 12),
              if (repo.notifications.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No alerts yet.', textAlign: TextAlign.center),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: repo.notifications.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final n = repo.notifications[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          n.read ? Icons.notifications_none : Icons.notifications_active,
                          color: n.read ? PurchoonyColors.inkMuted : PurchoonyColors.brandGreen,
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: n.read ? FontWeight.w500 : FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(n.body, style: const TextStyle(fontSize: 12.5)),
                        trailing: Text(
                          formatTime(n.createdAt),
                          style: const TextStyle(fontSize: 11, color: PurchoonyColors.inkMuted),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
