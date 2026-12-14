// Bốn khối biểu đồ ở tab Tổng quan và khối đi học dùng chung với tab Chuyên cần (khung GV2-05_ho_so_dashboard, ho_so_rong).
import { formatScore, scaleTicks } from './homeworkScale';
import { CriteriaRadar, ChartBox, SessionChart } from './StudentCharts';
import {
  attendancePoints,
  commonMaxScore,
  examPoints,
  GROUPS,
  groupPoints,
  homeworkPoints,
} from './studentChartData';
import type { DashboardSession, StudentDashboard } from './studentDashboardData';
import { PHONE_TEXT } from './StudentStatCard';
import { useHomeworkScale } from './useHomeworkScale';

const REVIEW_TICKS = [1, 2, 3, 4, 5].map((v) => ({ value: v, label: String(v) })); // allow-number: thang 5 mức nhận xét

const Empty = ({ children }: { children: string }) => (
  <p className={`text-body text-fg-muted ${PHONE_TEXT}`}>{children}</p>
);

export function AttendanceChart({ sessions }: { sessions: DashboardSession[] }) {
  return (
    <ChartBox
      title="Đi học từng buổi"
      legend="Nét liền: em (đi học, kể cả đi muộn, là 100%; nghỉ là 0%). M: đi muộn · P: vắng có phép · K: vắng không phép. Nét đứt: tỷ lệ đi học của lớp buổi đó."
    >
      {sessions.some((s) => s.attendance_code !== null) ? (
        <SessionChart
          name="đi học từng buổi"
          points={attendancePoints(sessions)}
          min={0}
          max={100} // allow-number: phần trăm
          tone="success"
          ticks={[
            { value: 0, label: '0%' },
            { value: 100, label: '100%' }, // allow-number: phần trăm
          ]}
        />
      ) : (
        <Empty>Chưa có buổi nào. Mỗi buổi điểm danh sẽ thêm một chấm.</Empty>
      )}
    </ChartBox>
  );
}

export function ExamChart({ title, exams }: { title: string; exams: StudentDashboard['exams'] }) {
  const max = commonMaxScore(exams.rows);
  return (
    <ChartBox title={title} legend="Nét liền: điểm của em. Nét đứt: trung bình lớp.">
      {exams.rows.length === 0 ? (
        <Empty>Chưa có bài kiểm tra. Điểm hiện sau bài kiểm tra đầu tiên của lớp.</Empty>
      ) : max === null ? (
        <Empty>
          Các bài khác thang điểm nên không vẽ chung một trục. Xem từng bài ở danh sách.
        </Empty>
      ) : (
        <SessionChart
          name="điểm kiểm tra qua các bài"
          points={examPoints(exams.rows)}
          min={0}
          max={max}
          longLabels
          ticks={[0, max / 2, max].map((v) => ({ value: v, label: String(v) }))}
        />
      )}
    </ChartBox>
  );
}

export function OverviewCharts({ dashboard }: { dashboard: StudentDashboard }) {
  const { sessions, criteria } = dashboard;
  const reviewed = sessions.some((s) => Object.keys(s.groups.own).length > 0);
  const hasHomework = sessions.some((s) => s.homework?.status_code);
  // R-GV-11 (14/12/2026, mig 875): trục BTVN theo tham số Cài đặt, không viết cứng thang.
  const homeworkScale = useHomeworkScale();
  const scored = criteria.filter((c) => c.own_avg !== null);
  return (
    <div className="grid min-w-0 gap-3 lg:grid-cols-2">
      <ChartBox
        title="Ba nhóm tiêu chí nhận xét theo buổi"
        hint={homeworkScale ? `Thang ${formatScore(homeworkScale.max)} điểm` : ''}
        legend="Nét liền: điểm của em. Nét đứt: trung bình lớp."
      >
        {reviewed ? (
          GROUPS.map((g) => (
            <div key={g.code} className="min-w-0">
              <h3 className={`text-body font-semibold ${PHONE_TEXT}`}>{g.name}</h3>
              <SessionChart
                name={`nhóm ${g.name}`}
                points={groupPoints(sessions, g.code)}
                min={1}
                max={5} // allow-number: thang 5 mức nhận xét
                tone={g.tone}
                ticks={REVIEW_TICKS}
              />
            </div>
          ))
        ) : (
          <Empty>Chưa có dữ liệu. Sau buổi đầu tiên có nhận xét, xu hướng sẽ hiện ở đây.</Empty>
        )}
      </ChartBox>
      <ChartBox
        title={scored.length > 0 ? `${criteria.length} tiêu chí so với lớp` : 'Tiêu chí so với lớp'}
        hint="TB trong khoảng đã chọn"
        legend="Nét liền: điểm của em. Nét đứt: trung bình lớp. Tiêu chí chưa có điểm vẽ ở tâm, bảng ghi «—»."
      >
        {scored.length > 0 ? (
          <CriteriaRadar criteria={criteria} />
        ) : (
          <Empty>Chưa có dữ liệu. Cần ít nhất một buổi có nhận xét.</Empty>
        )}
      </ChartBox>
      <AttendanceChart sessions={sessions} />
      <ChartBox
        title="BTVN theo buổi"
        hint="Thang 5 mức"
        legend="Nét liền: điểm của em. Nét đứt: trung bình lớp. CX: làm chưa xong · ✕: không làm, không tính điểm · …: nộp sau, chưa có điểm · –: chưa có kết quả."
      >
        {hasHomework && homeworkScale ? (
          <SessionChart
            name="BTVN theo buổi"
            points={homeworkPoints(sessions)}
            min={0}
            max={homeworkScale.max}
            ticks={scaleTicks(homeworkScale.max)}
          />
        ) : (
          <Empty>Chưa có bài đến hạn. Điểm hiện sau khi thầy cô chấm bài đầu tiên.</Empty>
        )}
      </ChartBox>
      <ExamChart title="Điểm kiểm tra" exams={dashboard.exams} />
    </div>
  );
}
