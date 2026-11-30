// Hồ sơ học sinh (GV2-05), tab Nhận xét và BTVN: hàm thuần xếp số liệu máy chủ thành bảng. Điểm TB từng tiêu chí và điểm nhóm
// là của máy chủ (app.teacher_student_dashboard); điểm TB buổi là trung bình các ô đang hiện của buổi đó.
import { GROUPS } from './studentChartData';
import type { CriterionAvg, DashboardSession, GroupCode } from './studentDashboardData';
import type { ProfileSession } from './studentProfileLogic';

export const GROUP_TITLES: Record<GroupCode, string> = {
  THAI_DO: 'Thái độ',
  TIEP_THU: 'Tiếp thu kiến thức',
  VAN_DUNG: 'Năng lực vận dụng',
};
const OTHER_TITLE = 'Tiêu chí khác';

const scoreOf = (s: ProfileSession, name: string): number | null => {
  const c = s.criteria.find((x) => x.name === name);
  return c && c.state === 'DA_DANH_GIA' ? c.score : null;
};

const mean = (values: number[]) =>
  values.length === 0 ? null : values.reduce((a, b) => a + b, 0) / values.length;

export type MatrixRow = { name: string; cells: (number | null)[]; avg: number | null };
export type ReviewMatrix = {
  /** Buổi em có điểm, cũ trước. */
  columns: { session: ProfileSession; avg: number | null }[];
  groups: { title: string; rows: MatrixRow[] }[];
};

/** `sessions` mới trước như máy chủ trả. Tiêu chí đã đổi tên ở buổi cũ vẫn hiện thành dòng riêng, không bỏ điểm. */
export function reviewMatrix(sessions: ProfileSession[], criteria: CriterionAvg[]): ReviewMatrix {
  const scored = sessions
    .filter((s) => s.criteria.some((c) => c.state === 'DA_DANH_GIA' && c.score !== null))
    .reverse();
  const row = (name: string, avg: number | null): MatrixRow => ({
    name,
    cells: scored.map((s) => scoreOf(s, name)),
    avg,
  });
  const known = new Set(criteria.map((c) => c.name));
  const groups = GROUPS.map((g) => ({
    title: GROUP_TITLES[g.code],
    rows: criteria.filter((c) => c.group_code === g.code).map((c) => row(c.name, c.own_avg)),
  }));
  const extra = [...new Set(scored.flatMap((s) => s.criteria.map((c) => c.name)))].filter(
    (name) => !known.has(name),
  );
  groups.push({ title: OTHER_TITLE, rows: extra.map((name) => row(name, null)) });
  return {
    columns: scored.map((s, i) => ({
      session: s,
      avg: mean(
        groups.flatMap((g) => g.rows.flatMap((r) => (r.cells[i] == null ? [] : [r.cells[i]]))),
      ),
    })),
    groups: groups.filter((g) => g.rows.some((r) => r.cells.some((c) => c !== null))),
  };
}

/** Cột «Nổi bật»: nhóm điểm cao nhất và thấp nhất của em ở buổi đó. */
export function highlightText(own: DashboardSession['groups']['own'] | undefined): string {
  const scored = GROUPS.flatMap((g) => {
    const value = own?.[g.code];
    return value == null ? [] : [{ name: g.name, value }];
  }).sort((a, b) => b.value - a.value);
  const high = scored[0];
  const low = scored.at(-1);
  if (!high || !low || scored.length < 2) return '—';
  if (high.value === low.value) return 'Đều các nhóm';
  return `Cao: ${high.name} · Thấp: ${low.name}`;
}

export type HomeworkFilter = 'tat-ca' | 'chua-cham' | 'khong-lam';

export const HOMEWORK_FILTERS: { key: HomeworkFilter; label: string }[] = [
  { key: 'tat-ca', label: 'Tất cả' },
  { key: 'chua-cham', label: 'Chưa chấm / treo' },
  { key: 'khong-lam', label: 'Không làm' },
];

/** Bảng «Chi tiết từng buổi»: mới trước. «Chưa chấm / treo» là buổi chưa có kết quả hoặc Nộp sau. */
export function homeworkRows(
  sessions: DashboardSession[],
  filter: HomeworkFilter,
): DashboardSession[] {
  const newest = [...sessions].reverse();
  if (filter === 'tat-ca') return newest;
  return newest.filter((s) => {
    const status = s.homework?.status_code ?? null;
    if (filter === 'khong-lam') return status === 'KHONG_LAM';
    return status === null || status === 'NOP_SAU';
  });
}

/** Số buổi em không làm bài, cũ trước. */
export function missedHomework(sessions: DashboardSession[]): {
  count: number;
  session_nos: number[];
} {
  const missed = sessions.filter((s) => s.homework?.status_code === 'KHONG_LAM');
  return {
    count: missed.length,
    session_nos: missed.flatMap((s) => (s.session_no === null ? [] : [s.session_no])),
  };
}
