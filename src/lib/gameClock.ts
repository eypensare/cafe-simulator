import { useEffect, useState } from 'react';

export interface ClockConfigState {
  epochUtcMs: number;
  serverOffsetMs: number;
  dayStartMinute: number; // 08:00 = 480
  nightStartMinute: number; // 22:00 = 1320
  daySecPerHour: number; // Gündüz: 1 oyun saati = 6 gerçek sn (14s = 84 sn)
  nightSecPerHour: number; // Gece: 1 oyun saati = 3 gerçek sn (10s = 30 sn)
  marketOpenMinute: number; // 09:30 = 570
  marketCloseMinute: number; // 18:00 = 1080 (~51 sn seans)
}

export interface ComputedGameClock {
  gameDay: number;
  hour: number;
  minute: number;
  minuteOfDay: number;
  timeLabel: string;
  clockOnlyLabel: string;
  isDayPhase: boolean;
  currentSecPerHour: number;
  dayLengthSec: number;
  isMarketOpen: boolean;
  secondsToOpen: number;
  secondsToClose: number;
  secondsToEod: number;
  isWeekend: boolean;
  rushLabel: string;
  rushMultiplier: number;
}

export const DEFAULT_CLOCK_CONFIG: ClockConfigState = {
  epochUtcMs: Date.UTC(2026, 11, 19, 8, 3, 0),
  serverOffsetMs: 0,
  dayStartMinute: 480, // 08:00
  nightStartMinute: 1320, // 22:00
  daySecPerHour: 6, // 08:00 - 22:00 (14 saat × 6 sn = 84 sn)
  nightSecPerHour: 3, // 22:00 - 08:00 (10 saat × 3 sn = 30 sn)
  marketOpenMinute: 570, // 09:30
  marketCloseMinute: 1080, // 18:00 (8,5 saat × 6 sn = 51 sn)
};

export function minuteToDaySec(min: number, cfg: ClockConfigState): number {
  const m = Math.min(1440, Math.max(0, min));
  const preDaySec = (cfg.dayStartMinute / 60) * cfg.nightSecPerHour; // 24 sn
  const daySpanSec =
    ((cfg.nightStartMinute - cfg.dayStartMinute) / 60) * cfg.daySecPerHour; // 84 sn

  if (m <= cfg.dayStartMinute) {
    return (m / 60) * cfg.nightSecPerHour;
  }
  if (m <= cfg.nightStartMinute) {
    return preDaySec + ((m - cfg.dayStartMinute) / 60) * cfg.daySecPerHour;
  }
  return (
    preDaySec +
    daySpanSec +
    ((m - cfg.nightStartMinute) / 60) * cfg.nightSecPerHour
  );
}

export function getHourlyRushInfo(hour: number): {
  label: string;
  multiplier: number;
} {
  if (hour >= 7 && hour <= 10) {
    return { label: 'Sabah Kahve Akını', multiplier: 1.65 };
  }
  if (hour >= 11 && hour <= 14) {
    return { label: 'Öğle Yoğunluğu', multiplier: 1.45 };
  }
  if (hour >= 15 && hour <= 17) {
    return { label: 'Öğleden Sonra Akışı', multiplier: 1.25 };
  }
  if (hour >= 18 && hour <= 21) {
    return { label: 'Akşam Çıkışı', multiplier: 1.3 };
  }
  if (hour >= 22 && hour <= 23) {
    return { label: 'Kapanış Saati', multiplier: 0.45 };
  }
  return { label: 'Gece Sakinliği', multiplier: 0.25 };
}

export function computeClientGameClock(
  cfg: ClockConfigState,
  nowClientMs: number = Date.now(),
): ComputedGameClock {
  const syncedNowMs = nowClientMs + cfg.serverOffsetMs;
  const preDaySec = (cfg.dayStartMinute / 60) * cfg.nightSecPerHour; // 00:00–08:00 = 24 sn
  const daySpanSec =
    ((cfg.nightStartMinute - cfg.dayStartMinute) / 60) * cfg.daySecPerHour; // 08:00–22:00 = 84 sn
  const postNightSec =
    ((1440 - cfg.nightStartMinute) / 60) * cfg.nightSecPerHour; // 22:00–24:00 = 6 sn
  const dayLengthSec = preDaySec + daySpanSec + postNightSec; // 114 sn

  const elapsedSec = Math.max(0, (syncedNowMs - cfg.epochUtcMs) / 1000);
  const gameDay = Math.floor(elapsedSec / dayLengthSec) + 1;
  const secInDay = elapsedSec - (gameDay - 1) * dayLengthSec;

  let minFloat = 0;
  let currentSecPerHour = cfg.nightSecPerHour;
  let isDayPhase = false;

  if (secInDay < preDaySec) {
    minFloat = (secInDay / cfg.nightSecPerHour) * 60;
    currentSecPerHour = cfg.nightSecPerHour;
    isDayPhase = false;
  } else if (secInDay < preDaySec + daySpanSec) {
    minFloat =
      cfg.dayStartMinute + ((secInDay - preDaySec) / cfg.daySecPerHour) * 60;
    currentSecPerHour = cfg.daySecPerHour;
    isDayPhase = true;
  } else {
    minFloat =
      cfg.nightStartMinute +
      ((secInDay - preDaySec - daySpanSec) / cfg.nightSecPerHour) * 60;
    currentSecPerHour = cfg.nightSecPerHour;
    isDayPhase = false;
  }

  const minuteOfDay = Math.min(1439, Math.max(0, Math.floor(minFloat)));
  const hour = Math.floor(minuteOfDay / 60);
  const minute = minuteOfDay % 60;
  const hh = String(hour).padStart(2, '0');
  const mm = String(minute).padStart(2, '0');

  const openSec = minuteToDaySec(cfg.marketOpenMinute, cfg); // 33.0 sn (09:30)
  const closeSec = minuteToDaySec(cfg.marketCloseMinute, cfg); // 84.0 sn (18:00)
  const eodSec = preDaySec + daySpanSec; // 108.0 sn (22:00)

  const isMarketOpen =
    minuteOfDay >= cfg.marketOpenMinute && minuteOfDay < cfg.marketCloseMinute;

  let secondsToOpen = 0;
  let secondsToClose = 0;
  if (isMarketOpen) {
    secondsToClose = Math.max(0.1, Number((closeSec - secInDay).toFixed(1)));
  } else if (secInDay < openSec) {
    secondsToOpen = Math.max(0.1, Number((openSec - secInDay).toFixed(1)));
  } else {
    secondsToOpen = Math.max(
      0.1,
      Number((dayLengthSec - secInDay + openSec).toFixed(1)),
    );
  }

  const secondsToEod =
    secInDay < eodSec
      ? Number((eodSec - secInDay).toFixed(1))
      : Number((dayLengthSec - secInDay + eodSec).toFixed(1));

  const isWeekend = (gameDay - 1) % 7 >= 5;
  const rush = getHourlyRushInfo(hour);

  return {
    gameDay,
    hour,
    minute,
    minuteOfDay,
    timeLabel: `Gün #${gameDay} · ${hh}:${mm}`,
    clockOnlyLabel: `${hh}:${mm}`,
    isDayPhase,
    currentSecPerHour,
    dayLengthSec,
    isMarketOpen,
    secondsToOpen,
    secondsToClose,
    secondsToEod,
    isWeekend,
    rushLabel: rush.label,
    rushMultiplier: rush.multiplier,
  };
}

export function useLiveGameClock(cfg: ClockConfigState): ComputedGameClock {
  const [clock, setClock] = useState<ComputedGameClock>(() =>
    computeClientGameClock(cfg),
  );

  useEffect(() => {
    setClock(computeClientGameClock(cfg));
    const timer = window.setInterval(() => {
      setClock(computeClientGameClock(cfg));
    }, 200);
    return () => window.clearInterval(timer);
  }, [cfg]);

  return clock;
}
