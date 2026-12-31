import { ShoppingBag } from 'lucide-react';
import { AppView } from '../types/kirana';

interface HeaderProps {
  activeView: AppView;
  cartCount: number;
  reviewCount: number;
  newShopOrdersCount: number;
  onNavigate: (view: AppView) => void;
  onOpenCart: () => void;
}

export function Header({
  activeView,
  cartCount,
  reviewCount,
  newShopOrdersCount,
  onNavigate,
  onOpenCart,
}: HeaderProps) {
  const navItems: Array<{ view: AppView; label: string; count?: number }> = [
    { view: 'shops', label: 'Shops' },
    { view: 'my_orders', label: 'My Orders', count: reviewCount },
    { view: 'shop_desk', label: 'Shop Desk', count: newShopOrdersCount },
    { view: 'register_shop', label: 'Register Shop' },
  ];

  const isShopsActive = activeView === 'shops' || activeView === 'shop_detail';

  return (
    <header className="sticky top-0 z-30 border-b border-stone-200 bg-white/95 backdrop-blur-sm">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-8 px-4 sm:px-6 lg:px-8">
        {/* Zone 1: Single text element wordmark */}
        <button
          type="button"
          onClick={() => onNavigate('shops')}
          className="font-display shrink-0 whitespace-nowrap text-xl font-bold tracking-tight text-zinc-900 transition-opacity hover:opacity-80 focus-visible:rounded"
        >
          GaliMart
        </button>

        {/* Zone 2: 4 concise single-line nav links */}
        <nav
          aria-label="Primary navigation"
          className="hidden items-center gap-7 text-sm font-medium md:flex"
        >
          {navItems.map((item) => {
            const active =
              item.view === 'shops' ? isShopsActive : activeView === item.view;
            return (
              <button
                key={item.view}
                type="button"
                onClick={() => onNavigate(item.view)}
                className={`relative shrink-0 whitespace-nowrap py-1 transition-colors ${
                  active ? 'text-zinc-900' : 'text-zinc-500 hover:text-zinc-900'
                }`}
              >
                {item.label}
                {item.count ? (
                  <span className="ml-1.5 text-xs font-semibold text-amber-700 tabular-nums">
                    ({item.count})
                  </span>
                ) : null}
                {active && (
                  <span
                    className="absolute inset-x-0 -bottom-[19px] h-[2px] bg-green-900"
                    aria-hidden="true"
                  />
                )}
              </button>
            );
          })}
        </nav>

        {/* Zone 3: Single primary action */}
        <button
          type="button"
          onClick={onOpenCart}
          className="inline-flex shrink-0 items-center gap-2 whitespace-nowrap rounded-lg bg-green-900 px-4 py-2 text-sm font-medium text-white transition-colors hover:bg-green-800 focus-visible:ring-2 focus-visible:ring-green-900 focus-visible:ring-offset-2"
        >
          <ShoppingBag className="h-4 w-4 stroke-[1.8]" aria-hidden="true" />
          <span className="tabular-nums">Cart ({cartCount})</span>
        </button>
      </div>

      {/* Mobile navigation strip (compact to keep mobile sticky height <= 15%) */}
      <nav
        aria-label="Mobile navigation"
        className="flex items-center justify-between gap-2 overflow-x-auto border-t border-stone-100 px-4 py-2 text-xs font-medium md:hidden"
      >
        {navItems.map((item) => {
          const active =
            item.view === 'shops' ? isShopsActive : activeView === item.view;
          return (
            <button
              key={item.view}
              type="button"
              onClick={() => onNavigate(item.view)}
              className={`shrink-0 whitespace-nowrap px-2 py-1 transition-colors ${
                active ? 'font-semibold text-green-900 underline underline-offset-4' : 'text-zinc-600'
              }`}
            >
              {item.label}
              {item.count ? ` (${item.count})` : ''}
            </button>
          );
        })}
      </nav>
    </header>
  );
}
