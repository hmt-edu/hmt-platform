import { useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner } from '../../ui/Feedback';
import { Dialog } from '../../ui/Overlays';
import { cn } from '../../ui/cn';
import type { AttendanceSheet } from './attendanceLogic';
import type { SessionOverview } from './sessionContent';
import {
  buildMissing,
  buildOptional,
  doneItems,
  stampOf,
  unmarkedNames,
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
  const needSheet = open && overview.attendance_marked < overview.attendance_total;
  const sheet = useQuery({
    queryKey: ['gv-attendance', overview.session_id],
    enabled: needSheet,
    queryFn: () =>
      rpc<AttendanceSheet>(supabase, 'teacher_attendance_sheet', {
        p_session_id: overview.session_id,
      }),
    retry: false,
  });
  // GV09: hạn Đúng/Trễ từng mục (mig 832). Chỉ hiện cho mục đã xong; lỗi tải thì bỏ phần này, không chặn hộp.
  const deadlines = useQuery({
    queryKey: ['gv-item-deadlines', overview.session_id],
    enabled: open,
    retry: false,
    queryFn: () =>
      rpc<ItemDeadlines>(supabase, 'session_item_deadlines', { p_session_id: overview.session_id }),
  });
  const done = doneItems(deadlines.data);
  const names = sheet.data ? unmarkedNames(sheet.data.students) : null;
  const missing = buildMissing(overview, names, requiresReview);
  const optional = buildOptional(overview, requiresReview);
  const complete = missing.length === 0;
  const stamp = complete ? stampOf(overview, new Date()) : null;

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title="Kiểm và hoàn tất buổi"
      description={
        complete
          ? optional.length > 0
            ? 'Thầy cô đã làm đủ các việc bắt buộc của buổi.'
            : 'Thầy cô đã làm đủ các việc của buổi.'
          : 'Còn việc chưa xong. Làm xong từng mục rồi quay lại đây.'
      }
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
          {complete ? (
            <ButtonLink to="/gv" variant="primary">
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
          Kiểm tra các mục dưới đây trước khi hoàn tất buổi {overview.class_code}
          {overview.session_no !== null && ` · Buổi ${overview.session_no}`}.
        </Alert>
      )}
      {complete ? (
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
      ) : (
        <ItemList label="Việc còn thiếu" testId="gv09-missing" items={missing}>
          {(item) => (
            <>
              {item.key === 'attendance' && needSheet && sheet.isPending && <Spinner />}
              {item.key === 'attendance' && sheet.isError && (
                <Alert tone="warning" title="Chưa tải được tên em">
                  {errorOf(sheet.error).message}
                </Alert>
              )}
            </>
          )}
        </ItemList>
      )}
      {done.length > 0 && (
        <ul className="flex flex-col gap-2" aria-label="Việc đã xong" data-testid="gv09-done">
          {done.map((d) => (
            <li
              key={d.code}
              className="flex items-center justify-between gap-2 rounded-lg border border-border p-3"
            >
              <span className="text-body font-medium">{d.title}</span>
              {d.onTime !== null && (
                <span
                  className={cn(
                    'rounded-full px-2.5 py-0.5 text-caption font-semibold',
                    d.onTime
                      ? 'bg-success-subtle text-on-success-subtle'
                      : 'bg-warning-subtle text-on-warning-subtle',
                  )}
                  data-testid={`gv09-done-${d.code}`}
                  data-kind={d.onTime ? 'on-time' : 'late'}
                >
                  {d.onTime ? 'Đúng hạn' : 'Trễ hạn'}
                </span>
              )}
            </li>
          ))}
        </ul>
      )}
      {optional.length > 0 && (
        <div className="flex flex-col gap-2">
          <p className="text-body font-semibold">Không chặn hoàn tất</p>
          <p className="text-caption text-fg-muted">
            Chấm xong trước khi buổi Hoàn thành: buổi Hoàn thành rồi thì không chấm được nữa.
          </p>
          <ItemList label="Không chặn hoàn tất" testId="gv09-optional" items={optional} />
        </div>
      )}
    </Dialog>
  );
}

function ItemList({
  label,
  testId,
  items,
  children,
}: {
  label: string;
  testId: string;
  items: MissingItem[];
  /** Phần thêm trong từng mục (trạng thái tải tên em điểm danh). */
  children?: (item: MissingItem) => ReactNode;
}) {
  return (
    <ul className="flex flex-col gap-3" aria-label={label} data-testid={testId}>
      {items.map((item) => (
        <li key={item.key} className="flex flex-col gap-1 rounded-lg border border-border p-3">
          <div className="flex items-center gap-2">
            <div className="min-w-0 flex-1">
              <p className="text-body font-medium">{item.title}</p>
              <p className="text-caption text-fg-muted">{item.summary}</p>
            </div>
            {item.path && (
              <ButtonLink to={item.path} size="sm">
                Đi tới
              </ButtonLink>
            )}
          </div>
          {children?.(item)}
          {item.names.length > 0 && (
            <ul className="list-disc pl-5 text-body">
              {item.names.map((name) => (
                <li key={name}>{name}</li>
              ))}
              {item.more > 0 && <li>và {item.more} em nữa</li>}
            </ul>
          )}
        </li>
      ))}
    </ul>
  );
}
