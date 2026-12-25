// Chỉnh tiếng chuông của riêng mình (khung tieng_ca_nhan, tieng_dang_tat; kịch bản Q-197 mục 5): bánh răng trong bảng thả chuông mở
// hộp Âm lượng (thanh kéo, Nghe thử) và Tắt tiếng 30 phút / 1 giờ / Tới hết ngày. Đang tắt tiếng thì bảng thả có dải
// «Đang tắt tiếng tới hh:mm» kèm «Bật lại». Lưu ở máy chủ (app.save_notification_pref), mọi tab cùng theo.
import { useState } from 'react';
import { errorOf } from '../lib/db';
import { Button, IconButton } from '../ui/Button';
import { Icon } from '../ui/icons';
import { Popover } from '../ui/Overlays';
import { useToast } from '../ui/toastContext';
import type { NotificationCenterValue } from './notificationCenterContext';
import { muteLabel, muteUntil } from './notificationSound';

const VOLUME_MAX = 100; // allow-number: âm lượng phần trăm, như cột notification_pref.volume

const MUTE_CHOICES: { value: '30m' | '1h' | 'today'; label: string }[] = [
  { value: '30m', label: '30 phút' },
  { value: '1h', label: '1 giờ' },
  { value: 'today', label: 'Tới hết ngày' },
];

export function SoundSettingsButton({ center }: { center: NotificationCenterValue }) {
  const toast = useToast();
  const [draft, setDraft] = useState<number | null>(null);
  const volume = draft ?? center.volume;

  async function save(v: number, until: Date | null) {
    try {
      await center.savePref(v, until);
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    }
  }

  return (
    <Popover
      align="end"
      label="Tiếng chuông"
      className="w-72"
      trigger={<IconButton icon="settings" label="Tiếng chuông" />}
    >
      <div className="flex flex-col gap-4">
        <div className="flex flex-col gap-2">
          <p className="font-semibold">Âm lượng</p>
          <div className="flex items-center gap-2">
            <Icon name="volume" size={16} className="shrink-0 text-fg-muted" />
            <input
              type="range"
              min={0}
              max={VOLUME_MAX}
              step={5}
              value={volume}
              aria-label="Âm lượng"
              className="min-w-0 flex-1 accent-brand-600"
              onChange={(e) => setDraft(Number(e.target.value))}
              onPointerUp={() => draft !== null && void save(draft, center.muteUntil)}
              onKeyUp={() => draft !== null && void save(draft, center.muteUntil)}
            />
            <Button size="sm" onClick={() => void center.preview(volume)}>
              <Icon name="play" size={16} />
              Nghe thử
            </Button>
          </div>
        </div>
        <div className="flex flex-col gap-2">
          <p className="font-semibold">Tắt tiếng</p>
          <div className="flex flex-wrap gap-1.5" role="group" aria-label="Tắt tiếng">
            {MUTE_CHOICES.map((c) => (
              <button
                key={c.value}
                type="button"
                className="focus-ring rounded-full border border-border px-2.5 py-1 text-body hover:bg-hover"
                onClick={() => void save(volume, muteUntil(c.value, new Date()))}
              >
                {c.label}
              </button>
            ))}
          </div>
        </div>
      </div>
    </Popover>
  );
}

/** Dải trong bảng thả khi đang tắt tiếng (khung tieng_dang_tat). */
export function MutedStrip({ center, now }: { center: NotificationCenterValue; now: Date }) {
  const toast = useToast();
  const until = center.muteUntil;
  if (!until || until <= now) return null;
  return (
    <div className="flex items-center gap-2 border-b border-border bg-warning-subtle px-3 py-2 text-on-warning-subtle">
      <Icon name="bellOff" size={16} className="shrink-0" />
      <p className="min-w-0 flex-1">Đang tắt tiếng tới {muteLabel(until)}</p>
      <Button
        size="sm"
        onClick={() =>
          // Tester #1988: lỗi mạng khi Bật lại phải báo, không im lặng.
          void center
            .savePref(center.volume, null)
            .catch((e: unknown) => toast({ tone: 'danger', title: errorOf(e).message }))
        }
      >
        Bật lại
      </Button>
    </div>
  );
}
