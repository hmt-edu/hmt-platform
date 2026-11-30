// GV2-05 Hồ sơ học sinh, tab «Nhận xét»: bảng điểm từng tiêu chí qua các buổi và bảng nhận xét theo buổi. Chỉ đọc.
// Lời nhận xét của thầy cô chỉ hiện ở buổi em đã được xuất phiếu (R-GV-22, máy chủ quyết).
import { Link } from 'react-router';
import { StateView } from '../../ui/Feedback';
import type { CriterionAvg, DashboardSession } from './studentDashboardData';
import { sessionLabel, type ProfileSession } from './studentProfileLogic';
import { CAPTION, PHONE_TEXT } from './StudentStatCard';
import { pointText } from './studentStatText';
import { highlightText, reviewMatrix } from './studentTabsLogic';

const LOW = 2; // allow-number: ô tô đỏ nhạt từ mức này trở xuống (chỉ để hiển thị, theo khung)
const HIGH = 4; // allow-number: ô tô xanh nhạt từ mức này trở lên (chỉ để hiển thị, theo khung)
const cellClass = (score: number | null) =>
  score === null
    ? ''
    : score <= LOW
      ? 'bg-danger-subtle text-on-danger-subtle'
      : score >= HIGH
        ? 'bg-success-subtle text-on-success-subtle'
        : '';

const shortLabel = (s: ProfileSession) =>
  s.session_no === null ? sessionLabel(s).replace('Buổi · ', '') : `B${s.session_no}`;

export function ReviewTab({
  sessions,
  criteria,
  series,
  average,
}: {
  /** Buổi trong khoảng lọc, mới trước. */
  sessions: ProfileSession[];
  criteria: CriterionAvg[];
  series: DashboardSession[];
  /** Điểm TB nhận xét của em trong khoảng lọc (máy chủ tính). */
  average: number | null;
}) {
  const matrix = reviewMatrix(sessions, criteria);
  if (matrix.columns.length === 0)
    return (
      <StateView kind="empty" title="Chưa có điểm nhận xét" headingLevel={2}>
        Điểm hiện sau buổi đầu tiên em được nhận xét.
      </StateView>
    );
  const groupsOfSession = new Map(series.map((s) => [s.session_id, s.groups.own]));
  const newest = [...matrix.columns].reverse();
  const columns = matrix.columns.length + 2;
  const sticky = 'sticky left-0 bg-surface px-3 py-1 text-left';
  return (
    <div className="flex min-w-0 flex-col gap-3">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-h4">Điểm từng tiêu chí qua {matrix.columns.length} buổi có nhận xét</h2>
        <p className={CAPTION}>
          Ô đỏ nhạt: điểm {LOW} trở xuống. Ô xanh nhạt: điểm {HIGH} trở lên.
        </p>
      </div>
      <div
        className="focus-ring overflow-x-auto rounded-control border border-border bg-surface"
        tabIndex={0}
        role="group"
        aria-label="Bảng điểm tiêu chí, kéo ngang để xem thêm buổi"
      >
        <table aria-label="Điểm tiêu chí theo buổi" className={`w-full text-body ${PHONE_TEXT}`}>
          <thead className="text-caption text-fg-muted">
            <tr>
              <th scope="col" className={sticky}>
                Tiêu chí
              </th>
              {matrix.columns.map((c) => (
                <th key={c.session.session_id} scope="col" className="px-2 py-2">
                  <abbr title={sessionLabel(c.session)} className="no-underline">
                    {shortLabel(c.session)}
                  </abbr>
                </th>
              ))}
              <th scope="col" className="px-3 py-2">
                TB
              </th>
            </tr>
          </thead>
          {matrix.groups.map((g) => (
            <tbody key={g.title}>
              <tr className="border-t border-border bg-surface-subtle">
                <th colSpan={columns} scope="colgroup" className="px-3 py-1 text-left">
                  <span className="sticky left-3">{g.title}</span>
                </th>
              </tr>
              {g.rows.map((r) => (
                <tr key={r.name} className="border-t border-border">
                  <th scope="row" className={`${sticky} min-w-40 font-normal`}>
                    {r.name}
                  </th>
                  {r.cells.map((score, i) => (
                    <td
                      key={matrix.columns[i]?.session.session_id}
                      className={`tabular px-2 py-1 text-center ${cellClass(score)}`}
                    >
                      {score ?? '—'}
                    </td>
                  ))}
                  <td className="tabular px-3 py-1 text-center font-semibold">
                    {pointText(r.avg)}
                  </td>
                </tr>
              ))}
            </tbody>
          ))}
          <tfoot>
            <tr className="border-t border-border-strong font-semibold">
              <th scope="row" className={sticky}>
                Điểm TB buổi
              </th>
              {matrix.columns.map((c) => (
                <td key={c.session.session_id} className="tabular px-2 py-1 text-center">
                  {pointText(c.avg)}
                </td>
              ))}
              <td className="tabular px-3 py-1 text-center">{pointText(average)}</td>
            </tr>
          </tfoot>
        </table>
      </div>
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 className="text-h4">Nhận xét theo buổi</h2>
        <p className={CAPTION}>
          Buổi mới nhất ở trên. Lời nhận xét hiện sau khi xuất phiếu của em.
        </p>
      </div>
      <ul aria-label="Nhận xét theo buổi" className="flex flex-col gap-2">
        {newest.map(({ session, avg }) => (
          <li
            key={session.session_id}
            className="rounded-control border border-border bg-surface p-3"
          >
            <p className={`flex flex-wrap items-baseline gap-x-3 ${PHONE_TEXT}`}>
              <Link
                className="focus-ring tap font-semibold text-link underline max-md:inline-flex max-md:min-h-11 max-md:items-center"
                to={`/gv/buoi/${session.session_id}`}
              >
                {sessionLabel(session)}
              </Link>
              <span>
                Điểm TB <b className="tabular">{pointText(avg)}</b>
              </span>
              <span className="text-fg-muted">
                {highlightText(groupsOfSession.get(session.session_id))}
              </span>
            </p>
            <p className={`text-body whitespace-pre-line ${PHONE_TEXT}`}>
              {!session.exported_at
                ? 'Chưa xuất phiếu.'
                : session.parent_message?.trim() || 'Không có lời nhận xét.'}
            </p>
          </li>
        ))}
      </ul>
    </div>
  );
}
