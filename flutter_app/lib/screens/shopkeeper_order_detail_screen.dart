import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Comprehensive Shopkeeper-facing Order Detail screen.
///
/// Works for active, delivered, closed, and cancelled orders while keeping
/// terminal orders (`closed` / `cancelled`) strictly read-only.
/// Never displays internal `#PC-xxx` order codes.
class ShopkeeperOrderDetailScreen extends StatelessWidget {
  const ShopkeeperOrderDetailScreen({
    super.key,
    required this.repo,
    required this.orderId,
  });

  final PurchoonyRepository repo;
  final String orderId;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: repo,
      builder: (context, _) {
        final shop = repo.activeShop;
        final order = repo.findOrder(orderId);
        if (order == null || order.shopId != shop.id) {
          return Scaffold(
            appBar: AppBar(
              backgroundColor: PurchoonyColors.shopHeader,
              foregroundColor: Colors.white,
              title: const Text('Order Details'),
            ),
            body: const EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Order not found',
              subtitle: 'This order is not available for your shop.',
            ),
          );
        }

        final isClosed = order.status == OrderStatus.closed;
        final isCancelled = order.status == OrderStatus.cancelled;
        final isTerminal = isClosed || isCancelled;
        final billDelta = order.adjustedTotal - order.originalTotal;
        final missingItems = order.items
            .where((i) => i.availability == ItemAvailability.missing)
            .toList();
        final orderIssues = repo.issuesForOrder(order.id);
        final isCod = order.paymentMethod == PaymentMethod.cod;
        final isOutstandingCod = isCod &&
            !isCancelled &&
            !order.cashCollected &&
            (order.status == OrderStatus.outForDelivery ||
                order.status == OrderStatus.delivered ||
                order.status == OrderStatus.closed);
        final canMarkCashSettled = !isTerminal &&
            isCod &&
            !order.cashCollected &&
            (order.status == OrderStatus.outForDelivery ||
                order.status == OrderStatus.delivered);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: PurchoonyColors.shopHeader,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.customerName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  order.status.label,
                  style: const TextStyle(
                    color: Color(0xFFCBD5E1),
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          body: ListView(
            padding:
                EdgeInsets.fromLTRB(16, 16, 16, canMarkCashSettled ? 104 : 28),
            children: [
              // 1. Order Status Header Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusLabelText(status: order.status),
                          if (isTerminal)
                            const _TagChip(
                              label: 'Read-only',
                              backgroundColor: Color(0xFFF4F4F5),
                              foregroundColor: PurchoonyColors.inkMuted,
                            )
                          else if (isOutstandingCod)
                            const _TagChip(
                              label: 'Cash Pending',
                              backgroundColor: PurchoonyColors.warningBg,
                              foregroundColor: PurchoonyColors.warningInk,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${order.items.length} product${order.items.length == 1 ? '' : 's'} · ${isCancelled ? '₹0' : formatRupees(order.adjustedTotal)}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: PurchoonyColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Placed ${formatDateTime(order.placedAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PurchoonyColors.inkMuted,
                        ),
                      ),
                      if (order.deliveredAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Delivered ${formatDateTime(order.deliveredAt!)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                      if (order.closedAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Closed ${formatDateTime(order.closedAt!)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: PurchoonyColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // 2. Customer Information Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Customer Information',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _DetailLine(
                        icon: Icons.person_outline_rounded,
                        text: order.customerName,
                      ),
                      if (order.customerPhone.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: _DetailLine(
                                icon: Icons.phone_outlined,
                                text: order.customerPhone,
                              ),
                            ),
                            if (!isTerminal)
                              TextButton.icon(
                                onPressed: () => callPhoneNumber(
                                    context, order.customerPhone),
                                icon: const Icon(Icons.call_outlined, size: 16),
                                label: const Text('Call'),
                              ),
                          ],
                        ),
                      ],
                      if (order.deliveryAddress.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _DetailLine(
                          icon: Icons.location_on_outlined,
                          text: order.deliveryAddress,
                        ),
                      ],
                      const SizedBox(height: 6),
                      _DetailLine(
                        icon: Icons.schedule_outlined,
                        text: 'Slot: ${order.deliverySlot.label}',
                      ),
                      if (order.assignedHelper.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _DetailLine(
                          icon: Icons.delivery_dining_outlined,
                          text: 'Helper: ${order.assignedHelper}',
                        ),
                      ],
                      if (order.deliveryNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _DetailLine(
                          icon: Icons.note_outlined,
                          text: 'Delivery note: ${order.deliveryNote}',
                        ),
                      ],
                      if (order.voiceOrListNote.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        _DetailLine(
                          icon: Icons.edit_note_outlined,
                          text: 'List note: ${order.voiceOrListNote}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // 3. Order Items Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Order Items',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${order.items.length} item${order.items.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PurchoonyColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ...order.items.map((item) {
                        final isMissing =
                            item.availability == ItemAvailability.missing;
                        final acceptedSub = isMissing &&
                            item.customerChoice ==
                                CustomerMissingChoice.acceptedSubstitute &&
                            item.substituteName != null;
                        final removed = isMissing && !acceptedSub;
                        final imageUrl =
                            repo.imageUrlForProductId(item.productId);

                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: const BoxDecoration(
                            border: Border(
                              top: BorderSide(color: Color(0xFFF0F0F2)),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ProductThumbnail(
                                name: acceptedSub && item.substituteName != null
                                    ? item.substituteName!
                                    : item.productName,
                                imageUrl: acceptedSub ? null : imageUrl,
                                size: 48,
                                borderRadius: 10,
                                dimmed: removed,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.packSize.trim().isNotEmpty
                                          ? '${item.productName} · ${item.packSize}'
                                          : item.productName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        decoration: removed
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: removed
                                            ? PurchoonyColors.inkMuted
                                            : PurchoonyColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.isLooseWeight &&
                                              item.finalWeightKg != null
                                          ? '${formatRupees(item.unitPrice)}/kg × ${item.finalWeightKg!.toStringAsFixed(2)} kg'
                                          : '${formatRupees(item.unitPrice)} × ${item.quantity}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: PurchoonyColors.inkMuted,
                                      ),
                                    ),
                                    if (acceptedSub) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        'Substituted with ${item.substituteName} (${formatRupees(item.substitutePrice ?? item.unitPrice)} × ${item.quantity})',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: PurchoonyColors.brandGreen,
                                        ),
                                      ),
                                    ] else if (removed) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        item.customerChoice ==
                                                CustomerMissingChoice.removed
                                            ? 'Unavailable · Removed by customer'
                                            : 'Unavailable / Missing',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: PurchoonyColors.danger,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                removed ? '₹0' : formatRupees(item.lineTotal),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: removed
                                      ? PurchoonyColors.inkMuted
                                      : PurchoonyColors.ink,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),

              // 4. Missing-Item & Substitution Summary (only when applicable)
              if (missingItems.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  color: const Color(0xFFFFFBEB),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: PurchoonyColors.warningInk,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Missing Items & Substitutions (${missingItems.length})',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: PurchoonyColors.warningInk,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ...missingItems.map((item) {
                          final stageText =
                              item.missingStage == MissingStage.packing
                                  ? 'Reported unavailable during packing'
                                  : 'Reported unavailable during order review';
                          final choiceText = _describeCustomerChoice(item);

                          return Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: PurchoonyColors.warningBorder
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.packSize.trim().isNotEmpty
                                      ? '${item.productName} · ${item.packSize}'
                                      : item.productName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: PurchoonyColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  stageText,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: PurchoonyColors.inkMuted,
                                  ),
                                ),
                                if (item.substituteName != null &&
                                    item.substituteName!.trim().isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    item.substitutePrice != null
                                        ? 'Replacement option: ${item.substituteName} (${formatRupees(item.substitutePrice!)})'
                                        : 'Replacement option: ${item.substituteName}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: PurchoonyColors.ink,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  choiceText,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: item.customerChoice ==
                                            CustomerMissingChoice
                                                .acceptedSubstitute
                                        ? PurchoonyColors.brandGreen
                                        : item.customerChoice ==
                                                CustomerMissingChoice.removed
                                            ? PurchoonyColors.danger
                                            : PurchoonyColors.warningInk,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // 5. Payment & Cash Collection Information Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment Information',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SummaryRow(
                        label: 'Payment method',
                        value: order.paymentMethod.label,
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'Original total',
                        value: formatRupees(order.originalTotal),
                      ),
                      if (billDelta != 0) ...[
                        const SizedBox(height: 6),
                        _SummaryRow(
                          label: billDelta < 0
                              ? 'Missing / removed adjustment'
                              : 'Substitution price adjustment',
                          value: billDelta < 0
                              ? '−${formatRupees(billDelta.abs())}'
                              : '+${formatRupees(billDelta)}',
                          valueColor: billDelta < 0
                              ? PurchoonyColors.brandGreen
                              : PurchoonyColors.warningInk,
                        ),
                      ],
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1),
                      ),
                      _SummaryRow(
                        label: isCancelled
                            ? 'Adjusted total (cancelled)'
                            : 'Adjusted total',
                        value: isCancelled
                            ? '₹0'
                            : formatRupees(order.adjustedTotal),
                        emphasize: true,
                      ),
                      const SizedBox(height: 10),
                      _SummaryRow(
                        label: 'Collection status',
                        value: isCancelled
                            ? 'Not charged (Cancelled)'
                            : !isCod
                                ? 'Recorded on Monthly Khata'
                                : order.cashCollected
                                    ? 'Cash Collected'
                                    : 'Pending Collection',
                        valueColor: isCancelled
                            ? PurchoonyColors.inkMuted
                            : !isCod
                                ? const Color(0xFF1D4ED8)
                                : order.cashCollected
                                    ? PurchoonyColors.brandGreen
                                    : PurchoonyColors.warningInk,
                      ),
                      if (isOutstandingCod) ...[
                        const SizedBox(height: 6),
                        _SummaryRow(
                          label: 'Outstanding COD amount',
                          value: formatRupees(order.adjustedTotal),
                          valueColor: PurchoonyColors.warningInk,
                          emphasize: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // 6. Customer Rating Card (only when stored or closed)
              if (order.deliveryRating != null || isClosed) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Customer Rating',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (order.deliveryRating != null)
                          Row(
                            children: [
                              ...List.generate(
                                5,
                                (i) => Icon(
                                  i < order.deliveryRating!
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  size: 22,
                                  color: PurchoonyColors.brandGreen,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Rated ${order.deliveryRating}/5',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: PurchoonyColors.ink,
                                ),
                              ),
                            ],
                          )
                        else
                          const Text(
                            'Customer did not provide a rating for this order.',
                            style: TextStyle(
                              fontSize: 13,
                              color: PurchoonyColors.inkMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],

              // 7. Reported Item Issues (scoped to this order)
              if (orderIssues.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reported Item Issues',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...orderIssues.map((issue) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.report_problem_outlined,
                                    size: 18,
                                    color: PurchoonyColors.warningInk,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${issue.itemName} · ${issue.reason.label}',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (issue.note.trim().isNotEmpty)
                                          Text(
                                            issue.note,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: PurchoonyColors.inkMuted,
                                            ),
                                          ),
                                        Text(
                                          formatDateTime(issue.createdAt),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: PurchoonyColors.inkSubtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ),
              ],

              // 8. Order Timeline Card
              if (order.logs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Order Timeline',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...order.logs.map((log) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 5),
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: log.status ==
                                              OrderStatus.missingItemAlert
                                          ? PurchoonyColors.warningBorder
                                          : log.status == OrderStatus.cancelled
                                              ? PurchoonyColors.danger
                                              : PurchoonyColors.brandGreen,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          log.status.label,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: PurchoonyColors.ink,
                                          ),
                                        ),
                                        if (log.note.trim().isNotEmpty) ...[
                                          const SizedBox(height: 1),
                                          Text(
                                            log.note,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: PurchoonyColors.inkMuted,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 2),
                                        Text(
                                          formatDateTime(log.timestamp),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: PurchoonyColors.inkSubtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          // Terminal orders (`closed` / `cancelled`) never render operational buttons.
          bottomNavigationBar: canMarkCashSettled
              ? SafeArea(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        top: BorderSide(color: PurchoonyColors.hairline),
                      ),
                    ),
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () => repo.markHelperCashSettled(order.id),
                        icon: const Icon(Icons.payments_outlined, size: 18),
                        label: Text(
                          'Mark COD Cash Collected (${formatRupees(order.adjustedTotal)})',
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  String _describeCustomerChoice(OrderItem item) {
    switch (item.customerChoice) {
      case CustomerMissingChoice.acceptedSubstitute:
        return item.substituteName != null
            ? 'Customer accepted substitution (${item.substituteName}).'
            : 'Customer accepted substitution.';
      case CustomerMissingChoice.removed:
        return item.substituteName != null
            ? 'Customer rejected substitution and removed item from bill.'
            : 'Customer chose to remove item from bill.';
      case CustomerMissingChoice.pending:
        return 'Waiting for customer choice.';
    }
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: foregroundColor,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.emphasize = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool emphasize;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: emphasize ? 14 : 13.5,
              fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
              color: emphasize ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: emphasize ? 15.5 : 13.5,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
            color: valueColor ?? PurchoonyColors.ink,
          ),
        ),
      ],
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: PurchoonyColors.inkMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              color: PurchoonyColors.ink,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
