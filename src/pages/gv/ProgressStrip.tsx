// Thẻ tiến độ của màn Buổi dạy (khung GV2-01, HMT_COMPONENT_SPEC mục 29): mỗi việc một ô.
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import type { ProgressCard, ProgressTone } from './sessionProgress';

const TONES: Record<ProgressTone, { text: string; icon: IconName | null }> = {
  success: { text: 'text-on-success-subtle', icon: 'check' },
  warning: { text: 'text-on-warning-subtle', icon: 'warning' },
  danger: { text: 'text-danger', icon: 'alert' },
  muted: { text: 'text-fg', icon: null },
};

export function ProgressStrip({
  cards,
  onSelect = {},
}: {
  cards: ProgressCard[];
  /** Ô nào có việc làm được ngay trên trang thì bấm được, đưa tới chỗ làm. */
  onSelect?: Partial<Record<ProgressCard['key'], () => void>>;
}) {
  return (
    <ul
      aria-label="Tiến độ buổi dạy"
      className="grid grid-cols-2 gap-px overflow-hidden rounded-lg border border-border bg-border lg:grid-flow-col lg:auto-cols-fr lg:grid-cols-none"
    >
      {cards.map((card) => {
        const tone = TONES[card.tone];
        const icon = card.icon ?? tone.icon;
        const select = onSelect[card.key];
        // Chỉ dùng <span> bên trong để đặt được trong <button>.
        const body = (
          <>
            <span className="text-caption font-semibold text-fg-muted">{card.label}</span>
            <span className={cn('flex items-center gap-1.5 text-h2 tabular-nums', tone.text)}>
              {icon && <Icon name={icon} className="shrink-0" />}
              {card.value}
            </span>
            <span className="text-caption text-fg-muted">{card.note}</span>
          </>
        );
        return (
          <li key={card.key} className="flex flex-col bg-surface max-lg:last:odd:col-span-2">
            {select ? (
              <button
                type="button"
                onClick={select}
                className="focus-ring flex grow flex-col items-start gap-1 p-4 text-left hover:bg-hover"
              >
                {body}
              </button>
            ) : (
              <div className="flex flex-col gap-1 p-4">{body}</div>
            )}
          </li>
        );
      })}
    </ul>
  );
}
