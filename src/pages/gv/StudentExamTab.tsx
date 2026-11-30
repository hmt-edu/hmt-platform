// GV2-05 Hồ sơ học sinh, tab «Bài kiểm tra»: thẻ số, phổ điểm của lớp ở bài gần nhất, danh sách bài. Chỉ đặt chữ từ
// app.teacher_student_dashboard. R-GV-13 (30/11): thấy thứ hạng của em trong lớp mình, không có tên hay điểm của em khác.
import { Table, Tag, type Column } from '../../ui/Data';
import { ButtonLink } from '../../ui/Button';
import { StateView } from '../../ui/Feedback';
import { shortDate } from './classOverviewLogic';
import {
  binLabel,
  diffTag,
  examNumber,
  examSummaryCard,
  noScoreText,
  partText,
  type ExamRow,
  type StudentExams,
} from './studentDashboardData';
import { PHONE_TEXT, StatCard } from './StudentStatCard';
import { ExamChart } from './StudentDashboardCharts';

const PARTS = [
  { key: 'memory', header: 'Nhận biết' },
  { key: 'understand', header: 'Thông hiểu' },
  { key: 'apply', header: 'Vận dụng' },
] as const;

function columns(rows: ExamRow[]): Column<ExamRow>[] {
  // Ba cột nhóm chỉ hiện khi có ít nhất một bài chấm theo 3 nhóm (khung GV2-05).
  const grouped = rows.some((r) => r.entry_mode === 'NHOM');
  return [
    {
      key: 'name',
      header: 'Bài kiểm tra',
      primary: true,
      cell: (r) => r.scope_text?.trim() || 'Bài kiểm tra',
    },
    {
      key: 'session',
      header: 'Buổi',
      cell: (r) =>
        `${r.session_no === null ? 'Buổi' : `B${r.session_no}`} · ${shortDate(r.session_date)}`,
    },
    ...(grouped
      ? PARTS.map((p) => ({
          key: p.key,
          header: p.header,
          numeric: true,
          cell: (r: ExamRow) => partText(r, p.key),
        }))
      : []),
    {
      key: 'total',
      header: 'Điểm',
      numeric: true,
      cell: (r) => (r.score ? `${examNumber(r.score.total)}/${r.max_score}` : noScoreText(r)),
    },
    { key: 'class', header: 'TB lớp', numeric: true, cell: (r) => examNumber(r.class_avg) },
    {
      key: 'diff',
      header: 'So với lớp',
      cell: (r) => {
        const t = diffTag(r.diff);
        return t ? <Tag tone={t.tone}>{t.text}</Tag> : '—';
      },
    },
    {
      key: 'rank',
      header: 'Xếp hạng',
      numeric: true,
      cell: (r) => (r.rank === null ? '—' : `${r.rank}/${r.graded_count}`),
    },
    {
      key: 'comment',
      header: 'Nhận xét',
      // Bảng cuộn ngang theo khung («Kéo ngang»); giữ cột nhận xét đủ rộng, không gãy từng chữ.
      className: 'sm:min-w-56',
      cell: (r) => r.comment?.trim() || '—',
    },
    {
      key: 'open',
      header: 'Xem buổi',
      cell: (r) => (
        <ButtonLink
          to={`/gv/buoi/${r.session_id}`}
          className={`max-md:min-h-11 ${PHONE_TEXT}`}
          aria-label={`Xem buổi kiểm tra ${shortDate(r.session_date)}`}
        >
          Xem buổi
        </ButtonLink>
      ),
    },
  ];
}

export function ExamTab({ exams }: { exams: StudentExams }) {
  if (exams.rows.length === 0)
    return (
      <StateView kind="empty" title="Chưa có bài kiểm tra" headingLevel={2}>
        Điểm hiện sau bài kiểm tra đầu tiên của lớp.
      </StateView>
    );
  const latest = [...exams.rows].reverse().find((r) => r.score !== null);
  const average = examSummaryCard(exams.summary);
  const dist = exams.distribution;
  const distRow = exams.rows.find((r) => r.session_id === dist?.session_id);
  return (
    <div className="flex flex-col gap-4">
      <section aria-label="Số bài kiểm tra" className="grid grid-cols-2 gap-2 sm:grid-cols-3">
        <StatCard label="Điểm kiểm tra TB" value={average.value} note={average.note} />
        <StatCard
          label="Bài gần nhất"
          value={latest?.score ? `${examNumber(latest.score.total)}/${latest.max_score}` : '—'}
          tag={diffTag(latest?.diff ?? null)}
          note={latest ? `Ngày ${shortDate(latest.session_date)} · so với lớp` : 'Chưa có điểm'}
        />
        <StatCard
          label="Xếp hạng bài gần nhất"
          value={latest && latest.rank !== null ? `${latest.rank}/${latest.graded_count}` : '—'}
          note="Trong các em có điểm của lớp"
        />
      </section>
      <ExamChart title="Điểm tổng qua các bài" exams={exams} />
      {dist && distRow && (
        <>
          <h2 className="text-h4">Phổ điểm của lớp · bài gần nhất</h2>
          <ul
            aria-label="Phổ điểm của lớp"
            className="divide-y divide-border rounded-control border border-border bg-surface"
          >
            {dist.bins.map((bin, i) => (
              <li
                key={binLabel(bin, distRow.max_score)}
                className={`flex items-center justify-between gap-3 px-3 py-2 text-body ${PHONE_TEXT}`}
              >
                <span>{binLabel(bin, distRow.max_score)}</span>
                <span className="tabular flex items-center gap-2">
                  {/* Số thứ tự khoảng của máy chủ bắt đầu từ 1. */}
                  {dist.own_bin === i + 1 && <Tag tone="brand">Em ở đây</Tag>}
                  {bin.count} em
                </span>
              </li>
            ))}
          </ul>
        </>
      )}
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-h4">Danh sách bài kiểm tra</h2>
        {/* Điện thoại hiện thẻ nên không cần gợi ý này. */}
        <p className="text-caption text-fg-muted max-sm:hidden">Kéo ngang</p>
      </div>
      <Table<ExamRow>
        caption="Danh sách bài kiểm tra"
        columns={columns(exams.rows)}
        rows={exams.rows}
        rowKey={(r) => r.session_id}
        rowLabel={(r) => r.scope_text ?? shortDate(r.session_date)}
        empty={null}
      />
      <p className={`text-caption text-fg-muted ${PHONE_TEXT}`}>
        Ba cột Nhận biết, Thông hiểu, Vận dụng chỉ có khi chấm theo 3 nhóm. Em vắng buổi kiểm tra
        thì bài đó không có điểm.
      </p>
    </div>
  );
}
