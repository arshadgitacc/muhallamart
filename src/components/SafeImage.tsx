import { useState } from 'react';
import { Store } from 'lucide-react';

interface SafeImageProps {
  src?: string;
  alt: string;
  className?: string;
  fallbackLabel?: string;
}

export function SafeImage({ src, alt, className = '', fallbackLabel }: SafeImageProps) {
  const [failed, setFailed] = useState(false);

  if (!src || failed) {
    return (
      <div
        className={`flex flex-col items-center justify-center gap-2 bg-stone-100 text-zinc-500 ${className}`}
        role="img"
        aria-label={alt}
      >
        <Store className="h-7 w-7 stroke-[1.5] text-zinc-400" />
        {fallbackLabel && (
          <span className="max-w-[80%] text-center text-xs font-medium text-zinc-600">
            {fallbackLabel}
          </span>
        )}
      </div>
    );
  }

  return (
    <img
      src={src}
      alt={alt}
      referrerPolicy="no-referrer"
      onError={() => setFailed(true)}
      className={className}
    />
  );
}
