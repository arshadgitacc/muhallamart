export type ItemCategory =
  | 'Grains & Atta'
  | 'Dal & Pulses'
  | 'Oils & Spices'
  | 'Dairy & Bread'
  | 'Beverages & Snacks'
  | 'Household';

export interface CatalogItem {
  id: string;
  name: string;
  category: ItemCategory;
  unit: string;
  basePrice: number;
  shortNote: string;
}

export interface ShopInventoryItem {
  itemId: string;
  price: number;
  inStock: boolean;
}

export interface Shop {
  id: string;
  name: string;
  ownerName: string;
  lane: string;
  distanceMeters: number;
  walkMinutes: number;
  phone: string;
  openHours: string;
  minOrderAmount: number;
  deliveryMinutes: string;
  deliveryFee: number;
  specialty: string;
  imageUrl?: string;
  inventory: ShopInventoryItem[];
  registeredAt: string;
}

export type OrderStatus =
  | 'placed'
  | 'checking'
  | 'needs_review'
  | 'packing'
  | 'out_for_delivery'
  | 'delivered'
  | 'closed'
  | 'cancelled';

export interface OrderItem {
  itemId: string;
  name: string;
  unit: string;
  price: number;
  quantity: number;
  available: boolean;
  missingReason?: string;
}

export interface OrderEvent {
  id: string;
  timestamp: string;
  label: string;
  detail: string;
  actor: 'customer' | 'shop';
}

export interface Order {
  id: string;
  shopId: string;
  shopName: string;
  shopPhone: string;
  customerName: string;
  customerPhone: string;
  address: string;
  customerNote?: string;
  shopNote?: string;
  paymentMethod: 'Cash on Delivery';
  status: OrderStatus;
  items: OrderItem[];
  deliveryFee: number;
  originalSubtotal: number;
  subtotal: number;
  totalAmount: number;
  events: OrderEvent[];
  createdAt: string;
  updatedAt: string;
  closedAt?: string;
}

export interface CartItem {
  itemId: string;
  quantity: number;
}

export interface CartState {
  shopId: string | null;
  items: CartItem[];
}

export type AppView = 'shops' | 'shop_detail' | 'my_orders' | 'shop_desk' | 'register_shop';
