// Cấu hình màn Lớp (LOP-01, khuôn K03 danh sách): cột, lọc nhanh, điều kiện. Tìm, lọc, sắp xếp, phân trang ở máy chủ.
import { Link } from 'react-router';
import { formatDate } from '../../lib/format';
import type { ListConfig, ListState } from '../../list/types';
import { Code, Tag } from '../../ui/Data';
import { HintTip } from '../../ui/Overlays';
import { ORG_OPTIONS, organizationText } from './classForm';
import {
  classTypeGroupKey,
  MISSING_SCHEDULE,
  MISSING_TEACHER,
  OFF_QUICK_VALUE,
} from './classFilters';
import {
  classDisplayName,
  classSizeText,
  classTeacherText,
  WEEKDAY_LABEL,
  timeText,
} from './classLabels';
import { OPERATING_LABEL, type ClassRow } from './classTypes';
import { maCuDongPhu, maCuHienThi } from '../../lib/maCu';

/**
 * Lịch học ở danh sách Lớp (LOP-01, T13 «một ô một thông tin»): mỗi khung là một dòng, ba cột riêng Thứ, Giờ học, Phòng cùng thứ tự để các dòng thẳng hàng.
 * Giáo viên đã có cột riêng nên không ghép vào lịch. Khung chưa có phòng thì để trắng (anh chốt 26/11), giữ dòng để các cột thẳng hàng.
 */
export type ScheduleSlot = { day: string; time: string; room: string };
export function scheduleSlots(schedule: ClassRow['schedule']): ScheduleSlot[] {
  return [...schedule]
    .sort((x, y) => x.weekday - y.weekday || x.start_time.localeCompare(y.start_time))
    .map((s) => ({
      day: WEEKDAY_LABEL[s.weekday] ?? String(s.weekday),
      time: `${timeText(s.start_time)}–${timeText(s.end_time)}`,
      room: s.room_name ?? '\u00a0',
    }));
}

/**
 * Số khung hiện trong một ô lịch (Soi UX Đào tạo dòng 14, khung SOI2_LOP01_ds_thu_gon): lớp nhiều khung không làm dòng cao 7 hàng.
 * Quá số này thì hàng cuối cột Giờ học có nhãn «+N»; rê chuột hoặc Tab tới ô thì hiện đủ khung (SOI2_LOP01_ds_re_chuot).
 */
export const SLOT_LINES_SHOWN = 2; // allow-number: bố cục ô danh sách theo khung Design, không phải số nghiệp vụ

/** Một dòng đủ của khung giờ cho chú thích nổi: «T2 17:30–19:00», có phòng thì thêm «· Phòng». */
export function slotFullText(s: ScheduleSlot, withRoom = false): string {
  const room = s.room.trim();
  return withRoom && room ? `${s.day} ${s.time} · ${room}` : `${s.day} ${s.time}`;
}

/**
 * Ô lịch thu gọn: tối đa SLOT_LINES_SHOWN khung, cùng thứ tự (T2 → CN rồi theo giờ) giữa các cột Thứ, Giờ học, Phòng để thẳng hàng;
 * mỗi hàng cao cố định nên hai cột không lệch nhau. `more`: hiện «+N» ở hàng cuối; `focusable`: ô nhận Tab, không mang vai «nút» vì bấm không làm gì (soát chéo Code B 18:20) (chỉ cột Giờ học,
 * để mỗi lớp một điểm dừng bàn phím). Lớp không có lịch thì để trống.
 */
function slotLines(
  schedule: ClassRow['schedule'],
  pick: (s: ScheduleSlot) => string,
  { more = false, focusable = false, withRoom = false } = {},
) {
  const slots = scheduleSlots(schedule);
  if (slots.length === 0) return '';
  const shown = slots.slice(0, SLOT_LINES_SHOWN);
  const hidden = slots.length - shown.length;
  const lines = (
    <span className="flex flex-col">
      {shown.map((s, i) => (
        <span key={i} className="flex h-[22px] items-center gap-1.5 whitespace-nowrap">
          {pick(s)}
          {more && hidden > 0 && i === shown.length - 1 ? <Tag>+{hidden}</Tag> : null}
        </span>
      ))}
    </span>
  );
  if (hidden === 0) return lines;
  const full = slots.map((s) => slotFullText(s, withRoom));
  return (
    <HintTip
      trigger={
        <span
          className="focus-ring inline-flex rounded-tag"
          {...(focusable
            ? {
                tabIndex: 0,
                'aria-label': `Lịch học đủ ${slots.length} khung: ${full.join(', ')}`,
              }
            : {})}
        >
          {lines}
        </span>
      }
    >
      <span className="flex flex-col gap-0.5">
        {full.map((t, i) => (
          <span key={i} className="whitespace-nowrap">
            {t}
          </span>
        ))}
      </span>
    </HintTip>
  );
}

export const CLASS_SCREEN_CODE = 'LOP-01';

export const EMPTY_CLASS_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

export const classPath = (id: string) => `/crm/lop/${id}`;
export const editClassPath = (id: string) => `/crm/lop/${id}/sua`;
export const NEW_CLASS_PATH = '/crm/lop/tao';

type Option = { value: string; label: string };

const STATUS_TONE: Record<string, 'neutral' | 'info' | 'success' | 'warning' | 'danger'> = {
  NHAP: 'neutral',
  DA_TRINH: 'info',
  DA_XAC_NHAN: 'info',
  DA_DUYET: 'success',
  TU_CHOI: 'danger',
  DA_DONG: 'neutral',
  HUY: 'neutral',
};

/** Thứ trong tuần cho bộ lọc (1 = Thứ 2 … 7 = Chủ nhật, như class_slot.weekday). */
const WEEKDAY_OPTIONS: Option[] = Object.entries(WEEKDAY_LABEL).map(([value, label]) => ({
  value,
  label,
}));

export function buildClassConfig(opts: {
  branches: Option[];
  subjects: Option[];
  grades: Option[];
  types: Option[];
  statuses: Option[];
  /** Giáo viên, Phòng của cơ sở đang xem (mig 1016); chưa chọn cơ sở thì rỗng và hai ô lọc ẩn. */
  teachers?: Option[];
  rooms?: Option[];
  /** Số lớp có em lệch lịch (chip kèm số); chưa biết thì chip không có số. */
  offCount?: number | undefined;
}): ListConfig<ClassRow> {
  return {
    screenCode: CLASS_SCREEN_CODE,
    title: 'Lớp học', // Soi UX LOP-01 dòng 17: cùng tên mục menu
    searchPlaceholder: 'Tìm mã lớp hoặc mã cũ…',
    columns: [
      {
        key: 'code',
        label: 'Lớp',
        locked: true,
        primary: true,
        sortable: true,
        // Soi UX LOP-01 dòng 16 (khung SOI2_LOP01_danh_sach): tên hiển thị chung đậm ở trên, mã lớp ở dưới; cột vẫn sắp theo mã.
        render: (r) => (
          <span className="flex flex-col">
            <Link to={classPath(r.id)} className="font-semibold text-link hover:underline">
              {classDisplayName(r)}
            </Link>
            <Code>{r.code}</Code>
            {(r.group_name || maCuDongPhu(r.legacy_ref)) && (
              <span className="text-caption text-fg-muted">
                {[
                  r.group_name && `tên chung ${r.group_name}`,
                  // Soi UX Đào tạo vòng 2: mã cũ chỉ còn tiền tố «LR» thì không hiện (không mang thông tin).
                  maCuDongPhu(r.legacy_ref) && `mã cũ ${maCuDongPhu(r.legacy_ref)}`,
                ]
                  .filter(Boolean)
                  .join(' · ')}
              </span>
            )}
          </span>
        ),
      },
      {
        key: 'subject',
        label: 'Môn',
        sortable: true,
        render: (r) => r.subject_name ?? r.subject_code,
      },
      {
        key: 'grade',
        defaultVisible: false,
        label: 'Khối',
        render: (r) => r.grade_code.replace(/^K0?/, ''),
      },
      {
        key: 'type',
        defaultVisible: false,
        label: 'Phân loại',
        // Lớp riêng cũng chia Cơ bản/Nâng cao (mig 771, 775); lớp riêng chưa có cấp thì ghi Lớp riêng.
        render: (r) => r.private_type_name ?? r.class_type_name ?? r.class_type_code,
      },
      {
        key: 'org',
        defaultVisible: false,
        label: 'Hình thức tổ chức',
        render: (r) => organizationText(r.class_type_code),
      },
      { key: 'level', defaultVisible: false, label: 'Trình độ', render: (r) => r.level_name ?? '' },
      { key: 'branch', label: 'Cơ sở', sortable: true, render: (r) => r.branch_code },
      {
        key: 'weekday',
        label: 'Thứ',
        sortable: true,
        // Soi UX Đào tạo vòng 2 (Chat 08:37): lớp đã duyệt chưa có Time Table thì hiện nhãn, không để trống.
        render: (r) =>
          r.schedule.length === 0 && r.status_code === 'DA_DUYET' ? (
            <Tag tone="warning">Chưa có lịch</Tag>
          ) : (
            slotLines(r.schedule, (s) => s.day)
          ),
      },
      {
        key: 'time',
        label: 'Giờ học',
        sortable: true,
        render: (r) => slotLines(r.schedule, (s) => s.time, { more: true, focusable: true }),
      },
      {
        key: 'room',
        defaultVisible: false,
        label: 'Phòng',
        render: (r) => slotLines(r.schedule, (s) => s.room, { withRoom: true }),
      },
      {
        key: 'teacher',
        label: 'Giáo viên',
        sortable: true,
        // Soi UX Đào tạo dòng 134: lớp chưa có giáo viên (cả giáo viên dự kiến) ghi chữ mờ «Chưa phân công» như hồ sơ lớp.
        // Soi UX Đào tạo dòng 14 (khung SOI2_LOP01_ds_thu_gon): cột hẹp khoảng 130 px, tên dài cắt «…», rê chuột thấy đủ tên.
        render: (r) => {
          const name = classTeacherText(r.teacher_names, r.planned_teacher_name, '');
          if (!name) return <span className="text-fg-muted">Chưa phân công</span>;
          return (
            <span className="block max-w-[116px] truncate" title={name}>
              {name}
            </span>
          );
        },
      },
      {
        key: 'size',
        label: 'Sĩ số',
        numeric: true,
        sortable: true,
        render: (r) => classSizeText(r.enrolled, r.on_hold, r.max_students),
      },
      {
        key: 'off',
        label: 'Em lệch lịch',
        numeric: true,
        defaultVisible: false, // đã đủ DEFAULT_MAX_COLUMNS cột mặc định; chip «Lệch lịch» ở lọc nhanh là lối chính
        render: (r) => r.schedule_off_count ?? 0,
      },
      {
        key: 'start',
        defaultVisible: false,
        label: 'Bắt đầu',
        sortable: true,
        render: (r) => <span className="tabular">{formatDate(r.start_date)}</span>,
      },
      {
        key: 'status',
        label: 'Tình trạng duyệt',
        render: (r) => (
          <Tag tone={STATUS_TONE[r.status_code] ?? 'neutral'}>{r.status_name ?? r.status_code}</Tag>
        ),
      },
      {
        key: 'operating',
        defaultVisible: false,
        label: 'Vận hành',
        render: (r) => (r.operating_status ? OPERATING_LABEL[r.operating_status] : ''),
      },
      {
        key: 'legacy',
        label: 'Mã cũ',
        defaultVisible: false,
        render: (r) => maCuHienThi(r.legacy_ref) ?? '',
      },
      {
        key: 'seats',
        label: 'Còn chỗ',
        numeric: true,
        defaultVisible: false,
        render: (r) => (r.seats_left === null ? 'Không giới hạn' : r.seats_left),
      },
      { key: 'group', label: 'Nhóm lớp', defaultVisible: false, render: (r) => r.group_name ?? '' },
    ],
    quickGroups: [
      { key: 'status', label: 'Tình trạng duyệt', options: opts.statuses },
      {
        key: 'operating',
        label: 'Tình trạng vận hành',
        options: Object.entries(OPERATING_LABEL).map(([value, label]) => ({ value, label })),
      },
      {
        key: 'off',
        label: 'Lịch',
        options: [
          {
            value: OFF_QUICK_VALUE,
            // Soi UX LOP-01 dòng 7: nói rõ lệch gì.
            label:
              opts.offCount === undefined
                ? 'Có em lệch ngày vào lớp'
                : `Có em lệch ngày vào lớp ${opts.offCount}`,
            hint: 'Ngày vào lớp của em không trùng buổi nào của lớp (lịch lớp đổi sau khi xếp)',
          },
        ],
      },
      // Soi UX Đào tạo vòng 2 (Chat 08:37): lớp còn thiếu lịch, thiếu giáo viên để cơ sở xếp dần (mig 1021).
      {
        key: 'missing',
        label: 'Còn thiếu',
        options: [
          { value: MISSING_SCHEDULE, label: 'Chưa có lịch' },
          { value: MISSING_TEACHER, label: 'Chưa có giáo viên' },
        ],
      },
    ],
    filterFields: [
      { key: 'branch', label: 'Cơ sở', type: 'select', ops: ['eq'], options: opts.branches },
      { key: 'subject', label: 'Môn', type: 'select', ops: ['eq'], options: opts.subjects },
      { key: 'grade', label: 'Khối', type: 'select', ops: ['eq'], options: opts.grades },
      { key: 'type', label: 'Phân loại', type: 'select', ops: ['eq'], options: opts.types },
      { key: 'org', label: 'Hình thức tổ chức', type: 'select', ops: ['eq'], options: ORG_OPTIONS },
      // Soi UX Đào tạo dòng 6: lọc theo khung giờ đang dùng (mig 1016).
      ...(opts.teachers && opts.teachers.length > 0
        ? [
            {
              key: 'teacher',
              label: 'Giáo viên',
              type: 'select' as const,
              ops: ['eq' as const],
              options: opts.teachers,
            },
          ]
        : []),
      { key: 'weekday', label: 'Thứ', type: 'select', ops: ['eq'], options: WEEKDAY_OPTIONS },
      ...(opts.rooms && opts.rooms.length > 0
        ? [
            {
              key: 'room',
              label: 'Phòng',
              type: 'select' as const,
              ops: ['eq' as const],
              options: opts.rooms,
            },
          ]
        : []),
    ],
    groupFields: [
      { key: 'subject', label: 'Môn', value: (r) => r.subject_code },
      { key: 'grade', label: 'Khối', value: (r) => r.grade_code },
      { key: 'type', label: 'Phân loại', value: classTypeGroupKey },
      { key: 'branch', label: 'Cơ sở', value: (r) => r.branch_id },
      { key: 'status', label: 'Tình trạng duyệt', value: (r) => r.status_code },
      { key: 'operating', label: 'Vận hành', value: (r) => r.operating_status ?? '' },
    ],
    dateFields: [],
    views: ['list', 'kanban'],
  };
}
