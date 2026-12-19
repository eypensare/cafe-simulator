import { Ban, Flag, MessageCircle, Send } from 'lucide-react';
import { useAppStore } from '../../store/useAppStore';
import { supabase } from '../../lib/supabase';
import { mapRpcErrorToTurkish } from '../../constants/economy';

const AVATAR_STYLES = [
  'bg-accent/20 text-accent border-accent/30',
  'bg-profit/20 text-profit border-profit/30',
  'bg-info/20 text-info border-info/30',
  'bg-social/20 text-social border-social/30',
  'bg-warm/20 text-warm border-warm/30',
];

function getAvatarStyle(name: string): string {
  let hash = 0;
  for (let i = 0; i < name.length; i += 1) {
    hash = (hash * 31 + name.charCodeAt(i)) % AVATAR_STYLES.length;
  }
  return AVATAR_STYLES[Math.abs(hash) % AVATAR_STYLES.length];
}

export function ChatPanel({ compact = false }: { compact?: boolean }) {
  const channel = useAppStore((s) => s.chatChannel);
  const setChannel = useAppStore((s) => s.setChatChannel);
  const draft = useAppStore((s) => s.chatDraft);
  const setDraft = useAppStore((s) => s.setChatDraft);
  const messages = useAppStore((s) => s.chatMessages);
  const sendChat = useAppStore((s) => s.sendChat);
  const busyAction = useAppStore((s) => s.busyAction);

  const visibleMessages = messages.filter((m) => m.channel === channel);

  const handleReport = async (messageId: number) => {
    if (!supabase) return;
    await supabase.rpc('report_content', {
      p_message_id: messageId,
      p_reason: 'spam',
      p_note: null,
    });
  };

  const handleBlock = async (targetUserId: string) => {
    if (!supabase) return;
    const { data } = await supabase.auth.getUser();
    if (!data.user || data.user.id === targetUserId) return;
    await supabase.from('user_blocks').insert({
      blocker_id: data.user.id,
      blocked_id: targetUserId,
    });
  };

  return (
    <section className="flex flex-col rounded-2xl border border-white/10 bg-surface">
      <div className="flex flex-wrap items-center justify-between gap-2 border-b border-white/10 px-4 py-3">
        <div className="flex items-center gap-2">
          <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-social/15 text-social">
            <MessageCircle className="h-4 w-4" strokeWidth={2} />
          </div>
          <h2 className="text-[15px] font-bold text-text">Canlı Sohbet</h2>
        </div>

        <div className="inline-flex rounded-xl border border-white/10 bg-bg p-1 text-[12px]">
          <button
            type="button"
            onClick={() => setChannel('general')}
            className={`min-h-[34px] rounded-lg px-3 font-semibold transition-colors ${
              channel === 'general' ? 'bg-social text-bg' : 'text-text-muted'
            }`}
          >
            Genel
          </button>
          <button
            type="button"
            onClick={() => setChannel('market')}
            className={`min-h-[34px] rounded-lg px-3 font-semibold transition-colors ${
              channel === 'market' ? 'bg-social text-bg' : 'text-text-muted'
            }`}
          >
            Piyasa / İlan
          </button>
        </div>
      </div>

      <div
        className={`flex-1 space-y-2.5 overflow-y-auto p-4 ${
          compact ? 'max-h-[260px]' : 'min-h-[320px] max-h-[520px]'
        }`}
      >
        {visibleMessages.length === 0 ? (
          <p className="py-8 text-center text-[13px] text-text-muted">
            Bu kanalda henüz mesaj yok. İlk mesajı sen gönder.
          </p>
        ) : (
          visibleMessages.map((msg) => {
            const initial = (msg.username || 'O').charAt(0).toUpperCase();
            return (
              <div
                key={msg.id}
                className="flex items-start justify-between gap-2.5 rounded-xl border border-white/10 bg-surface-2 p-3"
              >
                <div className="flex min-w-0 items-start gap-2.5">
                  <div
                    className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-full border text-[12px] font-bold ${getAvatarStyle(
                      msg.username,
                    )}`}
                  >
                    {initial}
                  </div>
                  <div className="min-w-0">
                    <div className="flex items-baseline gap-2">
                      <span className="truncate text-[13px] font-semibold text-text">
                        {msg.username}
                      </span>
                      <span className="text-[11px] tabular-nums text-text-faint">
                        {new Date(msg.created_at).toLocaleTimeString('tr-TR', {
                          hour: '2-digit',
                          minute: '2-digit',
                        })}
                      </span>
                    </div>
                    <p className="mt-0.5 break-words text-[13px] text-text-muted">
                      {msg.body}
                    </p>
                  </div>
                </div>

                <div className="flex shrink-0 items-center gap-1">
                  <button
                    type="button"
                    aria-label={`${msg.username} mesajını raporla`}
                    onClick={() =>
                      void handleReport(msg.id).catch((e) => mapRpcErrorToTurkish(e))
                    }
                    className="flex h-8 w-8 items-center justify-center rounded-lg text-text-faint hover:bg-bg hover:text-accent"
                  >
                    <Flag className="h-3.5 w-3.5" strokeWidth={1.75} />
                  </button>
                  <button
                    type="button"
                    aria-label={`${msg.username} kullanıcısını engelle`}
                    onClick={() => void handleBlock(msg.user_id)}
                    className="flex h-8 w-8 items-center justify-center rounded-lg text-text-faint hover:bg-bg hover:text-loss"
                  >
                    <Ban className="h-3.5 w-3.5" strokeWidth={1.75} />
                  </button>
                </div>
              </div>
            );
          })
        )}
      </div>

      <form
        onSubmit={(e) => {
          e.preventDefault();
          void sendChat();
        }}
        className="flex items-center gap-2 border-t border-white/10 p-3"
      >
        <input
          type="text"
          maxLength={channel === 'market' ? 300 : 500}
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          placeholder={
            channel === 'market'
              ? 'Piyasa yorumu veya ilan yaz...'
              : 'Genel sohbete mesaj yaz...'
          }
          className="min-h-[44px] flex-1 rounded-xl border border-white/10 bg-bg px-3.5 text-[14px] text-text placeholder:text-text-faint"
        />
        <button
          type="submit"
          aria-label="Mesaj gönder"
          disabled={!draft.trim() || busyAction === 'chat'}
          className="flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl bg-social px-3.5 font-bold text-bg disabled:opacity-40"
        >
          <Send className="h-4 w-4" strokeWidth={2} />
        </button>
      </form>
    </section>
  );
}
