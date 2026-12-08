// Hai ô thống kê cùng cỡ dưới tiêu đề màn Nhận xét từng em (Chat chốt 08/12 23:50, thay bốn ô Đã đánh giá / Chưa đánh giá /
// Chưa đủ căn cứ / Không áp dụng): «Nhận xét · đã đủ x/y em», «BTVN buổi trước · đã chấm x/y em»; y = số em đi học buổi này.
import { ProgressBar } from '../../ui/Lms';

const PERCENT = 100; // allow-number: đổi tỉ lệ sang phần trăm cho thanh tiến độ

function StatCard({
  title,
  verb,
  value,
}: {
  title: string;
  verb: string;
  value: { done: number; total: number } | null;
}) {
  const text = value ? `${verb} ${value.done}/${value.total} em` : 'Buổi trước không giao BTVN';
  return (
    <div className="flex flex-col gap-1.5 rounded-lg border border-border bg-surface px-3 py-2">
      <p className="text-body">
        <span className="font-semibold">{title}</span> · {text}
      </p>
      {value && (
        <ProgressBar
          className="h-1.5"
          value={value.total > 0 ? (value.done / value.total) * PERCENT : 0}
          label={`${title}: ${text}`}
        />
      )}
    </div>
  );
}

export function ReviewStats({
  review,
  homework,
}: {
  review: { done: number; total: number };
  /** null: buổi trước không giao BTVN thì ô ghi rõ, không tính; undefined: chưa tải hoặc bản xem CRM, không hiện ô. */
  homework: { done: number; total: number } | null | undefined;
}) {
  return (
    <section aria-label="Tiến độ nhận xét và BTVN" className="grid gap-2 sm:grid-cols-2">
      <StatCard title="Nhận xét" verb="đã đủ" value={review} />
      {homework !== undefined && (
        <StatCard title="BTVN buổi trước" verb="đã chấm" value={homework} />
      )}
    </section>
  );
}
