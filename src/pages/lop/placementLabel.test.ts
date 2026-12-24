// Soi UX Đào tạo dòng 152: một dòng xếp lớp mang ba nhãn khác nhau ở LOP-09, LOP-02, GD-02 («Đã xếp lớp», «Đang học», «Còn trong lớp»).
import { describe, expect, it } from 'vitest';
import { placementLabel, vnTodayIso } from './placementLabel';
import { studentStateLabel } from './classStudentsConfig';

const today = '2026-12-23';

describe('nhãn chung của dòng xếp lớp (dòng 152)', () => {
  it('chưa tới ngày vào lớp: Đã xếp lớp; đã vào: Đang học; đã đóng: Đã rời lớp', () => {
    expect(placementLabel({ start_date: '2026-12-28', end_date: null }, 'DA_XEP_LOP', today)).toBe(
      'Đã xếp lớp',
    );
    expect(placementLabel({ start_date: '2026-12-23', end_date: null }, 'DANG_HOC', today)).toBe(
      'Đang học',
    );
    expect(
      placementLabel({ start_date: '2026-10-01', end_date: '2026-12-01' }, 'DANG_HOC', today),
    ).toBe('Đã rời lớp');
  });

  it('LOP-09 dùng cùng nhãn, không còn «Đã rời»; ghi danh Bảo lưu giữ tên tình trạng', () => {
    const name = (c: string) => ({ BAO_LUU: 'Bảo lưu', DANG_HOC: 'Đang học' })[c];
    expect(
      studentStateLabel(
        { start_date: '2026-10-01', end_date: '2026-12-01', enrollment_status: 'DANG_HOC' },
        name,
      ),
    ).toBe('Đã rời lớp');
    expect(
      studentStateLabel(
        { start_date: '2026-10-01', end_date: null, enrollment_status: 'BAO_LUU' },
        name,
      ),
    ).toBe('Bảo lưu');
  });

  it('dòng 159 (R-GD-05): đã tới ngày vào mà ghi danh còn Đã xếp lớp (chưa có buổi Hoàn thành) thì ghi Đã xếp lớp, khớp GD-02', () => {
    expect(placementLabel({ start_date: '2026-12-21', end_date: null }, 'DA_XEP_LOP', today)).toBe(
      'Đã xếp lớp',
    );
    expect(
      studentStateLabel(
        { start_date: '2026-12-21', end_date: null, enrollment_status: 'DA_XEP_LOP' },
        () => undefined,
      ),
    ).toBe('Đã xếp lớp');
  });

  it('ngày hôm nay theo giờ Việt Nam', () => {
    expect(vnTodayIso(new Date('2026-12-23T18:30:00Z'))).toBe('2026-12-24');
  });
});
