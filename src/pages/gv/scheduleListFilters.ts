// GV2-03_loc_mo_rong: cấu hình khuôn danh sách chung K03 cho Lịch dạy kiểu «Danh sách». Lọc và nhóm trên các buổi đã tải
// (tối đa một trang của máy chủ; thiếu thì màn đã cảnh báo). Lựa chọn của mỗi bộ lọc lấy từ chính các buổi đó.
// Giáo viên, Cơ sở, Hình thức, Loại lớp lấy từ trường máy chủ trả theo buổi (migration 788); Tiến độ việc, Hạn hoàn tất, Báo cáo lớp,
// Điểm danh khớp vận hành, Dạy thay là các trường riêng của buổi (migration 809, thay cho «Nhãn»).
import type { ColumnDef, GroupField, ListConfig, ListState, QuickGroup } from '../../list/types';
import { LIST_SCOPES, SCHEDULE_DATE_PRESETS, SCOPE_QUICK_KEY } from './scheduleListLogic';
import { statusTag, typeLabel } from './scheduleLogic';
import {
  classKindName,
  formatDayHeading,
  type MySession,
  type SessionField,
  type SessionFields,
} from './todayLogic';

type Value = { value: string; label: string };

const one = (value: string | null | undefined, label?: string): Value[] =>
  value ? [{ value, label: label ?? value }] : [];

const ROLE_NAMES: Record<MySession['my_role'], string> = {
  GIAO_VIEN: 'Giáo viên',
  TRO_GIANG: 'Trợ giảng',
};

type FieldKey = Exclude<keyof SessionFields, 'substitute'>;

/** Giá trị lọc, nhóm của một trường buổi (migration 809). «Còn thiếu: …» lọc chung một mục theo mã, chữ là phần trước dấu hai chấm. */
function field(s: MySession, key: FieldKey): Value[] {
  const f: SessionField | null | undefined = s.fields?.[key];
  return f ? one(f.code, f.text.split(':')[0]?.trim() ?? f.text) : [];
}

type Dimension = { key: string; label: string; of: (s: MySession) => Value[]; group?: boolean };

const DIMENSIONS: Dimension[] = [
  {
    key: 'date',
    label: 'Ngày',
    of: (s) => one(s.session_date, formatDayHeading(s.session_date)),
    group: true,
  },
  { key: 'subject', label: 'Môn học', of: (s) => one(s.subject_name), group: true },
  { key: 'class', label: 'Mã lớp', of: (s) => one(s.class_code), group: true },
  { key: 'teacher', label: 'Giáo viên', of: (s) => one(s.teacher_name), group: true },
  { key: 'branch', label: 'Cơ sở', of: (s) => one(s.branch_name), group: true },
  {
    key: 'delivery',
    label: 'Hình thức',
    of: (s) => one(s.delivery_mode_code, s.delivery_mode_name ?? undefined),
    group: true,
  },
  {
    key: 'kind',
    label: 'Loại lớp',
    of: (s) => one(classKindName(s) ?? undefined),
    group: true,
  },
  {
    key: 'deadline',
    label: 'Hạn hoàn tất',
    of: (s) => field(s, 'deadline'),
    group: true,
  },
  { key: 'room', label: 'Phòng', of: (s) => one(s.room_name?.trim()) },
  { key: 'type', label: 'Loại buổi', of: (s) => one(s.type_code, typeLabel(s)), group: true },
  {
    key: 'status',
    label: 'Trạng thái',
    of: (s) => one(s.status_code, statusTag(s.status_code)?.text ?? s.status_name ?? undefined),
    group: true,
  },
  { key: 'work', label: 'Tiến độ việc', of: (s) => field(s, 'work'), group: true },
  { key: 'report', label: 'Báo cáo lớp', of: (s) => field(s, 'class_report'), group: true },
  {
    key: 'match',
    label: 'Điểm danh khớp vận hành',
    of: (s) => field(s, 'attendance_match'),
    group: true,
  },
  {
    key: 'substitute',
    label: 'Dạy thay',
    of: (s) => (s.fields?.substitute ? one('CO', 'Có') : one('KHONG', 'Không')),
    group: true,
  },
  { key: 'role', label: 'Vai của tôi', of: (s) => one(s.my_role, ROLE_NAMES[s.my_role]) },
];

/** Các giá trị có trong những buổi đang tải, xếp theo mã; giá trị đang chọn mà không còn buổi nào vẫn giữ để bỏ được. */
function valuesOf(d: Dimension, rows: MySession[], picked: string[]): Value[] {
  const found = new Map<string, string>();
  for (const row of rows) for (const v of d.of(row)) found.set(v.value, v.label);
  for (const value of picked) if (!found.has(value)) found.set(value, value);
  return [...found]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([value, label]) => ({ value, label }));
}

/** Mã lưu bộ lọc yêu thích: DB chỉ nhận «CHỮ-SỐ» (khung GV2-03). */
export const SCHEDULE_SCREEN_CODE = 'GV-203';

export function scheduleListConfig(
  columns: ColumnDef<MySession>[],
  rows: MySession[],
  state: ListState,
): ListConfig<MySession> {
  // Góc nhìn nằm trong Filters (không còn hàng nút riêng): «Tuần này» là mặc định nên chỉ có hai lựa chọn. Máy chủ tải đúng
  // các buổi của góc nhìn, nên ở trình duyệt không lọc thêm (test luôn đúng).
  const scopeGroup: QuickGroup<MySession> = {
    key: SCOPE_QUICK_KEY,
    label: 'Góc nhìn',
    options: LIST_SCOPES.filter((x) => x.value !== 'tuan').map((x) => ({
      value: x.value,
      label: x.label,
      test: () => true,
    })),
  };
  const dimensionGroups: QuickGroup<MySession>[] = DIMENSIONS.map((d) => ({
    key: d.key,
    label: d.label,
    options: valuesOf(d, rows, state.quick[d.key] ?? []).map((v) => ({
      ...v,
      test: (s: MySession) => d.of(s).some((x) => x.value === v.value),
    })),
  })).filter((g) => g.options.length > 0);
  const quickGroups = [scopeGroup, ...dimensionGroups];
  const groupFields: GroupField<MySession>[] = DIMENSIONS.filter((d) => d.group).map((d) => {
    const names = new Map(valuesOf(d, rows, []).map((v) => [v.value, v.label]));
    return {
      key: d.key,
      label: d.label,
      // Buổi có nhiều nhãn thì vào nhóm của nhãn đầu (máy chủ xếp nhãn gấp trước).
      value: (s) => d.of(s)[0]?.value ?? '',
      valueLabel: (value) => names.get(value) ?? value,
    };
  });
  return {
    screenCode: SCHEDULE_SCREEN_CODE,
    // Màn ẩn tiêu đề của khuôn (đã có «Lịch dạy» phía trên); chữ này là tên của bảng.
    title: 'Danh sách buổi dạy',
    // Chữ theo artifact S02a (Ra soát 20:55 16/12). Lưu ý: ô tìm hiện chỉ khớp tên lớp, mã lớp (buổi tải về chưa có tên học sinh).
    searchPlaceholder: 'Tìm lớp, mã lớp, học sinh…',
    columns,
    defaultMaxColumns: columns.length,
    quickGroups,
    filterFields: [],
    groupFields,
    // Khoảng ngày (K03, cùng ô «Thời gian» như CRM): lọc theo ngày học trên các buổi đã tải. Lấy giữa trưa giờ Việt Nam để không lệch mốc ngày.
    dateFields: [
      {
        key: 'session_date',
        label: 'Ngày học',
        get: (s) => new Date(`${s.session_date}T12:00:00+07:00`),
      },
    ],
    views: ['list'],
    datePresets: SCHEDULE_DATE_PRESETS,
    maxGroupLevels: groupFields.length,
  };
}

export function scheduleSearchText(s: MySession): string {
  return `${s.subject_name ?? ''} ${s.class_code}`;
}
