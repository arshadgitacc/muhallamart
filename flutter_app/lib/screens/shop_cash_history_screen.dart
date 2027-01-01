import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Screen 15 — Daily Cash Collected & Closed Orders Ledger
class ShopCashHistoryScreen extends StatelessWidget {
  const ShopCashHistoryScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shop = repo.activeShop;
        final shopOrders = repo.orders.where((o) => o.shopId == shop.id).toList();
        final closed = shopOrders.where((o) => o.status == OrderStatus.closed).toList();
        final cancelled = shopOrders.where((o) => o.status == OrderStatus.cancelled).toList();
        final cashTotal = closed
            .where((o) => o.paymentMethod == PaymentMethod.cod)
            .fold<double>(0, (sum, o) => sum + o.adjustedTotal);
        final khataTotal = closed
            .where((o) => o.paymentMethod == PaymentMethod.khata)
            .fold<double>(0, (sum, o) => sum + o.adjustedTotal);
        final pendingHelperCash = shopOrders
            .where((o) =>
                (o.status == OrderStatus.outForDelivery || o.status == OrderStatus.delivered) &&
                o.paymentMethod == PaymentMethod.cod &&
                !o.cashCollected)
            .fold<double>(0, (sum, o) => sum + o.adjustedTotal);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Today — Cash Collected',
                      style: TextStyle(fontSize: 14, color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatRupees(cashTotal),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: PurchoonyColors.ink),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${closed.length} closed · ${cancelled.length} cancelled · Khata: ${formatRupees(khataTotal)} · Pending helper cash: ${formatRupees(pendingHelperCash)}',
                      style: const TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () {
                        final csv = repo.buildDailyCashSummaryCsv(shop.id);
                        Clipboard.setData(ClipboardData(text: csv));
                        showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Daily Summary CSV Copied'),
                            content: SingleChildScrollView(
                              child: SelectableText(
                                csv,
                                style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
                              ),
                            ),
                            actions: [
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Done'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Export Daily Cash Summary'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Closed & Cancelled Orders', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            if (closed.isEmpty && cancelled.isEmpty)
              const EmptyStateView(
                icon: Icons.payments_outlined,
                title: 'No closed orders yet',
                subtitle: 'Cash amounts appear here once customers confirm delivery.',
              )
            else ...[
              ...closed.map((o) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          '#${o.orderCode} · ${o.customerName}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'Closed ${formatTime(o.closedAt ?? o.placedAt)} · Paid Cash',
                          style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                        ),
                        trailing: Text(
                          formatRupees(o.adjustedTotal),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: PurchoonyColors.brandGreen,
                          ),
                        ),
                      ),
                    ),
                  )),
              ...cancelled.map((o) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      color: const Color(0xFFF4F4F5),
                      child: ListTile(
                        title: Text(
                          '#${o.orderCode} · ${o.customerName}',
                          style: const TextStyle(color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('Cancelled', style: TextStyle(fontSize: 12.5)),
                        trailing: Text(
                          formatTime(o.placedAt),
                          style: const TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                        ),
                      ),
                    ),
                  )),
            ],
            if (repo.issues.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('Reported Item Issues', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ...repo.issues.map((issue) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(Icons.report_problem_outlined, color: PurchoonyColors.warningInk),
                        title: Text('${issue.itemName} · ${issue.reason.label}'),
                        subtitle: Text(issue.note.isEmpty ? 'No extra note' : issue.note),
                      ),
                    ),
                  )),
            ],
            const SizedBox(height: 12),
            const Text(
              'All amounts are verified when customers close their orders.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
            ),
          ],
        );
      },
    );
  }
}
