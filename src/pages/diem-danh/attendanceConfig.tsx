// Cấu hình khuôn K03 của màn «Điểm danh» (canvas «Đào tạo — menu và điểm danh», khung Main): cột, lọc nhanh (chọn nhiều là HOẶC), trường nhóm.
import { FromLink } from '../../layout/FromLink';
import { formatDate, formatDateTime } from '../../lib/format';
import type { ListConfig } from '../../list/types';
import { AttendanceStatusMark } from '../../ui/AttendanceStatus';
import { Tag } from '../../ui/Data';
import { cn } from '../../ui/cn';
import { isMismatch } from './attendanceLogic';
import { NoteCell, OpsCell, ReasonCell, VisibleNoteCell, type Option } from './AttendanceCells';
import type { BoardRow } from './attendanceTypes';

/**
 * Đủ cột, theo thứ tự anh Trường chốt 09:42 24/12 (thư Chat 09:43): Giờ · Lớp · Học sinh (ghim) | Phụ huynh · SĐT |
 * GV điểm danh · Lý do (GV) | Vận hành · Lệch | Lý do liên hệ · Ghi chú | Ghi chú gửi GV · Giáo viên · Phụ trách.
 * Khung K03 mặc định chỉ hiện 8 cột nên màn đặt sẵn cả danh sách. Bộ cột người dùng đã lưu (Favorites) giữ thứ tự của họ.
 */
export const COLUMN_KEYS = [
  'time',
  'class',
  'student',
  'parent',
  'teacher_status',
  'teacher_note',
  'ops',
  'mismatch',
  'reason',
  'note',
  'visible_note',
  'teacher',
  'cskh',
];

export const GROUP_LABELS: Record<string, string> = {
  cskh: 'Phụ trách',
  start_time: 'Giờ bắt đầu',
  class: 'Lớp',
  date: 'Ngày',
  teacher: 'Giáo viên',
};

/** Nhóm mặc định (anh Trường 24/12): Phụ trách › Giờ bắt đầu › Lớp. Máy chủ cũng lấy bộ này khi không gửi khoá group (mig 1079). */
export const DEFAULT_GROUP = ['cskh', 'start_time', 'class'];

/** Trường lọc (Filters) của màn: lọc ở máy chủ, xem attendanceFilters. */
export type AttendanceFilterOptions = {
  branches: Option[];
  classes: Option[];
  teachers: Option[];
  owners: Option[];
};

export function buildAttendanceConfig(options: {
  statuses: Option[];
  reasons: Option[];
  canEdit: boolean;
  filters: AttendanceFilterOptions;
  /** Trường đang nhóm (Group By): nhóm theo Lớp, Phụ trách thì bỏ cột đó (Soi UX dòng 65, anh Trường 24/12). */
  groupBy?: string[] | undefined;
  /** Khoảng ngày đang xem dài hơn một ngày: cột Giờ hiện thêm ngày dưới giờ (trừ khi đang nhóm theo Ngày). */
  multiDay?: boolean | undefined;
}): ListConfig<BoardRow> {
  const { statuses, reasons, canEdit, filters } = options;
  const byDate = options.groupBy?.includes('date') ?? false;
  const byClass = options.groupBy?.includes('class') ?? false;
  const byOwner = options.groupBy?.includes('cskh') ?? false;
  const showDate = (options.multiDay ?? false) && !byDate;
  const statusName = (code: string) => statuses.find((s) => s.value === code)?.label ?? code;
  const two = (main: React.ReactNode, sub: React.ReactNode) => (
    <span className="flex flex-col whitespace-nowrap">
      <span>{main}</span>
      <span className="text-caption text-fg-muted">{sub}</span>
    </span>
  );
  const select = (key: string, label: string, opts: Option[]) => ({
    key,
    label,
    type: 'select' as const,
    ops: ['eq' as const],
    options: opts,
  });
  return {
    screenCode: 'BUOI-11',
    title: 'Điểm danh',
    searchPlaceholder: 'Tìm học sinh, mã, lớp, phụ huynh, SĐT…',
    views: ['list'],
    // Khoảng ngày theo ngày học (máy chủ giới hạn số ngày một lần xem, tham số attendance_range_max_days).
    dateFields: [{ key: 'session_date', label: 'Ngày học' }],
    filterFields: [
      ...(filters.branches.length > 1 ? [select('branch', 'Cơ sở', filters.branches)] : []),
      select('class', 'Lớp', filters.classes),
      select('teacher', 'Giáo viên', filters.teachers),
      select('cskh', 'Phụ trách', filters.owners),
    ],
    quickGroups: [
      {
        key: 'quick',
        label: 'Lọc nhanh',
        options: [
          {
            value: 'CHUA_VAO_LOP',
            label: 'Chưa vào lớp',
            hint: 'buổi đã bắt đầu, còn vắng, đi muộn hoặc chưa ai điểm danh',
          },
          { value: 'VANG', label: 'Vắng' },
          { value: 'DI_MUON', label: 'Đi muộn' },
          { value: 'CHUA_DIEM_DANH', label: 'Chưa điểm danh' },
          { value: 'LECH', label: 'Lệch' },
        ],
      },
    ],
    groupFields: Object.entries(GROUP_LABELS).map(([key, label]) => ({
      key,
      label,
      // Nhóm ở máy chủ: giá trị nhóm đi theo dòng (k1, k2, k3), khung không tự nhóm.
      value: () => '',
    })),
    // Ba tầng (anh Trường 24/12; máy chủ chặn từ tầng thứ tư, HMT_NHOM_SAI).
    maxGroupLevels: 3, // allow-number: số tầng nhóm của màn, khớp app.attendance_board (mig 1079)
    columns: [
      {
        key: 'time',
        label: 'Giờ',
        locked: true,
        // Soi UX dòng 62: Giờ, Lớp, Học sinh ghim trái khi cuộn sang các cột bên phải. Luôn giữ (kể cả khi nhóm theo Giờ bắt đầu):
        // là liên kết vào buổi và có giờ kết thúc. Xem nhiều ngày thì ngày nằm dưới giờ.
        pinned: true,
        render: (r) => {
          const time = (
            <FromLink to={`/crm/buoi-hoc/${r.session_id}`} className="focus-ring text-link">
              {r.start_time}–{r.end_time}
            </FromLink>
          );
          return showDate ? (
            two(time, formatDate(r.session_date))
          ) : (
            <span className="whitespace-nowrap">{time}</span>
          );
        },
      },
      ...(byClass
        ? []
        : [
            {
              key: 'class',
              label: 'Lớp',
              locked: true,
              pinned: true,
              render: (r: BoardRow) =>
                two([r.subject_name, r.grade_code].filter(Boolean).join(' '), r.class_code),
            },
          ]),
      {
        key: 'student',
        label: 'Học sinh',
        locked: true,
        pinned: true,
        primary: true,
        render: (r) => two(r.student_name, r.student_code),
      },
      {
        key: 'parent',
        label: 'Phụ huynh · SĐT',
        render: (r) =>
          two(
            r.parent_name,
            r.parent_phone ? (
              <a href={`tel:${r.parent_phone}`} className="focus-ring tabular text-link">
                {r.parent_phone}
              </a>
            ) : (
              '—'
            ),
          ),
      },
      {
        key: 'teacher_status',
        label: 'GV điểm danh',
        render: (r) =>
          r.teacher_status_code
            ? two(
                <span title={statusName(r.teacher_status_code)}>
                  <AttendanceStatusMark
                    code={r.teacher_status_code}
                    name={statusName(r.teacher_status_code)}
                  />
                </span>,
                r.teacher_marked_at ? `tích lúc ${formatDateTime(r.teacher_marked_at)}` : '',
              )
            : 'Chưa điểm danh',
      },
      {
        // Lý do giáo viên chọn, dưới là ghi chú của giáo viên. Chỉ xem (R-DD-05, R-DD-08); dài thì cắt, rê chuột xem đủ. Cột Vận hành đứng cuối, ghim phải nên luôn thấy.
        key: 'teacher_note',
        label: 'Lý do (GV)',
        render: (r) =>
          r.teacher_reason_name || r.teacher_note ? (
            <span
              className="flex max-w-48 flex-col"
              title={[r.teacher_reason_name, r.teacher_note].filter(Boolean).join(': ')}
            >
              {r.teacher_reason_name && <span className="truncate">{r.teacher_reason_name}</span>}
              {r.teacher_note && (
                <span
                  className={cn('truncate', r.teacher_reason_name && 'text-caption text-fg-muted')}
                >
                  {r.teacher_note}
                </span>
              )}
            </span>
          ) : (
            '—'
          ),
      },
      {
        key: 'ops',
        label: 'Vận hành',
        // Đứng sau hai cột của giáo viên để so ngay (anh Trường 24/12), nhưng luôn thấy đủ Có, Muộn, Phép, Vắng ở 1280
        // (Tester 11:52, Chat 11:54): ghim 'always' dính phải dù đứng giữa, cuộn qua thì dính sau Giờ, Lớp, Học sinh.
        pinnedEnd: 'always',
        render: (r) => <OpsCell row={r} statuses={statuses} canEdit={canEdit} />,
      },
      {
        key: 'mismatch',
        label: 'Lệch',
        render: (r) => (isMismatch(r) ? <Tag tone="warning">Lệch</Tag> : '—'),
      },
      {
        key: 'reason',
        label: 'Lý do liên hệ',
        render: (r) => <ReasonCell row={r} reasons={reasons} canEdit={canEdit} />,
      },
      {
        key: 'note',
        label: 'Ghi chú',
        render: (r) => <NoteCell row={r} canEdit={canEdit} />,
      },
      {
        key: 'visible_note',
        label: 'Ghi chú gửi GV',
        render: (r) => <VisibleNoteCell row={r} canEdit={canEdit} />,
      },
      {
        key: 'teacher',
        label: 'Giáo viên',
        render: (r) => <span className="whitespace-nowrap">{r.teacher_name ?? '—'}</span>,
      },
      ...(byOwner
        ? []
        : [
            {
              key: 'cskh',
              label: 'Phụ trách',
              render: (r: BoardRow) => (
                <span className="whitespace-nowrap">{r.cskh_name ?? 'Chưa giao'}</span>
              ),
            },
          ]),
    ],
  };
}
