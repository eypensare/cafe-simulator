import type { CurrencyCode } from '../types/game';

const CURRENCY_SYMBOLS: Record<CurrencyCode, string> = {
  TRY: '₺',
  USD: '$',
  EUR: '€',
};

const moneyFormatter2 = new Intl.NumberFormat('tr-TR', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

const rateFormatter4 = new Intl.NumberFormat('tr-TR', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 4,
});

const integerFormatter = new Intl.NumberFormat('tr-TR', {
  maximumFractionDigits: 0,
});

export function formatMoney(amount: number, currency: CurrencyCode = 'TRY'): string {
  const absFormatted = moneyFormatter2.format(Math.abs(amount));
  const sign = amount < 0 ? '−' : '';
  return `${sign}${absFormatted}\u00A0${CURRENCY_SYMBOLS[currency]}`;
}

export function formatSignedMoney(amount: number, currency: CurrencyCode = 'TRY'): string {
  const absFormatted = moneyFormatter2.format(Math.abs(amount));
  const sign = amount > 0 ? '+' : amount < 0 ? '−' : '';
  return `${sign}${absFormatted}\u00A0${CURRENCY_SYMBOLS[currency]}`;
}

export function formatRate(value: number): string {
  return `${rateFormatter4.format(value)}\u00A0₺`;
}

export function formatInt(value: number): string {
  return integerFormatter.format(value);
}

export function formatPctChange(current: number, reference: number): {
  label: string;
  direction: 'up' | 'down' | 'flat';
} {
  if (reference <= 0) return { label: '0,00%', direction: 'flat' };
  const pct = ((current - reference) / reference) * 100;
  if (Math.abs(pct) < 0.005) {
    return { label: '0,00%', direction: 'flat' };
  }
  const absStr = moneyFormatter2.format(Math.abs(pct));
  if (pct > 0) {
    return { label: `▲ +${absStr}%`, direction: 'up' };
  }
  return { label: `▼ −${absStr}%`, direction: 'down' };
}
