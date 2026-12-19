import { History, Landmark, ShieldAlert, Wallet } from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import { CREDIT_SCORE_TIERS, LEDGER_ENTRY_LABELS_TR } from '../../constants/economy';
import { formatInt, formatMoney, formatSignedMoney } from '../../lib/format';

export function CompanyPanel() {
  const playerState = useAppStore((s) => s.playerState);
  const companySubTab = useAppStore((s) => s.companySubTab);
  const setCompanySubTab = useAppStore((s) => s.setCompanySubTab);
  const loanDraft = useAppStore((s) => s.loanDraft);
  const updateLoanDraft = useAppStore((s) => s.updateLoanDraft);
  const takeLoan = useAppStore((s) => s.takeLoan);
  const repayLoan = useAppStore((s) => s.repayLoan);
  const ledgerEntries = useAppStore((s) => s.ledgerEntries);
  const busyAction = useAppStore((s) => s.busyAction);

  const wallets = playerState?.wallets ?? { TRY: 0, USD: 0, EUR: 0 };
  const creditScore = playerState?.profile.credit_score ?? 500;
  const totalDebt = playerState?.total_debt_try ?? 0;
  const netStatus = playerState?.net_status_try ?? 0;
  const loans = playerState?.loans ?? [];

  const activeTier =
    CREDIT_SCORE_TIERS.find((t) => creditScore >= t.min && creditScore <= t.max) ??
    CREDIT_SCORE_TIERS[2];

  const principalNum = Math.max(0, Number(loanDraft.principal) || 0);
  const estInterest =
    (principalNum * activeTier.daily_bps * loanDraft.termDays) / 10_000;

  return (
    <div className="space-y-4">
      {/* Üst Alt-Sekme Seçici */}
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl border border-white/10 bg-surface p-2.5">
        <div className="flex items-center gap-2 px-1.5">
          <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-info/15 text-info">
            <Wallet className="h-4 w-4" strokeWidth={2} />
          </div>
          <span className="text-[15px] font-bold text-text">Şirket &amp; Finans</span>
        </div>

        <div className="inline-flex rounded-xl border border-white/10 bg-bg p-1 text-[13px]">
          <button
            type="button"
            onClick={() => setCompanySubTab('finance')}
            className={`min-h-[36px] rounded-lg px-3.5 font-semibold transition-colors ${
              companySubTab === 'finance'
                ? 'bg-info text-bg'
                : 'text-text-muted hover:text-text'
            }`}
          >
            Finans &amp; Kredi
          </button>
          <button
            type="button"
            onClick={() => setCompanySubTab('history')}
            className={`inline-flex min-h-[36px] items-center gap-1.5 rounded-lg px-3.5 font-semibold transition-colors ${
              companySubTab === 'history'
                ? 'bg-info text-bg'
                : 'text-text-muted hover:text-text'
            }`}
          >
            <History className="h-3.5 w-3.5" strokeWidth={2} />
            Hareket Geçmişi
          </button>
        </div>
      </div>

      {companySubTab === 'finance' ? (
        <>
          {/* Cüzdan & Net Durum Kartı */}
          <section className="rounded-2xl border border-white/10 bg-surface p-4">
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-white/10 pb-3">
              <h2 className="text-[16px] font-bold text-text">
                Cüzdanlar &amp; Net Varlık
              </h2>
              <span className="rounded-full border border-accent/30 bg-accent/15 px-3 py-1 text-[12px] font-semibold tabular-nums whitespace-nowrap text-accent">
                Kredi Puanı: {formatInt(creditScore)} / 1.000
              </span>
            </div>

            <div className="mt-3.5 grid grid-cols-2 gap-2.5 tablet:grid-cols-5">
              <div className="rounded-xl border border-accent/25 bg-surface-2 p-3">
                <span className="block text-[11px] font-medium text-text-muted">
                  Harcanabilir TRY
                </span>
                <span className="mt-1 block text-[15px] font-bold tabular-nums whitespace-nowrap text-accent">
                  {formatMoney(wallets.TRY, 'TRY')}
                </span>
              </div>
              <div className="rounded-xl border border-white/10 bg-surface-2 p-3">
                <span className="block text-[11px] font-medium text-text-muted">
                  USD Cüzdanı
                </span>
                <span className="mt-1 block text-[15px] font-bold tabular-nums whitespace-nowrap text-text">
                  {formatMoney(wallets.USD, 'USD')}
                </span>
              </div>
              <div className="rounded-xl border border-white/10 bg-surface-2 p-3">
                <span className="block text-[11px] font-medium text-text-muted">
                  EUR Cüzdanı
                </span>
                <span className="mt-1 block text-[15px] font-bold tabular-nums whitespace-nowrap text-text">
                  {formatMoney(wallets.EUR, 'EUR')}
                </span>
              </div>
              <div className="rounded-xl border border-white/10 bg-surface-2 p-3">
                <span className="block text-[11px] font-medium text-text-muted">
                  Toplam Borç
                </span>
                <span className="mt-1 block text-[15px] font-bold tabular-nums whitespace-nowrap text-text-muted">
                  {formatMoney(totalDebt, 'TRY')}
                </span>
              </div>
              <div className="col-span-2 rounded-xl border border-white/10 bg-surface-2 p-3 tablet:col-span-1">
                <span className="block text-[11px] font-medium text-text-muted">
                  Net Durum
                </span>
                <span
                  className={`mt-1 block text-[15px] font-bold tabular-nums whitespace-nowrap ${
                    netStatus < 0 ? 'text-loss' : 'text-profit'
                  }`}
                >
                  {formatMoney(netStatus, 'TRY')}
                </span>
              </div>
            </div>

            <div className="mt-3 flex items-center gap-2 rounded-xl border border-white/10 bg-bg px-3 py-2 text-[12px] text-text-muted">
              <ShieldAlert className="h-4 w-4 shrink-0 text-accent" strokeWidth={2} />
              <span>
                Harcanabilir nakit eksiye düşmez. Vadesi geçen borçta yeni şube gelirinin
                %50&apos;si otomatik borca aktarılır, kalan %50 dükkanı döndürmek için kasada
                kalır.
              </span>
            </div>
          </section>

          {/* TL Banka Kredisi & Borçlar Kartı */}
          <section className="rounded-2xl border border-white/10 bg-surface p-4">
            <div className="flex flex-wrap items-center justify-between gap-2 border-b border-white/10 pb-3">
              <div className="flex items-center gap-2">
                <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-accent/15 text-accent">
                  <Landmark className="h-4 w-4" strokeWidth={2} />
                </div>
                <h3 className="text-[16px] font-bold text-text">TL Banka Kredisi</h3>
              </div>
              <span className="text-[12px] font-medium tabular-nums whitespace-nowrap text-text-muted">
                Limit: {formatMoney(activeTier.cap_try, 'TRY')} · Günlük:{' '}
                {(activeTier.daily_bps / 100).toFixed(2).replace('.', ',')}%
              </span>
            </div>

            <div className="mt-3.5 grid gap-3 tablet:grid-cols-3">
              <label className="block">
                <span className="mb-1.5 block text-[12px] font-medium text-text-muted">
                  Anapara (Min. 25.000 ₺)
                </span>
                <input
                  type="number"
                  min="25000"
                  step="5000"
                  value={loanDraft.principal}
                  onChange={(e) => updateLoanDraft({ principal: e.target.value })}
                  className="min-h-[46px] w-full rounded-xl border border-white/10 bg-bg px-3.5 text-right text-[15px] font-bold tabular-nums text-text"
                />
              </label>

              <div>
                <span className="mb-1.5 block text-[12px] font-medium text-text-muted">
                  Vade (Erken ödemede faiz indirimi)
                </span>
                <div className="grid grid-cols-3 gap-2">
                  {([3, 7, 14] as const).map((days) => (
                    <button
                      key={days}
                      type="button"
                      onClick={() => updateLoanDraft({ termDays: days })}
                      className={`min-h-[46px] rounded-xl border text-[13px] font-semibold tabular-nums ${
                        loanDraft.termDays === days
                          ? 'border-accent bg-accent/15 text-accent'
                          : 'border-white/10 bg-surface-2 text-text-muted'
                      }`}
                    >
                      {days} Gün
                    </button>
                  ))}
                </div>
              </div>

              <div className="flex flex-col justify-between rounded-xl border border-white/10 bg-surface-2 p-3 text-[13px]">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-text-muted">Geri Ödeme</span>
                  <span className="font-bold tabular-nums whitespace-nowrap text-text">
                    {formatMoney(principalNum + estInterest, 'TRY')}
                  </span>
                </div>
                <button
                  type="button"
                  disabled={
                    activeTier.cap_try === 0 ||
                    principalNum < 25_000 ||
                    busyAction === 'loan'
                  }
                  onClick={takeLoan}
                  className="mt-2.5 min-h-[42px] rounded-xl bg-accent px-4 text-[13px] font-bold text-bg disabled:opacity-40"
                >
                  {busyAction === 'loan' ? 'İşleniyor...' : 'Kredi Kullan'}
                </button>
              </div>
            </div>

            {loans.length > 0 && (
              <div className="mt-4 space-y-2.5 border-t border-white/10 pt-3.5">
                <h4 className="text-[13px] font-semibold text-text-muted">
                  Aktif Borçlar ({loans.length})
                </h4>
                {loans.map((loan) => (
                  <div
                    key={loan.id}
                    className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-white/10 bg-surface-2 p-3.5"
                  >
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="text-[14px] font-bold text-text">
                          {loan.loan_kind === 'family' ? 'Akraba Borcu' : 'TL Banka Kredisi'}
                        </span>
                        <span
                          className={`rounded-full px-2 py-0.5 text-[11px] font-bold ${
                            loan.status === 'in_enforcement'
                              ? 'bg-loss/15 text-loss'
                              : 'bg-accent/15 text-accent'
                          }`}
                        >
                          {loan.status === 'in_enforcement' ? 'İcrada (%50 Haciz)' : 'Aktif'}
                        </span>
                      </div>
                      <span className="mt-0.5 block text-[12px] tabular-nums text-text-muted">
                        Kalan: {formatMoney(loan.remaining_total, 'TRY')} · Vade:{' '}
                        {new Date(loan.due_at).toLocaleDateString('tr-TR')}
                      </span>
                    </div>

                    <button
                      type="button"
                      disabled={busyAction === `repay-${loan.id}`}
                      onClick={() => repayLoan(loan.id, loan.remaining_total)}
                      className="min-h-[40px] rounded-xl border border-profit/40 bg-profit/15 px-3.5 py-1.5 text-[13px] font-bold text-profit hover:bg-profit hover:text-bg"
                    >
                      Erken / Tam Kapat
                    </button>
                  </div>
                ))}
              </div>
            )}
          </section>
        </>
      ) : (
        <section className="rounded-2xl border border-white/10 bg-surface p-4">
          <div className="flex items-center justify-between border-b border-white/10 pb-3">
            <h3 className="text-[16px] font-bold text-text">Hareket Geçmişi</h3>
            <span className="text-[12px] text-text-muted">Son 60 İşlem</span>
          </div>

          {ledgerEntries.length === 0 ? (
            <p className="py-6 text-[13px] text-text-muted">Henüz hareket kaydı yok.</p>
          ) : (
            <div className="mt-2 divide-y divide-white/10">
              {ledgerEntries.map((row) => (
                <div
                  key={row.id}
                  className="flex items-center justify-between gap-3 py-2.5 text-[13px]"
                >
                  <div className="min-w-0">
                    <span className="block truncate font-medium text-text">
                      {LEDGER_ENTRY_LABELS_TR[row.entry_type] ?? row.entry_type}
                    </span>
                    <span className="text-[11px] tabular-nums text-text-faint">
                      {new Date(row.created_at).toLocaleTimeString('tr-TR')}
                    </span>
                  </div>

                  <div className="shrink-0 text-right tabular-nums whitespace-nowrap">
                    <span
                      className={`block font-bold ${
                        row.amount > 0 ? 'text-profit' : 'text-loss'
                      }`}
                    >
                      {formatSignedMoney(row.amount, row.currency)}
                    </span>
                    <span className="text-[11px] text-text-faint">
                      {row.balance_after !== null
                        ? formatMoney(row.balance_after, row.currency)
                        : '—'}
                    </span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>
      )}
    </div>
  );
}
