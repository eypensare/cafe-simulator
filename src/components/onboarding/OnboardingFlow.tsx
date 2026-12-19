import { Building2, Check, Lock, ShieldAlert, Wallet } from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import {
  getDistrictSetupTotal,
  mapRpcErrorToTurkish,
  ONBOARDING_BASE_EQUITY_TRY,
  ONBOARDING_FAMILY_LOAN_DAYS,
  ONBOARDING_FAMILY_LOAN_TOTAL_DUE_TRY,
  ONBOARDING_FAMILY_LOAN_TRY,
} from '../../constants/economy';
import { formatInt, formatMoney } from '../../lib/format';
import { isSupabaseConfigured } from '../../lib/supabase';

export function OnboardingFlow() {
  const draft = useAppStore((s) => s.onboardingDraft);
  const districts = useAppStore((s) => s.districts);
  const updateDraft = useAppStore((s) => s.updateOnboardingDraft);
  const submitOnboarding = useAppStore((s) => s.submitOnboarding);
  const busyAction = useAppStore((s) => s.busyAction);
  const lastError = useAppStore((s) => s.lastError);

  const availableStartCash =
    draft.choice === 'family_backed'
      ? ONBOARDING_BASE_EQUITY_TRY + ONBOARDING_FAMILY_LOAN_TRY
      : ONBOARDING_BASE_EQUITY_TRY;

  const selectedDistrict =
    districts.find((d) => d.code === draft.districtCode) ?? districts[0];
  const selectedTotal = selectedDistrict ? getDistrictSetupTotal(selectedDistrict) : 0;
  const remainingWorkingCapital = availableStartCash - selectedTotal;
  const canAffordSelected = remainingWorkingCapital >= 0;

  return (
    <div className="mx-auto max-w-4xl px-3 py-5">
      <div className="rounded-2xl border border-white/10 bg-surface p-5 tablet:p-6">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-white/10 pb-4">
          <div>
            <span className="rounded-full bg-accent/15 px-2.5 py-1 text-[11px] font-bold uppercase tracking-wide text-accent">
              Cafe Simulator · Adım {draft.step} / 3
            </span>
            <h1 className="mt-2 text-[22px] font-bold text-text">
              İstifa Dilekçesi &amp; İlk Şube Kuruluşu
            </h1>
          </div>

          <div className="flex items-center gap-1.5 text-[12px] font-bold tabular-nums">
            {([1, 2, 3] as const).map((stepNum) => (
              <button
                key={stepNum}
                type="button"
                onClick={() => updateDraft({ step: stepNum })}
                className={`min-h-[38px] min-w-[44px] rounded-xl border px-3 transition-colors ${
                  draft.step === stepNum
                    ? 'border-accent bg-accent text-bg'
                    : 'border-white/10 bg-surface-2 text-text-muted hover:text-text'
                }`}
              >
                {stepNum}/3
              </button>
            ))}
          </div>
        </div>

        {lastError && (
          <div className="mt-4 rounded-xl border border-loss/40 bg-loss/10 px-3.5 py-2.5 text-[13px] font-medium text-loss">
            {mapRpcErrorToTurkish(lastError)}
          </div>
        )}

        {draft.step === 1 && (
          <div className="mt-5 space-y-4">
            <p className="rounded-xl border border-white/10 bg-surface-2 p-4 text-[14px] leading-relaxed text-text-muted">
              Kurumsal mesai bugün bitti. Kıdem tazminatın ve yılların birikimi olan{' '}
              <span className="font-bold tabular-nums whitespace-nowrap text-accent">
                {formatMoney(ONBOARDING_BASE_EQUITY_TRY, 'TRY')}
              </span>{' '}
              hesabında bekliyor. İstanbul&apos;da ilk kahve dükkanını açmadan önce marka adını
              belirle.
            </p>

            <div className="grid gap-4 tablet:grid-cols-2">
              <label className="block">
                <span className="mb-1.5 block text-[12px] font-semibold text-text-muted">
                  Kafe / Marka Adı (3–32 karakter)
                </span>
                <input
                  type="text"
                  maxLength={32}
                  value={draft.cafeName}
                  onChange={(e) => updateDraft({ cafeName: e.target.value })}
                  placeholder="Örn: Karaköy Kavurma Evi"
                  className="min-h-[46px] w-full rounded-xl border border-white/10 bg-bg px-3.5 text-[14px] text-text placeholder:text-text-faint"
                />
              </label>

              <label className="block">
                <span className="mb-1.5 block text-[12px] font-semibold text-text-muted">
                  Kullanıcı Adı (opsiyonel)
                </span>
                <input
                  type="text"
                  maxLength={20}
                  value={draft.username}
                  onChange={(e) => updateDraft({ username: e.target.value })}
                  placeholder="Örn: barista_efe"
                  className="min-h-[46px] w-full rounded-xl border border-white/10 bg-bg px-3.5 text-[14px] text-text placeholder:text-text-faint"
                />
              </label>
            </div>

            <label className="flex min-h-[48px] cursor-pointer items-center gap-3 rounded-xl border border-white/10 bg-surface-2 px-3.5 py-2.5">
              <input
                type="checkbox"
                checked={draft.termsAccepted}
                onChange={(e) => updateDraft({ termsAccepted: e.target.checked })}
                className="h-4 w-4 accent-accent"
              />
              <span className="text-[13px] text-text-muted">
                Topluluk kurallarını ve oyundaki tüm finansal değerlerin kurgusal simülasyon
                olduğunu kabul ediyorum.
              </span>
            </label>

            <div className="flex justify-end">
              <button
                type="button"
                disabled={draft.cafeName.trim().length < 3 || !draft.termsAccepted}
                onClick={() => updateDraft({ step: 2 })}
                className="min-h-[46px] rounded-xl bg-accent px-6 text-[14px] font-bold text-bg disabled:opacity-40"
              >
                Sermaye Seçimine Geç
              </button>
            </div>
          </div>
        )}

        {draft.step === 2 && (
          <div className="mt-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-surface-2 px-3.5 py-2.5 text-[12px]">
              <span className="font-medium text-text-muted">
                Açılacak Cüzdanlar: TRY (₺) · USD ($) · EUR (€)
              </span>
              <span className="font-bold tabular-nums whitespace-nowrap text-accent">
                Net Özsermaye: {formatMoney(ONBOARDING_BASE_EQUITY_TRY, 'TRY')}
              </span>
            </div>

            <div className="grid gap-3.5 tablet:grid-cols-2">
              <button
                type="button"
                onClick={() => updateDraft({ choice: 'bootstrapped' })}
                className={`rounded-2xl border p-4 text-left transition-colors ${
                  draft.choice === 'bootstrapped'
                    ? 'border-accent bg-accent/10'
                    : 'border-white/10 bg-surface-2 hover:border-white/25'
                }`}
              >
                <div className="flex items-center justify-between">
                  <span className="rounded-full bg-profit/15 px-2.5 py-0.5 text-[11px] font-bold text-profit">
                    Seçenek A · Borçsuz
                  </span>
                  <Wallet className="h-4 w-4 text-text-muted" strokeWidth={2} />
                </div>
                <h2 className="mt-2 text-[17px] font-bold text-text">
                  Kendi Yağında Kavrul
                </h2>
                <p className="mt-1 text-[22px] font-bold tabular-nums whitespace-nowrap text-accent">
                  {formatMoney(ONBOARDING_BASE_EQUITY_TRY, 'TRY')}
                </p>
                <p className="mt-2 text-[13px] text-text-muted">
                  Sıfır borç, sıfır vade stresi. Üsküdar, Beşiktaş veya Kadıköy / Moda ile
                  güvenli başlangıç yapmaya yeter.
                </p>
              </button>

              <button
                type="button"
                onClick={() => updateDraft({ choice: 'family_backed' })}
                className={`rounded-2xl border p-4 text-left transition-colors ${
                  draft.choice === 'family_backed'
                    ? 'border-accent bg-accent/10'
                    : 'border-white/10 bg-surface-2 hover:border-white/25'
                }`}
              >
                <div className="flex items-center justify-between">
                  <span className="rounded-full bg-accent/15 px-2.5 py-0.5 text-[11px] font-bold text-accent">
                    Seçenek B · Kaldıraçlı
                  </span>
                  <ShieldAlert className="h-4 w-4 text-accent" strokeWidth={2} />
                </div>
                <h2 className="mt-2 text-[17px] font-bold text-text">
                  Akrabadan Destek Al
                </h2>
                <p className="mt-1 text-[22px] font-bold tabular-nums whitespace-nowrap text-accent">
                  {formatMoney(
                    ONBOARDING_BASE_EQUITY_TRY + ONBOARDING_FAMILY_LOAN_TRY,
                    'TRY',
                  )}
                </p>
                <p className="mt-2 text-[13px] text-text-muted">
                  +500.000 ₺ ({ONBOARDING_FAMILY_LOAN_DAYS} gün vadeli,{' '}
                  {formatMoney(ONBOARDING_FAMILY_LOAN_TOTAL_DUE_TRY, 'TRY')} geri ödemeli) aile
                  desteği. Beyoğlu veya Maslak kapısını açar.
                </p>
              </button>
            </div>

            <div className="flex items-center justify-between">
              <button
                type="button"
                onClick={() => updateDraft({ step: 1 })}
                className="min-h-[44px] rounded-xl border border-white/10 bg-surface-2 px-4 text-[14px] font-semibold text-text-muted hover:text-text"
              >
                Geri
              </button>
              <button
                type="button"
                onClick={() => updateDraft({ step: 3 })}
                className="min-h-[46px] rounded-xl bg-accent px-6 text-[14px] font-bold text-bg"
              >
                İstanbul Semtlerini Seç
              </button>
            </div>
          </div>
        )}

        {draft.step === 3 && (
          <div className="mt-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-surface-2 px-3.5 py-2.5 text-[13px]">
              <div className="flex items-center gap-2">
                <Building2 className="h-4 w-4 shrink-0 text-accent" strokeWidth={2} />
                <span className="text-text-muted">Başlangıç Nakdi:</span>
                <span className="font-bold tabular-nums whitespace-nowrap text-text">
                  {formatMoney(availableStartCash, 'TRY')}
                </span>
              </div>
              <span className="tabular-nums whitespace-nowrap text-text-muted">
                Kalan Kasa:{' '}
                <strong className={canAffordSelected ? 'text-profit' : 'text-loss'}>
                  {formatMoney(remainingWorkingCapital, 'TRY')}
                </strong>
              </span>
            </div>

            <div className="grid gap-3 tablet:grid-cols-2">
              {districts.map((d) => {
                const total = getDistrictSetupTotal(d);
                const affordable = availableStartCash >= total;
                const isSelected = draft.districtCode === d.code;

                return (
                  <button
                    key={d.code}
                    type="button"
                    onClick={() => updateDraft({ districtCode: d.code })}
                    className={`rounded-2xl border p-4 text-left transition-colors ${
                      isSelected
                        ? 'border-accent bg-accent/10'
                        : 'border-white/10 bg-surface-2 hover:border-white/25'
                    }`}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <h3 className="text-[16px] font-bold text-text">{d.name_tr}</h3>
                        <p className="mt-0.5 text-[12px] text-text-muted">{d.tagline_tr}</p>
                      </div>
                      <div className="shrink-0 text-right">
                        <span className="block text-[16px] font-bold tabular-nums whitespace-nowrap text-accent">
                          {formatMoney(total, 'TRY')}
                        </span>
                        {affordable ? (
                          <span className="inline-flex items-center gap-1 text-[11px] font-semibold whitespace-nowrap text-profit">
                            {isSelected && <Check className="h-3.5 w-3.5" />}
                            Bütçeye Uygun
                          </span>
                        ) : (
                          <span className="inline-flex items-center gap-1 rounded-full bg-loss/15 px-2 py-0.5 text-[11px] font-semibold whitespace-nowrap text-loss">
                            <Lock className="h-3 w-3" />
                            Seçenek B Gerekir
                          </span>
                        )}
                      </div>
                    </div>

                    <div className="mt-3 grid grid-cols-2 gap-x-4 gap-y-1.5 border-t border-white/10 pt-2.5 text-[12px]">
                      <div className="flex items-baseline justify-between gap-2">
                        <span className="text-text-faint">Depozito+Kira</span>
                        <span className="tabular-nums whitespace-nowrap text-text-muted">
                          {formatMoney(d.setup_deposit_rent, 'TRY')}
                        </span>
                      </div>
                      <div className="flex items-baseline justify-between gap-2">
                        <span className="text-text-faint">Tadilat</span>
                        <span className="tabular-nums whitespace-nowrap text-text-muted">
                          {formatMoney(d.setup_renovation, 'TRY')}
                        </span>
                      </div>
                      <div className="flex items-baseline justify-between gap-2">
                        <span className="text-text-faint">Ekipman</span>
                        <span className="tabular-nums whitespace-nowrap text-text-muted">
                          {formatMoney(d.setup_equipment, 'TRY')}
                        </span>
                      </div>
                      <div className="flex items-baseline justify-between gap-2">
                        <span className="text-text-faint">İlk Stok</span>
                        <span className="tabular-nums whitespace-nowrap text-text-muted">
                          {formatMoney(d.setup_initial_stock, 'TRY')}
                        </span>
                      </div>
                    </div>

                    <div className="mt-2.5 flex items-center justify-between gap-2 border-t border-white/10 pt-2 text-[11px] tabular-nums text-text-faint">
                      <span className="whitespace-nowrap">
                        Kira: {formatMoney(d.monthly_rent, 'TRY')}/ay
                      </span>
                      <span className="whitespace-nowrap">
                        Baz Akış: {formatInt(Math.round(d.base_hourly_customers * 24))} fincan/gün
                      </span>
                    </div>
                  </button>
                );
              })}
            </div>

            <div className="flex flex-wrap items-center justify-between gap-2 pt-2">
              <button
                type="button"
                onClick={() => updateDraft({ step: 2 })}
                className="min-h-[44px] rounded-xl border border-white/10 bg-surface-2 px-4 text-[14px] font-semibold text-text-muted hover:text-text"
              >
                Sermaye Seçimine Dön
              </button>

              <button
                type="button"
                disabled={
                  !canAffordSelected ||
                  draft.cafeName.trim().length < 3 ||
                  !draft.termsAccepted ||
                  busyAction === 'onboarding'
                }
                onClick={submitOnboarding}
                className="min-h-[46px] rounded-xl bg-profit px-6 text-[14px] font-bold tabular-nums whitespace-nowrap text-bg disabled:opacity-40"
              >
                {busyAction === 'onboarding'
                  ? 'Kurulum İşleniyor...'
                  : isSupabaseConfigured
                    ? `${selectedDistrict?.name_tr ?? ''} Şubesini Aç (${formatMoney(selectedTotal, 'TRY')})`
                    : `Şube Açılışı Hazır (${formatMoney(selectedTotal, 'TRY')})`}
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
