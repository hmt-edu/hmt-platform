// GV2-05 Hồ sơ học sinh, đợt 1: nội dung tab Tổng quan, Chuyên cần, Lời nhắn. Chỉ đặt chữ từ dữ liệu máy chủ
// (app.teacher_student_profile, app.teacher_class_student_stats). Không có học phí, công nợ, liên hệ phụ huynh (R-GV-13).
import { Tag, type TagTone } from '../../ui/Data';
import { ButtonLink } from '../../ui/Button';
import { Alert, StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { percentText, pointText, type StudentStat } from './studentStatText';
import { shortDate } from './classOverviewLogic';
import {
  absentOrLate,
  exportedMessages,
  sessionMap,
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

// D-30-12: điện thoại theo khuôn thẻ của tab Học sinh (số xếp hai cột, chữ từ 14px, nút cao từ 44px). Máy tính giữ cỡ chữ chung.
const PHONE_TEXT = 'max-md:text-[14px] max-md:leading-5';
const CAPTION = `text-caption text-fg-muted ${PHONE_TEXT}`;

function StatCard({
  label,
  value,
  note,
  wide = false,
}: {
  label: string;
  value: string;
  note: string;
  /** Điện thoại: thẻ lẻ cuối lưới hai cột thì chiếm cả hàng. */
  wide?: boolean;
}) {
  return (
    <div
      role="group"
      aria-label={label}
      className={`rounded-control border border-border bg-surface p-3 ${wide ? 'max-sm:col-span-2' : ''}`}
    >
      <p className={CAPTION}>{label}</p>
      <p className="tabular text-h3 font-semibold">{value}</p>
      <p className={CAPTION}>{note}</p>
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
      <Alert tone="info" className={PHONE_TEXT}>
        Giáo viên không thấy học phí, công nợ, số điện thoại hay thông tin liên hệ phụ huynh.
      </Alert>
      {stats.own === null && (
        <Alert tone="warning" className={PHONE_TEXT}>
          Em không còn xếp lớp này nên không có số tổng hợp. Điểm danh từng buổi vẫn xem được.
        </Alert>
      )}
      <section aria-label="Tóm tắt" className="grid grid-cols-2 gap-2 sm:grid-cols-3">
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
          wide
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
              <p className={`font-semibold ${PHONE_TEXT}`}>{sessionLabel(s)}</p>
              <p className="text-body">
                <Tag tone={s.attendance_code === null ? 'neutral' : 'info'}>
                  {s.attendance_name ?? 'Chưa điểm danh'}
                </Tag>
              </p>
              <p className={CAPTION}>{criteriaText(s)}</p>
              <p className={CAPTION}>{homeworkText(s.homework)}</p>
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

// Màu và chữ ngắn theo trạng thái điểm danh; luôn kèm chữ, không chỉ dùng màu.
const LOOKS: Record<string, { short: string; tone: TagTone; cell: string }> = {
  CO_MAT: { short: 'Có mặt', tone: 'success', cell: 'bg-success-subtle text-on-success-subtle' },
  DI_MUON: { short: 'Muộn', tone: 'warning', cell: 'bg-warning-subtle text-on-warning-subtle' },
  VANG_CO_PHEP: { short: 'Phép', tone: 'info', cell: 'bg-info-subtle text-on-info-subtle' },
  VANG_KHONG_PHEP: {
    short: 'K.phép',
    tone: 'danger',
    cell: 'bg-danger-subtle text-on-danger-subtle',
  },
};

export function AttendanceTab({
  stats,
  sessions,
  total,
}: {
  stats: RangeStats;
  sessions: ProfileSession[];
  /** Tổng số buổi của lớp, để vẽ các ô chưa học. */
  total: number | null;
}) {
  const cells = sessionMap(sessions, total);
  const absences = absentOrLate(sessions);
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
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-h4">Bản đồ {cells.length} buổi</h2>
        <p className={CAPTION}>Ô nét đứt: chưa học</p>
      </div>
      {cells.length === 0 ? (
        <p className={`text-body text-fg-muted ${PHONE_TEXT}`}>Chưa có buổi nào.</p>
      ) : (
        <ol aria-label="Bản đồ buổi học" className="grid grid-cols-6 gap-1 sm:grid-cols-10">
          {cells.map((c) => {
            const look = c.code === null ? undefined : LOOKS[c.code];
            return (
              <li
                key={c.no}
                className={`flex min-h-11 flex-col items-center justify-center rounded-control py-1 text-center whitespace-nowrap ${
                  c.studied
                    ? (look?.cell ?? 'bg-surface-subtle text-fg-label')
                    : 'border border-dashed border-border-strong text-fg-muted'
                }`}
              >
                <span className={`text-caption ${PHONE_TEXT}`}>B{c.no}</span>
                {c.studied && (
                  <span className={`text-caption font-semibold ${PHONE_TEXT}`}>
                    {look?.short ?? 'Chưa ĐD'}
                  </span>
                )}
              </li>
            );
          })}
        </ol>
      )}
      <h2 className="text-h4">Các buổi vắng và đi muộn</h2>
      {absences.length === 0 ? (
        <StateView kind="empty" title="Không có buổi vắng hay đi muộn" headingLevel={2}>
          Em đi học đúng giờ các buổi đã điểm danh.
        </StateView>
      ) : (
        <ul
          aria-label="Các buổi vắng và đi muộn"
          className="divide-y divide-border rounded-control border border-border bg-surface"
        >
          {absences.map((s) => (
            <li key={s.session_id} className="flex items-center justify-between gap-3 p-3">
              <div className="flex min-w-0 flex-col items-start gap-1">
                <p className={`font-semibold ${PHONE_TEXT}`}>{sessionLabel(s)}</p>
                <Tag tone={LOOKS[s.attendance_code ?? '']?.tone}>{s.attendance_name ?? '—'}</Tag>
              </div>
              <ButtonLink
                to={`/gv/buoi/${s.session_id}`}
                className={`shrink-0 max-md:min-h-11 ${PHONE_TEXT}`}
                aria-label={`Xem ${sessionLabel(s)}`}
              >
                Xem buổi
              </ButtonLink>
            </li>
          ))}
        </ul>
      )}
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
      <p className={CAPTION}>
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
                <span className={`font-semibold ${PHONE_TEXT}`}>{sessionLabel(s)}</span>
                <Tag icon="download">Đã xuất báo cáo lớp</Tag>
              </p>
              <p className={`text-body whitespace-pre-line ${PHONE_TEXT}`}>
                {s.parent_message?.trim() ? s.parent_message : 'Không có lời nhắn.'}
              </p>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
