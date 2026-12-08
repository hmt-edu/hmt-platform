// Bảng học sinh của màn Buổi dạy (khung GV2-01), phần điểm danh. Một cây DOM cho cả hai cỡ: laptop mỗi em một dòng cao 56px,
// điện thoại mỗi em một thẻ với lưới bốn nút (khung GV2-01_dien_thoai).
import type { ReactNode } from 'react';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { cn } from '../../ui/cn';
import { AttendanceSegment } from './AttendanceSegment';
import {
  effectiveStatus,
  type AttendanceStatus,
  type AttendanceStudent,
  type Draft,
} from './attendanceLogic';
import { OpsStatusChip } from './OpsStatusChip';
import type { ReviewSummary } from './reviewSummary';

const ROW = 'lg:grid lg:min-h-14 lg:items-center lg:gap-3';
// Mỗi dòng là một lưới riêng nên cột không được tự co (`auto`): bề rộng cố định thì tiêu đề mới thẳng với dòng.
const COLUMNS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_4.5rem]';
const COLUMNS_REVIEW = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_4.5rem_minmax(9rem,20rem)_6rem]';
const COLUMNS_NO_OPS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem]';
const COLUMNS_REVIEW_NO_OPS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_minmax(9rem,20rem)_6rem]';

/**
 * Ô «Nhận xét» (anh Trường 08/12 23:21): chính ô là nút, ghi «Nhận xét» khi chưa chấm đủ, «Đã nhận xét» khi xong; bấm mở form nhận xét em đó.
 * Em chưa điểm danh hoặc vắng thì chỉ là chữ (không mở form). Chấm dở ghi thêm số tiêu chí dưới nút.
 */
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
  if (!summary.action) return <p className="text-body text-fg-muted">{summary.text}</p>;
  const label =
    summary.tone === 'done' ? 'Đã nhận xét' : summary.action === 'Xem' ? 'Xem' : 'Nhận xét';
  return (
    <div className="flex flex-col items-start gap-0.5">
      <Button
        size="sm"
        // Nút phụ: màn chỉ có một nút cam chính (B4).
        variant="secondary"
        aria-label={`${label}: ${studentName}`}
        className="max-lg:min-h-11"
        onClick={onOpen}
      >
        {label}
      </Button>
      {summary.tone === 'partial' && (
        <span className="text-caption text-on-warning-subtle">{summary.text}</span>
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
  /** Cột «Nhận xét» và nút mở màn Chấm nhận xét đúng em; buổi chưa có phiếu nhận xét thì không truyền. */
  review?: {
    summaryOf: (studentId: string) => ReviewSummary | null;
    onOpen: (studentId: string) => void;
    /** Cột «Xuất báo cáo» (Chat 08/12 23:50): nút «Xuất» phiếu nhận xét của em, khoá khi em chưa đủ nhận xét. */
    exportCell: (studentId: string, studentName: string) => ReactNode;
  };
}) {
  // Cột «Vận hành» chỉ hiện khi có em Vận hành ghi khác giáo viên, tính cả ô đang nháp (B6, anh duyệt 02/12; R-DD-05).
  const showOps = students.some((s) => {
    const mine = effectiveStatus(s, draft);
    return mine !== null && s.ops_status_code !== null && s.ops_status_code !== mine;
  });
  const columns = showOps
    ? review
      ? COLUMNS_REVIEW
      : COLUMNS
    : review
      ? COLUMNS_REVIEW_NO_OPS
      : COLUMNS_NO_OPS;
  return (
    <div>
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
        {showOps && <span>Vận hành</span>}
        {review && <span>Nhận xét</span>}
        {review && <span>Xuất báo cáo</span>}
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
              {showOps && (
                <p className="flex items-center gap-2">
                  <span className="text-caption text-fg-muted lg:hidden">Vận hành</span>
                  <OpsStatusChip
                    statuses={statuses}
                    opsCode={student.ops_status_code}
                    teacherCode={current}
                  />
                </p>
              )}
              {review && (
                <ReviewCellView
                  summary={review.summaryOf(student.student_id)}
                  studentName={student.full_name}
                  onOpen={() => review.onOpen(student.student_id)}
                />
              )}
              {review && review.exportCell(student.student_id, student.full_name)}
            </li>
          );
        })}
      </ul>
    </div>
  );
}
