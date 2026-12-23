// Soi UX 22/12 (TS-L7 dòng 43): lịch tuần Phiếu Test chỉ 07:00–21:00, phiếu 23:15 bị nhét dưới đáy lưới, cắt chữ.
import { describe, expect, it } from 'vitest';
import { hourRange, layoutDay } from './calendarLogic';

const at = (h: number, m = 0, day = 23) => new Date(2026, 11, day, h, m);

describe('khung giờ lưới lịch theo sự kiện', () => {
  it('không có sự kiện ngoài khung thì giữ khung mặc định', () => {
    expect(hourRange([{ start: at(9), end: at(10) }], 7, 21)).toEqual({
      startHour: 7,
      endHour: 21,
    });
  });
  it('phiếu 23:15 kéo lưới tới 23 giờ', () => {
    expect(hourRange([{ start: at(23, 15), end: at(23, 54) }], 7, 21)).toEqual({
      startHour: 7,
      endHour: 23,
    });
  });
  it('sự kiện qua nửa đêm kéo tới hết 23 giờ, không quá', () => {
    expect(hourRange([{ start: at(23, 15), end: at(0, 15, 24) }], 7, 21).endHour).toBe(23);
  });
  it('sự kiện sớm 06:30 kéo đầu lưới về 6 giờ', () => {
    expect(hourRange([{ start: at(6, 30), end: at(7, 30) }], 7, 21).startHour).toBe(6);
  });
  it('kết thúc đúng đầu giờ không thêm một giờ trống', () => {
    expect(hourRange([{ start: at(21), end: at(22) }], 7, 21).endHour).toBe(21);
  });
});

// Kiểm staging 22/12 sau gộp #1650: phiếu 23:54–00:54 được nâng lên chiều cao tối thiểu nên tràn khỏi đáy lưới.
describe('sự kiện sát nửa đêm nằm gọn trong lưới', () => {
  it('phiếu 23:54: khung không vượt quá đáy lưới (07:00–24:00)', () => {
    const hour = 48; // allow-number: chiều cao một giờ trong bài kiểm
    const [p] = layoutDay(
      [{ id: 'x', title: 'Phiếu', start: at(23, 54), end: at(0, 54, 24), kind: 'x' }],
      at(0),
      7,
      24,
      hour,
    );
    expect(p).toBeDefined();
    expect((p?.top ?? 0) + (p?.height ?? 0)).toBeLessThanOrEqual((24 - 7) * hour);
    expect(p?.height).toBe(hour / 2);
  });
});
