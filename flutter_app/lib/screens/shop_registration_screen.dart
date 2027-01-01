import 'package:flutter/material.dart';

import '../services/location_service.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import 'map_location_picker_screen.dart';

/// Screen 11 — Register Your Kirana Shop (captures physical shop coordinates)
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
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  bool _capturingGps = false;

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
  void initState() {
    super.initState();
    _latCtrl = TextEditingController(
      text: widget.repo.userLocation.latitude.toStringAsFixed(4),
    );
    _lngCtrl = TextEditingController(
      text: widget.repo.userLocation.longitude.toStringAsFixed(4),
    );
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _landmarkCtrl.dispose();
    _openTimeCtrl.dispose();
    _closeTimeCtrl.dispose();
    _minOrderCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _openMapPicker({
    double? seedLat,
    double? seedLng,
    bool hasLocationPermission = false,
  }) async {
    final startLat = seedLat ??
        double.tryParse(_latCtrl.text.trim()) ??
        widget.repo.userLocation.latitude;
    final startLng = seedLng ??
        double.tryParse(_lngCtrl.text.trim()) ??
        widget.repo.userLocation.longitude;

    final picked = await Navigator.of(context).push<PickedMapLocation>(
      MaterialPageRoute(
        builder: (_) => MapLocationPickerScreen(
          initialLatitude: startLat,
          initialLongitude: startLng,
          initialLabel: _landmarkCtrl.text.trim(),
          isShopPin: true,
          nearbyShops: widget.repo.nearbyShopsSorted,
          hasLocationPermission: hasLocationPermission,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _latCtrl.text = picked.latitude.toStringAsFixed(5);
    _lngCtrl.text = picked.longitude.toStringAsFixed(5);
    if (_landmarkCtrl.text.trim().isEmpty && picked.label.isNotEmpty) {
      _landmarkCtrl.text = picked.label;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Shop pinned at (${picked.latitude.toStringAsFixed(5)}, ${picked.longitude.toStringAsFixed(5)})',
        ),
      ),
    );
  }

  Future<void> _captureShopLocation() async {
    setState(() => _capturingGps = true);
    try {
      final result = await LocationService.fetchCurrentForegroundLocation(
        defaultLabel: 'GPS shop entrance',
      );
      if (!mounted) return;
      if (!result.permissionGranted || result.location == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message ??
                  'Could not get GPS right now. Pin your shop on the map instead.',
            ),
          ),
        );
        await _openMapPicker(hasLocationPermission: false);
        return;
      }
      final loc = result.location!;
      await _openMapPicker(
        seedLat: loc.latitude,
        seedLng: loc.longitude,
        hasLocationPermission: true,
      );
    } finally {
      if (mounted) setState(() => _capturingGps = false);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    widget.repo.registerShop(
      name: _shopNameCtrl.text.trim(),
      ownerName: _ownerNameCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      streetLandmark: _landmarkCtrl.text.trim(),
      openTime: _openTimeCtrl.text.trim(),
      closeTime: _closeTimeCtrl.text.trim(),
      minOrderAmount: double.tryParse(_minOrderCtrl.text.trim()) ?? 0,
      categories: _selectedCategories.toList(),
      latitude: lat,
      longitude: lng,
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
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PurchoonyColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Physical shop location',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _capturingGps ? null : _captureShopLocation,
                        icon: const Icon(Icons.my_location_rounded, size: 16),
                        label: Text(_capturingGps ? 'Capturing...' : 'Use GPS'),
                      ),
                      TextButton.icon(
                        onPressed: () => _openMapPicker(),
                        icon: const Icon(Icons.map_outlined, size: 16),
                        label: const Text('Map'),
                      ),
                    ],
                  ),
                  const Text(
                    'Saved once so customers near your store see the exact walk distance.',
                    style: TextStyle(fontSize: 12.5, color: PurchoonyColors.inkMuted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _latCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(labelText: 'Latitude'),
                          validator: (v) => double.tryParse((v ?? '').trim()) == null ? 'Invalid' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _lngCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          decoration: const InputDecoration(labelText: 'Longitude'),
                          validator: (v) => double.tryParse((v ?? '').trim()) == null ? 'Invalid' : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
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
