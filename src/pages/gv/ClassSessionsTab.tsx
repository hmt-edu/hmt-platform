// GV2-05 Chi tiết lớp, tab «Buổi học» (canvas GV11 13/12): mọi buổi của lớp (app.teacher_class_overview, tối đa 100 buổi mới nhất);
// bấm một dòng: buổi Hoàn thành mở Điểm danh (chỉ xem), buổi Nháp / Đã chốt mở màn Buổi dạy («chưa đến giờ»). Không còn ngăn «Nhận xét ·
// Buổi n» của bản 02/12; xem nhận xét từng em ở màn Chấm nhận xét của buổi (R-GV-04, R-GV-02, R-GV-03 do máy chủ quyết).
import { Link, useNavigate } from 'react-router';
import { useFromState } from '../../layout/crumbTrail';
import { Table, Tag, type Column } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { sessionByOtherTeacher, sessionPath, type ClassOverview } from './classOverviewLogic';
import { deadlineLabel, fullDayText, labelIcon, sessionCrumb, statusTag } from './scheduleLogic';
import { hhmm } from './todayLogic';

type Session = ClassOverview['sessions'][number];

/** Chữ nút cuối dòng (artifact GV11): buổi Nháp «Xem», buổi Chốt lịch «Mở buổi», buổi Hoàn thành «Xem chi tiết». */
function actionText(status: string): string {
  if (status === 'DONE') return 'Xem chi tiết';
  return status === 'DA_CHOT' ? 'Mở buổi' : 'Xem';
}

export function ClassSessionsTab({
  sessions,
  room,
  progress,
}: {
  sessions: Session[];
  /** Phòng của lớp (từ khung giờ cố định), dùng khi buổi chưa có phòng riêng. */
  room?: string;
  /** «16 / 24»: số buổi đã học trên tổng, cùng cách đếm với đầu trang lớp. */
  progress?: string;
}) {
  const navigate = useNavigate();
  const from = useFromState();
  // V1 (Ra soát 13/12): buổi do giáo viên khác dạy không mở được (máy chủ cấm); cờ is_mine do máy chủ trả (mig 844).
  const byOther = sessionByOtherTeacher;
  const columns: Column<Session>[] = [
    {
      key: 'session',
      header: 'Buổi',
      primary: true,
      cell: (s) => (
        <span className="font-semibold">
          {s.session_no ? `Buổi ${s.session_no}` : (s.type_name ?? 'Buổi')}
        </span>
      ),
    },
    { key: 'date', header: 'Ngày', cell: (s) => fullDayText(s.session_date) },
    {
      key: 'time',
      header: 'Giờ',
      cell: (s) => `${hhmm(s.start_time)} – ${hhmm(s.end_time)}`,
    },
    { key: 'room', header: 'Phòng', cell: (s) => s.room_name ?? (room || '—') },
    {
      key: 'present',
      header: 'Có mặt',
      cell: (s) => (s.attendance ? `${s.attendance.present} / ${s.attendance.total}` : '—'),
    },
    {
      key: 'status',
      header: 'Trạng thái',
      cell: (s) => {
        const t = statusTag(s.status_code);
        // «Hoàn tất trễ hạn» của artifact: buổi đã đóng dấu trễ hạn đổi chữ trạng thái; số giờ trong nhãn đổi sang «287 giờ».
        const late = s.deadline?.text.startsWith('Trễ hạn');
        if (byOther(s)) return <Tag tone="neutral">Buổi do giáo viên khác dạy</Tag>;
        if (late && s.deadline)
          return (
            <Tag tone={s.deadline.tone} icon={labelIcon(s.deadline)}>
              {deadlineLabel(s.deadline.text)}
            </Tag>
          );
        return t ? (
          <Tag tone={t.tone} icon={t.icon}>
            {t.text}
          </Tag>
        ) : (
          '—'
        );
      },
    },
    {
      key: 'open',
      header: '',
      cell: (s) =>
        byOther(s) ? null : (
          <Link
            to={sessionPath(s)}
            state={from}
            aria-label={`Mở ${sessionCrumb(s)}`}
            className="focus-ring tap inline-flex min-h-11 items-center font-semibold text-brand-700 hover:underline sm:min-h-0"
          >
            {actionText(s.status_code)}
          </Link>
        ),
    },
  ];
  return (
    <section aria-labelledby="gv11-moi-buoi" className="flex flex-col gap-2">
      <h2 id="gv11-moi-buoi" className="sr-only">
        Mọi buổi của lớp
      </h2>
      <Table
        caption="Mọi buổi của lớp"
        columns={columns}
        rows={sessions}
        rowKey={(s) => s.id}
        rowLabel={sessionCrumb}
        onRowClick={(s) => {
          if (!byOther(s)) void navigate(sessionPath(s), { state: from });
        }}
        empty={
          <StateView kind="empty" title="Lớp chưa có buổi học" headingLevel={2}>
            Buổi học hiện ở đây khi lớp được xếp lịch.
          </StateView>
        }
      />
      {sessions.length > 0 && (
        <div className="flex flex-wrap items-center justify-between gap-2 text-body text-fg-muted">
          <span>{progress ? `Đã học ${progress.replace('/', ' / ')} buổi` : ''}</span>
          <span>Hiển thị {sessions.length} buổi gần nhất</span>
        </div>
      )}
    </section>
  );
}
