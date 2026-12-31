export type ScreenRole = 'shared' | 'customer' | 'shopkeeper';

export interface AppScreen {
  id: string;
  number: string;
  title: string;
  role: ScreenRole;
  roleLabel: string;
  stage: string;
  image: string;
  summary: string;
  actions: string[];
  nextHint: string;
}

export const APP_SCREENS: AppScreen[] = [
  {
    id: 'role-onboarding',
    number: '01',
    title: 'Welcome & Role Selection',
    role: 'shared',
    roleLabel: 'Customer & Shopkeeper',
    stage: 'Start',
    image: '/src/assets/images/purchoony_role_onboarding_1798709108785.jpg',
    summary: 'Choose whether to order as a customer or manage a kirana shop, then enter your area and phone number.',
    actions: [
      'Pick Customer or Shop Owner mode',
      'Enter neighborhood / colony name (no GPS map required)',
      'Verify mobile number to continue',
    ],
    nextHint: 'Opens Nearby Kirana Shops or Shop Registration',
  },
  {
    id: 'nearby-shops',
    number: '02',
    title: 'Nearby Kirana Shops',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Browse',
    image: '/src/assets/images/purchoony_nearby_shops_1798709111585.jpg',
    summary: 'Lists every registered kirana shop in your area with walk distance, open hours, minimum order, and stocked item count.',
    actions: [
      'Search registered shops or daily essentials',
      'Compare walk distance, open hours, and min order',
      'See how many items each shop keeps in stock',
    ],
    nextHint: 'Tap Browse Shop to open the store catalog',
  },
  {
    id: 'shop-catalog',
    number: '03',
    title: 'Shop Catalog & Basket',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Browse',
    image: '/src/assets/images/screen_shop_catalog_1798708757406.jpg',
    summary: 'Shows only items stocked by the chosen shop. Out-of-stock staples are muted and disabled automatically.',
    actions: [
      'Filter by category such as Atta & Rice, Dairy, or Spices',
      'Adjust item quantities directly in the list',
      'Unstocked items are clearly marked "Not stocked here"',
    ],
    nextHint: 'Tap Place COD Order to review delivery details',
  },
  {
    id: 'cart-checkout',
    number: '04',
    title: 'Review & Place Order',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Order',
    image: '/src/assets/images/screen_cart_checkout_1798708834046.jpg',
    summary: 'Confirm items, add flat/landmark delivery notes, and place a Cash on Delivery order with zero online payment.',
    actions: [
      'Review itemized rupee total with free local delivery',
      'Add house/flat, landmark, and optional drop note',
      'Confirm Cash on Delivery (no UPI or card needed)',
    ],
    nextHint: 'Sends order straight to the shopkeeper for review',
  },
  {
    id: 'order-placed',
    number: '05',
    title: 'Order Placed Confirmation',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Order',
    image: '/src/assets/images/purchoony_order_placed_1798709110350.jpg',
    summary: 'Instant confirmation showing the order ID, estimated Cash on Delivery total, and notice while the shop verifies stock.',
    actions: [
      'Shows Order ID and selected kirana shop name',
      'Confirms zero online payment was charged',
      'One-tap jump to Track Order Status or browse more shops',
    ],
    nextHint: 'Shopkeeper receives this order immediately for validation',
  },
  {
    id: 'customer-orders',
    number: '06',
    title: 'My Orders',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Track',
    image: '/src/assets/images/screen_customer_orders_1798708835090.jpg',
    summary: 'View active orders needing attention or out for delivery alongside past closed orders with one-tap reorder.',
    actions: [
      'Highlights missing-item alerts needing your reply',
      'Check live status text across multiple shops',
      'Reorder past closed baskets in one tap',
    ],
    nextHint: 'Tap any order card to open live tracking',
  },
  {
    id: 'order-tracking',
    number: '07',
    title: 'Order Tracking & Missing-Item Alert',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Track',
    image: '/src/assets/images/screen_order_tracking_1798708755227.jpg',
    summary: 'Step-by-step live status with an amber prompt whenever the shopkeeper marks an item unavailable.',
    actions: [
      'See exact updated COD total after missing items are removed',
      'Continue without the item or cancel the order',
      'Follow progress: Placed → Reviewing → Packing → Out for Delivery → Delivered',
    ],
    nextHint: 'Moves to Packing once you confirm',
  },
  {
    id: 'order-delivered',
    number: '08',
    title: 'Order Delivered & Close Confirmation',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Close',
    image: '/src/assets/images/screen_order_delivered_1798708836516.jpg',
    summary: 'Verify delivered items and cash handed over, rate the delivery, and formally close the order.',
    actions: [
      'Check final cash amount paid at the doorstep',
      'Confirm every item received matches the updated list',
      'Tap Confirm Received & Close Order (or report an issue)',
    ],
    nextHint: 'Closes the order or opens Report an Item Issue',
  },
  {
    id: 'report-issue',
    number: '09',
    title: 'Report an Item Issue',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Support',
    image: '/src/assets/images/purchoony_report_issue_1798709114026.jpg',
    summary: 'Flag any missing, damaged, or wrong-pack item before closing the order so the shopkeeper can adjust the cash amount.',
    actions: [
      'Pick the exact delivered item that had a problem',
      'Select issue reason: missing, damaged, or wrong pack',
      'Send a short note straight to the shopkeeper',
    ],
    nextHint: 'Shopkeeper calls or adjusts the COD bill before closure',
  },
  {
    id: 'customer-profile',
    number: '10',
    title: 'Profile & Saved Addresses',
    role: 'customer',
    roleLabel: 'Customer',
    stage: 'Account',
    image: '/src/assets/images/purchoony_customer_profile_1798709112870.jpg',
    summary: 'Manage phone number, active neighborhood area, saved flat/landmark addresses, and Cash on Delivery preference.',
    actions: [
      'Save multiple flat/house/landmark delivery addresses',
      'Update neighborhood colony without maps',
      'Switch to Shop Owner Mode anytime',
    ],
    nextHint: 'Used automatically on Review & Place Order',
  },
  {
    id: 'shop-registration',
    number: '11',
    title: 'Register Your Kirana Shop',
    role: 'shopkeeper',
    roleLabel: 'Shopkeeper',
    stage: 'Setup',
    image: '/src/assets/images/screen_shop_registration_1798708836785.jpg',
    summary: 'Simple onboarding form for local shops to list their name, landmark, timings, minimum order, and categories.',
    actions: [
      'Enter shop name, owner name, phone, and street landmark',
      'Set daily opening/closing times and minimum order',
      'Tick the basic categories you regularly stock',
    ],
    nextHint: 'Continues to My Shop Stock toggles',
  },
  {
    id: 'shopkeeper-inventory',
    number: '12',
    title: 'My Shop Stock',
    role: 'shopkeeper',
    roleLabel: 'Shopkeeper',
    stage: 'Stock',
    image: '/src/assets/images/screen_shopkeeper_inventory_1798708757751.jpg',
    summary: 'Flip individual items on or off and set local rupee prices. Turned-off items are hidden from customers automatically.',
    actions: [
      'Filter between All, Stocked, and Not Stocked items',
      'Toggle availability instantly with one switch',
      'Prevent orders for items your shop does not keep',
    ],
    nextHint: 'Customer catalogs reflect these toggles right away',
  },
  {
    id: 'shopkeeper-review',
    number: '13',
    title: 'Incoming Order Review',
    role: 'shopkeeper',
    roleLabel: 'Shopkeeper',
    stage: 'Review',
    image: '/src/assets/images/screen_shopkeeper_review_1798708759271.jpg',
    summary: 'Check every requested item as Available or Missing. The adjusted Cash on Delivery total updates automatically.',
    actions: [
      'Mark each line item Available or Missing',
      'Preview original vs. adjusted COD cash total',
      'Notify customer of missing item or send straight to packing',
    ],
    nextHint: 'Moves to Packing once confirmed',
  },
  {
    id: 'shopkeeper-packing',
    number: '14',
    title: 'Packing & Delivery Queue',
    role: 'shopkeeper',
    roleLabel: 'Shopkeeper',
    stage: 'Deliver',
    image: '/src/assets/images/screen_shopkeeper_packing_1798708836172.jpg',
    summary: 'Manage packed bags, call nearby customers, collect the exact cash amount, and mark orders delivered.',
    actions: [
      'Mark packed orders as Out for Delivery',
      'View flat/landmark address and cash to collect',
      'Call customer if needed, then tap Mark Delivered',
    ],
    nextHint: 'Customer verifies receipt and closes the order',
  },
  {
    id: 'shop-cash-history',
    number: '15',
    title: 'Daily Cash & Closed Orders',
    role: 'shopkeeper',
    roleLabel: 'Shopkeeper',
    stage: 'Cash',
    image: '/src/assets/images/purchoony_shop_cash_history_1798709115904.jpg',
    summary: 'Simple daily ledger showing total cash collected from closed COD orders plus any cancelled orders.',
    actions: [
      'Track total cash collected today in one glance',
      'Review every closed Cash on Delivery order with timestamp',
      'See cancelled orders (e.g., item missing) cleanly separated',
    ],
    nextHint: 'Balances daily cash when closing the shop',
  },
];

export interface FlowStep {
  step: string;
  actor: string;
  title: string;
  description: string;
  screenId: string;
  branch?: string;
}

export const END_TO_END_FLOW: FlowStep[] = [
  {
    step: '01',
    actor: 'Both',
    title: 'Pick Role & Area',
    description: 'Customers enter their colony; shop owners register their kirana store without needing GPS or maps.',
    screenId: 'role-onboarding',
  },
  {
    step: '02',
    actor: 'Shopkeeper',
    title: 'Register & Set Available Stock',
    description: 'Each shop switches on only the items they carry and sets local prices so customers never order unavailable staples.',
    screenId: 'shopkeeper-inventory',
  },
  {
    step: '03',
    actor: 'Customer',
    title: 'Choose Nearby Shop & Place COD Order',
    description: 'Customer picks a nearby registered shop, adds in-stock items, adds flat/landmark details, and places a Cash on Delivery order.',
    screenId: 'cart-checkout',
  },
  {
    step: '04',
    actor: 'Customer',
    title: 'Order Sent Confirmation',
    description: 'Customer gets an order ID immediately while waiting for the shopkeeper to verify stock availability.',
    screenId: 'order-placed',
  },
  {
    step: '05',
    actor: 'Shopkeeper',
    title: 'Validate Order Items',
    description: 'Shopkeeper checks every item as Available or Missing. Adjusted cash total updates automatically.',
    screenId: 'shopkeeper-review',
    branch: 'If any item is missing → notify customer & wait for approval or cancel',
  },
  {
    step: '06',
    actor: 'Customer',
    title: 'Confirm Missing-Item Update',
    description: 'When alerted, customer either continues with the revised cash total or cancels the order.',
    screenId: 'order-tracking',
  },
  {
    step: '07',
    actor: 'Shopkeeper',
    title: 'Pack & Deliver Locally',
    description: 'Shopkeeper packs the order, updates status to Out for Delivery, collects cash at the door, and marks Delivered.',
    screenId: 'shopkeeper-packing',
  },
  {
    step: '08',
    actor: 'Customer',
    title: 'Verify, Report Issue (If Any) & Close Order',
    description: 'Customer confirms received items and cash paid, reports any issue if needed, and closes the order.',
    screenId: 'order-delivered',
    branch: 'If an item is missing or damaged → open Report an Item Issue before closing',
  },
  {
    step: '09',
    actor: 'Shopkeeper',
    title: 'Daily Cash Reconciliation',
    description: 'Every closed order automatically updates the shopkeeper’s daily cash collected summary.',
    screenId: 'shop-cash-history',
  },
];
