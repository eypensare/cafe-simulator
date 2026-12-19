import { Scale } from 'lucide-react';

export function CourtPanel() {
  return (
    <section className="rounded-md border border-border bg-surface p-6">
      <div className="flex items-center gap-2 text-accent">
        <Scale className="h-5 w-5" strokeWidth={1.5} />
        <span className="text-[12px] font-semibold uppercase tracking-wide">
          FAZ 2 KİLİTLİ MODÜL
        </span>
      </div>
      <h2 className="mt-1 text-[20px] font-semibold text-text">
        Canlı Mahkeme &amp; Admin Hakim Paneli
      </h2>
      <p className="mt-2 text-[14px] text-text-muted">
        Oyuncular arası borç sözleşmeleri, konkordato, tekel/manipülasyon davaları ve Admin
        Hakim hükümleri Faz 2 güncellemesiyle açılır.
      </p>
    </section>
  );
}
