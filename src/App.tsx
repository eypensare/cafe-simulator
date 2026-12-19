import { useEffect, useRef } from 'react';
import { BrowserRouter, Route, Routes } from 'react-router';
import { AdaptiveShell } from './components/shell/AdaptiveShell';
import { AuthCallbackPage } from './pages/AuthCallbackPage';
import { useAppStore } from './store/useAppStore';
import { computeClientGameClock } from './lib/gameClock';
import { supabase } from './lib/supabase';

export function App() {
  const bootstrapFromServer = useAppStore((s) => s.bootstrapFromServer);
  const pulseMarket = useAppStore((s) => s.pulseMarket);
  const autoTickCafe = useAppStore((s) => s.autoTickCafe);
  const lastSeenDayRef = useRef<number | null>(null);
  const triggered22hForDayRef = useRef<number>(0);

  useEffect(() => {
    void bootstrapFromServer();

    if (!supabase) return;
    const { data: authSub } = supabase.auth.onAuthStateChange(() => {
      void bootstrapFromServer();
    });

    const channel = supabase
      .channel('nyxlabs-market-feed')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'fx_rates' },
        () => void pulseMarket(),
      )
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'market_commodities' },
        () => void pulseMarket(),
      )
      .on(
        'postgres_changes',
        { event: 'INSERT', schema: 'public', table: 'market_news' },
        () => void pulseMarket(),
      )
      .on(
        'postgres_changes',
        { event: 'INSERT', schema: 'public', table: 'chat_messages' },
        () => void bootstrapFromServer(),
      )
      .subscribe();

    // 1) Canlı Borsa Nabzı: 114 sn'lik parçalı güne ve 7/24 emtiaya yetişmesi için 4 sn'de bir
    const marketTimer = window.setInterval(() => {
      if (document.hidden) return;
      void pulseMarket();
    }, 4000);

    // 2) Canlı Kafe Müşteri Akışı: her 6 saniyede bir (collect_cafe_revenue 2.2s limitinin güvenli üzerinde)
    const cafeTimer = window.setInterval(() => {
      if (document.hidden) return;
      void autoTickCafe();
    }, 6000);

    // 3) Gün Sonu Raporu (22:00 = 108. sn / Gün Değişimi = 114. sn) İzleyicisi
    const eodWatcher = window.setInterval(() => {
      if (document.hidden) return;
      const store = useAppStore.getState();
      if (!store.hasSession || !store.playerState?.branches[0]) return;
      const clk = computeClientGameClock(store.clockConfig);

      if (lastSeenDayRef.current === null) {
        lastSeenDayRef.current = clk.gameDay;
      }

      if (clk.gameDay > lastSeenDayRef.current) {
        const finishedDay = lastSeenDayRef.current;
        lastSeenDayRef.current = clk.gameDay;
        if (triggered22hForDayRef.current < finishedDay) {
          triggered22hForDayRef.current = finishedDay;
          void store.autoTickCafe(finishedDay);
          return;
        }
      }

      // Oyun saati 22:00'a (gece başlangıcına) ulaştığında o günün özetini göster
      if (clk.hour >= 22 && triggered22hForDayRef.current < clk.gameDay) {
        triggered22hForDayRef.current = clk.gameDay;
        void store.autoTickCafe(clk.gameDay);
      }
    }, 400);

    return () => {
      window.clearInterval(marketTimer);
      window.clearInterval(cafeTimer);
      window.clearInterval(eodWatcher);
      authSub.subscription.unsubscribe();
      void supabase?.removeChannel(channel);
    };
  }, [autoTickCafe, bootstrapFromServer, pulseMarket]);

  return (
    <BrowserRouter basename={import.meta.env.BASE_URL.replace(/\/$/, '')}>
      <Routes>
        <Route path="/auth-callback" element={<AuthCallbackPage />} />
        <Route path="*" element={<AdaptiveShell />} />
      </Routes>
    </BrowserRouter>
  );
}
