import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'screens/customer_shell.dart';
import 'screens/role_onboarding_screen.dart';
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
  bool _onboarded = false;
  UserRole _role = UserRole.customer;
  bool _needsShopSetup = false;

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (!_onboarded) {
      home = RoleOnboardingScreen(
        initialArea: _repo.areaColony,
        onContinue: (result) async {
          _repo.updateUserIdentity(
            area: result.areaColony,
            phone: result.phoneNumber,
          );
          setState(() {
            _role = result.role;
            _onboarded = true;
            _needsShopSetup = result.role == UserRole.shopkeeper && _repo.shops.isEmpty;
          });
        },
      );
    } else if (_role == UserRole.customer) {
      home = CustomerShell(
        repo: _repo,
        onSwitchToShopMode: () => setState(() => _role = UserRole.shopkeeper),
      );
    } else if (_needsShopSetup) {
      home = ShopRegistrationScreen(
        repo: _repo,
        onRegistered: () => setState(() => _needsShopSetup = false),
      );
    } else {
      home = ShopkeeperShell(
        repo: _repo,
        onSwitchToCustomerMode: () => setState(() => _role = UserRole.customer),
      );
    }

    return MaterialApp(
      title: 'Purchoony',
      debugShowCheckedModeBanner: false,
      theme: buildPurchoonyTheme(),
      home: home,
    );
  }
}
