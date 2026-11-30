// GV2-05 Hồ sơ học sinh, đợt 1: nội dung tab Tổng quan, Chuyên cần, Lời nhắn. Chỉ đặt chữ từ dữ liệu máy chủ
// (app.teacher_student_profile, app.teacher_class_student_stats). Không có học phí, công nợ, liên hệ phụ huynh (R-GV-13).
import { Link } from 'react-router';
import { Table, Tag, type Column } from '../../ui/Data';
import { Alert, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { percentText, pointText, type StudentStat } from './studentStatText';
import { shortDate } from './classOverviewLogic';
import {
  absentOrLate,
  exportedMessages,
  sessionNumbers,
  sessionsWith,
} from './studentDashboardLogic';
import {
  criteriaText,
  homeworkText,
  sessionLabel,
  type ProfileSession,
} from './studentProfileLogic';

/** Số của em và của cả lớp trong khoảng đang lọc. `own` là null khi em không còn xếp lớp. */
export type RangeStats = {
  own: StudentStat | null;
  class: {
    attendance: StudentStat['attendance'];
    homework: StudentStat['homework'];
    review_avg: number | null;
  };
};

function StatCard({ label, value, note }: { label: string; value: string; note: string }) {
  return (
    <div
      role="group"
      aria-label={label}
      className="rounded-control border border-border bg-surface p-3"
    >
      <p className="text-caption text-fg-muted">{label}</p>
      <p className="tabular text-h3 font-semibold">{value}</p>
      <p className="text-caption text-fg-muted">{note}</p>
    </div>
  );
}

function attendanceNote(s: RangeStats): string {
  const a = s.own?.attendance;
  if (!a || a.total === 0) return 'Chưa có buổi nào được điểm danh';
  return `${a.present}/${a.total} buổi · vắng có phép vẫn tính là vắng · lớp ${percentText(s.class.attendance.rate)}`;
}

export function OverviewTab({
  stats,
  sessions,
}: {
  stats: RangeStats;
  sessions: ProfileSession[];
}) {
  const narrow = useMedia(NARROW_TABLE);
  const hw = stats.own?.homework;
  const review = stats.own?.review_avg ?? null;
  return (
    <div className="flex flex-col gap-4">
      <Alert tone="info">
        Giáo viên không thấy học phí, công nợ, số điện thoại hay thông tin liên hệ phụ huynh.
      </Alert>
      {stats.own === null && (
        <Alert tone="warning">
          Em không còn xếp lớp này nên không có số tổng hợp. Điểm danh từng buổi vẫn xem được.
        </Alert>
      )}
      <section aria-label="Tóm tắt" className="grid gap-2 sm:grid-cols-3">
        <StatCard
          label="Chuyên cần"
          value={percentText(stats.own?.attendance.rate ?? null)}
          note={attendanceNote(stats)}
        />
        <StatCard
          label="Điểm nhận xét TB"
          value={pointText(review)}
          note={
            review === null
              ? 'Chưa có nhận xét'
              : `thang 5 mức · lớp ${pointText(stats.class.review_avg)}`
          }
        />
        <StatCard
          label="Làm BTVN"
          value={percentText(hw?.rate ?? null)}
          note={
            !hw || hw.required === 0
              ? 'Chưa có bài đến hạn'
              : `${hw.done}/${hw.required} bài đến hạn (không tính Nộp sau) · điểm TB ${pointText(hw.avg_score)}`
          }
        />
      </section>
      {/* Giữ bảng theo buổi cho tới khi có tab Nhận xét, BTVN (đợt 2), để giáo viên không mất chỗ xem. */}
      <h2 className="text-h4">Theo buổi</h2>
      {sessions.length === 0 ? (
        <StateView kind="empty" title="Chưa có buổi nào trong khoảng này" headingLevel={2}>
          Điểm danh và điểm sẽ hiện sau buổi đầu tiên.
        </StateView>
      ) : narrow ? (
        <ul className="flex flex-col gap-2">
          {sessions.map((s) => (
            <li key={s.session_id} className="rounded-control border border-border bg-surface p-3">
              <p className="font-semibold">{sessionLabel(s)}</p>
              <p className="text-body">
                <Tag tone={s.attendance_code === null ? 'neutral' : 'info'}>
                  {s.attendance_name ?? 'Chưa điểm danh'}
                </Tag>
              </p>
              <p className="text-caption text-fg-muted">{criteriaText(s)}</p>
              <p className="text-caption text-fg-muted">{homeworkText(s.homework)}</p>
            </li>
          ))}
        </ul>
      ) : (
        <div className="overflow-x-auto rounded-control border border-border">
          <table aria-label="Theo buổi" className="w-full text-body">
            <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
              <tr>
                <th className="px-3 py-2">Buổi</th>
                <th className="px-3 py-2">Điểm danh</th>
                <th className="px-3 py-2">Điểm tiêu chí</th>
                <th className="px-3 py-2">BTVN</th>
              </tr>
            </thead>
            <tbody>
              {sessions.map((s) => (
                <tr key={s.session_id} className="border-t border-border">
                  <td className="px-3 py-2">{sessionLabel(s)}</td>
                  <td className="px-3 py-2">{s.attendance_name ?? 'Chưa điểm danh'}</td>
                  <td className="px-3 py-2">{criteriaText(s)}</td>
                  <td className="px-3 py-2">{homeworkText(s.homework)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

const COUNTED = [
  { code: 'DI_MUON', label: 'Đi muộn' },
  { code: 'VANG_CO_PHEP', label: 'Vắng có phép' },
  { code: 'VANG_KHONG_PHEP', label: 'Vắng không phép' },
];

const ABSENCE_COLUMNS: Column<ProfileSession>[] = [
  { key: 'session', header: 'Buổi', primary: true, cell: (s) => sessionLabel(s) },
  { key: 'status', header: 'Trạng thái', cell: (s) => s.attendance_name ?? '—' },
  {
    key: 'open',
    header: 'Xem buổi',
    cell: (s) => (
      <Link
        to={`/gv/buoi/${s.session_id}`}
        className="text-link underline"
        aria-label={`Xem ${sessionLabel(s)}`}
      >
        Xem buổi
      </Link>
    ),
  },
];

export function AttendanceTab({
  stats,
  sessions,
}: {
  stats: RangeStats;
  sessions: ProfileSession[];
}) {
  const oldestFirst = [...sessions].reverse();
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Số điểm danh" className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <StatCard
          label="Chuyên cần"
          value={percentText(stats.own?.attendance.rate ?? null)}
          note={attendanceNote(stats)}
        />
        {COUNTED.map((c) => {
          const list = sessionsWith(sessions, c.code);
          return (
            <StatCard
              key={c.code}
              label={c.label}
              value={`${list.length} buổi`}
              note={sessionNumbers(list)}
            />
          );
        })}
      </section>
      <h2 className="text-h4">Đi học từng buổi</h2>
      {oldestFirst.length === 0 ? (
        <p className="text-body text-fg-muted">Chưa có buổi nào trong khoảng này.</p>
      ) : (
        <ol aria-label="Đi học từng buổi" className="flex flex-wrap gap-2">
          {oldestFirst.map((s) => (
            <li
              key={s.session_id}
              className="rounded-control border border-border bg-surface px-2 py-1 text-center"
            >
              <p className="text-caption text-fg-muted">
                {s.session_no === null ? shortDate(s.session_date) : `B${s.session_no}`}
              </p>
              <p className="text-caption font-medium">{s.attendance_name ?? 'Chưa điểm danh'}</p>
            </li>
          ))}
        </ol>
      )}
      <h2 className="text-h4">Các buổi vắng và đi muộn</h2>
      <Table<ProfileSession>
        caption="Các buổi vắng và đi muộn"
        columns={ABSENCE_COLUMNS}
        rows={absentOrLate(sessions)}
        rowKey={(s) => s.session_id}
        rowLabel={sessionLabel}
        empty={
          <StateView kind="empty" title="Không có buổi vắng hay đi muộn" headingLevel={2}>
            Trong khoảng đang lọc.
          </StateView>
        }
      />
    </div>
  );
}

export function MessagesTab({ sessions }: { sessions: ProfileSession[] }) {
  const messages = exportedMessages(sessions);
  const latest = messages[0];
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Số lời nhắn" className="grid grid-cols-2 gap-2">
        <StatCard
          label="Lời nhắn đã xuất"
          value={`${messages.length} lần`}
          note={`trong ${sessions.length} buổi`}
        />
        <StatCard
          label="Lần gần nhất"
          value={latest ? shortDate(latest.session_date) : '—'}
          note={latest ? sessionLabel(latest) : 'Chưa xuất lần nào'}
        />
      </section>
      <h2 className="text-h4">Lịch sử lời nhắn cho phụ huynh</h2>
      <p className="text-caption text-fg-muted">
        Hệ thống chỉ ghi nhận việc xuất. Sửa lời nhắn sau khi xuất thì ở đây hiện bản mới.
      </p>
      {messages.length === 0 ? (
        <StateView kind="empty" title="Chưa có lời nhắn nào được xuất" headingLevel={2}>
          Lời nhắn hiện sau khi phiếu của em được xuất.
        </StateView>
      ) : (
        <ul className="flex flex-col gap-2">
          {messages.map((s) => (
            <li key={s.session_id} className="rounded-control border border-border bg-surface p-3">
              <p className="flex flex-wrap items-center gap-2">
                <span className="font-semibold">{sessionLabel(s)}</span>
                <Tag icon="download">Đã xuất báo cáo lớp</Tag>
              </p>
              <p className="text-body whitespace-pre-line">
                {s.parent_message?.trim() ? s.parent_message : 'Không có lời nhắn.'}
              </p>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
