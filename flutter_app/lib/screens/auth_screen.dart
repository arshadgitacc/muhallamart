import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/purchoony_repository.dart';
import '../theme/purchoony_theme.dart';

enum _AuthView { login, signUp, verifyOtp, forgotPassword }

/// Email-based Authentication screen for both Customers and Shopkeepers:
/// - Sign In (Password or Email OTP)
/// - Sign Up (Customer or Shop Owner) + 6-digit Email OTP Verification
/// - Forgot Password (Email -> 6-digit OTP -> New Password)
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.repo});

  final PurchoonyRepository repo;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  _AuthView _view = _AuthView.login;
  UserRole _signUpRole = UserRole.customer;

  final _loginFormKey = GlobalKey<FormState>();
  final _signUpFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _forgotFormKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  late final TextEditingController _areaCtrl;
  final _otpCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureNewPassword = true;
  bool _loginWithOtpMode = false;
  bool _recoveryOtpSent = false;
  bool _isBusy = false;

  EmailOtpPurpose _otpPurpose = EmailOtpPurpose.signup;
  String? _pendingEmail;
  String? _demoOtpHint;
  String? _errorText;
  String? _infoText;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  bool get _isSupabaseAuth => widget.repo.isSupabaseAuthMode;
  bool get _showDemoControls =>
      widget.repo.isLocalDemoAuthAllowed && !_isSupabaseAuth;
  int get _defaultResendCooldownSeconds => _isSupabaseAuth ? 60 : 30;

  @override
  void initState() {
    super.initState();
    _areaCtrl = TextEditingController(text: widget.repo.areaColony);
    if (_isSupabaseAuth) {
      _loginWithOtpMode = true;
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _areaCtrl.dispose();
    _otpCtrl.dispose();
    _newPasswordCtrl.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 30]) {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  void _switchView(_AuthView next) {
    setState(() {
      _view = next;
      _errorText = null;
      _infoText = null;
      if (next != _AuthView.forgotPassword) {
        _recoveryOtpSent = false;
      }
    });
  }

  String _normalizePhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    return '+$digits';
  }

  Future<void> _handleLogin() async {
    if (!_loginFormKey.currentState!.validate() || _isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isBusy = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      final email = _emailCtrl.text.trim().toLowerCase();
      if (_isSupabaseAuth || _loginWithOtpMode) {
        final res = _isSupabaseAuth
            ? await widget.repo.sendPasswordlessEmailOtp(email: email)
            : await widget.repo.sendEmailLoginOtp(email);
        if (!mounted) return;
        if (!res.success) {
          setState(() => _errorText = res.message);
          return;
        }
        setState(() {
          _pendingEmail = email;
          _otpPurpose = EmailOtpPurpose.login;
          _demoOtpHint = _showDemoControls ? res.demoOtpCode : null;
          _otpCtrl.clear();
          _infoText = res.message;
          _view = _AuthView.verifyOtp;
        });
        _startCooldown(_defaultResendCooldownSeconds);
        return;
      }

      final res = await widget.repo.loginWithEmail(
        email: email,
        password: _passwordCtrl.text,
      );
      if (!mounted) return;
      if (res.requiresOtp) {
        setState(() {
          _pendingEmail = email;
          _otpPurpose = EmailOtpPurpose.signup;
          _demoOtpHint = res.demoOtpCode;
          _otpCtrl.clear();
          _infoText = res.message;
          _view = _AuthView.verifyOtp;
        });
        _startCooldown();
        return;
      }
      if (!res.success) {
        setState(() => _errorText = res.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleSignUp() async {
    if (!_signUpFormKey.currentState!.validate() || _isBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isBusy = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      final email = _emailCtrl.text.trim().toLowerCase();
      final res = _isSupabaseAuth
          ? await widget.repo.sendPasswordlessEmailOtp(
              email: email,
              fullName: _nameCtrl.text.trim(),
              phone: _normalizePhone(_phoneCtrl.text),
              areaColony: _areaCtrl.text.trim(),
              role: _signUpRole,
              shouldCreateUser: true,
            )
          : await widget.repo.signUpWithEmail(
              email: email,
              password: _passwordCtrl.text,
              fullName: _nameCtrl.text.trim(),
              phone: _normalizePhone(_phoneCtrl.text),
              areaColony: _areaCtrl.text.trim(),
              role: _signUpRole,
            );
      if (!mounted) return;
      if (!res.success) {
        setState(() => _errorText = res.message);
        return;
      }
      if (res.requiresOtp) {
        setState(() {
          _pendingEmail = email;
          _otpPurpose =
              _isSupabaseAuth ? EmailOtpPurpose.login : EmailOtpPurpose.signup;
          _demoOtpHint = _showDemoControls ? res.demoOtpCode : null;
          _otpCtrl.clear();
          _infoText = res.message;
          _view = _AuthView.verifyOtp;
        });
        _startCooldown(_defaultResendCooldownSeconds);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (!_otpFormKey.currentState!.validate() || _isBusy) return;
    FocusScope.of(context).unfocus();
    final email = _pendingEmail ?? _emailCtrl.text.trim().toLowerCase();
    setState(() {
      _isBusy = true;
      _errorText = null;
    });

    try {
      final res = await widget.repo.verifyEmailOtp(
        email: email,
        code: _otpCtrl.text.trim(),
        purpose: _otpPurpose,
      );
      if (!mounted) return;
      if (!res.success) {
        setState(() => _errorText = res.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleResendOtp() async {
    if (_resendCooldown > 0 || _isBusy) return;
    final email = _pendingEmail ?? _emailCtrl.text.trim().toLowerCase();
    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      final res = await widget.repo.resendEmailOtp(
        email: email,
        purpose: _otpPurpose,
      );
      if (!mounted) return;
      if (res.success) {
        setState(() {
          _demoOtpHint = _showDemoControls ? res.demoOtpCode : null;
          _infoText = res.message;
        });
        _startCooldown(_defaultResendCooldownSeconds);
      } else {
        setState(() => _errorText = res.message);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleForgotPassword() async {
    if (!_forgotFormKey.currentState!.validate() || _isBusy) return;
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim().toLowerCase();
    setState(() {
      _isBusy = true;
      _errorText = null;
      _infoText = null;
    });

    try {
      if (!_recoveryOtpSent) {
        final res = await widget.repo.sendForgotPasswordOtp(email);
        if (!mounted) return;
        if (!res.success) {
          setState(() => _errorText = res.message);
          return;
        }
        setState(() {
          _recoveryOtpSent = true;
          _pendingEmail = email;
          _demoOtpHint = res.demoOtpCode;
          _otpCtrl.clear();
          _newPasswordCtrl.clear();
          _infoText = res.message;
        });
        _startCooldown();
      } else {
        final res = await widget.repo.resetPasswordWithOtp(
          email: email,
          code: _otpCtrl.text.trim(),
          newPassword: _newPasswordCtrl.text,
        );
        if (!mounted) return;
        if (!res.success) {
          setState(() => _errorText = res.message);
          return;
        }
        setState(() {
          _view = _AuthView.login;
          _recoveryOtpSent = false;
          _demoOtpHint = null;
          _passwordCtrl.clear();
          _infoText = res.message;
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _quickDemoSignIn(String email) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorText = null;
      _infoText = null;
    });
    try {
      final result = await widget.repo.loginWithEmail(
        email: email,
        password: 'Password@1',
      );
      if (!mounted || result.success) return;
      setState(() {
        _errorText = result.message ?? 'Could not sign in to the demo account.';
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PurchoonyColors.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Purchoony',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                      color: PurchoonyColors.brandGreen,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your neighborhood kirana, on cash on delivery',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: PurchoonyColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 22),

                  if (_view == _AuthView.login || _view == _AuthView.signUp)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE4E4E7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _ModeTabButton(
                              label: 'Sign In',
                              selected: _view == _AuthView.login,
                              onTap: () => _switchView(_AuthView.login),
                            ),
                          ),
                          Expanded(
                            child: _ModeTabButton(
                              label: 'Create Account',
                              selected: _view == _AuthView.signUp,
                              onTap: () => _switchView(_AuthView.signUp),
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (widget.repo.authNoticeMessage != null &&
                      _errorText == null) ...[
                    const SizedBox(height: 14),
                    _BannerCard(
                      message: widget.repo.authNoticeMessage!,
                      isError: true,
                    ),
                  ],
                  if (_errorText != null) ...[
                    const SizedBox(height: 14),
                    _BannerCard(
                      message: _errorText!,
                      isError: true,
                    ),
                  ],
                  if (_infoText != null) ...[
                    const SizedBox(height: 14),
                    _BannerCard(
                      message: _infoText!,
                      isError: false,
                    ),
                  ],

                  const SizedBox(height: 16),

                  if (_view == _AuthView.login) _buildLoginCard(),
                  if (_view == _AuthView.signUp) _buildSignUpCard(),
                  if (_view == _AuthView.verifyOtp) _buildVerifyOtpCard(),
                  if (_view == _AuthView.forgotPassword && !_isSupabaseAuth)
                    _buildForgotPasswordCard(),

                  if (_showDemoControls &&
                      (_view == _AuthView.login || _view == _AuthView.signUp)) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PurchoonyColors.hairline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Quick Demo Accounts (Development Only — Not Production Auth)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: PurchoonyColors.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: _isBusy
                                    ? null
                                    : () => _quickDemoSignIn('ramesh@purchoony.in'),
                                child: const Text('Customer'),
                              ),
                              OutlinedButton(
                                onPressed: _isBusy
                                    ? null
                                    : () => _quickDemoSignIn('newshop@purchoony.in'),
                                child: const Text('New Shop (Onboarding)'),
                              ),
                              OutlinedButton(
                                onPressed: _isBusy
                                    ? null
                                    : () => _quickDemoSignIn('lakshmi@purchoony.in'),
                                child: const Text('Approved Shop'),
                              ),
                              OutlinedButton(
                                onPressed: _isBusy
                                    ? null
                                    : () => _quickDemoSignIn('admin@purchoony.in'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF1E293B),
                                ),
                                child: const Text('Admin Panel'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginCard() {
    return Form(
      key: _loginFormKey,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Welcome back',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Sign in as a Customer or Shop Owner with your email.',
                style: TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  hintText: 'you@example.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  final val = (v ?? '').trim();
                  if (!val.contains('@') || !val.contains('.')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              if (!_isSupabaseAuth && !_loginWithOtpMode) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _handleLogin(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) {
                    if ((v ?? '').length < 6) {
                      return 'Enter your password (min 6 characters)';
                    }
                    return null;
                  },
                ),
              ],
              if (!_isSupabaseAuth) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () =>
                          setState(() => _loginWithOtpMode = !_loginWithOtpMode),
                      child: Text(
                        _loginWithOtpMode
                            ? 'Use password instead'
                            : 'Sign in with Email OTP',
                      ),
                    ),
                    TextButton(
                      onPressed: () => _switchView(_AuthView.forgotPassword),
                      child: const Text('Forgot password?'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isBusy ? null : _handleLogin,
                  child: _isBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          (_isSupabaseAuth || _loginWithOtpMode)
                              ? 'Send Email OTP'
                              : 'Sign In',
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSignUpCard() {
    return Form(
      key: _signUpFormKey,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create your account',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Verify your email once via OTP to get started.',
                style: TextStyle(fontSize: 13, color: PurchoonyColors.inkMuted),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _RolePill(
                      icon: Icons.person_outline,
                      title: 'Customer',
                      caption: 'Order immediately',
                      selected: _signUpRole == UserRole.customer,
                      onTap: () =>
                          setState(() => _signUpRole = UserRole.customer),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _RolePill(
                      icon: Icons.storefront_outlined,
                      title: 'Shop Owner',
                      caption: 'Submit onboarding',
                      selected: _signUpRole == UserRole.shopkeeper,
                      onTap: () =>
                          setState(() => _signUpRole = UserRole.shopkeeper),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  hintText: 'Ramesh Kumar',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 2) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  hintText: 'you@example.com',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  final val = (v ?? '').trim();
                  if (!val.contains('@') || !val.contains('.')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: const InputDecoration(
                  labelText: 'Mobile Number',
                  hintText: '98450 12345',
                  prefixText: '+91 ',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (v) {
                  final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                  if (digits.length != 10) {
                    return 'Enter a 10-digit mobile number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _areaCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Area / Colony',
                  hintText: 'Indiranagar, 4th Block',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
                validator: (v) => (v == null || v.trim().length < 3)
                    ? 'Enter your neighborhood / area'
                    : null,
              ),
              if (!_isSupabaseAuth) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Minimum 6 characters required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirmPasswordCtrl,
                  obscureText: _obscurePassword,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.lock_reset_outlined),
                  ),
                  validator: (v) {
                    if (v != _passwordCtrl.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isBusy ? null : _handleSignUp,
                  child: _isBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _signUpRole == UserRole.shopkeeper
                              ? 'Create Account & Verify Email'
                              : 'Sign Up & Verify Email',
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVerifyOtpCard() {
    final email = _pendingEmail ?? _emailCtrl.text.trim();
    return Form(
      key: _otpFormKey,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => _switchView(_AuthView.login),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Expanded(
                    child: Text(
                      'Verify Email OTP',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the 6-digit verification code sent to $email.',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: PurchoonyColors.inkMuted,
                ),
              ),
              if (_showDemoControls && _demoOtpHint != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PurchoonyColors.brandGreenSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Demo Email OTP: $_demoOtpHint',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: PurchoonyColors.brandGreen,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _otpCtrl.text = _demoOtpHint!,
                        child: const Text('Auto-fill'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 6,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: '6-digit Email OTP',
                  hintText: _showDemoControls ? '123456' : '••••••',
                ),
                validator: (v) {
                  if ((v ?? '').trim().length != 6) {
                    return 'Enter the 6-digit OTP code';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isBusy ? null : _handleVerifyOtp,
                  child: _isBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Verify & Continue'),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed:
                    (_resendCooldown > 0 || _isBusy) ? null : _handleResendOtp,
                child: Text(
                  _resendCooldown > 0
                      ? 'Resend OTP in ${_resendCooldown}s'
                      : 'Resend Email OTP',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForgotPasswordCard() {
    return Form(
      key: _forgotFormKey,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => _switchView(_AuthView.login),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Expanded(
                    child: Text(
                      'Reset Password',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _recoveryOtpSent
                    ? 'Enter the 6-digit OTP sent to ${_emailCtrl.text.trim()} and choose a new password.'
                    : 'Enter your registered email to receive a 6-digit recovery OTP.',
                style: const TextStyle(
                  fontSize: 13.5,
                  color: PurchoonyColors.inkMuted,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailCtrl,
                enabled: !_recoveryOtpSent,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Registered Email',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
                validator: (v) {
                  final val = (v ?? '').trim();
                  if (!val.contains('@') || !val.contains('.')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              if (_recoveryOtpSent) ...[
                if (_demoOtpHint != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: PurchoonyColors.brandGreenSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Demo Recovery OTP: $_demoOtpHint',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: PurchoonyColors.brandGreen,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _otpCtrl.text = _demoOtpHint!,
                          child: const Text('Auto-fill'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _otpCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(
                    labelText: '6-digit Recovery OTP',
                    prefixIcon: Icon(Icons.pin_outlined),
                  ),
                  validator: (v) => (v ?? '').trim().length != 6
                      ? 'Enter the 6-digit OTP'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _newPasswordCtrl,
                  obscureText: _obscureNewPassword,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () => setState(
                        () => _obscureNewPassword = !_obscureNewPassword,
                      ),
                      icon: Icon(
                        _obscureNewPassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 6)
                      ? 'Minimum 6 characters required'
                      : null,
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isBusy ? null : _handleForgotPassword,
                  child: _isBusy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _recoveryOtpSent
                              ? 'Update Password'
                              : 'Send Recovery OTP',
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

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: selected ? PurchoonyColors.ink : PurchoonyColors.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({
    required this.icon,
    required this.title,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? PurchoonyColors.brandGreenSoft.withValues(alpha: 0.7)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                selected ? PurchoonyColors.brandGreen : PurchoonyColors.hairline,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected
                  ? PurchoonyColors.brandGreen
                  : PurchoonyColors.inkMuted,
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              style: const TextStyle(
                fontSize: 11.5,
                color: PurchoonyColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFEF2F2) : PurchoonyColors.brandGreenSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isError
              ? const Color(0xFFFCA5A5)
              : PurchoonyColors.brandGreen.withValues(alpha: 0.3),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isError ? const Color(0xFF991B1B) : PurchoonyColors.brandGreen,
        ),
      ),
    );
  }
}
