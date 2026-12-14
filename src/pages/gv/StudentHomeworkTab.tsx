// GV2-05 Hồ sơ học sinh, tab «BTVN»: ba thẻ số, biểu đồ so với lớp và bảng từng buổi. Chỉ đọc.
// Tỷ lệ làm bài (R-GV-12), điểm TB do máy chủ tính; «Không làm» không phải điểm 0.
import { useState } from 'react';
import { Tag, type TagTone } from '../../ui/Data';
import { StateView } from '../../ui/Feedback';
import { NARROW_TABLE, useMedia } from '../../ui/useMedia';
import { ChartBox, SessionChart } from './StudentCharts';
import { homeworkPoints } from './studentChartData';
import { formatScore, scaleTicks } from './homeworkScale';
import { numbersText, type DashboardSession } from './studentDashboardData';
import type { RangeStats } from './StudentDashboardTabs';
import { sessionLabel } from './studentProfileLogic';
import { CAPTION, PHONE_TEXT, StatCard } from './StudentStatCard';
import { percentText, pointText } from './studentStatText';
import { useHomeworkScale } from './useHomeworkScale';
import {
  HOMEWORK_FILTERS,
  homeworkRows,
  missedHomework,
  type HomeworkFilter,
} from './studentTabsLogic';

const TONES: Record<string, TagTone> = {
  DA_CHAM: 'success',
  LAM_CHUA_XONG: 'warning',
  KHONG_LAM: 'danger',
  NOP_SAU: 'info',
};

const statusTag = (s: DashboardSession) => (
  <Tag tone={TONES[s.homework?.status_code ?? ''] ?? 'neutral'}>
    {s.homework?.status_name ?? 'Chưa có kết quả'}
  </Tag>
);

const scoreText = (s: DashboardSession) =>
  s.homework?.status_code === 'KHONG_LAM' ? '✕' : String(s.homework?.score ?? '—');

export function HomeworkTab({
  stats,
  sessions,
}: {
  /** Số toàn khoá của em và của lớp. */
  stats: RangeStats;
  /** Buổi cũ trước, như máy chủ trả. */
  sessions: DashboardSession[];
}) {
  const narrow = useMedia(NARROW_TABLE);
  // R-GV-11 (14/12/2026, mig 875): trục BTVN theo tham số Cài đặt, không viết cứng thang.
  const homeworkScale = useHomeworkScale();
  const [filter, setFilter] = useState<HomeworkFilter>('tat-ca');
  const own = stats.own?.homework;
  const missed = missedHomework(sessions);
  const rows = homeworkRows(sessions, filter);
  return (
    <div className="flex min-w-0 flex-col gap-4">
      <section aria-label="Số BTVN" className="grid grid-cols-2 gap-2 sm:grid-cols-3">
        <StatCard
          label="Làm BTVN"
          value={percentText(own?.rate ?? null)}
          note={
            !own || own.required === 0
              ? 'Chưa có bài đến hạn'
              : `${own.done}/${own.required} bài đến hạn (không tính Nộp sau) · lớp ${percentText(stats.class.homework.rate)}`
          }
        />
        <StatCard
          label="Điểm BTVN TB"
          value={pointText(own?.avg_score ?? null)}
          note={`chỉ bài Đã chấm và Làm chưa xong · lớp ${pointText(stats.class.homework.avg_score)}`}
        />
        <StatCard
          label="Không làm"
          value={`${missed.count} bài`}
          note={`${numbersText(missed.session_nos)} · không tính điểm`}
        />
      </section>
      <ChartBox
        title="Điểm BTVN theo buổi"
        hint={homeworkScale ? `Thang ${formatScore(homeworkScale.max)} điểm` : ''}
        legend="Nét liền: điểm của em. Nét đứt: trung bình lớp. CX: làm chưa xong · ✕: không làm, không tính điểm · …: nộp sau, chưa có điểm · –: chưa có kết quả."
      >
        {sessions.some((s) => s.homework?.status_code) && homeworkScale ? (
          <SessionChart
            name="điểm BTVN theo buổi"
            points={homeworkPoints(sessions)}
            min={0}
            max={homeworkScale.max}
            ticks={scaleTicks(homeworkScale.max)}
          />
        ) : (
          <p className={`text-body text-fg-muted ${PHONE_TEXT}`}>
            Chưa có bài đến hạn. Điểm hiện sau khi thầy cô chấm bài đầu tiên.
          </p>
        )}
      </ChartBox>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-h4">Chi tiết từng buổi</h2>
        <div role="group" aria-label="Lọc bài tập" className="flex flex-wrap gap-2">
          {HOMEWORK_FILTERS.map((f) => (
            <button
              key={f.key}
              type="button"
              aria-pressed={f.key === filter}
              onClick={() => setFilter(f.key)}
              className="focus-ring tap h-control rounded-full border border-border-strong bg-surface px-3 text-body whitespace-nowrap aria-pressed:border-brand-600 aria-pressed:bg-brand-100 aria-pressed:font-semibold aria-pressed:text-brand-800 max-md:h-11 max-md:text-[14px]"
            >
              {f.label}
            </button>
          ))}
        </div>
      </div>
      <p className={CAPTION}>✕ là không làm, không tính điểm.</p>
      {rows.length === 0 ? (
        <StateView kind="empty" title="Không có buổi nào theo bộ lọc này" headingLevel={2}>
          Chọn «Tất cả» để xem mọi buổi.
        </StateView>
      ) : narrow ? (
        <ul aria-label="Chi tiết từng buổi" className="flex flex-col gap-2">
          {rows.map((s) => (
            <li key={s.session_id} className="rounded-control border border-border bg-surface p-3">
              <p className={`font-semibold ${PHONE_TEXT}`}>{sessionLabel(s)}</p>
              <p>{statusTag(s)}</p>
              <p className={CAPTION}>
                Điểm {scoreText(s)} · TB lớp {pointText(s.homework?.class_avg ?? null)}
              </p>
            </li>
          ))}
        </ul>
      ) : (
        <div className="overflow-x-auto rounded-control border border-border bg-surface">
          <table aria-label="Chi tiết từng buổi" className="w-full text-body">
            <thead className="bg-surface-subtle text-left text-caption text-fg-muted">
              <tr>
                <th className="px-3 py-2">Buổi</th>
                <th className="px-3 py-2">Trạng thái</th>
                <th className="px-3 py-2">Điểm</th>
                <th className="px-3 py-2">TB lớp</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((s) => (
                <tr key={s.session_id} className="border-t border-border">
                  <td className="px-3 py-2">{sessionLabel(s)}</td>
                  <td className="px-3 py-2">{statusTag(s)}</td>
                  <td className="tabular px-3 py-2">{scoreText(s)}</td>
                  <td className="tabular px-3 py-2">{pointText(s.homework?.class_avg ?? null)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
