import React, { useState } from 'react';
import { Minus, Plus, Trash2, X } from 'lucide-react';
import { formatRupees, getCatalogItem } from '../data/catalog';
import { CartState, Order, Shop } from '../types/kirana';

interface CartDrawerProps {
  isOpen: boolean;
  cart: CartState;
  shops: Shop[];
  onClose: () => void;
  onUpdateQty: (itemId: string, delta: number) => void;
  onClearCart: () => void;
  onPlaceOrder: (details: {
    customerName: string;
    customerPhone: string;
    address: string;
    customerNote?: string;
  }) => Order | null;
  onOrderPlaced: (order: Order) => void;
}

export function CartDrawer({
  isOpen,
  cart,
  shops,
  onClose,
  onUpdateQty,
  onClearCart,
  onPlaceOrder,
  onOrderPlaced,
}: CartDrawerProps) {
  const [customerName, setCustomerName] = useState('Meera Nair');
  const [customerPhone, setCustomerPhone] = useState('99001 51204');
  const [address, setAddress] = useState('Flat 2B, Rosewood Enclave, 2nd Cross');
  const [customerNote, setCustomerNote] = useState('');
  const [error, setError] = useState('');

  if (!isOpen) return null;

  const shop = shops.find((s) => s.id === cart.shopId);
  const lineItems = shop
    ? cart.items
        .map((ci) => {
          const inv = shop.inventory.find((i) => i.itemId === ci.itemId);
          const cat = getCatalogItem(ci.itemId);
          if (!inv || !cat) return null;
          return {
            itemId: ci.itemId,
            name: cat.name,
            unit: cat.unit,
            price: inv.price,
            quantity: ci.quantity,
            total: inv.price * ci.quantity,
          };
        })
        .filter((x): x is NonNullable<typeof x> => x !== null)
    : [];

  const subtotal = lineItems.reduce((sum, li) => sum + li.total, 0);
  const deliveryFee = shop?.deliveryFee ?? 0;
  const grandTotal = subtotal + deliveryFee;
  const belowMin = shop ? subtotal < shop.minOrderAmount : false;

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!shop || lineItems.length === 0) return;
    if (belowMin) {
      setError(`Minimum order for ${shop.name} is ${formatRupees(shop.minOrderAmount)}.`);
      return;
    }
    if (!customerName.trim() || !customerPhone.trim() || !address.trim()) {
      setError('Please enter your name, phone number, and delivery address.');
      return;
    }
    setError('');
    const placed = onPlaceOrder({
      customerName,
      customerPhone,
      address,
      customerNote,
    });
    if (placed) {
      setCustomerNote('');
      onOrderPlaced(placed);
      onClose();
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex justify-end"
      role="dialog"
      aria-modal="true"
      aria-label="Shopping cart and Cash on Delivery checkout"
    >
      <div
        className="absolute inset-0 bg-zinc-900/40 backdrop-blur-[1px]"
        onClick={onClose}
        aria-hidden="true"
      />
      <div className="relative flex h-full w-full max-w-md flex-col bg-white shadow-xl">
        <div className="flex items-center justify-between border-b border-stone-200 px-6 py-4">
          <div>
            <h2 className="font-display text-lg font-semibold text-zinc-900">Your Cart</h2>
            {shop && (
              <p className="text-xs text-zinc-500">
                {shop.name} · {shop.deliveryMinutes}
              </p>
            )}
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close cart"
            className="rounded-lg p-1.5 text-zinc-500 hover:bg-stone-100 hover:text-zinc-900"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <div className="flex-1 overflow-y-auto px-6 py-5">
          {!shop || lineItems.length === 0 ? (
            <div className="flex h-full flex-col items-center justify-center py-12 text-center">
              <p className="text-base font-medium text-zinc-900">Your cart is empty</p>
              <p className="mt-1 max-w-xs text-sm text-zinc-500">
                Pick a nearby registered kirana shop and add items they have in stock.
              </p>
              <button
                type="button"
                onClick={onClose}
                className="mt-5 rounded-lg bg-green-900 px-4 py-2 text-sm font-medium text-white hover:bg-green-800"
              >
                Browse Shops
              </button>
            </div>
          ) : (
            <form id="cod-checkout-form" onSubmit={handleSubmit} className="space-y-6">
              {/* Itemized List */}
              <div>
                <div className="mb-3 flex items-center justify-between">
                  <p className="text-xs font-medium text-zinc-500">
                    Items ({lineItems.reduce((s, i) => s + i.quantity, 0)})
                  </p>
                  <button
                    type="button"
                    onClick={onClearCart}
                    className="inline-flex items-center gap-1 text-xs font-medium text-zinc-500 hover:text-zinc-900"
                  >
                    <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                    Clear
                  </button>
                </div>

                <ul className="divide-y divide-stone-100 border-y border-stone-200">
                  {lineItems.map((li) => (
                    <li key={li.itemId} className="flex items-center justify-between gap-3 py-3.5">
                      <div className="min-w-0">
                        <p className="truncate text-sm font-medium text-zinc-900">{li.name}</p>
                        <p className="text-xs text-zinc-500 tabular-nums">
                          {li.unit} · {formatRupees(li.price)} each
                        </p>
                      </div>
                      <div className="flex shrink-0 items-center gap-3">
                        <div className="inline-flex items-center gap-1.5 rounded-md border border-stone-300 px-1 py-0.5">
                          <button
                            type="button"
                            onClick={() => onUpdateQty(li.itemId, -1)}
                            aria-label={`Decrease quantity of ${li.name}`}
                            className="rounded p-1 text-zinc-600 hover:bg-stone-100"
                          >
                            <Minus className="h-3 w-3" />
                          </button>
                          <span className="min-w-[1.25rem] text-center text-xs font-semibold tabular-nums">
                            {li.quantity}
                          </span>
                          <button
                            type="button"
                            onClick={() => onUpdateQty(li.itemId, 1)}
                            aria-label={`Increase quantity of ${li.name}`}
                            className="rounded p-1 text-zinc-600 hover:bg-stone-100"
                          >
                            <Plus className="h-3 w-3" />
                          </button>
                        </div>
                        <span className="w-14 text-right text-sm font-semibold text-zinc-900 tabular-nums">
                          {formatRupees(li.total)}
                        </span>
                      </div>
                    </li>
                  ))}
                </ul>

                {belowMin && (
                  <p className="mt-3 text-xs font-medium text-amber-800">
                    Add {formatRupees(shop.minOrderAmount - subtotal)} more to meet {shop.name}&rsquo;s{' '}
                    {formatRupees(shop.minOrderAmount)} minimum order.
                  </p>
                )}
              </div>

              {/* Delivery details */}
              <div className="space-y-3.5">
                <p className="text-xs font-medium text-zinc-500">Delivery details</p>
                <div>
                  <label htmlFor="cod-name" className="mb-1 block text-xs font-medium text-zinc-700">
                    Full name
                  </label>
                  <input
                    id="cod-name"
                    type="text"
                    required
                    value={customerName}
                    onChange={(e) => setCustomerName(e.target.value)}
                    className="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm text-zinc-900 focus:border-green-900 focus:outline-none"
                  />
                </div>
                <div>
                  <label htmlFor="cod-phone" className="mb-1 block text-xs font-medium text-zinc-700">
                    Phone number
                  </label>
                  <input
                    id="cod-phone"
                    type="tel"
                    required
                    value={customerPhone}
                    onChange={(e) => setCustomerPhone(e.target.value)}
                    className="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm text-zinc-900 tabular-nums focus:border-green-900 focus:outline-none"
                  />
                </div>
                <div>
                  <label htmlFor="cod-address" className="mb-1 block text-xs font-medium text-zinc-700">
                    House / flat & lane
                  </label>
                  <textarea
                    id="cod-address"
                    rows={2}
                    required
                    value={address}
                    onChange={(e) => setAddress(e.target.value)}
                    className="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm text-zinc-900 focus:border-green-900 focus:outline-none"
                  />
                </div>
                <div>
                  <label htmlFor="cod-note" className="mb-1 block text-xs font-medium text-zinc-700">
                    Note for shopkeeper (optional)
                  </label>
                  <input
                    id="cod-note"
                    type="text"
                    value={customerNote}
                    onChange={(e) => setCustomerNote(e.target.value)}
                    placeholder="e.g. Call before coming, paper bag please"
                    className="w-full rounded-lg border border-stone-300 px-3 py-2 text-sm text-zinc-900 placeholder:text-zinc-400 focus:border-green-900 focus:outline-none"
                  />
                </div>
              </div>

              {/* Payment method summary */}
              <div className="space-y-2 border-t border-stone-200 pt-4 text-sm">
                <div className="flex justify-between text-zinc-600">
                  <span>Item total</span>
                  <span className="tabular-nums">{formatRupees(subtotal)}</span>
                </div>
                <div className="flex justify-between text-zinc-600">
                  <span>Doorstep delivery</span>
                  <span className="tabular-nums">
                    {deliveryFee === 0 ? 'Free' : formatRupees(deliveryFee)}
                  </span>
                </div>
                <div className="flex justify-between border-t border-stone-100 pt-2 text-base font-semibold text-zinc-900">
                  <span>Cash to pay on delivery</span>
                  <span className="tabular-nums">{formatRupees(grandTotal)}</span>
                </div>
                <p className="pt-1 text-xs leading-relaxed text-zinc-500">
                  Cash on Delivery only. If the shop finds any item missing during checking, they
                  will notify you with a revised total before packing.
                </p>
              </div>

              {error && <p className="text-xs font-medium text-red-700">{error}</p>}
            </form>
          )}
        </div>

        {shop && lineItems.length > 0 && (
          <div className="border-t border-stone-200 bg-stone-50 px-6 py-4">
            <button
              type="submit"
              form="cod-checkout-form"
              disabled={belowMin}
              className="w-full rounded-lg bg-green-900 px-4 py-3 text-sm font-semibold text-white transition-colors hover:bg-green-800 disabled:cursor-not-allowed disabled:bg-stone-300 disabled:text-zinc-500"
            >
              Place Cash on Delivery Order · {formatRupees(grandTotal)}
            </button>
          </div>
        )}
      </div>
    </div>
  );
}
