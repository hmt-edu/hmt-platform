// Lịch chọn ngày vào lớp: xếp các buổi sắp tới thật của lớp vào ô lịch theo tháng (tuần bắt đầu thứ 2). Hàm thuần, có kiểm thử.

export type CalendarMonth = {
  /** yyyy-mm */
  key: string;
  label: string;
  /** Mỗi tuần 7 ô; ô ngoài tháng là null. */
  weeks: (string | null)[][];
};

const WEEK = 7;
const pad = (n: number) => String(n).padStart(2, '0'); // allow-number: hai chữ số

function monthOf(key: string): CalendarMonth {
  const [year = 0, month = 1] = key.split('-').map(Number);
  const count = new Date(Date.UTC(year, month, 0)).getUTCDate();
  const lead = (new Date(Date.UTC(year, month - 1, 1)).getUTCDay() + WEEK - 1) % WEEK;
  const cells: (string | null)[] = Array.from({ length: lead }, () => null);
  for (let d = 1; d <= count; d += 1) cells.push(`${key}-${pad(d)}`);
  while (cells.length % WEEK !== 0) cells.push(null);
  const weeks: (string | null)[][] = [];
  for (let i = 0; i < cells.length; i += WEEK) weeks.push(cells.slice(i, i + WEEK));
  return { key, label: `Tháng ${month}/${year}`, weeks };
}

/** Các tháng có ít nhất một buổi, theo thứ tự thời gian. `dates` là yyyy-mm-dd. */
export function sessionMonths(dates: string[]): CalendarMonth[] {
  return [...new Set(dates.map((d) => d.slice(0, 'yyyy-mm'.length)))].sort().map(monthOf);
}
