import { describe, expect, it } from 'vitest';
import {
  buildFrameFilters,
  frameCodePreview,
  frameGroupFilter,
  nextVersion,
  yearLabel,
  yearOptions,
} from './frameLogic';

describe('mã khung dự kiến (spec 02)', () => {
  it('bản đầu không hậu tố, bản kế thêm -v2, -v3', () => {
    expect(frameCodePreview('TOAN', 'K03', 'CB', '2627', 1)).toBe('TOAN-K03-CB-2627');
    expect(frameCodePreview('TOAN', 'K03', 'CB', '2627', 2)).toBe('TOAN-K03-CB-2627-v2');
    expect(frameCodePreview('DAI', 'K08', 'NC', '2627', 3)).toBe('DAI-K08-NC-2627-v3');
  });
  it('số bản kế tiếp: chưa có thì bản 1, đã có thì lớn nhất cộng một', () => {
    expect(nextVersion([])).toBe(1);
    expect(nextVersion([{ version: 1 }, { version: 3 }, { version: 2 }])).toBe(4);
  });
});

describe('năm học', () => {
  it('đổi mã sang nhãn', () => {
    expect(yearLabel('2627')).toBe('2026–2027');
    expect(yearLabel('xx')).toBe('xx');
  });
  it('danh sách năm quanh năm hiện tại, mã đúng hai năm liền nhau', () => {
    const o = yearOptions(2026);
    expect(o.map((x) => x.value)).toEqual(['2526', '2627', '2728', '2829']);
    expect(o[1]?.label).toBe('2026–2027');
  });
});

describe('bộ lọc khuôn danh sách chung → máy chủ (Soi UX Đào tạo dòng 85)', () => {
  it('lọc nhanh Trạng thái và điều kiện «là» của Môn, Khối, Cấp độ, Năm học', () => {
    expect(
      buildFrameFilters({
        quick: { status: ['DANG_DUNG'] },
        conditions: [
          { field: 'subject', op: 'eq', value: 'TOAN' },
          { field: 'grade', op: 'eq', value: ['K08'] },
          { field: 'level', op: 'eq', value: 'NC' },
          { field: 'year', op: 'eq', value: '2627' },
        ],
      }),
    ).toEqual({ status: ['DANG_DUNG'], subject: 'TOAN', grade: 'K08', level: 'NC', year: '2627' });
  });
  it('bỏ qua giá trị rỗng, phép khác «là», trường lạ; không lọc gì thì rỗng', () => {
    expect(
      buildFrameFilters({
        quick: { status: [] },
        conditions: [
          { field: 'subject', op: 'eq', value: '' },
          { field: 'grade', op: 'ne', value: 'K08' },
          { field: 'code', op: 'eq', value: 'X' },
        ],
      }),
    ).toEqual({});
  });
});

describe('ô tìm và Group By khung (mig 1005)', () => {
  it('ô tìm gửi chữ đã cắt khoảng trắng; rỗng thì không gửi', () => {
    expect(buildFrameFilters({ search: '  K03 ', quick: {}, conditions: [] })).toEqual({
      search: 'K03',
    });
    expect(buildFrameFilters({ search: '   ', quick: {}, conditions: [] })).toEqual({});
  });
  it('bộ lọc của một nhóm', () => {
    expect(frameGroupFilter('status', 'NGUNG')).toEqual({ status: ['NGUNG'] });
    expect(frameGroupFilter('grade', 'K03')).toEqual({ grade: 'K03' });
    expect(frameGroupFilter('grade', '')).toEqual({});
    expect(frameGroupFilter('code', 'X')).toEqual({});
  });
});
