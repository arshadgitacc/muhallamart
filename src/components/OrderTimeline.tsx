import { AlertTriangle, Check, Clock } from 'lucide-react';
import { formatDateTime } from '../data/catalog';
import { Order, OrderStatus } from '../types/kirana';

const FLOW_STEPS: Array<{ key: OrderStatus; label: string }> = [
  { key: 'placed', label: 'Placed' },
  { key: 'checking', label: 'Checking' },
  { key: 'packing', label: 'Packing' },
  { key: 'out_for_delivery', label: 'Out' },
  { key: 'delivered', label: 'Delivered' },
  { key: 'closed', label: 'Closed' },
];

const STATUS_INDEX: Record<OrderStatus, number> = {
  placed: 0,
  checking: 1,
  needs_review: 1,
  packing: 2,
  out_for_delivery: 3,
  delivered: 4,
  closed: 5,
  cancelled: -1,
};

interface OrderTimelineProps {
  order: Order;
  showEvents?: boolean;
}

export function OrderTimeline({ order, showEvents = true }: OrderTimelineProps) {
  const currentIdx = STATUS_INDEX[order.status];
  const isNeedsReview = order.status === 'needs_review';
  const isCancelled = order.status === 'cancelled';

  return (
    <div className="space-y-5">
      {/* Horizontal progress stepper */}
      {!isCancelled && (
        <div className="overflow-x-auto pb-1">
          <ol className="flex min-w-[440px] items-center justify-between gap-2">
            {FLOW_STEPS.map((step, idx) => {
              const isCompleted = currentIdx > idx || order.status === 'closed';
              const isCurrent = currentIdx === idx && order.status !== 'closed';
              const showAlert = isCurrent && isNeedsReview;

              return (
                <li key={step.key} className="flex flex-1 items-center gap-2 last:flex-none">
                  <div className="flex items-center gap-2">
                    <span
                      className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full text-xs font-semibold transition-colors ${
                        showAlert
                          ? 'bg-amber-700 text-white'
                          : isCompleted
                            ? 'bg-green-900 text-white'
                            : isCurrent
                              ? 'border-2 border-green-900 bg-white text-green-900'
                              : 'border border-stone-300 bg-stone-50 text-zinc-400'
                      }`}
                    >
                      {showAlert ? (
                        <AlertTriangle className="h-3.5 w-3.5" aria-hidden="true" />
                      ) : isCompleted ? (
                        <Check className="h-3.5 w-3.5" aria-hidden="true" />
                      ) : (
                        <span className="tabular-nums">{idx + 1}</span>
                      )}
                    </span>
                    <span
                      className={`whitespace-nowrap text-xs font-medium ${
                        showAlert
                          ? 'text-amber-800'
                          : isCompleted || isCurrent
                            ? 'text-zinc-900'
                            : 'text-zinc-400'
                      }`}
                    >
                      {showAlert ? 'Review' : step.label}
                    </span>
                  </div>
                  {idx < FLOW_STEPS.length - 1 && (
                    <div
                      className={`h-px flex-1 ${
                        currentIdx > idx ? 'bg-green-900' : 'bg-stone-200'
                      }`}
                      aria-hidden="true"
                    />
                  )}
                </li>
              );
            })}
          </ol>
        </div>
      )}

      {/* Daily timestamped status log */}
      {showEvents && (
        <div className="border-t border-stone-200 pt-4">
          <p className="mb-3 text-xs font-medium text-zinc-500">Status updates</p>
          <ul className="space-y-2.5">
            {[...order.events].reverse().map((ev, index) => (
              <li key={ev.id} className="flex items-start justify-between gap-4 text-sm">
                <div className="min-w-0">
                  <p className={index === 0 ? 'font-medium text-zinc-900' : 'text-zinc-700'}>
                    {ev.label}
                  </p>
                  <p className="text-xs leading-relaxed text-zinc-500">{ev.detail}</p>
                </div>
                <span className="flex shrink-0 items-center gap-1 whitespace-nowrap pt-0.5 text-xs text-zinc-500 tabular-nums">
                  <Clock className="h-3 w-3 text-zinc-400" aria-hidden="true" />
                  {formatDateTime(ev.timestamp)}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </div>
  );
}
