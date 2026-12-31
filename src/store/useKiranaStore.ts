import { useCallback, useEffect, useState } from 'react';
import {
  formatRupees,
  getCatalogItem,
  INITIAL_ORDERS,
  INITIAL_SHOPS,
} from '../data/catalog';
import {
  CartState,
  Order,
  OrderEvent,
  OrderItem,
  OrderStatus,
  Shop,
} from '../types/kirana';

const SHOPS_KEY = 'galimart_shops_v1';
const ORDERS_KEY = 'galimart_orders_v1';
const CART_KEY = 'galimart_cart_v1';

function readJson<T>(key: string, fallback: T): T {
  try {
    const raw = window.localStorage.getItem(key);
    if (!raw) return fallback;
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

function makeEvent(
  label: string,
  detail: string,
  actor: 'customer' | 'shop'
): OrderEvent {
  return {
    id: `ev-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
    timestamp: new Date().toISOString(),
    label,
    detail,
    actor,
  };
}

export const ORDER_STATUS_META: Record<
  OrderStatus,
  { label: string; shortLabel: string; tone: 'neutral' | 'amber' | 'green' | 'muted' }
> = {
  placed: { label: 'Order Placed', shortLabel: 'Placed', tone: 'neutral' },
  checking: { label: 'Shop Checking Items', shortLabel: 'Checking', tone: 'neutral' },
  needs_review: { label: 'Missing Item Alert', shortLabel: 'Needs Review', tone: 'amber' },
  packing: { label: 'Packing Order', shortLabel: 'Packing', tone: 'green' },
  out_for_delivery: { label: 'Out for Delivery', shortLabel: 'Out for Delivery', tone: 'green' },
  delivered: { label: 'Delivered — Ready to Close', shortLabel: 'Delivered', tone: 'green' },
  closed: { label: 'Order Closed (COD Paid)', shortLabel: 'Closed', tone: 'muted' },
  cancelled: { label: 'Order Cancelled', shortLabel: 'Cancelled', tone: 'muted' },
};

export function useKiranaStore() {
  const [shops, setShops] = useState<Shop[]>(() => readJson(SHOPS_KEY, INITIAL_SHOPS));
  const [orders, setOrders] = useState<Order[]>(() => readJson(ORDERS_KEY, INITIAL_ORDERS));
  const [cart, setCart] = useState<CartState>(() =>
    readJson(CART_KEY, { shopId: null, items: [] })
  );

  useEffect(() => {
    try {
      window.localStorage.setItem(SHOPS_KEY, JSON.stringify(shops));
    } catch {
      // Ignore storage quota errors
    }
  }, [shops]);

  useEffect(() => {
    try {
      window.localStorage.setItem(ORDERS_KEY, JSON.stringify(orders));
    } catch {
      // Ignore storage quota errors
    }
  }, [orders]);

  useEffect(() => {
    try {
      window.localStorage.setItem(CART_KEY, JSON.stringify(cart));
    } catch {
      // Ignore storage quota errors
    }
  }, [cart]);

  useEffect(() => {
    const onStorage = (e: StorageEvent) => {
      if (e.key === SHOPS_KEY && e.newValue) {
        try {
          setShops(JSON.parse(e.newValue));
        } catch {
          // ignore
        }
      }
      if (e.key === ORDERS_KEY && e.newValue) {
        try {
          setOrders(JSON.parse(e.newValue));
        } catch {
          // ignore
        }
      }
    };
    window.addEventListener('storage', onStorage);
    return () => window.removeEventListener('storage', onStorage);
  }, []);

  const addToCart = useCallback(
    (shopId: string, itemId: string, replaceIfDifferentShop = false) => {
      setCart((prev) => {
        if (prev.shopId && prev.shopId !== shopId && prev.items.length > 0) {
          if (!replaceIfDifferentShop) {
            return prev;
          }
          return { shopId, items: [{ itemId, quantity: 1 }] };
        }
        const existing = prev.items.find((i) => i.itemId === itemId);
        if (existing) {
          return {
            shopId,
            items: prev.items.map((i) =>
              i.itemId === itemId ? { ...i, quantity: i.quantity + 1 } : i
            ),
          };
        }
        return { shopId, items: [...prev.items, { itemId, quantity: 1 }] };
      });
    },
    []
  );

  const updateCartQuantity = useCallback((itemId: string, delta: number) => {
    setCart((prev) => {
      const nextItems = prev.items
        .map((i) => (i.itemId === itemId ? { ...i, quantity: i.quantity + delta } : i))
        .filter((i) => i.quantity > 0);
      return {
        shopId: nextItems.length === 0 ? null : prev.shopId,
        items: nextItems,
      };
    });
  }, []);

  const clearCart = useCallback(() => {
    setCart({ shopId: null, items: [] });
  }, []);

  const placeOrder = useCallback(
    (details: {
      customerName: string;
      customerPhone: string;
      address: string;
      customerNote?: string;
    }): Order | null => {
      if (!cart.shopId || cart.items.length === 0) return null;
      const shop = shops.find((s) => s.id === cart.shopId);
      if (!shop) return null;

      const orderItems: OrderItem[] = [];
      for (const ci of cart.items) {
        const inv = shop.inventory.find((x) => x.itemId === ci.itemId);
        const cat = getCatalogItem(ci.itemId);
        if (!inv || !cat) continue;
        orderItems.push({
          itemId: cat.id,
          name: cat.name,
          unit: cat.unit,
          price: inv.price,
          quantity: ci.quantity,
          available: true,
        });
      }
      if (orderItems.length === 0) return null;

      const subtotal = orderItems.reduce((sum, i) => sum + i.price * i.quantity, 0);
      const totalAmount = subtotal + shop.deliveryFee;
      const nextNumber =
        1043 +
        orders.reduce((max, o) => {
          const num = parseInt(o.id.replace('GM-', ''), 10);
          return Number.isFinite(num) && num >= max ? num - 1042 : max;
        }, 0);
      const now = new Date().toISOString();

      const newOrder: Order = {
        id: `GM-${nextNumber}`,
        shopId: shop.id,
        shopName: shop.name,
        shopPhone: shop.phone,
        customerName: details.customerName.trim(),
        customerPhone: details.customerPhone.trim(),
        address: details.address.trim(),
        customerNote: details.customerNote?.trim() || undefined,
        paymentMethod: 'Cash on Delivery',
        status: 'placed',
        items: orderItems,
        deliveryFee: shop.deliveryFee,
        originalSubtotal: subtotal,
        subtotal,
        totalAmount,
        createdAt: now,
        updatedAt: now,
        events: [
          makeEvent(
            'Order placed',
            `Cash on Delivery order of ${formatRupees(totalAmount)} sent to ${shop.name}.`,
            'customer'
          ),
        ],
      };

      setOrders((prev) => [newOrder, ...prev]);
      setCart({ shopId: null, items: [] });
      return newOrder;
    },
    [cart, orders, shops]
  );

  const shopStartChecking = useCallback((orderId: string) => {
    setOrders((prev) =>
      prev.map((order) => {
        if (order.id !== orderId || order.status !== 'placed') return order;
        return {
          ...order,
          status: 'checking',
          updatedAt: new Date().toISOString(),
          events: [
            ...order.events,
            makeEvent(
              'Shop checking order',
              `${order.shopName} is verifying each item on the shelf.`,
              'shop'
            ),
          ],
        };
      })
    );
  }, []);

  const shopReviewOrder = useCallback(
    (
      orderId: string,
      updatedItems: Array<{ itemId: string; available: boolean; missingReason?: string }>,
      shopNote?: string
    ) => {
      setOrders((prev) =>
        prev.map((order) => {
          if (order.id !== orderId) return order;
          const items = order.items.map((item) => {
            const match = updatedItems.find((u) => u.itemId === item.itemId);
            if (!match) return item;
            return {
              ...item,
              available: match.available,
              missingReason: match.available ? undefined : match.missingReason || 'Out of stock today',
            };
          });

          const missingItems = items.filter((i) => !i.available);
          const availableSubtotal = items
            .filter((i) => i.available)
            .reduce((sum, i) => sum + i.price * i.quantity, 0);
          const now = new Date().toISOString();

          if (missingItems.length === 0) {
            return {
              ...order,
              items,
              shopNote: shopNote?.trim() || undefined,
              subtotal: availableSubtotal,
              totalAmount: availableSubtotal + order.deliveryFee,
              status: 'packing',
              updatedAt: now,
              events: [
                ...order.events,
                makeEvent(
                  'All items available',
                  `Every item passed check. ${order.shopName} has started packing your order.`,
                  'shop'
                ),
              ],
            };
          }

          const missingNames = missingItems.map((m) => m.name).join(', ');
          return {
            ...order,
            items,
            shopNote: shopNote?.trim() || undefined,
            subtotal: availableSubtotal,
            totalAmount: availableSubtotal > 0 ? availableSubtotal + order.deliveryFee : 0,
            status: 'needs_review',
            updatedAt: now,
            events: [
              ...order.events,
              makeEvent(
                'Missing item alert',
                `${missingItems.length} item${missingItems.length > 1 ? 's' : ''} unavailable (${missingNames}). Revised COD total is ${formatRupees(
                  availableSubtotal > 0 ? availableSubtotal + order.deliveryFee : 0
                )}. Waiting for customer confirmation.`,
                'shop'
              ),
            ],
          };
        })
      );
    },
    []
  );

  const customerAcceptRevisedOrder = useCallback((orderId: string) => {
    setOrders((prev) =>
      prev.map((order) => {
        if (order.id !== orderId || order.status !== 'needs_review') return order;
        const availableItems = order.items.filter((i) => i.available);
        if (availableItems.length === 0) {
          return {
            ...order,
            status: 'cancelled',
            updatedAt: new Date().toISOString(),
            events: [
              ...order.events,
              makeEvent(
                'Order cancelled',
                'All items were unavailable, so the order was cancelled.',
                'customer'
              ),
            ],
          };
        }
        const newSubtotal = availableItems.reduce((sum, i) => sum + i.price * i.quantity, 0);
        const newTotal = newSubtotal + order.deliveryFee;
        return {
          ...order,
          items: availableItems,
          subtotal: newSubtotal,
          totalAmount: newTotal,
          status: 'packing',
          updatedAt: new Date().toISOString(),
          events: [
            ...order.events,
            makeEvent(
              'Revised order approved',
              `Customer accepted the remaining ${availableItems.length} item${availableItems.length > 1 ? 's' : ''} for ${formatRupees(newTotal)} COD. Packing started.`,
              'customer'
            ),
          ],
        };
      })
    );
  }, []);

  const customerCancelOrder = useCallback((orderId: string) => {
    setOrders((prev) =>
      prev.map((order) => {
        if (order.id !== orderId) return order;
        return {
          ...order,
          status: 'cancelled',
          updatedAt: new Date().toISOString(),
          events: [
            ...order.events,
            makeEvent('Order cancelled', 'Order cancelled by customer before dispatch.', 'customer'),
          ],
        };
      })
    );
  }, []);

  const shopAdvanceOrderStatus = useCallback((orderId: string, nextStatus: 'packing' | 'out_for_delivery' | 'delivered') => {
    setOrders((prev) =>
      prev.map((order) => {
        if (order.id !== orderId) return order;
        const now = new Date().toISOString();
        let label = '';
        let detail = '';
        if (nextStatus === 'packing') {
          label = 'Packing started';
          detail = `${order.shopName} is packing your items into a paper bag.`;
        } else if (nextStatus === 'out_for_delivery') {
          label = 'Out for delivery';
          detail = `On the way from ${order.shopName}. Keep ${formatRupees(order.totalAmount)} cash ready.`;
        } else {
          label = 'Delivered';
          detail = `Order handed over at doorstep. Please confirm receipt to close the order.`;
        }
        return {
          ...order,
          status: nextStatus,
          updatedAt: now,
          events: [...order.events, makeEvent(label, detail, 'shop')],
        };
      })
    );
  }, []);

  const customerCloseOrder = useCallback((orderId: string) => {
    setOrders((prev) =>
      prev.map((order) => {
        if (order.id !== orderId || order.status !== 'delivered') return order;
        const now = new Date().toISOString();
        return {
          ...order,
          status: 'closed',
          updatedAt: now,
          closedAt: now,
          events: [
            ...order.events,
            makeEvent(
              'Order closed',
              `Customer confirmed delivery received and paid ${formatRupees(order.totalAmount)} cash.`,
              'customer'
            ),
          ],
        };
      })
    );
  }, []);

  const toggleShopItemStock = useCallback((shopId: string, itemId: string) => {
    setShops((prev) =>
      prev.map((shop) => {
        if (shop.id !== shopId) return shop;
        const exists = shop.inventory.find((i) => i.itemId === itemId);
        if (exists) {
          return {
            ...shop,
            inventory: shop.inventory.map((i) =>
              i.itemId === itemId ? { ...i, inStock: !i.inStock } : i
            ),
          };
        }
        const cat = getCatalogItem(itemId);
        return {
          ...shop,
          inventory: [
            ...shop.inventory,
            { itemId, price: cat?.basePrice ?? 50, inStock: true },
          ],
        };
      })
    );
  }, []);

  const updateShopItemPrice = useCallback((shopId: string, itemId: string, price: number) => {
    if (!Number.isFinite(price) || price <= 0) return;
    setShops((prev) =>
      prev.map((shop) => {
        if (shop.id !== shopId) return shop;
        return {
          ...shop,
          inventory: shop.inventory.map((i) =>
            i.itemId === itemId ? { ...i, price: Math.round(price) } : i
          ),
        };
      })
    );
  }, []);

  const removeShopItem = useCallback((shopId: string, itemId: string) => {
    setShops((prev) =>
      prev.map((shop) => {
        if (shop.id !== shopId) return shop;
        return {
          ...shop,
          inventory: shop.inventory.filter((i) => i.itemId !== itemId),
        };
      })
    );
  }, []);

  const registerShop = useCallback(
    (payload: {
      name: string;
      ownerName: string;
      lane: string;
      distanceMeters: number;
      phone: string;
      openHours: string;
      minOrderAmount: number;
      deliveryMinutes: string;
      deliveryFee: number;
      specialty: string;
      itemIds: string[];
    }): Shop => {
      const slug =
        payload.name
          .toLowerCase()
          .replace(/[^a-z0-9]+/g, '-')
          .replace(/^-|-$/g, '') +
        '-' +
        Math.random().toString(36).slice(2, 5);
      const newShop: Shop = {
        id: slug,
        name: payload.name.trim(),
        ownerName: payload.ownerName.trim(),
        lane: payload.lane.trim(),
        distanceMeters: Math.max(50, Math.round(payload.distanceMeters)),
        walkMinutes: Math.max(1, Math.round(payload.distanceMeters / 75)),
        phone: payload.phone.trim(),
        openHours: payload.openHours.trim(),
        minOrderAmount: Math.max(0, Math.round(payload.minOrderAmount)),
        deliveryMinutes: payload.deliveryMinutes.trim() || '20–30 min',
        deliveryFee: Math.max(0, Math.round(payload.deliveryFee)),
        specialty: payload.specialty.trim() || 'Neighborhood daily essentials',
        registeredAt: new Date().toISOString().slice(0, 10),
        inventory: payload.itemIds.map((itemId) => ({
          itemId,
          price: getCatalogItem(itemId)?.basePrice ?? 50,
          inStock: true,
        })),
      };
      setShops((prev) => [newShop, ...prev]);
      return newShop;
    },
    []
  );

  const resetDemoData = useCallback(() => {
    setShops(INITIAL_SHOPS);
    setOrders(INITIAL_ORDERS);
    setCart({ shopId: null, items: [] });
  }, []);

  return {
    shops,
    orders,
    cart,
    addToCart,
    updateCartQuantity,
    clearCart,
    placeOrder,
    shopStartChecking,
    shopReviewOrder,
    shopAdvanceOrderStatus,
    customerAcceptRevisedOrder,
    customerCancelOrder,
    customerCloseOrder,
    toggleShopItemStock,
    updateShopItemPrice,
    removeShopItem,
    registerShop,
    resetDemoData,
  };
}
