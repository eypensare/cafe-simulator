import { useState } from 'react';
import { Coffee, KeyRound, UserCheck } from 'lucide-react';
import { supabase } from '../../lib/supabase';
import { useAppStore } from '../../store/useAppStore';
import { mapRpcErrorToTurkish } from '../../constants/economy';

export function AuthPanel() {
  const [mode, setMode] = useState<'signin' | 'signup'>('signup');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [infoMsg, setInfoMsg] = useState<string | null>(null);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const bootstrapFromServer = useAppStore((s) => s.bootstrapFromServer);
  const setPreviewOnboarding = useAppStore((s) => s.setPreviewOnboarding);

  const handleEmailSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase) return;
    setBusy(true);
    setErrorMsg(null);
    setInfoMsg(null);
    try {
      if (mode === 'signup') {
        const { data, error } = await supabase.auth.signUp({
          email: email.trim(),
          password,
          options: {
            emailRedirectTo: `${window.location.origin}${import.meta.env.BASE_URL}auth-callback`,
          },
        });
        if (error) throw error;
        if (data.session) {
          await bootstrapFromServer();
        } else {
          setInfoMsg(
            'Kayıt oluşturuldu. E-posta doğrulaması açıksa gelen kutunuzdaki bağlantıyı onaylayın veya giriş yapın.',
          );
        }
      } else {
        const { error } = await supabase.auth.signInWithPassword({
          email: email.trim(),
          password,
        });
        if (error) throw error;
        await bootstrapFromServer();
      }
    } catch (err) {
      setErrorMsg(mapRpcErrorToTurkish(err));
    } finally {
      setBusy(false);
    }
  };

  const handleGoogleOAuth = async () => {
    if (!supabase) return;
    setBusy(true);
    setErrorMsg(null);
    try {
      const { error } = await supabase.auth.signInWithOAuth({
        provider: 'google',
        options: {
          redirectTo: `${window.location.origin}${import.meta.env.BASE_URL}auth-callback`,
        },
      });
      if (error) throw error;
    } catch (err) {
      setErrorMsg(mapRpcErrorToTurkish(err));
      setBusy(false);
    }
  };

  const handleGuestSignIn = async () => {
    if (!supabase) return;
    setBusy(true);
    setErrorMsg(null);
    try {
      const { error } = await supabase.auth.signInAnonymously();
      if (error) throw error;
      await bootstrapFromServer();
    } catch (err) {
      setErrorMsg(mapRpcErrorToTurkish(err));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="mx-auto max-w-md px-3 py-8">
      <section className="rounded-2xl border border-white/10 bg-surface p-5">
        <div className="border-b border-white/10 pb-4">
          <div className="flex items-center gap-2.5">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl border border-accent/30 bg-accent/15 text-accent">
              <Coffee className="h-5 w-5" strokeWidth={2} />
            </div>
            <div>
              <h1 className="text-[20px] font-bold text-text">Cafe Simulator</h1>
              <span className="text-[11px] font-bold uppercase tracking-wide text-accent">
                by nyxlabs
              </span>
            </div>
          </div>
          <p className="mt-3 text-[13px] text-text-muted">
            İstanbul&apos;da ilk kahve şubeni aç, canlı döviz ve emtia borsasında stok yönet,
            ortak sunucu ekonomisinde büyü.
          </p>
        </div>

        <div className="mt-4 grid grid-cols-2 gap-1 rounded-xl border border-white/10 bg-bg p-1">
          <button
            type="button"
            onClick={() => setMode('signup')}
            className={`min-h-[38px] rounded-lg text-[13px] font-bold ${
              mode === 'signup' ? 'bg-accent text-bg' : 'text-text-muted'
            }`}
          >
            Yeni Hesap Aç
          </button>
          <button
            type="button"
            onClick={() => setMode('signin')}
            className={`min-h-[38px] rounded-lg text-[13px] font-bold ${
              mode === 'signin' ? 'bg-accent text-bg' : 'text-text-muted'
            }`}
          >
            Giriş Yap
          </button>
        </div>

        {errorMsg && (
          <div className="mt-3 rounded-xl border border-loss/40 bg-loss/10 px-3 py-2 text-[13px] text-loss">
            {errorMsg}
          </div>
        )}
        {infoMsg && (
          <div className="mt-3 rounded-xl border border-accent/40 bg-accent/10 px-3 py-2 text-[13px] text-text">
            {infoMsg}
          </div>
        )}

        <form onSubmit={(e) => void handleEmailSubmit(e)} className="mt-4 space-y-3">
          <label className="block">
            <span className="mb-1 block text-[12px] font-semibold text-text-muted">
              E-posta Adresi
            </span>
            <input
              type="email"
              required
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="ornek@nyxlabs.org"
              className="min-h-[46px] w-full rounded-xl border border-white/10 bg-bg px-3.5 text-[14px] text-text placeholder:text-text-faint"
            />
          </label>

          <label className="block">
            <span className="mb-1 block text-[12px] font-semibold text-text-muted">
              Şifre (en az 6 karakter)
            </span>
            <input
              type="password"
              required
              minLength={6}
              autoComplete={mode === 'signup' ? 'new-password' : 'current-password'}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="••••••••"
              className="min-h-[46px] w-full rounded-xl border border-white/10 bg-bg px-3.5 text-[14px] text-text placeholder:text-text-faint"
            />
          </label>

          <button
            type="submit"
            disabled={busy}
            className="flex min-h-[46px] w-full items-center justify-center gap-2 rounded-xl bg-accent px-4 text-[14px] font-bold text-bg disabled:opacity-40"
          >
            <KeyRound className="h-4 w-4" strokeWidth={2} />
            <span>
              {busy
                ? 'İşleniyor...'
                : mode === 'signup'
                  ? 'Kayıt Ol ve Başla'
                  : 'Giriş Yap'}
            </span>
          </button>
        </form>

        <div className="mt-3.5 grid gap-2 border-t border-white/10 pt-3.5">
          <button
            type="button"
            disabled={busy}
            onClick={() => void handleGoogleOAuth()}
            className="min-h-[44px] w-full rounded-xl border border-white/10 bg-surface-2 px-4 text-[13px] font-semibold text-text hover:border-accent/50 disabled:opacity-40"
          >
            Google ile Devam Et
          </button>

          <button
            type="button"
            disabled={busy}
            onClick={() => void handleGuestSignIn()}
            className="flex min-h-[44px] w-full items-center justify-center gap-2 rounded-xl border border-white/10 bg-surface-2 px-4 text-[13px] font-semibold text-text-muted hover:border-accent/50 hover:text-text disabled:opacity-40"
          >
            <UserCheck className="h-4 w-4" strokeWidth={2} />
            <span>Misafir Olarak Dene</span>
          </button>

          <button
            type="button"
            onClick={() => setPreviewOnboarding(true)}
            className="min-h-[36px] w-full rounded-xl text-[12px] text-text-faint hover:text-text-muted"
          >
            3 Adımlı Kurulum Ekranını Önizle
          </button>
        </div>
      </section>
    </div>
  );
}
