// Bảng học sinh của màn Buổi dạy (khung GV2-01), phần điểm danh. Một cây DOM cho cả hai cỡ: laptop mỗi em một dòng cao 56px,
// điện thoại mỗi em một thẻ với lưới bốn nút (khung GV2-01_dien_thoai).
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import { cn } from '../../ui/cn';
import { AttendanceSegment } from './AttendanceSegment';
import {
  effectiveStatus,
  type AttendanceStatus,
  type AttendanceStudent,
  type Draft,
} from './attendanceLogic';
import { attendanceLook } from './attendanceLook';
import { OpsStatusChip } from './OpsStatusChip';
import type { ReviewSummary } from './reviewSummary';

const ROW = 'lg:grid lg:min-h-14 lg:items-center lg:gap-3';
const COLUMNS = 'lg:grid-cols-[minmax(12rem,1fr)_auto_5rem]';
const COLUMNS_REVIEW = 'lg:grid-cols-[minmax(10rem,1fr)_auto_5rem_minmax(13rem,auto)]';

/** Chú giải bốn nút; điện thoại ẩn vì mỗi nút đã có chữ. */
function Legend({ statuses }: { statuses: AttendanceStatus[] }) {
  return (
    <p className="hidden flex-wrap items-center gap-x-4 gap-y-1 border-b border-border px-4 py-2 text-caption text-fg-muted lg:flex">
      <b>Chú giải</b>
      {statuses.map((status) => {
        const look = attendanceLook(status);
        return (
          <span key={status.code} className="inline-flex items-center gap-1">
            {look.icon && <Icon name={look.icon} />}
            {look.word} = {status.name}
          </span>
        );
      })}
      <span>Cột Vận hành: chỉ xem, đổi sang vàng khi khác giáo viên</span>
    </p>
  );
}

function ReviewCellView({
  summary,
  studentName,
  onOpen,
}: {
  summary: ReviewSummary | null;
  studentName: string;
  onOpen: () => void;
}) {
  if (!summary) return <p />;
  return (
    <div className="flex items-center justify-between gap-2">
      <p className="min-w-0">
        <span
          className={cn(
            'block text-body',
            summary.tone === 'done' && 'font-semibold',
            summary.tone === 'partial' && 'font-semibold text-on-warning-subtle',
            summary.tone === 'none' && 'text-fg-muted',
          )}
        >
          {summary.text}
        </span>
        {summary.note && <span className="block text-caption text-fg-muted">{summary.note}</span>}
      </p>
      {summary.action && (
        // Nút chữ: lối chính sang nhận xét là nút ở chân khối.
        <Button
          size="sm"
          variant="text"
          className="max-lg:min-h-11"
          aria-label={`${summary.action}: ${studentName}`}
          onClick={onOpen}
        >
          {summary.action}
        </Button>
      )}
    </div>
  );
}

export function SessionStudentTable({
  students,
  statuses,
  draft,
  disabled = false,
  onChoose,
  rowRef,
  review,
}: {
  students: AttendanceStudent[];
  statuses: AttendanceStatus[];
  draft: Draft;
  disabled?: boolean;
  onChoose: (student: AttendanceStudent, code: string | null) => void;
  /** Để nút «Nhảy tới» của dải Còn thiếu đưa tiêu điểm vào dòng của em. */
  rowRef?: (studentId: string, element: HTMLElement | null) => void;
  /** Cột «Nhận xét» và nút mở ngăn kéo; buổi chưa có phiếu nhận xét thì không truyền. */
  review?: {
    summaryOf: (studentId: string) => ReviewSummary | null;
    onOpen: (studentId: string) => void;
  };
}) {
  const columns = review ? COLUMNS_REVIEW : COLUMNS;
  return (
    <div>
      <Legend statuses={statuses} />
      <div
        aria-hidden="true"
        className={cn(
          'hidden border-b border-border bg-surface-subtle px-4 py-2 text-caption font-semibold text-fg-muted',
          ROW,
          columns,
        )}
      >
        <span>Học sinh</span>
        <span>Điểm danh</span>
        <span>Vận hành</span>
        {review && <span>Nhận xét</span>}
      </div>
      <ul aria-label="Danh sách em" className="flex flex-col gap-2 p-2 lg:gap-0 lg:p-0">
        {students.map((student, index) => {
          const current = effectiveStatus(student, draft);
          return (
            <li
              key={student.student_id}
              ref={(el) => rowRef?.(student.student_id, el)}
              tabIndex={-1}
              className={cn(
                'focus-ring flex flex-col gap-2 rounded-control border border-border bg-surface p-3',
                'lg:rounded-none lg:border-0 lg:border-b lg:px-4 lg:py-1',
                ROW,
                columns,
              )}
            >
              <p className="flex min-w-0 items-center gap-2">
                <span className="w-5 shrink-0 text-right text-caption text-fg-muted">
                  {index + 1}
                </span>
                <span className="font-semibold">{student.full_name}</span>
                {student.is_trial && <Tag>Học thử</Tag>}
              </p>
              <AttendanceSegment
                studentName={student.full_name}
                statuses={statuses}
                value={current}
                disabled={disabled}
                onChange={(code) => onChoose(student, code)}
              />
              <p className="flex items-center gap-2">
                <span className="text-caption text-fg-muted lg:hidden">Vận hành</span>
                <OpsStatusChip
                  statuses={statuses}
                  opsCode={student.ops_status_code}
                  teacherCode={current}
                />
              </p>
              {review && (
                <ReviewCellView
                  summary={review.summaryOf(student.student_id)}
                  studentName={student.full_name}
                  onOpen={() => review.onOpen(student.student_id)}
                />
              )}
            </li>
          );
        })}
      </ul>
    </div>
  );
}
