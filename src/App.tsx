/**
 * @license
 * SPDX-License-Identifier: Apache-2.0
 */

import React, { useEffect, useMemo, useState } from 'react';
import {
  ArrowDown,
  ArrowLeft,
  ArrowRight,
  ChevronRight,
  Maximize2,
  Smartphone,
  X,
} from 'lucide-react';
import { APP_SCREENS, END_TO_END_FLOW, type AppScreen } from './data/screens';

type ViewTab = 'all' | 'customer' | 'shopkeeper' | 'flow';

function ScreenImage({
  src,
  alt,
  className = '',
}: {
  src: string;
  alt: string;
  className?: string;
}) {
  const [failed, setFailed] = useState(false);

  if (failed) {
    return (
      <div
        className={`flex flex-col items-center justify-center bg-stone-100 text-zinc-500 p-6 text-center ${className}`}
      >
        <Smartphone className="w-8 h-8 mb-2 text-zinc-400" strokeWidth={1.5} />
        <p className="text-sm font-medium text-zinc-700">{alt}</p>
        <p className="text-xs text-zinc-500 mt-1">Screen preview unavailable</p>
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

export default function App() {
  const [activeTab, setActiveTab] = useState<ViewTab>('all');
  const [selectedIndex, setSelectedIndex] = useState<number | null>(null);

  const visibleScreens = useMemo<AppScreen[]>(() => {
    if (activeTab === 'customer') {
      return APP_SCREENS.filter((s) => s.role === 'shared' || s.role === 'customer');
    }
    if (activeTab === 'shopkeeper') {
      return APP_SCREENS.filter((s) => s.role === 'shared' || s.role === 'shopkeeper');
    }
    return APP_SCREENS;
  }, [activeTab]);

  const activeScreen = selectedIndex !== null ? APP_SCREENS[selectedIndex] : null;

  useEffect(() => {
    if (selectedIndex === null) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setSelectedIndex(null);
      } else if (event.key === 'ArrowRight') {
        setSelectedIndex((prev) =>
          prev === null ? null : (prev + 1) % APP_SCREENS.length
        );
      } else if (event.key === 'ArrowLeft') {
        setSelectedIndex((prev) =>
          prev === null ? null : (prev - 1 + APP_SCREENS.length) % APP_SCREENS.length
        );
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [selectedIndex]);

  const openScreenById = (id: string) => {
    const idx = APP_SCREENS.findIndex((s) => s.id === id);
    if (idx !== -1) setSelectedIndex(idx);
  };

  const navItems: { id: ViewTab; label: string }[] = [
    { id: 'all', label: 'All Screens' },
    { id: 'customer', label: 'Customer Flow' },
    { id: 'shopkeeper', label: 'Shopkeeper Flow' },
    { id: 'flow', label: 'Order Flow' },
  ];

  return (
    <div className="min-h-screen bg-[#f7f8f6] text-zinc-900">
      {/* Top Bar Contract: 3 zones, gap-8, single-line controls */}
      <header className="sticky top-0 z-30 bg-[#f7f8f6]/95 backdrop-blur border-b border-zinc-200/80">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between gap-8">
          <button
            type="button"
            onClick={() => setActiveTab('all')}
            className="font-display text-xl font-bold tracking-tight text-grocer-900 whitespace-nowrap shrink-0 cursor-pointer focus-visible:outline-2 focus-visible:outline-offset-4 rounded"
          >
            Purchoony
          </button>

          <nav
            aria-label="Screen views"
            className="hidden md:flex items-center gap-6 text-sm font-medium"
          >
            {navItems.map((item) => (
              <button
                key={item.id}
                type="button"
                onClick={() => setActiveTab(item.id)}
                className={`whitespace-nowrap shrink-0 py-1 border-b-2 transition-colors cursor-pointer ${
                  activeTab === item.id
                    ? 'border-grocer-900 text-grocer-900'
                    : 'border-transparent text-zinc-600 hover:text-zinc-900'
                }`}
              >
                {item.label}
              </button>
            ))}
          </nav>

          <div className="flex items-center shrink-0">
            <button
              type="button"
              onClick={() => setSelectedIndex(0)}
              className="px-4 py-2 text-sm font-medium text-white bg-grocer-900 hover:bg-grocer-800 rounded-lg transition-colors whitespace-nowrap shrink-0 cursor-pointer"
            >
              Start Walkthrough
            </button>
          </div>
        </div>
      </header>

      <main className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 lg:py-12">
        {/* Heading block */}
        <div className="flex flex-col md:flex-row md:items-end md:justify-between gap-4 pb-8 border-b border-zinc-200/80">
          <div className="max-w-2xl">
            <h1 className="font-display text-3xl sm:text-4xl font-semibold tracking-tight text-zinc-900 text-balance">
              {activeTab === 'all' && `All ${APP_SCREENS.length} Purchoony Screens`}
              {activeTab === 'customer' && 'Customer Screens'}
              {activeTab === 'shopkeeper' && 'Shopkeeper Screens'}
              {activeTab === 'flow' && 'End-to-End Order Flow'}
            </h1>
            <p className="mt-2 text-sm sm:text-base text-zinc-600">
              <span>{APP_SCREENS.length} total screens</span>
              <span aria-hidden="true" className="mx-2 text-zinc-400">·</span>
              <span>Cash on Delivery only</span>
              <span aria-hidden="true" className="mx-2 text-zinc-400">·</span>
              <span>No maps required</span>
              <span aria-hidden="true" className="mx-2 text-zinc-400">·</span>
              <span>Per-shop stock toggles</span>
            </p>
          </div>

          <p className="text-sm text-zinc-500">
            Select any screen to inspect full-size and step through the flow.
          </p>
        </div>

        {/* Mobile view switcher */}
        <div className="md:hidden mt-6 flex items-center gap-1 p-1 bg-zinc-200/60 rounded-lg overflow-x-auto">
          {navItems.map((item) => (
            <button
              key={item.id}
              type="button"
              onClick={() => setActiveTab(item.id)}
              className={`px-3 py-2 text-xs font-medium rounded-md whitespace-nowrap shrink-0 transition-colors cursor-pointer ${
                activeTab === item.id
                  ? 'bg-white text-zinc-900 shadow-sm'
                  : 'text-zinc-600 hover:text-zinc-900'
              }`}
            >
              {item.label}
            </button>
          ))}
        </div>

        {/* Screens Grid */}
        {activeTab !== 'flow' ? (
          <section className="mt-8 grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-x-6 gap-y-10">
            {visibleScreens.map((screen) => (
              <article key={screen.id} className="group flex flex-col">
                <button
                  type="button"
                  onClick={() => openScreenById(screen.id)}
                  className="relative w-full aspect-[9/16] rounded-xl overflow-hidden bg-white border border-zinc-200/90 transition-transform duration-200 ease-out group-hover:-translate-y-1 focus-visible:outline-2 focus-visible:outline-offset-2 cursor-pointer text-left"
                >
                  <ScreenImage
                    src={screen.image}
                    alt={`${screen.title} screen`}
                    className="w-full h-full object-cover object-top"
                  />
                  <div className="absolute inset-x-0 bottom-0 h-20 bg-gradient-to-t from-zinc-950/60 via-zinc-950/20 to-transparent opacity-0 group-hover:opacity-100 transition-opacity duration-200 flex items-end justify-end p-3">
                    <span className="inline-flex items-center gap-1.5 text-xs font-medium text-white">
                      <Maximize2 className="w-3.5 h-3.5" aria-hidden="true" />
                      Open full screen
                    </span>
                  </div>
                </button>

                <div className="mt-3.5 flex flex-col gap-1">
                  <div className="text-xs text-zinc-500 tabular-nums">
                    <span>{screen.number}</span>
                    <span aria-hidden="true" className="mx-1.5 text-zinc-400">·</span>
                    <span>{screen.roleLabel}</span>
                    <span aria-hidden="true" className="mx-1.5 text-zinc-400">·</span>
                    <span>{screen.stage}</span>
                  </div>
                  <button
                    type="button"
                    onClick={() => openScreenById(screen.id)}
                    className="text-left font-display text-base font-semibold text-zinc-900 group-hover:text-grocer-900 transition-colors cursor-pointer"
                  >
                    {screen.title}
                  </button>
                  <p className="text-sm text-zinc-600 leading-snug">{screen.summary}</p>
                </div>
              </article>
            ))}
          </section>
        ) : (
          /* End-to-End Flow View */
          <section className="mt-8 max-w-4xl mx-auto">
            <div className="space-y-2">
              {END_TO_END_FLOW.map((item, idx) => {
                const screen = APP_SCREENS.find((s) => s.id === item.screenId)!;
                const isLast = idx === END_TO_END_FLOW.length - 1;
                return (
                  <div key={item.step}>
                    <button
                      type="button"
                      onClick={() => openScreenById(screen.id)}
                      className="w-full text-left bg-white border border-zinc-200 rounded-xl p-4 sm:p-5 flex flex-col sm:flex-row sm:items-center gap-5 hover:border-grocer-900/40 transition-colors cursor-pointer group"
                    >
                      <div className="w-20 h-36 rounded-lg overflow-hidden border border-zinc-200 shrink-0 bg-stone-50">
                        <ScreenImage
                          src={screen.image}
                          alt={`${screen.title} thumbnail`}
                          className="w-full h-full object-cover object-top"
                        />
                      </div>

                      <div className="flex-1 min-w-0">
                        <div className="text-xs text-zinc-500 tabular-nums">
                          <span>Step {item.step}</span>
                          <span aria-hidden="true" className="mx-1.5 text-zinc-400">·</span>
                          <span>{item.actor}</span>
                          <span aria-hidden="true" className="mx-1.5 text-zinc-400">·</span>
                          <span>Screen {screen.number}</span>
                        </div>
                        <h2 className="mt-1 font-display text-xl font-semibold text-zinc-900 group-hover:text-grocer-900 transition-colors">
                          {item.title}
                        </h2>
                        <p className="mt-1 text-sm text-zinc-600 leading-relaxed">
                          {item.description}
                        </p>
                        {item.branch && (
                          <p className="mt-2.5 text-xs font-medium text-amber-800 bg-amber-50 border border-amber-200/80 rounded-lg px-3 py-2 inline-block">
                            {item.branch}
                          </p>
                        )}
                      </div>

                      <div className="hidden sm:flex items-center text-sm font-medium text-grocer-900 shrink-0 whitespace-nowrap">
                        <span>View screen</span>
                        <ChevronRight className="w-4 h-4 ml-1" aria-hidden="true" />
                      </div>
                    </button>

                    {!isLast && (
                      <div className="flex justify-center py-2 text-zinc-400" aria-hidden="true">
                        <ArrowDown className="w-5 h-5" strokeWidth={1.75} />
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          </section>
        )}
      </main>

      {/* Footer */}
      <footer className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 mt-8 border-t border-zinc-200/80 flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 text-xs text-zinc-500">
        <span>Purchoony — Screen mockups &amp; order flow preview</span>
        <span>Use arrow keys in full-screen view to step through all {APP_SCREENS.length} screens</span>
      </footer>

      {/* Full-Size Walkthrough Modal */}
      {activeScreen && selectedIndex !== null && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={`${activeScreen.title} screen preview`}
          className="fixed inset-0 z-50 bg-zinc-950/80 backdrop-blur-sm flex items-center justify-center p-4 sm:p-6"
          onClick={() => setSelectedIndex(null)}
        >
          <div
            className="bg-white rounded-2xl w-full max-w-5xl max-h-[92vh] overflow-hidden flex flex-col shadow-2xl"
            onClick={(e) => e.stopPropagation()}
          >
            {/* Modal top strip */}
            <div className="px-5 py-3.5 border-b border-zinc-200 flex items-center justify-between gap-4">
              <div className="text-xs sm:text-sm text-zinc-600 tabular-nums truncate">
                <span className="font-semibold text-zinc-900">
                  {selectedIndex + 1} of {APP_SCREENS.length}
                </span>
                <span aria-hidden="true" className="mx-2 text-zinc-400">·</span>
                <span>{activeScreen.roleLabel}</span>
                <span aria-hidden="true" className="mx-2 text-zinc-400">·</span>
                <span>{activeScreen.stage}</span>
              </div>

              <div className="flex items-center gap-2 shrink-0">
                <button
                  type="button"
                  onClick={() =>
                    setSelectedIndex(
                      (selectedIndex - 1 + APP_SCREENS.length) % APP_SCREENS.length
                    )
                  }
                  aria-label="Previous screen"
                  className="p-2 rounded-lg border border-zinc-200 text-zinc-700 hover:bg-zinc-50 cursor-pointer"
                >
                  <ArrowLeft className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={() => setSelectedIndex((selectedIndex + 1) % APP_SCREENS.length)}
                  aria-label="Next screen"
                  className="p-2 rounded-lg border border-zinc-200 text-zinc-700 hover:bg-zinc-50 cursor-pointer"
                >
                  <ArrowRight className="w-4 h-4" />
                </button>
                <button
                  type="button"
                  onClick={() => setSelectedIndex(null)}
                  aria-label="Close preview"
                  className="p-2 rounded-lg text-zinc-600 hover:bg-zinc-100 cursor-pointer ml-1"
                >
                  <X className="w-5 h-5" />
                </button>
              </div>
            </div>

            {/* Modal content */}
            <div className="flex-1 overflow-y-auto grid grid-cols-1 md:grid-cols-12 items-stretch">
              <div className="md:col-span-6 bg-[#f7f8f6] flex items-center justify-center p-6 border-b md:border-b-0 md:border-r border-zinc-200">
                <div className="w-full max-w-[320px] aspect-[9/16] rounded-xl overflow-hidden border border-zinc-200 bg-white shadow-sm">
                  <ScreenImage
                    src={activeScreen.image}
                    alt={`${activeScreen.title} full screen`}
                    className="w-full h-full object-cover object-top"
                  />
                </div>
              </div>

              <div className="md:col-span-6 p-6 sm:p-8 flex flex-col justify-between gap-6">
                <div>
                  <p className="text-xs text-zinc-500 tabular-nums">
                    Screen {activeScreen.number} · {activeScreen.roleLabel}
                  </p>
                  <h2 className="mt-1 font-display text-2xl sm:text-3xl font-semibold text-zinc-900 text-balance">
                    {activeScreen.title}
                  </h2>
                  <p className="mt-3 text-sm sm:text-base text-zinc-600 leading-relaxed">
                    {activeScreen.summary}
                  </p>

                  <div className="mt-6 pt-6 border-t border-zinc-200">
                    <h3 className="text-sm font-semibold text-zinc-900">
                      Key actions on this screen
                    </h3>
                    <ul className="mt-3 space-y-2.5 text-sm text-zinc-700">
                      {activeScreen.actions.map((action) => (
                        <li key={action} className="flex items-start gap-2.5">
                          <span
                            className="mt-1.5 w-1.5 h-1.5 rounded-full bg-grocer-900 shrink-0"
                            aria-hidden="true"
                          />
                          <span>{action}</span>
                        </li>
                      ))}
                    </ul>
                  </div>

                  <div className="mt-6 pt-6 border-t border-zinc-200">
                    <p className="text-xs text-zinc-500">Next step</p>
                    <p className="mt-1 text-sm font-medium text-zinc-900">
                      {activeScreen.nextHint}
                    </p>
                  </div>
                </div>

                {/* Jump strip */}
                <div className="pt-4 border-t border-zinc-200">
                  <p className="text-xs text-zinc-500 mb-2.5">Jump to screen</p>
                  <div className="flex items-center gap-1.5 overflow-x-auto pb-1">
                    {APP_SCREENS.map((s, idx) => (
                      <button
                        key={s.id}
                        type="button"
                        onClick={() => setSelectedIndex(idx)}
                        className={`px-2.5 py-1.5 text-xs font-medium rounded-md tabular-nums shrink-0 transition-colors cursor-pointer ${
                          idx === selectedIndex
                            ? 'bg-grocer-900 text-white'
                            : 'bg-zinc-100 text-zinc-700 hover:bg-zinc-200'
                        }`}
                      >
                        {s.number}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
