// Thẻ số của Hồ sơ học sinh (GV2-05), dùng chung giữa các tab.
import { Tag, type TagTone } from '../../ui/Data';

// D-30-12: điện thoại theo khuôn thẻ của tab Học sinh (số xếp hai cột, chữ từ 14px, nút cao từ 44px). Máy tính giữ cỡ chữ chung.
export const PHONE_TEXT = 'max-md:text-[14px] max-md:leading-5';
export const CAPTION = `text-caption text-fg-muted ${PHONE_TEXT}`;

export function StatCard({
  label,
  value,
  note,
  tag,
}: {
  label: string;
  value: string;
  note: string;
  tag?: { text: string; tone: TagTone } | null;
}) {
  return (
    <div
      role="group"
      aria-label={label}
      className="rounded-control border border-border bg-surface p-3"
    >
      <p className={CAPTION}>{label}</p>
      <p className="tabular text-h3 font-semibold">{value}</p>
      {tag && <Tag tone={tag.tone}>{tag.text}</Tag>}
      <p className={CAPTION}>{note}</p>
    </div>
  );
}
