import { CatalogItem, ItemCategory, Order, Shop } from '../types/kirana';

export const HERO_IMAGE = '/src/assets/images/hero_kirana_store_1798708590326.jpg';

export const CATEGORIES: ItemCategory[] = [
  'Grains & Atta',
  'Dal & Pulses',
  'Oils & Spices',
  'Dairy & Bread',
  'Beverages & Snacks',
  'Household',
];

export const MASTER_CATALOG: CatalogItem[] = [
  { id: 'atta-5kg', name: 'Whole Wheat Atta', category: 'Grains & Atta', unit: '5 kg bag', basePrice: 245, shortNote: 'Chakki fresh' },
  { id: 'basmati-1kg', name: 'Aged Basmati Rice', category: 'Grains & Atta', unit: '1 kg pack', basePrice: 118, shortNote: 'Long grain' },
  { id: 'sona-masoori-5kg', name: 'Sona Masoori Rice', category: 'Grains & Atta', unit: '5 kg bag', basePrice: 310, shortNote: 'Daily cooking' },
  { id: 'poha-500g', name: 'Thick Poha', category: 'Grains & Atta', unit: '500 g pack', basePrice: 42, shortNote: 'Cleaned flakes' },
  { id: 'sooji-500g', name: 'Roasted Sooji (Rava)', category: 'Grains & Atta', unit: '500 g pack', basePrice: 38, shortNote: 'Fine grain' },

  { id: 'toor-dal-1kg', name: 'Toor Dal (Arhar)', category: 'Dal & Pulses', unit: '1 kg pack', basePrice: 165, shortNote: 'Unpolished' },
  { id: 'moong-dal-500g', name: 'Yellow Moong Dal', category: 'Dal & Pulses', unit: '500 g pack', basePrice: 74, shortNote: 'Quick cook' },
  { id: 'chana-dal-500g', name: 'Chana Dal', category: 'Dal & Pulses', unit: '500 g pack', basePrice: 56, shortNote: 'Split gram' },
  { id: 'kabuli-chana-500g', name: 'Kabuli Chana', category: 'Dal & Pulses', unit: '500 g pack', basePrice: 88, shortNote: 'Bold size' },

  { id: 'sunflower-oil-1l', name: 'Sunflower Cooking Oil', category: 'Oils & Spices', unit: '1 L pouch', basePrice: 138, shortNote: 'Refined' },
  { id: 'mustard-oil-1l', name: 'Kachi Ghani Mustard Oil', category: 'Oils & Spices', unit: '1 L bottle', basePrice: 162, shortNote: 'Cold pressed' },
  { id: 'coconut-oil-500ml', name: 'Pure Coconut Oil', category: 'Oils & Spices', unit: '500 ml bottle', basePrice: 145, shortNote: 'Cooking grade' },
  { id: 'turmeric-200g', name: 'Turmeric Powder (Haldi)', category: 'Oils & Spices', unit: '200 g pack', basePrice: 68, shortNote: 'Pure ground' },
  { id: 'red-chilli-200g', name: 'Kashmiri Chilli Powder', category: 'Oils & Spices', unit: '200 g pack', basePrice: 96, shortNote: 'Mild colour' },
  { id: 'cumin-100g', name: 'Whole Cumin (Jeera)', category: 'Oils & Spices', unit: '100 g pack', basePrice: 78, shortNote: 'Aromatic' },
  { id: 'salt-1kg', name: 'Iodised Salt', category: 'Oils & Spices', unit: '1 kg pack', basePrice: 28, shortNote: 'Free flowing' },
  { id: 'sugar-1kg', name: 'Crystal Sugar', category: 'Oils & Spices', unit: '1 kg pack', basePrice: 48, shortNote: 'Medium grain' },

  { id: 'milk-500ml', name: 'Toned Fresh Milk', category: 'Dairy & Bread', unit: '500 ml pouch', basePrice: 29, shortNote: 'Morning batch' },
  { id: 'bread-400g', name: 'Brown Wheat Bread', category: 'Dairy & Bread', unit: '400 g loaf', basePrice: 45, shortNote: 'Fresh baked' },
  { id: 'butter-100g', name: 'Salted Table Butter', category: 'Dairy & Bread', unit: '100 g pack', basePrice: 58, shortNote: 'Chilled' },
  { id: 'eggs-6pc', name: 'Farm Eggs', category: 'Dairy & Bread', unit: '6 pieces', basePrice: 48, shortNote: 'Tray packed' },

  { id: 'tea-250g', name: 'Assam Leaf Tea', category: 'Beverages & Snacks', unit: '250 g pack', basePrice: 112, shortNote: 'Strong blend' },
  { id: 'filter-coffee-200g', name: 'Filter Coffee Powder', category: 'Beverages & Snacks', unit: '200 g pack', basePrice: 125, shortNote: '80/20 roast' },
  { id: 'biscuits-200g', name: 'Glucose Biscuits', category: 'Beverages & Snacks', unit: '200 g pack', basePrice: 30, shortNote: 'Family pack' },

  { id: 'dishwash-500ml', name: 'Lemon Dishwash Gel', category: 'Household', unit: '500 ml bottle', basePrice: 98, shortNote: 'Concentrate' },
  { id: 'detergent-1kg', name: 'Washing Powder', category: 'Household', unit: '1 kg pack', basePrice: 86, shortNote: 'Bucket & machine' },
  { id: 'bath-soap-3pc', name: 'Neem Bath Soap', category: 'Household', unit: 'Pack of 3', basePrice: 105, shortNote: 'Gentle bar' },
];

export const INITIAL_SHOPS: Shop[] = [
  {
    id: 'sharma-general',
    name: 'Sharma General Store',
    ownerName: 'Rajesh Sharma',
    lane: '2nd Cross, Near Banyan Tree',
    distanceMeters: 140,
    walkMinutes: 2,
    phone: '98450 22109',
    openHours: '7:00 AM – 9:30 PM',
    minOrderAmount: 150,
    deliveryMinutes: '20–30 min',
    deliveryFee: 0,
    specialty: 'Atta, pulses, daily staples & household',
    imageUrl: '/src/assets/images/shop_sharma_general_1798708589865.jpg',
    registeredAt: '2026-11-12',
    inventory: [
      { itemId: 'atta-5kg', price: 242, inStock: true },
      { itemId: 'basmati-1kg', price: 118, inStock: true },
      { itemId: 'poha-500g', price: 42, inStock: true },
      { itemId: 'toor-dal-1kg', price: 164, inStock: true },
      { itemId: 'moong-dal-500g', price: 74, inStock: true },
      { itemId: 'chana-dal-500g', price: 55, inStock: true },
      { itemId: 'sunflower-oil-1l', price: 136, inStock: true },
      { itemId: 'mustard-oil-1l', price: 160, inStock: true },
      { itemId: 'turmeric-200g', price: 68, inStock: true },
      { itemId: 'salt-1kg', price: 28, inStock: true },
      { itemId: 'sugar-1kg', price: 47, inStock: true },
      { itemId: 'tea-250g', price: 110, inStock: true },
      { itemId: 'biscuits-200g', price: 30, inStock: true },
      { itemId: 'dishwash-500ml', price: 96, inStock: true },
      { itemId: 'detergent-1kg', price: 85, inStock: true },
      { itemId: 'bath-soap-3pc', price: 105, inStock: true },
      { itemId: 'milk-500ml', price: 29, inStock: false },
    ],
  },
  {
    id: 'lakshmi-provisions',
    name: 'Lakshmi Provision Mart',
    ownerName: 'Venkatesh Iyer',
    lane: 'Temple Street, Opposite Post Box',
    distanceMeters: 280,
    walkMinutes: 4,
    phone: '98451 44018',
    openHours: '6:30 AM – 9:00 PM',
    minOrderAmount: 200,
    deliveryMinutes: '25–35 min',
    deliveryFee: 10,
    specialty: 'South Indian grains, coconut oil & filter coffee',
    imageUrl: '/src/assets/images/shop_lakshmi_provisions_1798708590009.jpg',
    registeredAt: '2026-11-18',
    inventory: [
      { itemId: 'sona-masoori-5kg', price: 305, inStock: true },
      { itemId: 'basmati-1kg', price: 120, inStock: true },
      { itemId: 'sooji-500g', price: 38, inStock: true },
      { itemId: 'poha-500g', price: 40, inStock: true },
      { itemId: 'toor-dal-1kg', price: 168, inStock: true },
      { itemId: 'moong-dal-500g', price: 75, inStock: true },
      { itemId: 'chana-dal-500g', price: 56, inStock: true },
      { itemId: 'coconut-oil-500ml', price: 142, inStock: true },
      { itemId: 'sunflower-oil-1l', price: 140, inStock: true },
      { itemId: 'turmeric-200g', price: 66, inStock: true },
      { itemId: 'cumin-100g', price: 76, inStock: true },
      { itemId: 'salt-1kg', price: 28, inStock: true },
      { itemId: 'sugar-1kg', price: 48, inStock: true },
      { itemId: 'filter-coffee-200g', price: 122, inStock: true },
    ],
  },
  {
    id: 'gupta-daily',
    name: 'Gupta Daily & Dairy',
    ownerName: 'Anita Gupta',
    lane: 'Park Corner, Lane 4',
    distanceMeters: 190,
    walkMinutes: 3,
    phone: '98802 67312',
    openHours: '6:00 AM – 10:00 PM',
    minOrderAmount: 100,
    deliveryMinutes: '15–20 min',
    deliveryFee: 0,
    specialty: 'Fresh milk, bread, eggs, butter & morning tea',
    imageUrl: '/src/assets/images/shop_gupta_daily_1798708591632.jpg',
    registeredAt: '2026-12-01',
    inventory: [
      { itemId: 'milk-500ml', price: 29, inStock: true },
      { itemId: 'bread-400g', price: 44, inStock: true },
      { itemId: 'butter-100g', price: 58, inStock: true },
      { itemId: 'eggs-6pc', price: 48, inStock: true },
      { itemId: 'tea-250g', price: 112, inStock: true },
      { itemId: 'biscuits-200g', price: 28, inStock: true },
      { itemId: 'sugar-1kg', price: 49, inStock: true },
      { itemId: 'salt-1kg', price: 28, inStock: true },
      { itemId: 'poha-500g', price: 44, inStock: true },
    ],
  },
  {
    id: 'patel-masala',
    name: 'Patel Masala & Ration',
    ownerName: 'Kiran Patel',
    lane: 'Market Lane, Shop 7',
    distanceMeters: 420,
    walkMinutes: 6,
    phone: '97400 88215',
    openHours: '8:00 AM – 8:30 PM',
    minOrderAmount: 200,
    deliveryMinutes: '30–40 min',
    deliveryFee: 10,
    specialty: 'Pure ground spices, pulses & bulk dry rations',
    imageUrl: '/src/assets/images/shop_patel_masala_1798708591574.jpg',
    registeredAt: '2026-12-05',
    inventory: [
      { itemId: 'atta-5kg', price: 245, inStock: true },
      { itemId: 'basmati-1kg', price: 116, inStock: true },
      { itemId: 'toor-dal-1kg', price: 162, inStock: true },
      { itemId: 'moong-dal-500g', price: 72, inStock: true },
      { itemId: 'chana-dal-500g', price: 54, inStock: true },
      { itemId: 'kabuli-chana-500g', price: 85, inStock: true },
      { itemId: 'turmeric-200g', price: 65, inStock: true },
      { itemId: 'red-chilli-200g', price: 92, inStock: true },
      { itemId: 'cumin-100g', price: 75, inStock: true },
      { itemId: 'mustard-oil-1l', price: 158, inStock: true },
      { itemId: 'salt-1kg', price: 27, inStock: true },
      { itemId: 'sugar-1kg', price: 46, inStock: true },
    ],
  },
];

function hoursAgoIso(hours: number): string {
  return new Date(Date.now() - hours * 3600 * 1000).toISOString();
}

function minsAgoIso(mins: number): string {
  return new Date(Date.now() - mins * 60 * 1000).toISOString();
}

export const INITIAL_ORDERS: Order[] = [
  {
    id: 'GM-1042',
    shopId: 'sharma-general',
    shopName: 'Sharma General Store',
    shopPhone: '98450 22109',
    customerName: 'Meera Nair',
    customerPhone: '99001 51204',
    address: 'Flat 2B, Rosewood Enclave, 2nd Cross',
    customerNote: 'Please send fresh stock for dal.',
    shopNote: 'Mustard oil 1L pouch finished this morning; rest of your order is ready to pack.',
    paymentMethod: 'Cash on Delivery',
    status: 'needs_review',
    items: [
      { itemId: 'atta-5kg', name: 'Whole Wheat Atta', unit: '5 kg bag', price: 242, quantity: 1, available: true },
      { itemId: 'toor-dal-1kg', name: 'Toor Dal (Arhar)', unit: '1 kg pack', price: 164, quantity: 1, available: true },
      { itemId: 'mustard-oil-1l', name: 'Kachi Ghani Mustard Oil', unit: '1 L bottle', price: 160, quantity: 1, available: false, missingReason: 'Out of stock today' },
    ],
    deliveryFee: 0,
    originalSubtotal: 566,
    subtotal: 406,
    totalAmount: 406,
    createdAt: minsAgoIso(22),
    updatedAt: minsAgoIso(8),
    events: [
      { id: 'ev-1', timestamp: minsAgoIso(22), label: 'Order placed', detail: 'Cash on Delivery order of ₹566 sent to Sharma General Store.', actor: 'customer' },
      { id: 'ev-2', timestamp: minsAgoIso(14), label: 'Shop checking order', detail: 'Rajesh Sharma started verifying shelf availability.', actor: 'shop' },
      { id: 'ev-3', timestamp: minsAgoIso(8), label: 'Missing item alert', detail: '1 item unavailable (Kachi Ghani Mustard Oil). Revised COD total is ₹406. Waiting for your approval.', actor: 'shop' },
    ],
  },
  {
    id: 'GM-1041',
    shopId: 'gupta-daily',
    shopName: 'Gupta Daily & Dairy',
    shopPhone: '98802 67312',
    customerName: 'Meera Nair',
    customerPhone: '99001 51204',
    address: 'Flat 2B, Rosewood Enclave, 2nd Cross',
    paymentMethod: 'Cash on Delivery',
    status: 'delivered',
    items: [
      { itemId: 'milk-500ml', name: 'Toned Fresh Milk', unit: '500 ml pouch', price: 29, quantity: 2, available: true },
      { itemId: 'bread-400g', name: 'Brown Wheat Bread', unit: '400 g loaf', price: 44, quantity: 1, available: true },
      { itemId: 'eggs-6pc', name: 'Farm Eggs', unit: '6 pieces', price: 48, quantity: 1, available: true },
    ],
    deliveryFee: 0,
    originalSubtotal: 150,
    subtotal: 150,
    totalAmount: 150,
    createdAt: hoursAgoIso(2.5),
    updatedAt: minsAgoIso(18),
    events: [
      { id: 'ev-10', timestamp: hoursAgoIso(2.5), label: 'Order placed', detail: 'Cash on Delivery order of ₹150 sent to Gupta Daily & Dairy.', actor: 'customer' },
      { id: 'ev-11', timestamp: hoursAgoIso(2.2), label: 'All items available', detail: 'Order verified and packing started.', actor: 'shop' },
      { id: 'ev-12', timestamp: hoursAgoIso(1.6), label: 'Out for delivery', detail: 'Shop helper left on bicycle with ₹150 COD bill.', actor: 'shop' },
      { id: 'ev-13', timestamp: minsAgoIso(18), label: 'Delivered', detail: 'Handed over at doorstep. Please confirm receipt to close this order.', actor: 'shop' },
    ],
  },
];

export const MISSING_REASONS = [
  'Out of stock today',
  'Restock arrives tomorrow',
  'Damaged / expired pack',
  'Temporarily unavailable',
];

export function formatRupees(amount: number): string {
  return `₹${amount.toLocaleString('en-IN')}`;
}

export function formatTime(iso: string): string {
  const d = new Date(iso);
  return d.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true });
}

export function formatDateTime(iso: string): string {
  const d = new Date(iso);
  const now = new Date();
  const isToday = d.toDateString() === now.toDateString();
  const time = formatTime(iso);
  if (isToday) return `Today, ${time}`;
  return `${d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short' })}, ${time}`;
}

export function getCatalogItem(itemId: string): CatalogItem | undefined {
  return MASTER_CATALOG.find((item) => item.id === itemId);
}
