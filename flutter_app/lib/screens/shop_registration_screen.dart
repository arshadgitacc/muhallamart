import 'package:flutter/material.dart';

import '../config/supabase_config.dart';
import '../models/models.dart';
import '../services/location_service.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';
import 'map_location_picker_screen.dart';

/// Screen 11 — Shopkeeper Onboarding Request & Pending Admin Approval
/// Shopkeepers submit basic store details after login & email OTP verification.
/// Admin reviews and approves the request in the background before the store goes live.
class ShopRegistrationScreen extends StatefulWidget {
  const ShopRegistrationScreen({
    super.key,
    required this.repo,
    this.onRegistered,
    this.onSwitchToCustomerMode,
  });

  final PurchoonyRepository repo;
  final VoidCallback? onRegistered;
  final VoidCallback? onSwitchToCustomerMode;

  @override
  State<ShopRegistrationScreen> createState() => _ShopRegistrationScreenState();
}

class _ShopRegistrationScreenState extends State<ShopRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameCtrl = TextEditingController();
  late final TextEditingController _ownerNameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _areaCtrl;
  final _landmarkCtrl = TextEditingController();
  final _openTimeCtrl = TextEditingController(text: '7:00 AM');
  final _closeTimeCtrl = TextEditingController(text: '10:00 PM');
  final _minOrderCtrl = TextEditingController(text: '100');
  final _notesCtrl = TextEditingController();
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;

  bool _capturingGps = false;
  bool _submitting = false;
  bool _editingExisting = false;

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
    final existing = widget.repo.currentOnboardingRequest;
    final acc = widget.repo.currentAccount;

    _shopNameCtrl.text = existing?.shopName ?? '';
    _ownerNameCtrl = TextEditingController(
      text: existing?.ownerName ?? acc?.fullName ?? '',
    );
    _phoneCtrl = TextEditingController(
      text: existing?.phone ?? acc?.phone ?? widget.repo.customerPhone,
    );
    _areaCtrl = TextEditingController(
      text: existing?.areaColony ?? acc?.areaColony ?? widget.repo.areaColony,
    );
    _landmarkCtrl.text = existing?.streetLandmark ?? '';
    _openTimeCtrl.text = existing?.openTime ?? '7:00 AM';
    _closeTimeCtrl.text = existing?.closeTime ?? '10:00 PM';
    _minOrderCtrl.text = existing != null
        ? existing.minOrderAmount.round().toString()
        : '100';
    _notesCtrl.text = existing?.businessNotes ?? '';
    if (existing != null && existing.categories.isNotEmpty) {
      _selectedCategories
        ..clear()
        ..addAll(existing.categories);
    }

    _latCtrl = TextEditingController(
      text: (existing?.latitude ?? widget.repo.userLocation.latitude)
          .toStringAsFixed(4),
    );
    _lngCtrl = TextEditingController(
      text: (existing?.longitude ?? widget.repo.userLocation.longitude)
          .toStringAsFixed(4),
    );
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _areaCtrl.dispose();
    _landmarkCtrl.dispose();
    _openTimeCtrl.dispose();
    _closeTimeCtrl.dispose();
    _minOrderCtrl.dispose();
    _notesCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _openMapPicker({
    double? seedLat,
    double? seedLng,
    bool hasLocationPermission = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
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
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Shop pinned at (${picked.latitude.toStringAsFixed(5)}, ${picked.longitude.toStringAsFixed(5)})',
        ),
      ),
    );
  }

  Future<void> _captureShopLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _capturingGps = true);
    try {
      final result = await LocationService.fetchCurrentForegroundLocation(
        defaultLabel: 'GPS shop entrance',
      );
      if (!mounted) return;
      if (!result.permissionGranted || result.location == null) {
        messenger.showSnackBar(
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _submitting = true);
    try {
      final lat = double.tryParse(_latCtrl.text.trim());
      final lng = double.tryParse(_lngCtrl.text.trim());
      await widget.repo.submitShopOnboardingRequest(
        shopName: _shopNameCtrl.text.trim(),
        ownerName: _ownerNameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        streetLandmark: _landmarkCtrl.text.trim(),
        area: _areaCtrl.text.trim(),
        openTime: _openTimeCtrl.text.trim(),
        closeTime: _closeTimeCtrl.text.trim(),
        minOrderAmount: double.tryParse(_minOrderCtrl.text.trim()) ?? 0,
        categories: _selectedCategories.toList(),
        latitude: lat,
        longitude: lng,
        businessNotes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() => _editingExisting = false);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Onboarding request submitted! Pending admin approval.',
          ),
        ),
      );
      widget.onRegistered?.call();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not submit request: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.repo,
      builder: (context, _) {
        final request = widget.repo.currentOnboardingRequest;
        final status = widget.repo.onboardingStatus;

        if (status == ShopOnboardingStatus.pendingApproval &&
            request != null &&
            !_editingExisting) {
          return _buildPendingApprovalScaffold(request);
        }
        return _buildRequestFormScaffold(request, status);
      },
    );
  }

  Widget _buildPendingApprovalScaffold(ShopOnboardingRequest request) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop Onboarding Status'),
        actions: [
          if (widget.repo.canSwitchRole && widget.onSwitchToCustomerMode != null)
            TextButton(
              onPressed: widget.onSwitchToCustomerMode,
              child: const Text('Customer'),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => widget.repo.signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 22,
                        backgroundColor: Color(0xFFFEF3C7),
                        child: Icon(
                          Icons.hourglass_top_rounded,
                          color: Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pending Admin Approval',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Application ${request.id}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: PurchoonyColors.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Your shop onboarding request has been received. Once the admin verifies your shop info in the background, your store will automatically be onboarded and open to nearby customers.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: PurchoonyColors.inkMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _OnboardingStepTile(
                    done: true,
                    title: 'Account & Email OTP Verified',
                    subtitle: 'Owner email confirmed',
                  ),
                  const _OnboardingStepTile(
                    done: true,
                    title: 'Onboarding Request Submitted',
                    subtitle: 'Basic shop details & coordinates saved',
                  ),
                  const _OnboardingStepTile(
                    done: false,
                    title: 'Admin Approval & Store Activation',
                    subtitle: 'Waiting for background admin verification',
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
                  const Text(
                    'Submitted Shop Info',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                  ),
                  const Divider(height: 18),
                  _DetailRow('Shop Name', request.shopName),
                  _DetailRow('Owner', request.ownerName),
                  _DetailRow('Email', request.ownerEmail),
                  _DetailRow('Phone', request.phone),
                  _DetailRow('Area / Colony', request.areaColony),
                  _DetailRow('Landmark', request.streetLandmark),
                  _DetailRow('Hours', '${request.openTime} – ${request.closeTime}'),
                  _DetailRow('Min Order', '₹${request.minOrderAmount.round()}'),
                  _DetailRow('Categories', request.categories.join(', ')),
                  if (request.businessNotes.isNotEmpty)
                    _DetailRow('Notes / License', request.businessNotes),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _editingExisting = true),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit Request'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final next =
                        await widget.repo.refreshShopOnboardingStatus();
                    if (!mounted) return;
                    messenger.showSnackBar(
                      SnackBar(content: Text('Status: ${next.label}')),
                    );
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Check Status'),
                ),
              ),
            ],
          ),
          if (!SupabaseConfig.isConfigured) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PurchoonyColors.brandGreenSoft.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: PurchoonyColors.brandGreen.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Offline Preview Helper',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PurchoonyColors.brandGreen,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Admin panel will be added next. Tap below to simulate background admin approval and open your live shop dashboard.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: PurchoonyColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        widget.repo.simulateAdminApprovalForDemo();
                        widget.onRegistered?.call();
                      },
                      child: const Text('Simulate Admin Approval (Preview)'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRequestFormScaffold(
    ShopOnboardingRequest? existing,
    ShopOnboardingStatus status,
  ) {
    final account = widget.repo.currentAccount;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop Onboarding Request'),
        actions: [
          if (widget.repo.canSwitchRole && widget.onSwitchToCustomerMode != null)
            TextButton(
              onPressed: widget.onSwitchToCustomerMode,
              child: const Text('Customer'),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => widget.repo.signOut(),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PurchoonyColors.brandGreenSoft.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account != null
                        ? 'Signed in as ${account.email} (Verified)'
                        : 'Verified Shop Owner',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: PurchoonyColors.brandGreen,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Provide your basic shop info to request onboarding. Once admin approves in the background, your store goes live to nearby customers.',
                    style: TextStyle(
                      fontSize: 13,
                      color: PurchoonyColors.ink,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (status == ShopOnboardingStatus.rejected &&
                existing?.adminNotes != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Text(
                  'Admin note: ${existing!.adminNotes!}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF991B1B),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _shopNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Shop Name',
                hintText: 'Sri Lakshmi Provision Store',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter your shop name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _ownerNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Owner Name',
                hintText: 'Venkatesh Rao',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter owner name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Shop Mobile Number',
                hintText: '+91 98450 67890',
              ),
              validator: (v) => (v == null || v.trim().length < 10)
                  ? 'Enter valid mobile number'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _areaCtrl,
              decoration: const InputDecoration(
                labelText: 'Area / Colony',
                hintText: 'Indiranagar, 4th Block',
              ),
              validator: (v) => (v == null || v.trim().length < 3)
                  ? 'Enter area or colony'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _landmarkCtrl,
              decoration: const InputDecoration(
                labelText: 'Street & Landmark',
                hintText: '4th Block Main Road, Near Bus Stop',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter shop street/landmark'
                  : null,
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
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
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
                    'Verified once by admin so nearby homes see exact walking distance.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: PurchoonyColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _latCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Latitude'),
                          validator: (v) =>
                              double.tryParse((v ?? '').trim()) == null
                                  ? 'Invalid'
                                  : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _lngCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          decoration: const InputDecoration(labelText: 'Longitude'),
                          validator: (v) =>
                              double.tryParse((v ?? '').trim()) == null
                                  ? 'Invalid'
                                  : null,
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
              decoration:
                  const InputDecoration(labelText: 'Minimum Order Amount (₹)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'GSTIN / Shop License / Note for Admin (Optional)',
                hintText: 'e.g. Udyam / FSSAI registration or delivery coverage notes',
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Basic Categories You Keep',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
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
          child: Row(
            children: [
              if (_editingExisting) ...[
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () => setState(() => _editingExisting = false),
                      child: const Text('Cancel'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _editingExisting
                                ? 'Update Onboarding Request'
                                : 'Submit Onboarding Request',
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingStepTile extends StatelessWidget {
  const _OnboardingStepTile({
    required this.done,
    required this.title,
    required this.subtitle,
  });

  final bool done;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 20,
            color: done ? PurchoonyColors.brandGreen : const Color(0xFFD97706),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PurchoonyColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: PurchoonyColors.inkMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
