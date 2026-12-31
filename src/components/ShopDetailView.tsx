import { useMemo, useState } from 'react';
import {
  ArrowLeft,
  ArrowRight,
  ChevronDown,
  ChevronUp,
  Minus,
  Phone,
  Plus,
  Search,
  ShoppingBag,
} from 'lucide-react';
import { formatRupees, getCatalogItem, MASTER_CATALOG } from '../data/catalog';
import { CartState, ItemCategory, Shop } from '../types/kirana';
import { ProductGraphic } from './ProductGraphic';
import { SafeImage } from './SafeImage';

interface ShopDetailViewProps {
  shop: Shop;
  allShops: Shop[];
  cart: CartState;
  onBack: () => void;
  onSelectShop: (shopId: string) => void;
  onAddToCart: (shopId: string, itemId: string, replace?: boolean) => void;
  onUpdateQty: (itemId: string, delta: number) => void;
  onOpenCart: () => void;
}

export function ShopDetailView({
  shop,
  allShops,
  cart,
  onBack,
  onSelectShop,
  onAddToCart,
  onUpdateQty,
  onOpenCart,
}: ShopDetailViewProps) {
  const [selectedCategory, setSelectedCategory] = useState<'All' | ItemCategory>('All');
  const [search, setSearch] = useState('');
  const [showNotStocked, setShowNotStocked] = useState(false);
  const [pendingReplaceItemId, setPendingReplaceItemId] = useState<string | null>(null);

  const isCartFromOtherShop = Boolean(cart.shopId && cart.shopId !== shop.id && cart.items.length > 0);
  const otherShopName = isCartFromOtherShop
    ? allShops.find((s) => s.id === cart.shopId)?.name ?? 'another shop'
    : '';

  const stockedItems = useMemo(() => {
    return shop.inventory
      .filter((inv) => inv.inStock)
      .map((inv) => {
        const cat = getCatalogItem(inv.itemId);
        return cat ? { ...cat, price: inv.price } : null;
      })
      .filter((x): x is NonNullable<typeof x> => x !== null);
  }, [shop.inventory]);

  const notStockedItems = useMemo(() => {
    const stockedIds = new Set(stockedItems.map((i) => i.id));
    return MASTER_CATALOG.filter((item) => !stockedIds.has(item.id)).map((item) => {
      const altShop = allShops
        .filter((s) => s.id !== shop.id)
        .map((s) => {
          const inv = s.inventory.find((i) => i.itemId === item.id && i.inStock);
          return inv ? { shop: s, price: inv.price } : null;
        })
        .filter((x): x is { shop: Shop; price: number } => x !== null)
        .sort((a, b) => a.shop.distanceMeters - b.shop.distanceMeters)[0];
      const outHere = shop.inventory.some((i) => i.itemId === item.id && !i.inStock);
      return { item, altShop, outHere };
    });
  }, [allShops, shop.id, shop.inventory, stockedItems]);

  const shopCategories = useMemo(() => {
    const set = new Set<ItemCategory>();
    stockedItems.forEach((i) => set.add(i.category));
    return Array.from(set);
  }, [stockedItems]);

  const visibleItems = useMemo(() => {
    const q = search.trim().toLowerCase();
    return stockedItems.filter((item) => {
      if (selectedCategory !== 'All' && item.category !== selectedCategory) return false;
      if (q && !item.name.toLowerCase().includes(q) && !item.shortNote.toLowerCase().includes(q)) {
        return false;
      }
      return true;
    });
  }, [search, selectedCategory, stockedItems]);

  const getQtyInCart = (itemId: string): number => {
    if (cart.shopId !== shop.id) return 0;
    return cart.items.find((c) => c.itemId === itemId)?.quantity ?? 0;
  };

  const shopCartSubtotal =
    cart.shopId === shop.id
      ? cart.items.reduce((sum, ci) => {
          const inv = shop.inventory.find((i) => i.itemId === ci.itemId);
          return sum + (inv?.price ?? 0) * ci.quantity;
        }, 0)
      : 0;
  const shopCartCount =
    cart.shopId === shop.id ? cart.items.reduce((sum, ci) => sum + ci.quantity, 0) : 0;

  const handleAdd = (itemId: string) => {
    if (isCartFromOtherShop) {
      setPendingReplaceItemId(itemId);
      return;
    }
    onAddToCart(shop.id, itemId, false);
  };

  return (
    <div className="mx-auto max-w-6xl px-4 pb-24 pt-6 sm:px-6 lg:px-8">
      <button
        type="button"
        onClick={onBack}
        className="mb-5 inline-flex items-center gap-1.5 text-sm font-medium text-zinc-600 transition-colors hover:text-zinc-900"
      >
        <ArrowLeft className="h-4 w-4" aria-hidden="true" />
        Back to nearby shops
      </button>

      {/* Shop header banner */}
      <div className="grid grid-cols-1 overflow-hidden rounded-xl border border-stone-200 bg-white lg:grid-cols-12">
        <div className="p-6 sm:p-8 lg:col-span-7">
          <p className="text-xs text-zinc-500 tabular-nums">
            {shop.distanceMeters} m away · {shop.walkMinutes} min walk · Cash on Delivery
          </p>
          <h1 className="font-display mt-2 text-3xl font-bold tracking-tight text-zinc-900">
            {shop.name}
          </h1>
          <p className="mt-2 text-sm text-zinc-600">{shop.specialty}</p>

          <dl className="mt-6 grid grid-cols-2 gap-x-6 gap-y-4 border-t border-stone-100 pt-5 text-sm sm:grid-cols-4">
            <div>
              <dt className="text-xs text-zinc-500">Minimum order</dt>
              <dd className="mt-0.5 font-semibold text-zinc-900 tabular-nums">
                {formatRupees(shop.minOrderAmount)}
              </dd>
            </div>
            <div>
              <dt className="text-xs text-zinc-500">Delivery</dt>
              <dd className="mt-0.5 font-semibold text-zinc-900 tabular-nums">
                {shop.deliveryFee === 0 ? 'Free' : formatRupees(shop.deliveryFee)} ·{' '}
                {shop.deliveryMinutes}
              </dd>
            </div>
            <div>
              <dt className="text-xs text-zinc-500">Hours</dt>
              <dd className="mt-0.5 font-medium text-zinc-900 tabular-nums">{shop.openHours}</dd>
            </div>
            <div>
              <dt className="text-xs text-zinc-500">Shopkeeper</dt>
              <dd className="mt-0.5 flex items-center gap-1 font-medium text-zinc-900">
                <Phone className="h-3.5 w-3.5 text-zinc-400" aria-hidden="true" />
                <span className="tabular-nums">{shop.phone}</span>
              </dd>
            </div>
          </dl>
          <p className="mt-4 text-xs text-zinc-500">
            Showing {stockedItems.length} stocked items carried by {shop.name}. Not all kiranas
            keep every item — shopkeeper verifies availability again before packing.
          </p>
        </div>

        <div className="aspect-[16/9] bg-stone-100 lg:col-span-5 lg:aspect-auto">
          <SafeImage
            src={shop.imageUrl}
            alt={shop.name}
            className="h-full w-full object-cover"
            fallbackLabel={shop.name}
          />
        </div>
      </div>

      {/* Replace cart confirmation bar if user tries to order from a second shop */}
      {pendingReplaceItemId && (
        <div className="mt-5 flex flex-wrap items-center justify-between gap-4 rounded-xl border border-amber-300 bg-amber-50/70 px-5 py-3.5">
          <p className="text-sm text-amber-950">
            Your cart currently has items from <strong>{otherShopName}</strong>. Orders go to one
            kirana shop at a time. Start a new cart at {shop.name}?
          </p>
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={() => setPendingReplaceItemId(null)}
              className="whitespace-nowrap px-3 py-1.5 text-sm font-medium text-zinc-700 hover:text-zinc-900"
            >
              Keep old cart
            </button>
            <button
              type="button"
              onClick={() => {
                onAddToCart(shop.id, pendingReplaceItemId, true);
                setPendingReplaceItemId(null);
              }}
              className="whitespace-nowrap rounded-lg bg-green-900 px-3.5 py-1.5 text-sm font-medium text-white hover:bg-green-800"
            >
              Start new cart
            </button>
          </div>
        </div>
      )}

      {/* Search & Category filter toolbar */}
      <div className="mt-8 flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div className="flex items-center gap-1 overflow-x-auto rounded-lg bg-stone-200/70 p-1">
          <button
            type="button"
            onClick={() => setSelectedCategory('All')}
            className={`shrink-0 whitespace-nowrap rounded-md px-3 py-1.5 text-xs font-medium transition-colors ${
              selectedCategory === 'All'
                ? 'bg-white text-zinc-900 shadow-xs'
                : 'text-zinc-600 hover:text-zinc-900'
            }`}
          >
            All ({stockedItems.length})
          </button>
          {shopCategories.map((cat) => (
            <button
              key={cat}
              type="button"
              onClick={() => setSelectedCategory(cat)}
              className={`shrink-0 whitespace-nowrap rounded-md px-3 py-1.5 text-xs font-medium transition-colors ${
                selectedCategory === cat
                  ? 'bg-white text-zinc-900 shadow-xs'
                  : 'text-zinc-600 hover:text-zinc-900'
              }`}
            >
              {cat}
            </button>
          ))}
        </div>

        <div className="relative w-full lg:w-72">
          <Search
            className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-zinc-400"
            aria-hidden="true"
          />
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder={`Search in ${shop.name}`}
            aria-label={`Search items in ${shop.name}`}
            className="w-full rounded-lg border border-stone-300 bg-white py-2 pl-9 pr-3 text-sm text-zinc-900 placeholder:text-zinc-400 focus:border-green-900 focus:outline-none"
          />
        </div>
      </div>

      {/* Stocked Items Grid */}
      {visibleItems.length === 0 ? (
        <div className="mt-8 rounded-xl border border-stone-200 bg-white px-6 py-10 text-center">
          <p className="text-sm font-medium text-zinc-900">
            No stocked items match that filter here.
          </p>
          <p className="mt-1 text-xs text-zinc-500">
            Check the list below to see if another nearby kirana carries it.
          </p>
        </div>
      ) : (
        <div className="mt-6 grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3">
          {visibleItems.map((item) => {
            const qty = getQtyInCart(item.id);
            return (
              <article
                key={item.id}
                className="flex h-full flex-col rounded-xl border border-stone-200 bg-white p-4 transition-transform duration-150 hover:-translate-y-0.5"
              >
                <ProductGraphic category={item.category} name={item.name} unit={item.unit} />
                <div className="mt-4 flex flex-1 flex-col">
                  <h3 className="text-base font-semibold text-zinc-900">{item.name}</h3>
                  <p className="mt-0.5 text-xs text-zinc-500">
                    {item.shortNote} · {item.unit}
                  </p>
                  <div className="mt-auto flex items-center justify-between pt-4">
                    <span className="text-base font-semibold text-zinc-900 tabular-nums">
                      {formatRupees(item.price)}
                    </span>
                    {qty === 0 ? (
                      <button
                        type="button"
                        onClick={() => handleAdd(item.id)}
                        className="inline-flex h-9 items-center gap-1 whitespace-nowrap rounded-lg border border-stone-300 bg-white px-3.5 text-sm font-medium text-zinc-900 transition-colors hover:border-green-900 hover:bg-green-900 hover:text-white"
                      >
                        <Plus className="h-3.5 w-3.5" aria-hidden="true" />
                        Add
                      </button>
                    ) : (
                      <div className="inline-flex h-9 items-center gap-2 rounded-lg bg-green-900 px-1.5 text-white">
                        <button
                          type="button"
                          onClick={() => onUpdateQty(item.id, -1)}
                          aria-label={`Remove one ${item.name}`}
                          className="flex h-6 w-6 items-center justify-center rounded hover:bg-green-800"
                        >
                          <Minus className="h-3.5 w-3.5" />
                        </button>
                        <span className="min-w-[1.25rem] text-center text-sm font-semibold tabular-nums">
                          {qty}
                        </span>
                        <button
                          type="button"
                          onClick={() => onUpdateQty(item.id, 1)}
                          aria-label={`Add one more ${item.name}`}
                          className="flex h-6 w-6 items-center justify-center rounded hover:bg-green-800"
                        >
                          <Plus className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    )}
                  </div>
                </div>
              </article>
            );
          })}
        </div>
      )}

      {/* Quiet transparency section for items NOT stocked in this shop */}
      {notStockedItems.length > 0 && (
        <div className="mt-10 border-t border-stone-200 pt-6">
          <button
            type="button"
            onClick={() => setShowNotStocked((v) => !v)}
            className="inline-flex items-center gap-2 text-sm font-medium text-zinc-600 hover:text-zinc-900"
          >
            {showNotStocked ? (
              <ChevronUp className="h-4 w-4" aria-hidden="true" />
            ) : (
              <ChevronDown className="h-4 w-4" aria-hidden="true" />
            )}
            <span>
              Items not stocked at {shop.name} ({notStockedItems.length})
            </span>
          </button>

          {showNotStocked && (
            <div className="mt-4 divide-y divide-stone-200 rounded-xl border border-stone-200 bg-white px-5">
              {notStockedItems.map(({ item, altShop, outHere }) => (
                <div
                  key={item.id}
                  className="flex flex-wrap items-center justify-between gap-3 py-3 text-sm"
                >
                  <div>
                    <p className="font-medium text-zinc-700">{item.name}</p>
                    <p className="text-xs text-zinc-500">
                      {item.unit} · {outHere ? 'Marked out of stock today' : 'Not carried by this shop'}
                    </p>
                  </div>
                  {altShop ? (
                    <button
                      type="button"
                      onClick={() => onSelectShop(altShop.shop.id)}
                      className="inline-flex items-center gap-1 whitespace-nowrap text-xs font-semibold text-green-900 hover:underline underline-offset-4"
                    >
                      Available at {altShop.shop.name} ({formatRupees(altShop.price)})
                      <ArrowRight className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  ) : (
                    <span className="text-xs text-zinc-400">Unavailable nearby</span>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Slim inline checkout bar at bottom when this shop has items in cart */}
      {shopCartCount > 0 && (
        <div className="fixed inset-x-0 bottom-0 z-20 border-t border-stone-200 bg-white/95 px-4 py-3 backdrop-blur-sm">
          <div className="mx-auto flex max-w-6xl items-center justify-between gap-4 sm:px-2">
            <div className="text-sm">
              <span className="font-semibold text-zinc-900 tabular-nums">
                {shopCartCount} item{shopCartCount > 1 ? 's' : ''} · {formatRupees(shopCartSubtotal)}
              </span>
              <span className="hidden text-zinc-500 sm:inline">
                {' '}
                · {shopCartSubtotal < shop.minOrderAmount
                  ? `Add ${formatRupees(shop.minOrderAmount - shopCartSubtotal)} more for min order`
                  : 'Ready for Cash on Delivery'}
              </span>
            </div>
            <button
              type="button"
              onClick={onOpenCart}
              className="inline-flex shrink-0 items-center gap-2 whitespace-nowrap rounded-lg bg-green-900 px-4 py-2 text-sm font-medium text-white hover:bg-green-800"
            >
              <ShoppingBag className="h-4 w-4" aria-hidden="true" />
              Review Cart
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
