import {
  Coffee,
  Droplets,
  Milk,
  Package,
  Sparkles,
  Wheat,
} from 'lucide-react';
import { ItemCategory } from '../types/kirana';

const CATEGORY_STYLE: Record<
  ItemCategory,
  { bg: string; iconColor: string; Icon: typeof Wheat; code: string }
> = {
  'Grains & Atta': {
    bg: 'bg-stone-100',
    iconColor: 'text-amber-800/80',
    Icon: Wheat,
    code: 'GRN',
  },
  'Dal & Pulses': {
    bg: 'bg-stone-100',
    iconColor: 'text-orange-800/75',
    Icon: Package,
    code: 'DAL',
  },
  'Oils & Spices': {
    bg: 'bg-stone-100',
    iconColor: 'text-yellow-800/80',
    Icon: Droplets,
    code: 'OIL',
  },
  'Dairy & Bread': {
    bg: 'bg-stone-100',
    iconColor: 'text-sky-900/70',
    Icon: Milk,
    code: 'DRY',
  },
  'Beverages & Snacks': {
    bg: 'bg-stone-100',
    iconColor: 'text-emerald-900/75',
    Icon: Coffee,
    code: 'BEV',
  },
  Household: {
    bg: 'bg-stone-100',
    iconColor: 'text-zinc-700',
    Icon: Sparkles,
    code: 'HME',
  },
};

interface ProductGraphicProps {
  category: ItemCategory;
  name: string;
  unit: string;
  muted?: boolean;
}

export function ProductGraphic({ category, name, unit, muted = false }: ProductGraphicProps) {
  const style = CATEGORY_STYLE[category];
  const Icon = style.Icon;
  const initial = name
    .split(' ')
    .slice(0, 2)
    .map((w) => w[0])
    .join('')
    .toUpperCase();

  return (
    <div
      className={`relative flex aspect-[4/3] w-full flex-col justify-between rounded-lg p-4 ${style.bg} ${
        muted ? 'opacity-55' : ''
      }`}
    >
      <div className="flex items-center justify-between text-xs text-zinc-500">
        <span className="font-medium tracking-wide">{category}</span>
        <Icon className={`h-4 w-4 stroke-[1.7] ${style.iconColor}`} aria-hidden="true" />
      </div>
      <div className="flex items-end justify-between">
        <span className="font-display text-3xl font-semibold tracking-tight text-zinc-900/80">
          {initial}
        </span>
        <span className="text-xs font-medium text-zinc-600 tabular-nums">{unit}</span>
      </div>
    </div>
  );
}
