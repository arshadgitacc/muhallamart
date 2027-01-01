# Purchoony — Flutter App (Android, iOS & Web)

Neighborhood kirana ordering app with **Cash on Delivery only**, **interactive OpenStreetMap latitude/longitude picker + foreground GPS**, **per-shop partial stock toggles**, **missing-item alerts (during review and packing)**, and **Supabase** support.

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

## OpenStreetMap & Live GPS (Android & iOS)

Purchoony uses **OpenStreetMap** (`flutter_map`) to pick shop and customer latitude/longitude coordinates — **no Google Maps API key or billing account is needed**.

The Android project declares foreground-only location and internet permissions.
On first use, allow location access in the phone's permission prompt. GPS needs
Location enabled; the picker can still be moved manually if GPS is unavailable.
The selected map pin also looks up a nearby area through OpenStreetMap's
Nominatim service and shows OpenStreetMap attribution.

**Android (`android/app/src/main/AndroidManifest.xml`)**
- The app manifest includes:
```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```
> Do **not** add `ACCESS_BACKGROUND_LOCATION` — Purchoony only uses foreground location while the app is open, keeping it Google Play Store compliant.

**iOS (`ios/Runner/Info.plist`)**
- In `Info.plist`:
```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>Purchoony uses your location while the app is open to show nearby kirana shops and walk distance.</string>
```

## Enable Barcode Scanner Camera (Android & iOS)

The shopkeeper barcode scanner uses `mobile_scanner` (offline ML Kit / Apple Vision). Add camera permission:
- **Android (`android/app/src/main/AndroidManifest.xml`):**
```xml
<uses-permission android:name="android.permission.CAMERA" />
```
- **iOS (`ios/Runner/Info.plist`):**
```xml
<key>NSCameraUsageDescription</key>
<string>Purchoony uses the camera when you scan product barcodes to update shop stock or verify packed items.</string>
```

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

## Included Screens (All 18)

**Shared**
- `01` `role_onboarding_screen.dart` — Welcome & Role Selection
- `map_location_picker_screen.dart` — Draggable center-pin OpenStreetMap lat/lng picker
- `barcode_scanner_screen.dart` — Offline EAN-13/UPC barcode scanner (torch + manual fallback)

**Customer Mode**
- `02` `nearby_shops_screen.dart` — Nearby Kirana Shops (foreground GPS + OpenStreetMap picker + manual fallback)
- `03` `shop_catalog_screen.dart` — Shop Catalog & Basket (hides/disables unstocked items)
- `04` `cart_checkout_screen.dart` — Review & Place COD Order
- `05` `order_placed_screen.dart` — Order Placed Confirmation
- `06` `customer_orders_screen.dart` — My Orders (Active & Past, with item previews & Receipt shortcut)
- `07` `order_tracking_screen.dart` — Live Tracking & Missing-Item Alert (continue / substitute / cancel)
- `08` `order_delivered_screen.dart` — Verify Cash Paid, Rate & Close Order
- `order_receipt_screen.dart` — Full Order Details & COD Receipt (itemized products, bill adjustments, address, timeline logs, Call Shop & Reorder)
- `09` `report_issue_screen.dart` — Report Missing / Damaged / Wrong-Pack Item
- `10` `customer_profile_screen.dart` — Profile, Saved Addresses & Switch Mode
- `multi_cart_screen.dart` — Separate per-shop carts so customers can shop across multiple kiranas

**Shopkeeper Mode**
- `11` `shop_registration_screen.dart` — Register Your Kirana Shop (with GPS + OpenStreetMap shop lat/lng pin)
- `12` `shopkeeper_inventory_screen.dart` — My Shop Stock (on/off toggles, local prices & Scan Barcode)
- `13` `shopkeeper_review_screen.dart` — Incoming Order Review (Available / Missing + optional substitute)
- `14` `shopkeeper_packing_screen.dart` — Packing & Delivery Queue (scan-to-verify checklist + mid-packing alert + Call Customer)
- `15` `shop_cash_history_screen.dart` — Daily Cash Collected & Closed Orders
