import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import '../widgets/common_widgets.dart';

/// Screen 09 — Report a Missing, Damaged, or Wrong-Pack Item
class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({
    super.key,
    required this.repo,
    required this.order,
  });

  final PurchoonyRepository repo;
  final PurchoonyOrder order;

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  String? _selectedItemName;
  IssueReason _reason = IssueReason.missing;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final delivered = widget.order.items
        .where((i) => i.availability != ItemAvailability.missing)
        .toList();
    if (delivered.isNotEmpty) {
      _selectedItemName = delivered.first.productName;
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.order.items;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Report an Item Issue', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              'Order #${widget.order.orderCode} · ${widget.order.shopName}',
              style: const TextStyle(fontSize: 12, color: PurchoonyColors.inkMuted, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Which item had an issue?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...items.map((item) => InkWell(
                        onTap: () => setState(() => _selectedItemName = item.productName),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Checkbox(
                                value: _selectedItemName == item.productName,
                                activeColor: PurchoonyColors.warningBorder,
                                onChanged: (_) => setState(() => _selectedItemName = item.productName),
                              ),
                              ProductThumbnail(
                                name: item.productName,
                                size: 40,
                                borderRadius: 8,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${item.productName} ${item.packSize} (x${item.quantity})',
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ),
                              Text(
                                formatRupees(item.unitPrice * item.quantity),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('What happened?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: IssueReason.values.map((reason) {
                      final selected = _reason == reason;
                      return ChoiceChip(
                        label: Text(reason.label),
                        selected: selected,
                        onSelected: (_) => setState(() => _reason = reason),
                        selectedColor: PurchoonyColors.brandGreenSoft,
                        side: BorderSide(
                          color: selected ? PurchoonyColors.brandGreen : PurchoonyColors.hairline,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Short note for the shopkeeper', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Milk packet was not inside the bag.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'The shopkeeper will call or adjust your cash amount before closing the order.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () {
                    widget.repo.reportOrderIssue(
                      orderId: widget.order.id,
                      itemName: _selectedItemName ?? 'Order item',
                      reason: _reason,
                      note: _noteController.text.trim(),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Issue sent to shopkeeper.')),
                    );
                    Navigator.of(context).pop();
                  },
                  child: const Text('Send Issue to Shopkeeper'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
