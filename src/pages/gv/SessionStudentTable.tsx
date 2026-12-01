// Bảng học sinh của màn Buổi dạy (khung GV2-01), phần điểm danh. Một cây DOM cho cả hai cỡ: laptop mỗi em một dòng cao 56px,
// điện thoại mỗi em một thẻ với lưới bốn nút (khung GV2-01_dien_thoai).
import { useId, useState } from 'react';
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
// Mỗi dòng là một lưới riêng nên cột không được tự co (`auto`): bề rộng cố định thì tiêu đề mới thẳng với dòng.
const COLUMNS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_4.5rem]';
const COLUMNS_REVIEW = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_4.5rem_minmax(9rem,20rem)]';
const COLUMNS_NO_OPS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem]';
const COLUMNS_REVIEW_NO_OPS = 'lg:grid-cols-[minmax(8rem,16rem)_20rem_minmax(9rem,20rem)]';

/** Chú giải bốn nút, gập sau nút «?» (B6); điện thoại không có vì mỗi nút đã có chữ. */
function Legend({ statuses }: { statuses: AttendanceStatus[] }) {
  const [open, setOpen] = useState(false);
  const id = useId();
  return (
    <div className="hidden items-start justify-end gap-3 border-b border-border px-4 py-1 lg:flex">
      <p
        id={id}
        hidden={!open}
        className="mr-auto flex flex-wrap items-center gap-x-4 gap-y-1 self-center text-caption text-fg-muted [&[hidden]]:hidden"
      >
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
        <span>Cột Vận hành chỉ hiện khi Vận hành ghi khác giáo viên (chỉ xem)</span>
      </p>
      <Button
        size="sm"
        aria-label="Chú giải điểm danh"
        aria-expanded={open}
        aria-controls={id}
        onClick={() => setOpen(!open)}
      >
        ?
      </Button>
    </div>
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
        <Button size="sm" aria-label={`${summary.action}: ${studentName}`} onClick={onOpen}>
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
        {showOps && <span>Vận hành</span>}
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
            </li>
          );
        })}
      </ul>
    </div>
  );
}
