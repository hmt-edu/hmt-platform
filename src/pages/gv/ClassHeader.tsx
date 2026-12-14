// GV2-05 Chi tiết lớp, đầu trang (ảnh điện thoại GV2-05_dt_chi_tiet_lop): thẻ tên lớp, các thẻ số bấm được, khối «Thông tin lớp».
// Số do máy chủ tính (app.teacher_class_overview, app.teacher_class_student_stats). Số buổi đếm buổi Done, cùng cách với Danh sách lớp.
// Nhãn trạng thái lớp và ngày khai giảng đến từ migration 766.
import type { ReactNode } from 'react';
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
import { ButtonLink } from '../../ui/Button';
import { Icon, type IconName } from '../../ui/icons';
import { GvAvatar } from '../../ui/GvAvatar';
import { GvStatCard } from '../../ui/GvStatCard';
import { REVIEW_SCORE_MAX } from './reviewChartLogic';
import { filterCount } from './ticketLogic';
import { useClassStudentStats } from './useClassStudentStats';
import { useClassTickets } from './useClassTickets';

/** Một dòng meta của đầu trang lớp: biểu tượng nhỏ rồi chữ. */
function Meta({ icon, children }: { icon: IconName; children: ReactNode }) {
  return (
    <span className="inline-flex items-center gap-1.5">
      <Icon name={icon} />
      {children}
    </span>
  );
}

/** Chữ tắt ô tròn đầu trang lớp (artifact «8A»): số khối, không có thì chữ đầu môn. */
function classBadge(c: { grade_name: string | null; subject_name: string | null }): string {
  const grade = /\d+/.exec(c.grade_name ?? '')?.[0];
  return grade ?? c.subject_name?.[0]?.toUpperCase() ?? '?';
}

/** Liên kết «Xem …» của thẻ số: mở tab tương ứng của chính màn này. */
const tabLink = (tab: 'hoc-sinh' | 'btvn' | 'nhan-xet') => `?tab=${tab}`;

export function ClassHeader({ overview: o }: { overview: ClassOverview }) {
  const stats = useClassStudentStats(o.class.id);
  const whole = stats.data?.class;
  // Phân hệ chưa bật hoặc lỗi thì không hiện thẻ số Yêu cầu; tab «Yêu cầu» báo rõ lý do.
  const tickets = useClassTickets(o.class.id).data;
  const facts = classFacts(o);
  const state = o.class.state ? stateTag(o.class.state) : null;
  const sessions = classSessionProgress(o);
  const schedule = slotPreview(o).join(' · '); // UX LH-1: gom thứ cùng giờ, tối đa 2 dòng
  const openId = sessionToOpen(o.sessions, new Date());
  // «Xem yêu cầu của lớp»: Hỗ trợ lọc sẵn theo lớp (canvas GV11 không có tab Yêu cầu).
  const requestsOfClass = `/gv/ho-tro?lop=${o.class.id}`;
  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-col gap-3 rounded-control border border-border bg-surface p-4 lg:flex-row lg:items-start lg:justify-between">
        <div className="flex min-w-0 items-start gap-3">
          <GvAvatar text={classBadge(o.class)} size="lg" />
          <div className="flex min-w-0 flex-col gap-2">
            {/* Artifact GV11: chip trạng thái ngay cạnh tên lớp; các dòng meta có biểu tượng đầu dòng. */}
            <div className="flex flex-wrap items-center gap-2">
              <h1 className="text-h2">{classTitle(o.class) || o.class.code}</h1>
              {state && (
                <Tag tone={state.tone} {...(state.icon ? { icon: state.icon } : {})}>
                  {state.label}
                </Tag>
              )}
            </div>
            <div className="flex flex-wrap gap-x-5 gap-y-1 text-body">
              {schedule && <Meta icon="calendar">{schedule}</Meta>}
              {(o.class.branch_name || facts.rooms) && (
                <Meta icon="location">
                  {[o.class.branch_name, facts.rooms && `Phòng ${facts.rooms}`]
                    .filter(Boolean)
                    .join(' · ')}
                </Meta>
              )}
            </div>
            <div className="flex flex-wrap gap-x-5 gap-y-1 text-body text-fg-muted">
              <Meta icon="file">{o.class.code}</Meta>
              <Meta icon="clock">Đã học {sessions.replace('/', ' / ')} buổi</Meta>
            </div>
            {(facts.teachers || facts.assistants) && (
              <p className="text-caption text-fg-muted">
                {[
                  facts.teachers && `Giáo viên ${facts.teachers}`,
                  facts.assistants && `Trợ giảng ${facts.assistants}`,
                ]
                  .filter(Boolean)
                  .join(' · ')}
              </p>
            )}
          </div>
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
              <ButtonLink icon="arrowRight" to={requestsOfClass}>
                Xem yêu cầu của lớp
              </ButtonLink>
            </>
          )}
        </div>
      </div>
      {/* Máy tính: các thẻ số chia đều hết bề ngang (B1); điện thoại cuộn ngang. */}
      <ul
        aria-label="Số liệu lớp"
        className="grid grid-cols-2 gap-3 lg:auto-cols-fr lg:grid-flow-col"
      >
        <li className="flex *:w-full">
          <GvStatCard
            iconSide="left"
            icon="customers"
            tone="info"
            value={`${o.students.length} em`}
            label="Số học sinh"
            link={{ to: tabLink('hoc-sinh'), text: 'Xem danh sách' }}
          />
        </li>
        <li className="flex *:w-full">
          <GvStatCard
            iconSide="left"
            icon="check"
            tone="success"
            value={percentText(whole?.attendance.rate ?? null)}
            label="Chuyên cần"
            link={{ to: tabLink('hoc-sinh'), text: 'Xem chi tiết' }}
          />
        </li>
        <li className="flex *:w-full">
          <GvStatCard
            iconSide="left"
            icon="homework"
            tone="brand"
            value={percentText(whole?.homework.rate ?? null)}
            label="BTVN hoàn thành"
            link={{ to: tabLink('btvn'), text: 'Xem chi tiết' }}
          />
        </li>
        <li className="flex *:w-full">
          <GvStatCard
            iconSide="left"
            icon="star"
            tone="warning"
            value={
              whole?.review_avg == null
                ? '—'
                : `${pointText(whole.review_avg)} / ${REVIEW_SCORE_MAX}`
            }
            label="Điểm nhận xét TB"
            link={{ to: tabLink('nhan-xet'), text: 'Xem chi tiết' }}
          />
        </li>
        {tickets && (
          <li className="flex *:w-full">
            <GvStatCard
              iconSide="left"
              icon="inbox"
              tone="danger"
              value={String(filterCount('DANG_MO', tickets.status_counts))}
              label="Yêu cầu hỗ trợ"
              note="đang mở"
              link={{ to: requestsOfClass, text: 'Xem yêu cầu' }}
            />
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
    <section aria-labelledby="gv11-thong-tin" className="flex h-full flex-col gap-2">
      <h2 id="gv11-thong-tin" className="text-h4">
        Thông tin lớp
      </h2>
      <dl className="grid flex-1 grid-cols-[max-content_1fr] content-start gap-x-4 gap-y-2 rounded-control border border-border bg-surface p-3 text-body">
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
