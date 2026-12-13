// GV2-05 Chi tiết lớp, đầu trang (ảnh điện thoại GV2-05_dt_chi_tiet_lop): thẻ tên lớp, các thẻ số bấm được, khối «Thông tin lớp».
// Số do máy chủ tính (app.teacher_class_overview, app.teacher_class_student_stats). Số buổi đếm buổi Done, cùng cách với Danh sách lớp.
// Nhãn trạng thái lớp và ngày khai giảng đến từ migration 766.
import { formatDate } from '../../lib/format';
import { Tag } from '../../ui/Data';
import {
  classFacts,
  classSessionProgress,
  sessionToOpen,
  type ClassOverview,
} from './classOverviewLogic';
import { classTitle, slotPreview, slotSummary, stateTag } from './classesLogic';
import { percentText, pointText } from './classStudentsLogic';
import { ButtonLink, Button } from '../../ui/Button';
import { Icon, type IconName } from '../../ui/icons';
import { filterCount } from './ticketLogic';
import { useClassStudentStats } from './useClassStudentStats';
import { useClassTickets } from './useClassTickets';

const TILE =
  'focus-ring tap flex min-h-11 w-44 shrink-0 items-center gap-3 rounded-card border p-3 text-left lg:w-full';

/** Thẻ số của GV11: biểu tượng trong vòng trắng, nền màu nhạt theo từng số (canvas). */
function TileText({
  value,
  label,
  note,
  icon,
}: {
  value: string;
  label: string;
  note?: string;
  icon: IconName;
}) {
  return (
    <>
      <span className="flex size-10 shrink-0 items-center justify-center rounded-full bg-surface">
        <Icon name={icon} />
      </span>
      <span className="flex min-w-0 flex-col">
        <span className="text-caption text-fg-muted">{label}</span>
        <span className="tabular text-h2">{value}</span>
        {note && <span className="text-caption text-fg-muted">{note}</span>}
      </span>
    </>
  );
}

export function ClassHeader({
  overview: o,
  onOpenTab,
}: {
  overview: ClassOverview;
  onOpenTab: (tab: 'hoc-sinh' | 'btvn' | 'nhan-xet' | 'yeu-cau') => void;
}) {
  const stats = useClassStudentStats(o.class.id);
  const whole = stats.data?.class;
  // Phân hệ chưa bật hoặc lỗi thì không hiện thẻ số Yêu cầu; tab «Yêu cầu» báo rõ lý do.
  const tickets = useClassTickets(o.class.id).data;
  const facts = classFacts(o);
  const state = o.class.state ? stateTag(o.class.state) : null;
  const sessions = classSessionProgress(o);
  const schedule = slotPreview(o).join(' · '); // UX LH-1: gom thứ cùng giờ, tối đa 2 dòng
  const openId = sessionToOpen(o.sessions, new Date());
  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-col gap-3 rounded-control border border-border bg-surface p-4 lg:flex-row lg:items-start lg:justify-between">
        <div className="flex min-w-0 flex-col gap-2">
          <h1 className="text-h2">{classTitle(o.class) || o.class.code}</h1>
          <div className="flex flex-wrap gap-2">
            {state && (
              <Tag tone={state.tone} {...(state.icon ? { icon: state.icon } : {})}>
                {state.label}
              </Tag>
            )}
            <Tag>Buổi {sessions}</Tag>
          </div>
          {/* Hai dòng meta ngang (khung GV2-05, B2). Môn, khối đã nằm trong tên lớp (UX LH-3). */}
          <p className="text-body">
            {[
              o.class.branch_name,
              facts.rooms && `Phòng ${facts.rooms}`,
              schedule && `Lịch ${schedule}`,
            ]
              .filter(Boolean)
              .join(' · ')}
          </p>
          <p className="text-caption text-fg-muted">
            {[
              facts.teachers && `Giáo viên ${facts.teachers}`,
              facts.assistants && `Trợ giảng ${facts.assistants}`,
              o.class.code,
            ]
              .filter(Boolean)
              .join(' · ')}
          </p>
        </div>
        {/* Canvas GV11: «Mở buổi», «Tạo yêu cầu», «Xem yêu cầu của lớp». Hai nút sau chỉ có khi phân hệ Chăm sóc bật. */}
        <div className="flex flex-wrap gap-2">
          {openId && (
            <ButtonLink variant="primary" icon="calendar" to={`/gv/buoi/${openId}`}>
              Mở buổi
            </ButtonLink>
          )}
          {tickets && (
            <>
              <ButtonLink icon="send" to={`/gv/ho-tro/tao?class_id=${o.class.id}&tu=lop`}>
                Tạo yêu cầu
              </ButtonLink>
              <Button icon="arrowRight" onClick={() => onOpenTab('yeu-cau')}>
                Xem yêu cầu của lớp
              </Button>
            </>
          )}
        </div>
      </div>
      {/* Máy tính: các thẻ số chia đều hết bề ngang (B1); điện thoại cuộn ngang. */}
      <ul
        aria-label="Số liệu lớp"
        className="flex gap-2 overflow-x-auto p-1 lg:grid lg:auto-cols-fr lg:grid-flow-col"
      >
        <li className="flex">
          <button
            type="button"
            className={`${TILE} border-border bg-info-subtle`}
            onClick={() => onOpenTab('hoc-sinh')}
          >
            <TileText
              icon="customers"
              value={`${o.students.length} em`}
              label="Học sinh"
              note={`Chuyên cần ${percentText(whole?.attendance.rate ?? null)}`}
            />
          </button>
        </li>
        <li className="flex">
          <button
            type="button"
            className={`${TILE} border-border bg-success-subtle`}
            onClick={() => onOpenTab('hoc-sinh')}
          >
            <TileText
              icon="check"
              value={percentText(whole?.attendance.rate ?? null)}
              label="Chuyên cần"
              note="cả lớp"
            />
          </button>
        </li>
        <li className="flex">
          <button
            type="button"
            className={`${TILE} border-border bg-brand-50`}
            onClick={() => onOpenTab('btvn')}
          >
            <TileText
              icon="homework"
              value={percentText(whole?.homework.rate ?? null)}
              label="Bài tập về nhà"
              note="Hoàn thành cả lớp"
            />
          </button>
        </li>
        <li className="flex">
          <button
            type="button"
            className={`${TILE} border-border bg-warning-subtle`}
            onClick={() => onOpenTab('nhan-xet')}
          >
            <TileText
              icon="star"
              value={pointText(whole?.review_avg ?? null)}
              label="Nhận xét"
              note="Điểm TB nhận xét"
            />
          </button>
        </li>
        {tickets && (
          <li className="flex">
            <button
              type="button"
              className={`${TILE} border-border bg-danger-subtle`}
              onClick={() => onOpenTab('yeu-cau')}
            >
              <TileText
                icon="inbox"
                value={String(filterCount('DANG_MO', tickets.status_counts))}
                label="Yêu cầu hỗ trợ"
                note="Đang mở"
              />
            </button>
          </li>
        )}
      </ul>
    </div>
  );
}

export function ClassInfo({ overview: o }: { overview: ClassOverview }) {
  const facts = classFacts(o);
  const rows: [string, string | null][] = [
    ['Giáo trình', o.class.curriculum_ref],
    ['Lịch cố định', slotSummary(o).join(' · ') || 'Lớp chưa có lịch học cố định.'],
    // Phòng là phòng học của lịch cố định; cơ sở là dòng riêng (Chat 00:02 02/12, G1: trước đây lớp chưa có phòng hiện tên cơ sở).
    ['Phòng', facts.rooms || 'Chưa xếp phòng'],
    ['Cơ sở', o.class.branch_name],
    ['Khai giảng', o.class.start_date ? formatDate(o.class.start_date) : null],
    ['Giáo viên', facts.teachers],
    ['Trợ giảng', facts.assistants],
  ];
  return (
    <section aria-labelledby="gv11-thong-tin" className="flex flex-col gap-2">
      <h2 id="gv11-thong-tin" className="text-h4">
        Thông tin lớp
      </h2>
      <dl className="grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 rounded-control border border-border bg-surface p-3 text-body">
        {rows
          .filter(([, value]) => value)
          .map(([label, value]) => (
            <div key={label} className="contents">
              <dt className="text-fg-muted">{label}</dt>
              <dd>{value}</dd>
            </div>
          ))}
      </dl>
    </section>
  );
}
