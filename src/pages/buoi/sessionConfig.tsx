// Cấu hình hai màn danh sách cụm Buổi A cho khuôn K03: BUOI-01 Buổi học và BUOI-11 Học sinh vắng / chưa đến. Cột và chữ theo canvas BUOI01, BUOI11.
// Lọc, sắp xếp, phân trang làm ở máy chủ nên cấu hình không có hàm `test` chạy ở trình duyệt.

import { formatDate, formatDateWeekday, formatTime, formatWeekday } from '../../lib/format';
import { shortDateTime } from './classReportSection';
import type { AccessView } from '../../nav/access';
import { Tag, type TagTone } from '../../ui/Data';
import type { IconName } from '../../ui/icons';
import type { ListConfig } from '../../list/types';
import type { LeadCatalogs } from '../lead/useCatalogs';
import {
  PENDING_QUICK_GROUP,
  SESSION_LABEL_OPTIONS,
  deadlineLabel,
  sessionNoLabel,
} from './sessionLogic';
import type { AbsentRow, PendingRow, SessionRow } from './sessionTypes';
import { FromLink } from '../../layout/FromLink';

export const SESSION_SCREEN_CODE = 'BUOI-01';
export const ABSENT_SCREEN_CODE = 'BUOI-11';
/** Số cột hiện mặc định của BUOI-01 theo canvas GV2-08 (thêm «Hạn hoàn tất» khi #947 gộp). */
// Chat 11:52 25/12 (Q-195, soát khổ 1280/1440): 14 cột mặc định rộng 1680px, cả 1440 vẫn cuộn ngang; còn 9 cột, các cột tiến độ bật ở «Cột».
const SESSION_DEFAULT_COLUMNS = 9; // allow-number: giới hạn hiển thị mặc định, không phải số nghiệp vụ

const MUTED = <span className="text-fg-muted">—</span>;
const NO_TEACHER = <span className="text-fg-muted">Chưa phân công</span>;

const STATUS_TONE: Record<string, TagTone> = {
  NHAP: 'neutral',
  DA_CHOT: 'info',
  DONE: 'success',
  HUY_CO_PHI: 'warning',
  HUY_KHONG_PHI: 'neutral',
};
/** Nhãn buổi = biểu tượng + chữ + màu (BA Cổng GV mục 13). */
const LABEL_ICON = {
  info: 'info',
  warning: 'clock',
  danger: 'alert',
  success: 'check',
  neutral: 'info',
} as const;
/** Nhãn có biểu tượng riêng theo mã (B-30-07): «Đã xuất báo cáo lớp» trung tính, biểu tượng tải xuống. */
const LABEL_CODE_ICON: Partial<Record<string, IconName>> = { DA_XUAT_BAO_CAO_LOP: 'download' };
export const sessionLabelIcon = (code: string, tone: keyof typeof LABEL_ICON): IconName =>
  LABEL_CODE_ICON[code] ?? LABEL_ICON[tone];
export const sessionTone = (code: string): TagTone => STATUS_TONE[code] ?? 'neutral';

const branchField = (access: AccessView) =>
  access.seesAllBranches
    ? [
        {
          key: 'branch',
          label: 'Cơ sở',
          type: 'select' as const,
          ops: ['eq' as const],
          options: access.teachingBranches.map((b) => ({
            value: b.id,
            label: `${b.code} ${b.name}`,
          })),
        },
      ]
    : [];

// Cột tiến độ theo canvas GV2-08 (Danh sách buổi): «x/y» hoặc «—» khi chưa có dữ liệu. Số lấy từ app.session_progress.
function ratio(done: number | undefined, total: number | undefined) {
  if (done === undefined || total === undefined || total === 0) return MUTED;
  return `${done}/${total}`;
}

/** Có mặt: số em Có mặt hoặc Đi muộn trên số em trong buổi. */
export function presentCell(r: SessionRow) {
  // Soi UX Đào tạo vòng 2 dòng 144: buổi đã chốt danh sách mà không có em nào thì nói rõ, không để «—» như buổi chưa có số.
  if (
    r.progress?.attendance_total === 0 &&
    (r.status_code === 'DA_CHOT' || r.status_code === 'DONE')
  )
    return <span className="text-fg-muted">0 em</span>;
  return ratio(r.progress?.review_total, r.progress?.attendance_total);
}

/** Nhận xét: số em có mặt đã nhận xét đủ (buổi kiểm tra: đã chấm điểm) trên số em có mặt. */
export function reviewCell(r: SessionRow) {
  return ratio(r.progress?.review_done, r.progress?.review_total);
}

/** BTVN buổi trước: chỉ khi buổi trước có giao (R-GV-10); không áp dụng thì «—». */
export function homeworkCell(r: SessionRow) {
  if (r.progress?.homework_state !== 'CAN_CHAM') return MUTED;
  return ratio(r.progress.homework_done, r.progress.homework_total);
}

/** Đã xuất phiếu: phiếu từng em đã xuất trên số em có mặt; chỉ buổi Done (chưa Done thì «—»). */
export function exportedCell(r: SessionRow) {
  if (r.status_code !== 'DONE') return MUTED;
  return ratio(r.progress?.exported_done, r.progress?.exported_total);
}

/** Báo cáo lớp: một bản cho cả lớp, «Đã xuất hh:mm» hoặc «—» (GHI_CHU GV2 mục 5). */
export function classReportCell(r: SessionRow) {
  const at = r.progress?.class_report_exported_at;
  if (!at) return MUTED;
  return (
    <Tag tone="neutral" icon={sessionLabelIcon('DA_XUAT_BAO_CAO_LOP', 'neutral')}>
      Đã xuất {formatTime(at)}
    </Tag>
  );
}

export function buildSessionConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  withPending = true,
): ListConfig<SessionRow> {
  const statusOptions = catalogs
    .filterOptions('SESSION_STATUS')
    .filter((o) => o.value !== 'DA_THAY');
  return {
    screenCode: SESSION_SCREEN_CODE,
    title: 'Buổi học',
    searchPlaceholder: 'Tìm mã lớp…',
    columns: [
      {
        key: 'time',
        label: 'Giờ',
        locked: true,
        primary: true,
        // Soi UX Đào tạo dòng 45 (Chat 23:01): ghim Giờ, Ngày, (Môn khi bật), Lớp khi cuộn ngang; cột ghim phải liền nhau từ đầu.
        pinned: true,
        sortable: true,
        render: (r) => (
          // Soi UX BUOI-01 dòng 45: giờ, mã lớp không xuống dòng (bảng đã cuộn ngang trong khung), mỗi dòng thấp lại.
          <FromLink
            to={`/crm/buoi-hoc/${r.id}`}
            className="whitespace-nowrap font-medium text-link hover:underline"
          >
            {r.start_time}–{r.end_time}
          </FromLink>
        ),
      },
      // Soi UX Đào tạo dòng 49: ngày có thứ, không xuống dòng.
      {
        key: 'date',
        label: 'Ngày',
        pinned: true,
        render: (r) => (
          <span className="whitespace-nowrap">{formatDateWeekday(r.session_date)}</span>
        ),
      },
      {
        key: 'subject',
        label: 'Môn',
        pinned: true,
        defaultVisible: false,
        render: (r) => r.subject_name ?? MUTED,
      },
      // Soi UX BUOI-01 (dòng 48): ô Lớp mở lớp; ô Buổi mở buổi (ô Giờ vẫn mở buổi vì là tiêu đề thẻ trên điện thoại).
      {
        key: 'class',
        label: 'Lớp',
        pinned: true,
        render: (r) => (
          <FromLink
            to={`/crm/lop/${r.class_id}`}
            className="whitespace-nowrap text-link hover:underline"
          >
            {r.class_code}
          </FromLink>
        ),
      },
      { key: 'branch', label: 'Cơ sở', defaultVisible: false, render: (r) => r.branch_code },
      {
        key: 'no',
        label: 'Buổi',
        render: (r) => (
          <FromLink
            to={`/crm/buoi-hoc/${r.id}`}
            className="whitespace-nowrap text-link hover:underline"
          >
            {sessionNoLabel(r.session_no, r.type_name)}
          </FromLink>
        ),
      },
      { key: 'type', label: 'Loại', defaultVisible: false, render: (r) => r.type_name },
      // Soi UX Đào tạo vòng 2 dòng 137: trống để trắng (anh chốt 26/11); giáo viên trống thì nói rõ.
      {
        key: 'teacher',
        label: 'Giáo viên',
        // Dòng 45: tên giáo viên một dòng (bảng đã cuộn ngang), dòng không cao gấp đôi.
        render: (r) => <span className="whitespace-nowrap">{r.teacher_name ?? NO_TEACHER}</span>,
      },
      { key: 'room', label: 'Phòng', defaultVisible: false, render: (r) => r.room_name ?? '' },
      { key: 'present', label: 'Có mặt', numeric: true, render: (r) => presentCell(r) },
      {
        key: 'review',
        label: 'Nhận xét',
        numeric: true,
        defaultVisible: false,
        render: (r) => reviewCell(r),
      },
      {
        key: 'homework',
        label: 'BTVN',
        numeric: true,
        defaultVisible: false,
        render: (r) => homeworkCell(r),
      },
      {
        key: 'exported',
        label: 'Đã xuất phiếu',
        numeric: true,
        defaultVisible: false,
        render: (r) => exportedCell(r),
      },
      {
        key: 'class_report',
        label: 'Báo cáo lớp',
        defaultVisible: false,
        render: (r) => classReportCell(r),
      },
      {
        key: 'status',
        label: 'Tình trạng',
        render: (r) => (
          <Tag tone={sessionTone(r.status_code)} dot>
            {r.status_name}
          </Tag>
        ),
      },
      {
        key: 'labels',
        label: 'Nhãn',
        render: (r) => {
          // Canvas GV2-08: cột Nhãn hiện đủ nhãn, kể cả «Đã xuất báo cáo lớp» (trung tính).
          const shown = r.labels ?? [];
          if (shown.length === 0) return MUTED;
          return (
            <span className="flex flex-wrap gap-1">
              {shown.map((l) => (
                <Tag key={l.code} tone={l.tone} icon={sessionLabelIcon(l.code, l.tone)}>
                  {l.text}
                </Tag>
              ))}
            </span>
          );
        },
      },
      {
        key: 'complete_due',
        label: 'Hạn hoàn tất',
        render: (r) =>
          // Tester 24/12 (mig 1032): buổi «Không có em học» không có hạn hoàn tất; danh sách để «—» như chi tiết buổi.
          r.complete_due_at && !r.labels?.some((l) => l.code === 'KHONG_CO_EM') ? (
            // Soi UX Đào tạo dòng 49: «T3 01/12 05:15» (ngày giờ ngắn như khung GV2-08, thêm thứ, không xuống dòng).
            <span className="whitespace-nowrap">
              {formatWeekday(r.complete_due_at)} {shortDateTime(r.complete_due_at)}
            </span>
          ) : (
            MUTED
          ),
      },
      { key: 'note', label: 'Ghi chú', defaultVisible: false, render: (r) => r.note ?? MUTED },
      {
        key: 'open',
        label: 'Xử lý',
        defaultVisible: false,
        render: (r) => (
          <FromLink to={`/crm/buoi-hoc/${r.id}`} className="focus-ring text-link hover:underline">
            Mở
          </FromLink>
        ),
      },
    ],
    quickGroups: [
      ...(withPending ? [PENDING_QUICK_GROUP] : []),
      { key: 'status', label: 'Tình trạng', options: statusOptions },
      { key: 'labels', label: 'Nhãn', options: SESSION_LABEL_OPTIONS },
    ],
    filterFields: [
      { key: 'status', label: 'Tình trạng', type: 'multi', options: statusOptions },
      { key: 'labels', label: 'Nhãn', type: 'multi', options: SESSION_LABEL_OPTIONS },
      { key: 'session_date', label: 'Ngày học', type: 'date', ops: ['from', 'to'] },
      ...branchField(access),
    ],
    // Group By ở máy chủ (Kho #17, F65): giá trị đọc từ dòng chỉ để khoá nhóm, nhãn do máy chủ trả.
    groupFields: [
      { key: 'date', label: 'Ngày học', value: (r) => r.session_date },
      { key: 'class', label: 'Lớp', value: (r) => r.class_id },
      { key: 'branch', label: 'Cơ sở', value: (r) => r.branch_code },
      { key: 'teacher', label: 'Giáo viên', value: (r) => r.teacher_name ?? '' },
      { key: 'type', label: 'Loại buổi', value: (r) => r.type_code },
      { key: 'status', label: 'Tình trạng', value: (r) => r.status_code },
    ],
    dateFields: [{ key: 'session_date', label: 'Ngày học' }],
    views: ['list'],
    // Mặc định 9 cột (Chat 11:52 25/12, thay chốt 14:30 theo canvas GV2-08 13 cột): Giờ, Ngày, Lớp, Buổi, Giáo viên, Có mặt,
    // Tình trạng, Nhãn, Hạn hoàn tất. Phòng, Nhận xét, BTVN, Đã xuất phiếu, Báo cáo lớp, Môn, Cơ sở, Loại, Ghi chú, Xử lý bật ở «Cột».
    defaultMaxColumns: SESSION_DEFAULT_COLUMNS,
  };
}

const KIND_OPTIONS = [
  { value: 'VANG', label: 'Vắng' },
  { value: 'CHUA_DEN', label: 'Chưa đến' },
];

/** BUOI-11: mỗi dòng một em vắng hoặc chưa đến hôm nay; "Ghi lý do" mở hộp ghi lý do liên hệ, "Mở buổi" sang BUOI-03. */
export function buildAbsentConfig(
  access: AccessView,
  onReason: (row: AbsentRow) => void,
): ListConfig<AbsentRow> {
  return {
    screenCode: ABSENT_SCREEN_CODE,
    title: 'Học sinh vắng / chưa đến',
    searchPlaceholder: 'Tìm tên học sinh, mã lớp…',
    columns: [
      {
        key: 'student',
        label: 'Học sinh',
        locked: true,
        primary: true,
        render: (r) => r.student_name,
      },
      { key: 'subject', label: 'Môn', render: (r) => r.subject_name ?? MUTED },
      { key: 'class', label: 'Lớp', render: (r) => r.class_code },
      { key: 'session_date', label: 'Ngày học', render: (r) => formatDate(r.session_date) },
      { key: 'start_time', label: 'Giờ bắt đầu', render: (r) => r.start_time },
      {
        key: 'kind',
        label: 'Tình trạng',
        render: (r) => (
          <Tag tone={r.kind === 'VANG' ? 'danger' : 'warning'} dot>
            {r.kind === 'VANG' ? 'Vắng' : 'Chưa đến'}
          </Tag>
        ),
      },
      {
        key: 'reason',
        label: 'Lý do liên hệ',
        render: (r) => r.contact_reason_name ?? <span className="text-fg-muted">chưa ghi</span>,
      },
      {
        key: 'action',
        label: 'Xử lý',
        render: (r) => (
          <span className="flex flex-wrap gap-3">
            <button
              type="button"
              className="focus-ring text-link hover:underline"
              onClick={() => onReason(r)}
            >
              Ghi lý do
            </button>
            <FromLink
              to={`/crm/diem-danh/buoi/${r.session_id}`}
              className="focus-ring text-link hover:underline"
            >
              Mở buổi
            </FromLink>
          </span>
        ),
      },
    ],
    quickGroups: [{ key: 'kind', label: 'Tình trạng', options: KIND_OPTIONS }],
    filterFields: [
      { key: 'kind', label: 'Tình trạng', type: 'multi', options: KIND_OPTIONS },
      ...branchField(access),
    ],
    // Canvas BUOI11: nhóm Tình trạng (Vắng, Chưa tới); máy chủ đếm (migration 614).
    groupFields: [{ key: 'status', label: 'Tình trạng', value: (r) => r.kind }],
    dateFields: [],
    views: ['list'],
  };
}

const PENDING_KINDS = [
  { value: 'QUA_HAN', label: 'Quá hạn' },
  { value: 'CON_HAN', label: 'Còn hạn' },
];

/** BUOI-12: buổi Đã chốt đã kết thúc mà giáo viên chưa hoàn tất; "Nhắc GV" tạm mờ (cổng giáo viên chưa có hộp thông báo, Chat 11/11), "Mở buổi" sang BUOI-02. */
export function buildPendingConfig(access: AccessView, canRemind: boolean): ListConfig<PendingRow> {
  return {
    // Cùng mã màn với BUOI-01 để bộ lọc yêu thích dùng chung.
    screenCode: SESSION_SCREEN_CODE,
    title: 'Buổi học',
    searchPlaceholder: 'Tìm mã lớp…',
    columns: [
      {
        key: 'class',
        label: 'Lớp',
        locked: true,
        primary: true,
        render: (r) => r.class_code,
      },
      { key: 'subject', label: 'Môn', render: (r) => r.subject_name ?? MUTED },
      { key: 'no', label: 'Buổi', render: (r) => sessionNoLabel(r.session_no) },
      { key: 'date', label: 'Ngày học', render: (r) => formatDate(r.session_date) },
      { key: 'time', label: 'Giờ bắt đầu', render: (r) => r.start_time },
      { key: 'teacher', label: 'Giáo viên', render: (r) => r.teacher_name ?? MUTED },
      {
        key: 'deadline',
        label: 'Hạn hoàn tất',
        render: (r) => (
          <Tag tone={r.minutes_left < 0 ? 'danger' : 'warning'} dot>
            {deadlineLabel(r.minutes_left)}
          </Tag>
        ),
      },
      { key: 'reason', label: 'Lý do chưa hoàn tất', render: (r) => r.reason ?? MUTED },
      {
        key: 'action',
        label: 'Xử lý',
        render: (r) => (
          <span className="flex flex-wrap gap-3">
            {canRemind && (
              <span className="flex flex-col">
                <button
                  type="button"
                  disabled
                  aria-describedby="nhac-gv-ghi-chu"
                  className="focus-ring cursor-not-allowed text-left text-fg-muted opacity-60"
                >
                  Nhắc GV
                </button>
                <span id="nhac-gv-ghi-chu" className="text-caption text-fg-muted">
                  Giáo viên chưa có hộp thông báo, làm sau 17/11
                </span>
              </span>
            )}
            <FromLink to={`/crm/buoi-hoc/${r.id}`} className="focus-ring text-link hover:underline">
              Mở buổi
            </FromLink>
          </span>
        ),
      },
    ],
    quickGroups: [PENDING_QUICK_GROUP, { key: 'kind', label: 'Hạn', options: PENDING_KINDS }],
    filterFields: [
      { key: 'kind', label: 'Hạn', type: 'multi', options: PENDING_KINDS },
      ...branchField(access),
    ],
    // Canvas BUOI12: nhóm Giáo viên (khoá nhóm là mã giáo viên, máy chủ trả tên); máy chủ đếm (migration 614).
    groupFields: [{ key: 'teacher', label: 'Giáo viên', value: (r) => r.teacher_name ?? '' }],
    dateFields: [],
    views: ['list'],
  };
}
