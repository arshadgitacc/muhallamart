import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
export '../models/models.dart' show UserRole;

class RoleOnboardingResult {
  const RoleOnboardingResult({
    required this.role,
    required this.areaColony,
    required this.phoneNumber,
  });

  final UserRole role;
  final String areaColony;
  final String phoneNumber;
}

/// Screen 01 — Purchoony: Welcome & Role Selection
///
/// Usage:
/// ```dart
/// RoleOnboardingScreen(
///   onContinue: (result) async {
///     // Save role, areaColony, and phoneNumber in Supabase `profiles`
///     // Then navigate to NearbyShopsScreen (customer)
///     // or ShopRegistrationScreen (shopkeeper).
///   },
/// )
/// ```
class RoleOnboardingScreen extends StatefulWidget {
  const RoleOnboardingScreen({
    super.key,
    required this.onContinue,
    this.initialRole = UserRole.customer,
    this.initialArea = '',
    this.initialPhone = '',
  });

  final Future<void> Function(RoleOnboardingResult result) onContinue;
  final UserRole initialRole;
  final String initialArea;
  final String initialPhone;

  @override
  State<RoleOnboardingScreen> createState() => _RoleOnboardingScreenState();
}

class _RoleOnboardingScreenState extends State<RoleOnboardingScreen> {
  static const Color _bgCanvas = Color(0xFFF7F8F6);
  static const Color _brandGreen = Color(0xFF14532D);
  static const Color _inkPrimary = Color(0xFF18181B);
  static const Color _inkMuted = Color(0xFF52525B);
  static const Color _hairline = Color(0xFFE4E4E7);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _areaController;
  late final TextEditingController _phoneController;

  late UserRole _selectedRole;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.initialRole;
    _areaController = TextEditingController(text: widget.initialArea);
    _phoneController = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _areaController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);

    try {
      final rawDigits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
      final normalizedPhone = rawDigits.length == 10 ? '+91$rawDigits' : '+$rawDigits';

      await widget.onContinue(
        RoleOnboardingResult(
          role: _selectedRole,
          areaColony: _areaController.text.trim(),
          phoneNumber: normalizedPhone,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgCanvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header
                const Text(
                  'Purchoony',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: _brandGreen,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your neighborhood kirana, on cash on delivery',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: _inkMuted,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 32),

                // Prompt Heading
                const Text(
                  'How would you like to use Purchoony?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: _inkPrimary,
                    height: 1.25,
                  ),
                ),

                const SizedBox(height: 20),

                // Role Card 1: Customer
                _RoleOptionCard(
                  icon: Icons.person_outline_rounded,
                  title: 'I am a Customer',
                  subtitle:
                      'Browse nearby kirana shops, place orders, and pay cash on delivery.',
                  selected: _selectedRole == UserRole.customer,
                  onTap: () => setState(() => _selectedRole = UserRole.customer),
                ),

                const SizedBox(height: 12),

                // Role Card 2: Shop Owner
                _RoleOptionCard(
                  icon: Icons.storefront_outlined,
                  title: 'I am a Shop Owner',
                  subtitle:
                      'Register your shop, set available stock, review orders, and deliver locally.',
                  selected: _selectedRole == UserRole.shopkeeper,
                  onTap: () => setState(() => _selectedRole = UserRole.shopkeeper),
                ),

                const SizedBox(height: 20),

                // Area & Mobile Form Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enter your area & phone',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _areaController,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: _inputDecoration(
                          label: 'Area / Colony',
                          hint: 'e.g. Indiranagar, 4th Block',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().length < 3) {
                            return 'Enter your area or colony name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleContinue(),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: _inputDecoration(
                          label: 'Mobile Number',
                          hint: '98450 12345',
                          prefixText: '+91 ',
                        ),
                        validator: (value) {
                          final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
                          if (digits.length != 10) {
                            return 'Enter a valid 10-digit mobile number';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Primary Action Button
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _handleContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: _brandGreen.withValues(alpha: 0.6),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Continue',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    String? prefixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      labelStyle: const TextStyle(color: _inkMuted, fontSize: 13),
      hintStyle: const TextStyle(color: Color(0xFFA1A1AA), fontSize: 14),
      prefixStyle: const TextStyle(
        color: _inkPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _brandGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB45309)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB45309), width: 1.5),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  static const Color _brandGreen = Color(0xFF14532D);
  static const Color _inkPrimary = Color(0xFF18181B);
  static const Color _inkMuted = Color(0xFF52525B);
  static const Color _hairline = Color(0xFFE4E4E7);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? _brandGreen : _hairline,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _brandGreen, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: _inkMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? _brandGreen : const Color(0xFFD4D4D8),
                    width: selected ? 2 : 1.5,
                  ),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _brandGreen,
                          ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
