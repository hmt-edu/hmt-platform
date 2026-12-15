import { describe, expect, it } from 'vitest';
import {
  attentionItems,
  filterStudents,
  percentText,
  studentStatus,
  pointText,
  studentRows,
  trendTag,
  type StudentStat,
  viDecimals,
} from './classStudentsLogic';

const stat = (id: string): StudentStat => ({
  student_id: id,
  attendance: { present: 4, total: 5, rate: 80 },
  homework: { required: 4, done: 3, rate: 75, avg_score: 3.5 },
  review_avg: 3.3,
  trend: 'TANG',
  trend_diff: 0.2,
  attention: [],
});

describe('GV2-05: tab Học sinh', () => {
  it('ghép tên theo mã em, giữ thứ tự máy chủ và đánh số; thiếu tên thì «—»', () => {
    const rows = studentRows(
      [stat('b'), stat('a'), stat('x')],
      [
        { student_id: 'a', full_name: 'Em A' },
        { student_id: 'b', full_name: 'Em B' },
      ],
    );
    expect(rows.map((r) => [r.no, r.full_name])).toEqual([
      [1, 'Em B'],
      [2, 'Em A'],
      [3, '—'],
    ]);
  });

  it('chưa có dữ liệu hiện «—», khác với 0', () => {
    expect(percentText(null)).toBe('—');
    expect(percentText(0)).toBe('0%');
    expect(percentText(87.5)).toBe('88%');
    expect(pointText(null)).toBe('—');
    expect(pointText(4)).toBe('4,0');
  });

  it('xu hướng hiện chữ; chưa đủ buổi thì không có', () => {
    expect(trendTag('GIAM')).toEqual({ label: 'Giảm', tone: 'danger' });
    expect(trendTag('TANG', 0.2)?.label).toBe('Tăng 0,2');
    expect(trendTag('GIAM', -1)?.label).toBe('Giảm 1,0');
    expect(trendTag('NGANG', 0)?.label).toBe('Giữ nguyên');
    expect(trendTag('NGANG')?.label).toBe('Giữ nguyên');
    expect(trendTag(null)).toBeNull();
  });
});

describe('N2: số thập phân kiểu vi-VN trong chữ cảnh báo', () => {
  it('đổi dấu chấm giữa hai chữ số thành dấu phẩy, giữ dấu chấm câu', () => {
    expect(viDecimals('Điểm nhận xét giảm 2.4 mức')).toBe('Điểm nhận xét giảm 2,4 mức');
    expect(viDecimals('Vắng 3 buổi. Xem lại.')).toBe('Vắng 3 buổi. Xem lại.');
  });
});

describe('GV11 tab Học sinh: trạng thái và lọc', () => {
  const base: Pick<StudentStat, 'trend' | 'attention'> = { trend: null, attention: [] };
  it('Điểm giảm khi xu hướng giảm, Cần quan tâm khi có cảnh báo, còn lại Tốt', () => {
    expect(studentStatus({ ...base, trend: 'GIAM' })).toBe('DIEM_GIAM');
    expect(studentStatus({ ...base, trend: 'GIAM', attention: [{ code: 'x', text: 'y' }] })).toBe(
      'DIEM_GIAM',
    );
    expect(studentStatus({ trend: 'NGANG', attention: [{ code: 'x', text: 'y' }] })).toBe(
      'CAN_QUAN_TAM',
    );
    expect(studentStatus({ ...base, trend: 'TANG' })).toBe('TOT');
  });
  it('lọc theo tên không dấu và theo trạng thái', () => {
    const rows = studentRows(
      [stat('a'), { ...stat('b'), trend: 'GIAM' }],
      [
        { student_id: 'a', full_name: 'Lương Thu Hà' },
        { student_id: 'b', full_name: 'Đinh Hải Yến' },
      ],
    );
    expect(filterStudents(rows, 'dinh', '').map((r) => r.student_id)).toEqual(['b']);
    expect(filterStudents(rows, '', 'DIEM_GIAM').map((r) => r.student_id)).toEqual(['b']);
    expect(filterStudents(rows, 'xyz', '')).toEqual([]);
    expect(filterStudents(rows, '', '')).toHaveLength(2);
  });
});

describe('GV11: khối «Học sinh cần chú ý»', () => {
  const rows = studentRows(
    [
      { ...stat('a'), attention: [{ code: 'BO_BTVN', text: 'Không làm BTVN 2 lần' }] },
      { ...stat('b'), trend: 'GIAM' },
      { ...stat('c'), attention: [{ code: 'NHAN_XET_GIAM', text: 'Điểm nhận xét giảm 1.5 mức' }] },
      stat('d'),
    ],
    [
      { student_id: 'a', full_name: 'A' },
      { student_id: 'b', full_name: 'B' },
      { student_id: 'c', full_name: 'C' },
      { student_id: 'd', full_name: 'D' },
    ],
  );
  it('tab BTVN chỉ lấy em bỏ bài', () => {
    expect(attentionItems(rows, 'homework').map((i) => i.row.student_id)).toEqual(['a']);
  });
  it('tab Nhận xét lấy em xu hướng giảm (Điểm giảm) và em có cảnh báo nhận xét (Cần quan tâm), số lẻ dùng dấu phẩy', () => {
    const items = attentionItems(rows, 'review');
    expect(items.map((i) => [i.row.student_id, i.status])).toEqual([
      ['b', 'DIEM_GIAM'],
      ['c', 'CAN_QUAN_TAM'],
    ]);
    expect(items[1]?.reason).toBe('Điểm nhận xét giảm 1,5 mức');
  });
});
