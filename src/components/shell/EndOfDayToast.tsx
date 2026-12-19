import { useEffect } from 'react';
import { Pin, Sparkles, X } from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import { formatInt, formatMoney, formatSignedMoney } from '../../lib/format';

export function EndOfDayToast() {
  const report = useAppStore((s) => s.eodReport);
  const togglePin = useAppStore((s) => s.togglePinEodReport);
  const dismiss = useAppStore((s) => s.dismissEodReport);

  useEffect(() => {
    if (!report || report.pinned) return;
    const remainingMs = Math.max(400, report.expiresAtMs - Date.now());
    const timer = window.setTimeout(() => {
      dismiss();
    }, remainingMs);
    return () => window.clearTimeout(timer);
  }, [report, dismiss]);

  if (!report) return null;

  return (
    <aside
      aria-live="polite"
      onClick={() => {
        if (!report.pinned) togglePin();
      }}
      className="fixed right-3 bottom-24 z-40 w-[calc(100vw-1.5rem)] max-w-sm cursor-pointer rounded-2xl border border-accent/50 bg-surface p-4 lg:right-5 lg:bottom-5"
    >
      <div className="flex items-center justify-between gap-2 border-b border-white/10 pb-2.5">
        <div className="flex items-center gap-2">
          <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-accent/15 text-accent">
            <Sparkles className="h-4 w-4" strokeWidth={2} />
          </div>
          <div>
            <span className="block text-[13px] font-semibold text-text">
              Gün #{formatInt(report.gameDay)} Özeti
            </span>
            <span className="text-[11px] text-text-muted">
              {report.pinned ? 'Sabitlendi' : '6 sn sonra kapanır · sabitlemek için dokun'}
            </span>
          </div>
        </div>

        <div className="flex items-center gap-1">
          <button
            type="button"
            aria-label={report.pinned ? 'Sabitlemeyi kaldır' : 'Özeti sabitle'}
            onClick={(e) => {
              e.stopPropagation();
              togglePin();
            }}
            className={`flex h-8 w-8 items-center justify-center rounded-lg border ${
              report.pinned
                ? 'border-accent bg-accent/15 text-accent'
                : 'border-white/10 bg-surface-2 text-text-muted hover:text-text'
            }`}
          >
            <Pin className="h-3.5 w-3.5" strokeWidth={1.75} />
          </button>
          <button
            type="button"
            aria-label="Gün sonu özetini kapat"
            onClick={(e) => {
              e.stopPropagation();
              dismiss();
            }}
            className="flex h-8 w-8 items-center justify-center rounded-lg border border-white/10 bg-surface-2 text-text-muted hover:text-text"
          >
            <X className="h-3.5 w-3.5" strokeWidth={1.75} />
          </button>
        </div>
      </div>

      <div className="mt-3 space-y-1.5 text-[13px]">
        <div className="flex items-center justify-between gap-2">
          <span className="text-text-muted">
            Brüt Satış ({formatInt(report.cupsSold)} fincan)
          </span>
          <span className="font-medium tabular-nums whitespace-nowrap text-text">
            {formatMoney(report.grossSalesTry, 'TRY')}
          </span>
        </div>
        <div className="flex items-center justify-between gap-2">
          <span className="text-text-muted">Hammadde (COGS)</span>
          <span className="tabular-nums whitespace-nowrap text-text-muted">
            {formatMoney(-report.cogsTry, 'TRY')}
          </span>
        </div>
        <div className="flex items-center justify-between gap-2">
          <span className="text-text-muted">Günlük Kira</span>
          <span className="tabular-nums whitespace-nowrap text-text-muted">
            {formatMoney(-report.rentTry, 'TRY')}
          </span>
        </div>
        <div className="flex items-center justify-between gap-2">
          <span className="text-text-muted">Eleman Maaşları</span>
          <span className="tabular-nums whitespace-nowrap text-text-muted">
            {formatMoney(-report.payrollTry, 'TRY')}
          </span>
        </div>

        <div className="flex items-center justify-between gap-2 border-t border-white/10 pt-2 text-[14px] font-semibold">
          <span className="text-text">Net Kâr / Zarar</span>
          <span
            className={`tabular-nums whitespace-nowrap ${
              report.netProfitTry > 0
                ? 'text-profit'
                : report.netProfitTry < 0
                  ? 'text-loss'
                  : 'text-text'
            }`}
          >
            {formatSignedMoney(report.netProfitTry, 'TRY')}
          </span>
        </div>
      </div>

      <div className="mt-3 rounded-xl border border-white/10 bg-surface-2 px-3 py-2 text-[12px]">
        <span className="font-semibold text-accent">Günün Olayı: </span>
        <span className="text-text-muted">{report.eventHeadline}</span>
      </div>
    </aside>
  );
}
