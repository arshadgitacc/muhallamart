# Purchoony — Flutter App (Android, iOS & Web)

Neighborhood kirana ordering app with **Cash on Delivery only**, **no maps**, **per-shop partial stock toggles**, **missing-item alerts (during review and packing)**, and **Supabase** support.

## Run in Chrome (no phone required)

From the `flutter_app` folder:
```bash
flutter pub get
flutter run -d chrome
```

To preview the phone layout in desktop Chrome, open DevTools and enable the device toolbar, then choose a phone-sized viewport (for example, 390 × 844).

## Quick Start in Android Studio

1. Download/copy the `flutter_app` folder to your computer (rename it to `purchoony` if you like).
2. Open a terminal inside that folder and generate the native `android/` and `ios/` folders:
   ```bash
   flutter create . --project-name purchoony
   flutter pub get
   ```
3. Run on an Android emulator or physical device:
   ```bash
   flutter run
   ```
   > Works **immediately** in built-in demo mode (seeded with 3 local kirana shops, daily staples, and live orders shared between Customer Mode and Shopkeeper Mode so you can test the entire end-to-end flow right away!).

## Enable Normal Phone Calls (Android 11+)

Inside `android/app/src/main/AndroidManifest.xml`, add inside `<manifest>`:
```xml
<queries>
  <intent>
    <action android:name="android.intent.action.DIAL" />
    <data android:scheme="tel" />
  </intent>
</queries>
```

## Connect Your Supabase Project

1. Open Supabase Dashboard → **SQL Editor** and run `supabase_schema.sql`.
2. In **Database → Replication**, enable **Realtime** for `orders`, `order_items`, and `order_status_logs`.
3. Create a public Storage bucket named `product-images` for master catalog photos.
4. Paste your Project URL and Anon Key into `lib/config/supabase_config.dart`.

## Included Screens (All 15)

**Shared**
- `01` `role_onboarding_screen.dart` — Welcome & Role Selection

**Customer Mode**
- `02` `nearby_shops_screen.dart` — Nearby Kirana Shops (no maps)
- `03` `shop_catalog_screen.dart` — Shop Catalog & Basket (hides/disables unstocked items)
- `04` `cart_checkout_screen.dart` — Review & Place COD Order
- `05` `order_placed_screen.dart` — Order Placed Confirmation
- `06` `customer_orders_screen.dart` — My Orders (Active & Past)
- `07` `order_tracking_screen.dart` — Live Tracking & Missing-Item Alert (continue / substitute / cancel)
- `08` `order_delivered_screen.dart` — Verify Cash Paid, Rate & Close Order
- `09` `report_issue_screen.dart` — Report Missing / Damaged / Wrong-Pack Item
- `10` `customer_profile_screen.dart` — Profile, Saved Addresses & Switch Mode

**Shopkeeper Mode**
- `11` `shop_registration_screen.dart` — Register Your Kirana Shop
- `12` `shopkeeper_inventory_screen.dart` — My Shop Stock (on/off toggles & local prices)
- `13` `shopkeeper_review_screen.dart` — Incoming Order Review (Available / Missing + optional substitute)
- `14` `shopkeeper_packing_screen.dart` — Packing & Delivery Queue (mid-packing out-of-stock alert + Call Customer)
- `15` `shop_cash_history_screen.dart` — Daily Cash Collected & Closed Orders
