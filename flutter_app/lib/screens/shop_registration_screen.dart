import 'package:flutter/material.dart';

import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';

/// Screen 11 — Register Your Kirana Shop (no maps, no bank/UPI fields)
class ShopRegistrationScreen extends StatefulWidget {
  const ShopRegistrationScreen({
    super.key,
    required this.repo,
    required this.onRegistered,
  });

  final PurchoonyRepository repo;
  final VoidCallback onRegistered;

  @override
  State<ShopRegistrationScreen> createState() => _ShopRegistrationScreenState();
}

class _ShopRegistrationScreenState extends State<ShopRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _openTimeCtrl = TextEditingController(text: '7:00 AM');
  final _closeTimeCtrl = TextEditingController(text: '10:00 PM');
  final _minOrderCtrl = TextEditingController(text: '100');

  final List<String> _allCategories = const [
    'Atta & Rice',
    'Dal & Pulses',
    'Oil & Ghee',
    'Dairy',
    'Spices & Staples',
    'Snacks',
  ];

  final Set<String> _selectedCategories = {
    'Atta & Rice',
    'Dal & Pulses',
    'Oil & Ghee',
    'Dairy',
  };

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _landmarkCtrl.dispose();
    _openTimeCtrl.dispose();
    _closeTimeCtrl.dispose();
    _minOrderCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.repo.registerShop(
      name: _shopNameCtrl.text.trim(),
      ownerName: _ownerNameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      streetLandmark: _landmarkCtrl.text.trim(),
      openTime: _openTimeCtrl.text.trim(),
      closeTime: _closeTimeCtrl.text.trim(),
      minOrderAmount: double.tryParse(_minOrderCtrl.text.trim()) ?? 0,
      categories: _selectedCategories.toList(),
    );
    widget.onRegistered();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Register Your Kirana Shop')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            const Text(
              'Start receiving Cash on Delivery orders from nearby homes.',
              style: TextStyle(fontSize: 13.5, color: PurchoonyColors.inkMuted),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _shopNameCtrl,
              decoration: const InputDecoration(labelText: 'Shop Name', hintText: 'Sri Lakshmi Provision Store'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your shop name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ownerNameCtrl,
              decoration: const InputDecoration(labelText: 'Owner Name', hintText: 'Venkatesh Rao'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter owner name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Shop Mobile Number', hintText: '+91 98450 67890'),
              validator: (v) => (v == null || v.trim().length < 10) ? 'Enter valid mobile number' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _landmarkCtrl,
              decoration: const InputDecoration(
                labelText: 'Street, Landmark & Area',
                hintText: '4th Block Main Road, Near Bus Stop',
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter shop street/landmark' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _openTimeCtrl,
                    decoration: const InputDecoration(labelText: 'Opening Time'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _closeTimeCtrl,
                    decoration: const InputDecoration(labelText: 'Closing Time'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _minOrderCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Minimum Order Amount (₹)'),
            ),
            const SizedBox(height: 20),
            const Text('Basic Categories You Keep', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _allCategories.map((cat) {
                final selected = _selectedCategories.contains(cat);
                return FilterChip(
                  label: Text(cat),
                  selected: selected,
                  selectedColor: PurchoonyColors.brandGreenSoft,
                  checkmarkColor: PurchoonyColors.brandGreen,
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        _selectedCategories.add(cat);
                      } else {
                        _selectedCategories.remove(cat);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _submit,
              child: const Text('Register & Set My Stock'),
            ),
          ),
        ),
      ),
    );
  }
}
