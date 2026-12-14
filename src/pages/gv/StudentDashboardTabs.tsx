// GV2-05 Hồ sơ học sinh, đợt 1: nội dung tab Tổng quan, Chuyên cần, Lời nhắn. Chỉ đặt chữ từ dữ liệu máy chủ
// (app.teacher_student_profile, app.teacher_class_student_stats, app.teacher_student_dashboard). Không có học phí, công nợ, liên hệ phụ huynh (R-GV-13).
import type { ReactNode } from 'react';
import { Tag, type TagTone } from '../../ui/Data';
import { ButtonLink } from '../../ui/Button';
import { Alert, StateView } from '../../ui/Feedback';
import { percentText, pointText, type StudentStat } from './studentStatText';
import { CAPTION, PHONE_TEXT, StatCard } from './StudentStatCard';
import { GvStatCard } from '../../ui/GvStatCard';
import { REVIEW_SCORE_MAX } from './reviewChartLogic';
import { AttendanceChart } from './StudentDashboardCharts';
import { shortDate } from './classOverviewLogic';
import { absentOrLate, sessionMap } from './studentDashboardLogic';
import { CriteriaCompareCard, RecentActivityCard } from './StudentOverviewExtras';
import {
  deltaTag,
  examSummaryCard,
  exporterText,
  numbersText,
  reviewChangeTag,
  type StudentDashboard,
} from './studentDashboardData';
import { sessionLabel, type ProfileSession } from './studentProfileLogic';

/** Số của em và của cả lớp trong khoảng đang lọc. `own` là null khi em không còn xếp lớp. */
export type RangeStats = {
  own: StudentStat | null;
  class: {
    attendance: StudentStat['attendance'];
    homework: StudentStat['homework'];
    review_avg: number | null;
  };
};

/** Thẻ «Vắng liên tiếp»: chuỗi máy chủ tính trên toàn khoá; nhãn «Cần chú ý» theo cờ máy chủ (ngưỡng là tham số cấu hình). */
function StreakCard({
  streak,
  flagged,
}: {
  streak: StudentDashboard['absent_streak'];
  flagged: boolean;
}) {
  return (
    <StatCard
      label="Vắng liên tiếp"
      value={`${streak.count} buổi`}
      tag={flagged ? { text: 'Cần chú ý', tone: 'warning' } : null}
      note={numbersText(streak.session_nos)}
    />
  );
}

const needsAttention = (s: RangeStats) =>
  s.own?.attention.some((a) => a.code === 'VANG_LIEN_TIEP') ?? false;

function attendanceNote(s: RangeStats): string {
  const a = s.own?.attendance;
  if (!a || a.total === 0) return 'Chưa có buổi nào được điểm danh';
  return `${a.present}/${a.total} buổi · vắng có phép vẫn tính là vắng · lớp ${percentText(s.class.attendance.rate)}`;
}

/**
 * Năm ô số tóm tắt của em (artifact GV13): đứng TRÊN hàng tab, hiện ở mọi tab. Số theo khoảng thời gian đang chọn.
 */
export function SummaryCards({
  stats,
  dashboard,
}: {
  stats: RangeStats;
  dashboard: StudentDashboard;
}) {
  const cmp = dashboard.compare ?? null;
  const hw = stats.own?.homework;
  const review = stats.own?.review_avg ?? null;
  const exam = examSummaryCard(dashboard.exams.summary);
  // Artifact GV13 (Ra soát 00:59): thẻ nền màu nhạt, biểu tượng tròn bên trái, MỘT dòng xu hướng «↑ 2%» (số liệu giữ nguyên).
  const trend = (tag: { text: string } | null | undefined) => tag?.text ?? null;
  const cards: { key: string; node: ReactNode }[] = [
    {
      key: 'attendance',
      node: (
        <GvStatCard
          iconSide="left"
          icon="check"
          tone="success"
          label="Chuyên cần"
          value={percentText(stats.own?.attendance.rate ?? null)}
          note={trend(
            cmp ? deltaTag(cmp.current.attendance_rate, cmp.prev.attendance_rate, 'PERCENT') : null,
          )}
        />
      ),
    },
    {
      key: 'review',
      node: (
        <GvStatCard
          iconSide="left"
          icon="star"
          tone="brand"
          label="Điểm nhận xét TB"
          value={review === null ? pointText(review) : `${pointText(review)} / ${REVIEW_SCORE_MAX}`}
          note={trend(
            (cmp ? deltaTag(cmp.current.review_avg, cmp.prev.review_avg, 'POINT') : null) ??
              reviewChangeTag(dashboard.review_change),
          )}
        />
      ),
    },
    {
      key: 'homework',
      node: (
        <GvStatCard
          iconSide="left"
          icon="homework"
          tone="info"
          label="Mức làm BTVN"
          value={percentText(hw?.rate ?? null)}
          note={trend(
            cmp ? deltaTag(cmp.current.homework_rate, cmp.prev.homework_rate, 'PERCENT') : null,
          )}
        />
      ),
    },
    {
      key: 'exam',
      node: (
        <GvStatCard
          iconSide="left"
          icon="file"
          tone="neutral"
          label="Điểm kiểm tra TB"
          value={exam.value}
        />
      ),
    },
    {
      key: 'streak',
      node: (
        <GvStatCard
          iconSide="left"
          icon="warning"
          tone="danger"
          label="Vắng liên tiếp"
          value={`${dashboard.absent_streak.count} buổi`}
          note={needsAttention(stats) ? 'Cần chú ý' : null}
        />
      ),
    },
  ];
  return (
    <ul aria-label="Tóm tắt" className="grid grid-cols-2 gap-3 sm:grid-cols-5">
      {cards.map((c) => (
        <li key={c.key} className="flex *:w-full">
          {c.node}
        </li>
      ))}
    </ul>
  );
}

export function OverviewTab({
  stats,
  classId,
  studentId,
  range,
}: {
  stats: RangeStats;
  classId: string;
  studentId: string;
  /** Khoảng đang lọc (null là không chặn), dùng cho khối «So sánh với lớp». */
  range: { from: string | null; to: string | null };
}) {
  return (
    <div className="flex flex-col gap-4">
      {stats.own === null && (
        <Alert tone="warning" className={PHONE_TEXT}>
          Em không còn xếp lớp này nên không có số tổng hợp. Điểm danh từng buổi vẫn xem được.
        </Alert>
      )}
      <div className="grid min-w-0 gap-3 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
        <CriteriaCompareCard
          classId={classId}
          studentId={studentId}
          from={range.from}
          to={range.to}
        />
        <RecentActivityCard
          classId={classId}
          studentId={studentId}
          seeAllTo={`/gv/lop/${classId}/hoc-sinh/${studentId}?tab=nhan-xet`}
        />
      </div>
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
  dashboard,
  sessions,
  total,
}: {
  stats: RangeStats;
  dashboard: StudentDashboard;
  sessions: ProfileSession[];
  /** Tổng số buổi của lớp, để vẽ các ô chưa học. */
  total: number | null;
}) {
  const cells = sessionMap(sessions, total);
  const absences = absentOrLate(sessions);
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Số điểm danh" className="grid grid-cols-2 gap-2 sm:grid-cols-5">
        <StatCard
          label="Chuyên cần"
          value={percentText(stats.own?.attendance.rate ?? null)}
          note={attendanceNote(stats)}
        />
        {COUNTED.map((c) => {
          const found = dashboard.attendance_counts[c.code];
          return (
            <StatCard
              key={c.code}
              label={c.label}
              value={`${found?.count ?? 0} buổi`}
              note={numbersText(found?.session_nos ?? [])}
            />
          );
        })}
        <StreakCard streak={dashboard.absent_streak} flagged={needsAttention(stats)} />
      </section>
      <AttendanceChart sessions={dashboard.sessions} />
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
                    {look?.short ?? 'Chưa điểm danh'}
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

export function MessagesTab({
  dashboard,
  sessionCount,
}: {
  dashboard: StudentDashboard;
  sessionCount: number;
}) {
  const messages = dashboard.messages;
  const latest = messages[0];
  const substitutes = messages.filter((m) => m.is_substitute);
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Số lời nhắn" className="grid grid-cols-2 gap-2 sm:grid-cols-3">
        <StatCard
          label="Lời nhắn đã xuất"
          value={`${messages.length} lần`}
          note={`trong ${sessionCount} buổi`}
        />
        <StatCard
          label="Lần gần nhất"
          value={latest ? shortDate(latest.session_date) : '—'}
          note={latest ? sessionLabel(latest) : 'Chưa xuất lần nào'}
        />
        <StatCard
          label="Xuất thay"
          value={`${substitutes.length} lần`}
          note={numbersText(
            substitutes.flatMap((m) => (m.session_no === null ? [] : [m.session_no])).reverse(),
          )}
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
          {messages.map((m) => (
            <li key={m.session_id} className="rounded-control border border-border bg-surface p-3">
              <p className="flex flex-wrap items-center gap-2">
                <span className={`font-semibold ${PHONE_TEXT}`}>{sessionLabel(m)}</span>
                <Tag icon="download">Đã xuất báo cáo lớp</Tag>
              </p>
              {exporterText(m) && <p className={CAPTION}>{exporterText(m)}</p>}
              <p className={`text-body whitespace-pre-line ${PHONE_TEXT}`}>
                {m.parent_message?.trim() ? m.parent_message : 'Không có lời nhắn.'}
              </p>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
