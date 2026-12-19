import { useEffect } from 'react';
import { useNavigate } from 'react-router';
import { supabase } from '../lib/supabase';
import { useAppStore } from '../store/useAppStore';

export function AuthCallbackPage() {
  const navigate = useNavigate();
  const bootstrapFromServer = useAppStore((s) => s.bootstrapFromServer);

  useEffect(() => {
    const run = async () => {
      if (supabase) {
        await supabase.auth.getSession();
        await bootstrapFromServer();
      }
      navigate('/', { replace: true });
    };
    void run();
  }, [bootstrapFromServer, navigate]);

  return (
    <div className="flex min-h-dvh items-center justify-center bg-bg p-4 text-[14px] text-text-muted">
      Oturum doğrulanıyor...
    </div>
  );
}
