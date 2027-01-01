import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'models/models.dart';
import 'screens/auth_screen.dart';
import 'screens/customer_shell.dart';
import 'screens/shop_registration_screen.dart';
import 'screens/shopkeeper_shell.dart';
import 'services/purchoony_repository.dart';
import 'theme/purchoony_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Connects to Supabase automatically once URL & anon key are filled in.
  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }

  runApp(const PurchoonyApp());
}

class PurchoonyApp extends StatefulWidget {
  const PurchoonyApp({super.key});

  @override
  State<PurchoonyApp> createState() => _PurchoonyAppState();
}

class _PurchoonyAppState extends State<PurchoonyApp> {
  final PurchoonyRepository _repo = PurchoonyRepository();

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _repo,
      builder: (context, _) {
        Widget home;
        if (!_repo.isSignedIn || !_repo.isEmailVerified) {
          home = AuthScreen(repo: _repo);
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
