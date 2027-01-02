import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'models/models.dart';
import 'screens/admin_approval_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/customer_shell.dart';
import 'screens/shop_registration_screen.dart';
import 'screens/shopkeeper_shell.dart';
import 'services/purchoony_repository.dart';
import 'theme/purchoony_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase for real Email OTP Auth when explicitly opted in,
  // keeping operational tables local (`SupabaseConfig.isConfigured == false`).
  if (SupabaseConfig.shouldUseSupabaseAuth) {
    await Supabase.initialize(
      url: SupabaseConfig.authUrl,
      anonKey: SupabaseConfig.authPublishableKey,
    );
  } else if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }

  final repo = PurchoonyRepository();
  await repo.initialize();

  runApp(PurchoonyApp(repo: repo));
}

class PurchoonyApp extends StatefulWidget {
  const PurchoonyApp({super.key, this.repo});

  final PurchoonyRepository? repo;

  @override
  State<PurchoonyApp> createState() => _PurchoonyAppState();
}

class _PurchoonyAppState extends State<PurchoonyApp> {
  late final PurchoonyRepository _repo;
  late final bool _ownsRepo;

  @override
  void initState() {
    super.initState();
    _ownsRepo = widget.repo == null;
    _repo = widget.repo ?? PurchoonyRepository();
    if (_ownsRepo && !_repo.isInitialized) {
      _repo.initialize();
    }
  }

  @override
  void dispose() {
    if (_ownsRepo) {
      _repo.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _repo,
      builder: (context, _) {
        Widget home;
        if (_repo.isPasswordRecoveryPending) {
          home = AuthScreen(repo: _repo, initialPasswordRecoveryMode: true);
        } else if (!_repo.isSignedIn || !_repo.isEmailVerified) {
          home = AuthScreen(repo: _repo);
        } else if (_repo.canAccessAdminPanel) {
          home = AdminApprovalScreen(
            repo: _repo,
            onExitAdminMode: () => _repo.signOut(),
          );
        } else if (_repo.activeRole == UserRole.customer) {
          home = CustomerShell(
            repo: _repo,
            onSwitchToShopMode: () => _repo.switchRole(UserRole.shopkeeper),
          );
        } else if (_repo.isOwnedShopApproved) {
          home = ShopkeeperShell(
            repo: _repo,
            onSwitchToCustomerMode: () => _repo.switchRole(UserRole.customer),
          );
        } else {
          home = ShopRegistrationScreen(
            repo: _repo,
            onSwitchToCustomerMode: () => _repo.switchRole(UserRole.customer),
          );
        }

        return MaterialApp(
          title: 'Purchoony',
          debugShowCheckedModeBanner: false,
          theme: buildPurchoonyTheme(),
          home: home,
        );
      },
    );
  }
}
