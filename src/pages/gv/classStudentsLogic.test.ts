import { describe, expect, it } from 'vitest';
import {
  percentText,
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
