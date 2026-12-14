import { describe, expect, it } from 'vitest';
import { formatScore, scaleRange, scaleTicks, scoreOptions, scoreOutOf } from './homeworkScale';

describe('thang điểm BTVN theo Cài đặt (R-GV-11, mig 875)', () => {
  it('10 bước 0,5 có 20 mức từ 0,5 đến 10', () => {
    const options = scoreOptions({ max: 10, step: 0.5 });
    expect(options).toHaveLength(20);
    expect(options[0]).toBe(0.5);
    expect(options[1]).toBe(1);
    expect(options.at(-1)).toBe(10);
  });
  it('đổi tham số thì mức đổi theo: tối đa 5 bước 1 là 1…5; bước 0,3 không sinh sai số số thực', () => {
    expect(scoreOptions({ max: 5, step: 1 })).toEqual([1, 2, 3, 4, 5]);
    expect(scoreOptions({ max: 1, step: 0.3 })).toEqual([0.3, 0.6, 0.9]);
  });
  it('thang hỏng thì không có mức nào', () => {
    expect(scoreOptions({ max: 0, step: 0.5 })).toEqual([]);
    expect(scoreOptions({ max: 10, step: 0 })).toEqual([]);
    expect(scoreOptions({ max: 1, step: 2 })).toEqual([]);
  });
  it('hiển thị dấu phẩy: «9,5», «9,5/10», chưa có điểm là «—»', () => {
    expect(formatScore(9.5)).toBe('9,5');
    expect(formatScore(10)).toBe('10');
    expect(scoreOutOf(9.5, 10)).toBe('9,5/10');
    expect(scoreOutOf(null, 10)).toBe('—');
    expect(scaleRange({ max: 10, step: 0.5 })).toBe('0,5–10');
  });
  it('mốc trục biểu đồ chia đều từ 0 đến tối đa', () => {
    expect(scaleTicks(10).map((t) => t.label)).toEqual(['0', '2', '4', '6', '8', '10']);
  });
});
