import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';
import 'shopkeeper_order_detail_screen.dart';

/// Screen 15 — Shop Income Summary, Cash Collection & Closed Orders Ledger.
///
/// Uses [PurchoonyRepository.shopIncomeSummary] so cancelled orders are
/// excluded from sales, uncollected COD orders are never counted as collected
/// cash, Khata credit is kept separate from COD, and delivered orders awaiting
/// customer confirmation are shown distinctly from closed orders.
///
/// Never displays internal `#PC-xxx` order codes or CSV cash export UI.
class ShopCashHistoryScreen extends StatelessWidget {
  const ShopCashHistoryScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  void _openOrderDetail(BuildContext context, PurchoonyOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ShopkeeperOrderDetailScreen(
          repo: repo,
          orderId: order.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shop = repo.activeShop;
        final shopOrders = repo.ordersForShop(shop.id);
        final summary = repo.shopIncomeSummary(shop.id);
        final closed = shopOrders
            .where((o) => o.status == OrderStatus.closed)
            .toList(growable: false);
        final cancelled = shopOrders
            .where((o) => o.status == OrderStatus.cancelled)
            .toList(growable: false);
        final shopIssues = repo.issuesForShop(shop.id);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Shop Income Summary Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Shop Income Summary',
                      style: TextStyle(
                        fontSize: 14,
                        color: PurchoonyColors.inkMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatRupees(summary.totalCompletedSales),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: PurchoonyColors.ink,
                      ),
                    ),
                    const Text(
                      'Total Completed Sales (closed orders, adjusted totals)',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PurchoonyColors.inkMuted,
                      ),
                    ),
                    const Divider(height: 24),
                    _IncomeRow(
                      label: 'COD Cash Collected',
                      value: formatRupees(summary.totalCodCashCollected),
                      valueColor: PurchoonyColors.brandGreen,
                      emphasize: true,
                    ),
                    const SizedBox(height: 8),
                    _IncomeRow(
                      label: 'Khata Sales (Credit)',
                      value: formatRupees(summary.totalKhataSales),
                      valueColor: const Color(0xFF1D4ED8),
                    ),
                    const SizedBox(height: 8),
                    _IncomeRow(
                      label: 'Pending COD Collection',
                      value: formatRupees(summary.pendingCodCollection),
                      valueColor: summary.pendingCodCollection > 0
                          ? PurchoonyColors.warningInk
                          : PurchoonyColors.inkMuted,
                    ),
                    const Divider(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: _CountTile(
                            label: 'Completed',
                            value: '${summary.completedOrderCount}',
                            valueColor: PurchoonyColors.brandGreen,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CountTile(
                            label: 'Cancelled',
                            value: '${summary.cancelledOrderCount}',
                            valueColor: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                    if (summary.deliveredAwaitingClosureCount > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PurchoonyColors.warningBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${summary.deliveredAwaitingClosureCount} delivered order${summary.deliveredAwaitingClosureCount == 1 ? '' : 's'} awaiting customer confirmation (${formatRupees(summary.deliveredAwaitingClosureTotal)}). Not yet counted in completed sales.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PurchoonyColors.warningInk,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
            const Text(
              'Closed & Cancelled Orders',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),

            if (closed.isEmpty && cancelled.isEmpty)
              const EmptyStateView(
                icon: Icons.payments_outlined,
                title: 'No closed or cancelled orders yet',
                subtitle:
                    'Completed and cancelled orders appear here once finalized.',
              )
            else ...[
              ...closed.map((o) => _ClosedOrderCard(
                    order: o,
                    onTap: () => _openOrderDetail(context, o),
                  )),
              ...cancelled.map((o) => _CancelledOrderCard(
                    order: o,
                    onTap: () => _openOrderDetail(context, o),
                  )),
            ],

            if (shopIssues.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Reported Item Issues',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ...shopIssues.map((issue) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.report_problem_outlined,
                          color: PurchoonyColors.warningInk,
                        ),
                        title:
                            Text('${issue.itemName} · ${issue.reason.label}'),
                        subtitle: Text(
                          issue.note.trim().isEmpty
                              ? 'No extra note'
                              : issue.note,
                        ),
                      ),
                    ),
                  )),
            ],

            const SizedBox(height: 12),
            const Text(
              'Completed sales include closed orders only (adjusted totals). COD cash collected counts only orders explicitly marked collected; cancelled orders are excluded. Stored locally on this device.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: PurchoonyColors.inkMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
          ],
        );
      },
    );
  }
}

class _IncomeRow extends StatelessWidget {
  const _IncomeRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: emphasize ? FontWeight.w700 : FontWeight.w500,
              color: emphasize ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: emphasize ? 16 : 14.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? PurchoonyColors.ink,
          ),
        ),
      ],
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PurchoonyColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: PurchoonyColors.inkMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClosedOrderCard extends StatelessWidget {
  const _ClosedOrderCard({
    required this.order,
    required this.onTap,
  });

  final PurchoonyOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isCod = order.paymentMethod == PaymentMethod.cod;
    final String statusBadge;
    final Color badgeBg;
    final Color badgeFg;

    if (!isCod) {
      statusBadge = 'Khata';
      badgeBg = const Color(0xFFEFF6FF);
      badgeFg = const Color(0xFF1D4ED8);
    } else if (order.cashCollected) {
      statusBadge = 'Cash Collected';
      badgeBg = PurchoonyColors.brandGreenSoft;
      badgeFg = PurchoonyColors.brandGreen;
    } else {
      statusBadge = 'COD Pending';
      badgeBg = PurchoonyColors.warningBg;
      badgeFg = PurchoonyColors.warningInk;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.customerName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Closed ${formatDateTime(order.closedAt ?? order.placedAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              statusBadge,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: badgeFg,
                              ),
                            ),
                          ),
                          if (order.deliveryRating != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: PurchoonyColors.brandGreen,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${order.deliveryRating}/5',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: PurchoonyColors.ink,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatRupees(order.adjustedTotal),
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: isCod && !order.cashCollected
                        ? PurchoonyColors.warningInk
                        : PurchoonyColors.brandGreen,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CancelledOrderCard extends StatelessWidget {
  const _CancelledOrderCard({
    required this.order,
    required this.onTap,
  });

  final PurchoonyOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        color: const Color(0xFFF4F4F5),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.customerName,
                        style: const TextStyle(
                          fontSize: 15,
                          color: PurchoonyColors.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cancelled · ${formatDateTime(order.placedAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  '₹0',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: PurchoonyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
