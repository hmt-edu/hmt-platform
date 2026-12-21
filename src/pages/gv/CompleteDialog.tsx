import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { Dialog } from '../../ui/Overlays';
import { cn } from '../../ui/cn';
import { EXAM_FORM, type SessionOverview } from './sessionContent';
import {
  buildMissing,
  buildOptional,
  doneItems,
  stampOf,
  type ItemDeadlines,
  type MissingItem,
} from './sessionCompletion';

/**
 * GV-09 · Hoàn tất buổi: hộp thoại (máy tính) / tấm trượt dưới (điện thoại, do Dialog tự đổi). Liệt kê em còn thiếu theo từng việc,
 * mỗi việc có nút Đi tới; đủ hết thì hiện Đúng hạn / Trễ hạn. KHÔNG đổi tình trạng buổi (R-GV-08: Done do hệ thống).
 */
export function CompleteDialog({
  overview,
  unsaved = false,
  requiresReview = null,
  open,
  onOpenChange,
}: {
  overview: SessionOverview;
  /** Màn đang có thay đổi chưa bấm Lưu: danh sách việc thiếu tính theo bản đã lưu. */
  unsaved?: boolean;
  /** Tham số session_done_requires_review (cùng giá trị với dải «Còn thiếu» của trang); chưa đọc được thì null. */
  requiresReview?: boolean | null;
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const supabase = useDb();
  // GV09: hạn Đúng/Trễ từng mục (mig 832). Chỉ hiện cho mục đã xong; lỗi tải thì bỏ phần này, không chặn hộp.
  const deadlines = useQuery({
    queryKey: ['gv-item-deadlines', overview.session_id],
    enabled: open,
    retry: false,
    queryFn: () =>
      rpc<ItemDeadlines>(supabase, 'session_item_deadlines', { p_session_id: overview.session_id }),
  });
  const done = doneItems(deadlines.data, overview.review_form === EXAM_FORM);
  const missing = buildMissing(overview, null, requiresReview);
  const optional = buildOptional(overview, requiresReview);
  const complete = missing.length === 0;
  const stamp = complete ? stampOf(overview, new Date()) : null;
  const rows = buildRows(missing, optional, done);

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title="Kiểm và hoàn tất buổi"
      footer={
        <>
          <Button variant="secondary" onClick={() => onOpenChange(false)}>
            Đóng
          </Button>
          {/* Canvas GV09: «Còn N mục chưa xong» đứng cạnh nút; nút khoá tới khi đủ mục bắt buộc (Chat 15:03). */}
          {!complete && (
            <span className="mr-auto text-caption text-fg-muted sm:mr-0 sm:ml-auto">
              Còn {missing.length} mục chưa xong
            </span>
          )}
          {/* Chat 15:25 (anh OK 15:18): hoàn tất xong sang bước 6 «Gửi phụ huynh» thay vì về Trang chủ; điều kiện hoàn tất giữ nguyên. */}
          {complete ? (
            <ButtonLink to={`/gv/buoi/${overview.session_id}/gui-phu-huynh`} variant="primary">
              Hoàn tất buổi
            </ButtonLink>
          ) : (
            <Button variant="primary" disabled>
              Hoàn tất buổi
            </Button>
          )}
        </>
      }
    >
      {unsaved && (
        <Alert tone="warning" title="Còn thay đổi chưa lưu.">
          Việc còn thiếu tính theo bản đã lưu. Đóng hộp này và bấm Lưu để cập nhật.
        </Alert>
      )}
      {!complete && (
        <Alert tone="warning">
          Kiểm tra các mục dưới đây trước khi hoàn tất buổi{' '}
          {overview.class_name ?? overview.class_code}
          {overview.session_no !== null && ` · Buổi ${overview.session_no}`}.
        </Alert>
      )}
      {complete && (
        <div className="flex flex-col gap-2" data-testid="gv09-complete">
          {stamp ? (
            <p
              className="text-h4"
              data-testid="gv09-stamp"
              data-kind={stamp.kind === 'ON_TIME' ? 'on-time' : 'late'}
            >
              {stamp.text}
            </p>
          ) : (
            <p className="text-body">Buổi đã Hoàn thành.</p>
          )}
          <p className="text-caption text-fg-muted">
            Hệ thống tự chuyển buổi sang Hoàn thành. Màn này không đổi tình trạng buổi.
          </p>
        </div>
      )}
      {/* Canvas GV09 (artifact 14/12): MỘT danh sách bốn mục Điểm danh, Nội dung, Nhận xét, BTVN, mỗi mục một biểu tượng tròn. */}
      <ul className="flex flex-col gap-2" aria-label="Các mục của buổi" data-testid="gv09-items">
        {rows.map((row) => (
          <li
            key={row.key}
            data-state={row.state}
            className="flex items-center gap-3 rounded-lg border border-border p-3"
          >
            <span
              aria-hidden="true"
              className={cn(
                'flex size-8 shrink-0 items-center justify-center rounded-full',
                row.state === 'done'
                  ? 'bg-success-subtle text-on-success-subtle'
                  : 'bg-warning-subtle text-on-warning-subtle',
              )}
            >
              <Icon name={row.state === 'done' ? 'check' : 'clock'} />
            </span>
            <div className="min-w-0 flex-1">
              <p className="text-body font-medium">{row.title}</p>
              {row.summary && <p className="text-caption text-fg-muted">{row.summary}</p>}
            </div>
            {row.onTime !== null && (
              <span
                className={cn(
                  'rounded-full px-2.5 py-0.5 text-caption font-semibold',
                  row.onTime
                    ? 'bg-success-subtle text-on-success-subtle'
                    : 'bg-warning-subtle text-on-warning-subtle',
                )}
                data-testid={`gv09-done-${row.code}`}
                data-kind={row.onTime ? 'on-time' : 'late'}
              >
                {row.onTime ? 'Đúng hạn' : 'Trễ hạn'}
              </span>
            )}
            {row.path && (
              <ButtonLink to={row.path} size="sm" className="text-brand-700">
                Đi tới
              </ButtonLink>
            )}
          </li>
        ))}
      </ul>
    </Dialog>
  );
}

type Row = {
  key: string;
  code: string;
  title: string;
  summary: string | null;
  state: 'done' | 'todo';
  onTime: boolean | null;
  path: string | null;
};

const ORDER: { key: MissingItem['key']; code: string }[] = [
  { key: 'attendance', code: 'DIEM_DANH' },
  { key: 'content', code: 'NOI_DUNG' },
  { key: 'grading', code: 'NHAN_XET' },
  { key: 'homework', code: 'BTVN' },
];

/** Gom mục còn thiếu (chặn hoặc không chặn) và mục đã xong thành một danh sách theo thứ tự bốn việc; không liệt kê tên em. */
function buildRows(
  missing: MissingItem[],
  optional: MissingItem[],
  done: { code: string; title: string; onTime: boolean | null }[],
): Row[] {
  const rows: Row[] = [];
  for (const { key, code } of ORDER) {
    const todo = [...missing, ...optional].find((m) => m.key === key);
    const ok = done.find((d) => d.code === code);
    if (todo) {
      rows.push({
        key,
        code,
        title: todo.title,
        summary: todo.summary,
        state: 'todo',
        onTime: null,
        path: todo.path,
      });
    } else if (ok) {
      rows.push({
        key,
        code,
        title: ok.title,
        summary: null,
        state: 'done',
        onTime: ok.onTime,
        path: null,
      });
    }
  }
  const other = missing.find((m) => m.key === 'other');
  if (other) {
    rows.push({
      key: 'other',
      code: 'KHAC',
      title: other.title,
      summary: other.summary,
      state: 'todo',
      onTime: null,
      path: null,
    });
  }
  return rows;
}
