import { useMemo, useState } from 'react';
import { ArrowRight, Search, X } from 'lucide-react';
import { formatRupees, getCatalogItem, HERO_IMAGE, MASTER_CATALOG } from '../data/catalog';
import { AppView, Shop } from '../types/kirana';
import { SafeImage } from './SafeImage';

interface ShopsViewProps {
  shops: Shop[];
  activeReviewCount: number;
  deliveredCount: number;
  onSelectShop: (shopId: string) => void;
  onNavigate: (view: AppView) => void;
}

export function ShopsView({
  shops,
  activeReviewCount,
  deliveredCount,
  onSelectShop,
  onNavigate,
}: ShopsViewProps) {
  const [query, setQuery] = useState('');
  const [sortBy, setSortBy] = useState<'distance' | 'items' | 'min_order'>('distance');

  const trimmed = query.trim().toLowerCase();

  const sortedAndFilteredShops = useMemo(() => {
    const filtered = shops.filter((shop) => {
      if (!trimmed) return true;
      const inShopText =
        shop.name.toLowerCase().includes(trimmed) ||
        shop.lane.toLowerCase().includes(trimmed) ||
        shop.specialty.toLowerCase().includes(trimmed) ||
        shop.ownerName.toLowerCase().includes(trimmed);
      if (inShopText) return true;
      return shop.inventory.some((inv) => {
        if (!inv.inStock) return false;
        const cat = getCatalogItem(inv.itemId);
        return (
          cat &&
          (cat.name.toLowerCase().includes(trimmed) ||
            cat.category.toLowerCase().includes(trimmed))
        );
      });
    });

    return [...filtered].sort((a, b) => {
      if (sortBy === 'distance') return a.distanceMeters - b.distanceMeters;
      if (sortBy === 'items') {
        const aCount = a.inventory.filter((i) => i.inStock).length;
        const bCount = b.inventory.filter((i) => i.inStock).length;
        return bCount - aCount;
      }
      return a.minOrderAmount - b.minOrderAmount;
    });
  }, [shops, trimmed, sortBy]);

  const itemMatches = useMemo(() => {
    if (!trimmed) return [];
    return MASTER_CATALOG.filter(
      (item) =>
        item.name.toLowerCase().includes(trimmed) ||
        item.category.toLowerCase().includes(trimmed)
    )
      .slice(0, 4)
      .map((item) => {
        const carriedBy = shops
          .map((shop) => {
            const inv = shop.inventory.find((i) => i.itemId === item.id && i.inStock);
            return inv ? { shop, price: inv.price } : null;
          })
          .filter((x): x is { shop: Shop; price: number } => x !== null)
          .sort((a, b) => a.shop.distanceMeters - b.shop.distanceMeters);
        return { item, carriedBy };
      });
  }, [shops, trimmed]);

  const scrollToDirectory = () => {
    const el = document.getElementById('nearby-shops');
    el?.scrollIntoView({ behavior: 'smooth' });
  };

  return (
    <div className="space-y-12 pb-16">
      {/* Attention Banner only when customer action is waiting */}
      {(activeReviewCount > 0 || deliveredCount > 0) && (
        <div className="mx-auto max-w-6xl px-4 pt-6 sm:px-6 lg:px-8">
          <div className="flex flex-wrap items-center justify-between gap-4 rounded-xl border border-stone-200 bg-white px-5 py-3.5">
            <div className="text-sm text-zinc-800">
              {activeReviewCount > 0 ? (
                <span>
                  <strong className="font-semibold text-amber-800">
                    Missing item alert
                  </strong>{' '}
                  — {activeReviewCount} order{activeReviewCount > 1 ? 's need' : ' needs'} your
                  review before packing.
                </span>
              ) : (
                <span>
                  <strong className="font-semibold text-green-900">
                    Order delivered
                  </strong>{' '}
                  — {deliveredCount} order{deliveredCount > 1 ? 's are' : ' is'} ready to confirm
                  and close.
                </span>
              )}
            </div>
            <button
              type="button"
              onClick={() => onNavigate('my_orders')}
              className="inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap text-sm font-semibold text-green-900 hover:underline underline-offset-4"
            >
              View My Orders
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </button>
          </div>
        </div>
      )}

      {/* Editorial Hero Split */}
      <section className="mx-auto max-w-6xl px-4 pt-8 sm:px-6 lg:px-8">
        <div className="grid grid-cols-1 items-stretch gap-8 lg:grid-cols-12 lg:gap-10">
          <div className="flex flex-col justify-center lg:col-span-6">
            <p className="mb-3 text-sm font-medium text-green-900">
              Neighborhood Kirana · Cash on Delivery
            </p>
            <h1 className="font-display text-balance text-4xl font-bold tracking-tight text-zinc-900 sm:text-5xl lg:leading-[1.08]">
              Order daily groceries from the shops down your lane.
            </h1>
            <p className="mt-5 max-w-lg text-base leading-relaxed text-zinc-600">
              Every registered kirana shows only the staples it actually stocks. Place an order
              with cash on delivery, get notified immediately if an item is missing, and close
              your order once it reaches your door.
            </p>
            <div className="mt-8 flex flex-wrap items-center gap-4">
              <button
                type="button"
                onClick={scrollToDirectory}
                className="inline-flex items-center gap-2 whitespace-nowrap rounded-lg bg-green-900 px-5 py-3 text-sm font-medium text-white transition-colors hover:bg-green-800"
              >
                Choose a Nearby Shop
                <ArrowRight className="h-4 w-4" aria-hidden="true" />
              </button>
              <button
                type="button"
                onClick={() => onNavigate('shop_desk')}
                className="whitespace-nowrap px-2 py-2.5 text-sm font-medium text-zinc-700 underline-offset-4 transition-colors hover:text-zinc-900 hover:underline"
              >
                Open Shopkeeper Desk
              </button>
            </div>
          </div>

          <div className="lg:col-span-6">
            <div className="overflow-hidden rounded-xl border border-stone-200 bg-stone-100 lg:h-full">
              <SafeImage
                src={HERO_IMAGE}
                alt="Welcoming neighborhood kirana grocery store stocked with lentils, rice, oil tins, and produce baskets"
                className="aspect-[16/10] w-full object-cover lg:h-full lg:aspect-auto"
                fallbackLabel="Neighborhood Kirana"
              />
            </div>
          </div>
        </div>

        {/* Full-width 3-column summary strip below hero */}
        <div className="mt-10 grid grid-cols-1 gap-6 border-y border-stone-200 py-5 sm:grid-cols-3">
          <div>
            <p className="font-display text-2xl font-semibold text-zinc-900 tabular-nums">
              {shops.length} Shops
            </p>
            <p className="mt-0.5 text-sm text-zinc-500">
              Registered nearby · 140 to 420 m walk
            </p>
          </div>
          <div>
            <p className="font-display text-2xl font-semibold text-zinc-900">
              Cash on Delivery
            </p>
            <p className="mt-0.5 text-sm text-zinc-500">
              Pay at your doorstep when items arrive
            </p>
          </div>
          <div>
            <p className="font-display text-2xl font-semibold text-zinc-900">
              No Maps Needed
            </p>
            <p className="mt-0.5 text-sm text-zinc-500">
              Clear daily status updates until you close
            </p>
          </div>
        </div>
      </section>

      {/* Nearby Registered Kirana Shops */}
      <section id="nearby-shops" className="mx-auto max-w-6xl scroll-mt-24 px-4 sm:px-6 lg:px-8">
        <div className="flex flex-col justify-between gap-5 sm:flex-row sm:items-end">
          <div>
            <h2 className="font-display text-2xl font-bold tracking-tight text-zinc-900 sm:text-3xl">
              Nearby Registered Shops
            </h2>
            <p className="mt-1 text-sm text-zinc-600">
              Each shop carries its own stocked selection. Select a shop or search for an item
              below to see who has it.
            </p>
          </div>

          <div className="flex items-center gap-1 rounded-lg bg-stone-200/70 p-1">
            {(
              [
                { id: 'distance', label: 'Nearest' },
                { id: 'items', label: 'Most Items' },
                { id: 'min_order', label: 'Lowest Min.' },
              ] as const
            ).map((option) => (
              <button
                key={option.id}
                type="button"
                onClick={() => setSortBy(option.id)}
                className={`whitespace-nowrap rounded-md px-3 py-1.5 text-xs font-medium transition-colors ${
                  sortBy === option.id
                    ? 'bg-white text-zinc-900 shadow-xs'
                    : 'text-zinc-600 hover:text-zinc-900'
                }`}
              >
                {option.label}
              </button>
            ))}
          </div>
        </div>

        {/* Search across shops & stocked items */}
        <div className="relative mt-6 max-w-xl">
          <Search
            className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-zinc-400"
            aria-hidden="true"
          />
          <input
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Search a shop or item (e.g. Milk, Mustard Oil, Filter Coffee)"
            aria-label="Search nearby shops or grocery items"
            className="w-full rounded-lg border border-stone-300 bg-white py-2.5 pl-10 pr-9 text-sm text-zinc-900 placeholder:text-zinc-400 focus:border-green-900 focus:outline-none"
          />
          {query && (
            <button
              type="button"
              onClick={() => setQuery('')}
              aria-label="Clear search"
              className="absolute right-2.5 top-1/2 -translate-y-1/2 rounded p-1 text-zinc-400 hover:text-zinc-700"
            >
              <X className="h-4 w-4" />
            </button>
          )}
        </div>

        {/* Cross-shop item availability results when searching */}
        {trimmed && itemMatches.length > 0 && (
          <div className="mt-5 rounded-xl border border-stone-200 bg-white p-5">
            <p className="mb-3 text-xs font-medium text-zinc-500">
              Which nearby shop stocks &ldquo;{query.trim()}&rdquo;?
            </p>
            <div className="divide-y divide-stone-100">
              {itemMatches.map(({ item, carriedBy }) => (
                <div
                  key={item.id}
                  className="flex flex-col justify-between gap-2 py-3 first:pt-0 last:pb-0 sm:flex-row sm:items-center"
                >
                  <div>
                    <p className="text-sm font-medium text-zinc-900">{item.name}</p>
                    <p className="text-xs text-zinc-500">
                      {item.category} · {item.unit}
                    </p>
                  </div>
                  <div className="flex flex-wrap items-center gap-3 text-xs">
                    {carriedBy.length === 0 ? (
                      <span className="text-zinc-500">Currently out of stock nearby</span>
                    ) : (
                      carriedBy.map(({ shop, price }) => (
                        <button
                          key={shop.id}
                          type="button"
                          onClick={() => onSelectShop(shop.id)}
                          className="inline-flex items-center gap-1 whitespace-nowrap font-medium text-green-900 hover:underline underline-offset-4"
                        >
                          {shop.name} ({formatRupees(price)})
                        </button>
                      ))
                    )}
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* Shop Cards Grid */}
        {sortedAndFilteredShops.length === 0 ? (
          <div className="mt-8 rounded-xl border border-stone-200 bg-white px-6 py-12 text-center">
            <p className="text-base font-medium text-zinc-900">
              No nearby shops matched &ldquo;{query.trim()}&rdquo;
            </p>
            <p className="mt-1 text-sm text-zinc-500">
              Try clearing your search or register a new kirana shop for your lane.
            </p>
            <button
              type="button"
              onClick={() => setQuery('')}
              className="mt-4 text-sm font-semibold text-green-900 hover:underline underline-offset-4"
            >
              Show all shops
            </button>
          </div>
        ) : (
          <div className="mt-8 grid grid-cols-1 gap-6 md:grid-cols-2 lg:gap-8">
            {sortedAndFilteredShops.map((shop) => {
              const stockedCount = shop.inventory.filter((i) => i.inStock).length;
              return (
                <article
                  key={shop.id}
                  onClick={() => onSelectShop(shop.id)}
                  role="button"
                  tabIndex={0}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' || e.key === ' ') {
                      e.preventDefault();
                      onSelectShop(shop.id);
                    }
                  }}
                  className="group flex h-full cursor-pointer flex-col overflow-hidden rounded-xl border border-stone-200 bg-white transition-transform duration-200 hover:-translate-y-0.5 focus-visible:ring-2 focus-visible:ring-green-900"
                >
                  <div className="aspect-[16/10] w-full overflow-hidden bg-stone-100">
                    <SafeImage
                      src={shop.imageUrl}
                      alt={`${shop.name} interior shelves`}
                      className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-[1.02]"
                      fallbackLabel={shop.name}
                    />
                  </div>
                  <div className="flex flex-1 flex-col p-6">
                    <div className="flex items-start justify-between gap-4">
                      <div>
                        <p className="text-xs text-zinc-500 tabular-nums">
                          {shop.distanceMeters} m away · {shop.walkMinutes} min walk ·{' '}
                          {shop.deliveryMinutes}
                        </p>
                        <h3 className="font-display mt-1.5 text-xl font-semibold text-zinc-900 group-hover:text-green-900">
                          {shop.name}
                        </h3>
                      </div>
                      <span className="shrink-0 whitespace-nowrap pt-1 text-sm font-medium text-green-900 tabular-nums">
                        {stockedCount} items
                      </span>
                    </div>

                    <p className="mt-2 text-sm text-zinc-600">{shop.specialty}</p>
                    <p className="mt-1 text-xs text-zinc-500">
                      {shop.lane} · {shop.openHours}
                    </p>

                    <div className="mt-auto flex items-center justify-between border-t border-stone-100 pt-4 text-sm">
                      <span className="text-zinc-600 tabular-nums">
                        Min {formatRupees(shop.minOrderAmount)} ·{' '}
                        {shop.deliveryFee === 0
                          ? 'Free delivery'
                          : `${formatRupees(shop.deliveryFee)} delivery`}{' '}
                        · COD
                      </span>
                      <span className="inline-flex shrink-0 items-center gap-1 font-semibold text-green-900">
                        Browse
                        <ArrowRight className="h-4 w-4 transition-transform group-hover:translate-x-0.5" aria-hidden="true" />
                      </span>
                    </div>
                  </div>
                </article>
              );
            })}
          </div>
        )}
      </section>

      {/* Simple 3-step How It Works */}
      <section className="mx-auto max-w-6xl px-4 sm:px-6 lg:px-8">
        <div className="border-t border-stone-200 pt-10">
          <h2 className="font-display text-xl font-semibold text-zinc-900">
            How local ordering works
          </h2>
          <div className="mt-6 grid grid-cols-1 gap-8 md:grid-cols-3">
            <div>
              <p className="font-display text-base font-semibold text-zinc-900">
                01. Pick a shop & stocked items
              </p>
              <p className="mt-1.5 text-sm leading-relaxed text-zinc-600">
                Different kiranas carry different items. Choose the shop that has what you need
                and place a Cash on Delivery order.
              </p>
            </div>
            <div>
              <p className="font-display text-base font-semibold text-zinc-900">
                02. Shop verifies & notifies
              </p>
              <p className="mt-1.5 text-sm leading-relaxed text-zinc-600">
                The shopkeeper checks shelf stock. If anything is missing, you receive an alert
                to approve the revised total before packing starts.
              </p>
            </div>
            <div>
              <p className="font-display text-base font-semibold text-zinc-900">
                03. Receive & close the order
              </p>
              <p className="mt-1.5 text-sm leading-relaxed text-zinc-600">
                Follow live status updates from packing to delivery. Pay cash at your doorstep
                and tap close once received.
              </p>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
