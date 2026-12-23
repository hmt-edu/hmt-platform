import { describe, expect, it } from 'vitest';
import {
  NO_FILTERS,
  filterValues,
  initialFilters,
  productGroups,
  productRows,
  sortByGrade,
} from './productSearchLogic';
import type { SellablePackage, SellablePackages } from './useQuoteData';

const pkg = (code: string, name: string, subject: string, grade: string): SellablePackage => ({
  id: code,
  code,
  name,
  package_type_code: 'LC',
  subject_code: subject,
  grade_from_code: grade,
  grade_to_code: null,
  unit_code: 'GIO',
  prices: { ONL: 120000, OFF: 220000 },
});
const data: SellablePackages = {
  types: [{ code: 'LC', name: 'Lớp nhóm' }],
  popular: ['LC-ANH-K07'],
  suggested: ['LC-TOAN-K06', 'LC-ANH-K07'],
  total: 2,
  packages: [pkg('LC-TOAN-K06', 'Toán 6', 'TOAN', 'K06'), pkg('LC-ANH-K07', 'Anh 7', 'ANH', 'K07')],
};
const names: Record<string, string> = { TOAN: 'Toán', ANH: 'Tiếng Anh', K06: '6', K07: '7' };
const rows = productRows(data, (_c, code) => names[code]);
const codes = (q: string, f = NO_FILTERS) =>
  productGroups(rows, data, q, f).flatMap((g) => g.rows.map((r) => r.pkg.code));

describe('Ô tìm sản phẩm', () => {
  it('chưa gõ: Hay dùng và Gợi ý theo cơ hội, không lặp sản phẩm', () => {
    expect(productGroups(rows, data, '', NO_FILTERS).map((g) => g.title)).toEqual([
      'Hay dùng',
      'Gợi ý theo cơ hội',
    ]);
    expect(codes('')).toEqual(['LC-ANH-K07', 'LC-TOAN-K06']);
  });
  it('chưa gõ: sau Hay dùng, Gợi ý vẫn hiện đủ mọi sản phẩm còn lại ở «Sản phẩm khác»', () => {
    const only = { popular: ['LC-ANH-K07'], suggested: [] };
    expect(productGroups(rows, only, '', NO_FILTERS).map((g) => g.title)).toEqual([
      'Hay dùng',
      'Sản phẩm khác',
    ]);
    expect(
      productGroups(rows, only, '', NO_FILTERS).flatMap((g) => g.rows.map((r) => r.pkg.code)),
    ).toEqual(['LC-ANH-K07', 'LC-TOAN-K06']);
  });
  it('lọc theo Hình thức: chỉ sản phẩm có giá hình thức đó', () => {
    const modeNames: Record<string, string> = { ...names, OFF: 'Offline', ONL: 'Online' };
    const mixed = productRows(
      {
        ...data,
        packages: [
          pkg('LC-TOAN-K06', 'Toán 6', 'TOAN', 'K06'),
          { ...pkg('VIP-TOAN-K07', 'VIP Toán 7', 'TOAN', 'K07'), prices: { ONL: 500000 } },
        ],
      },
      (_c, code) => modeNames[code],
    );
    expect(filterValues(mixed, 'mode')).toEqual(['Offline', 'Online']);
    expect(
      productGroups(mixed, data, '', { ...NO_FILTERS, mode: 'Offline' }).flatMap((g) =>
        g.rows.map((r) => r.pkg.code),
      ),
    ).toEqual(['LC-TOAN-K06']);
    expect(
      productGroups(mixed, data, '', { ...NO_FILTERS, mode: 'Online' }).flatMap((g) =>
        g.rows.map((r) => r.pkg.code),
      ),
    ).toEqual(['LC-TOAN-K06', 'VIP-TOAN-K07']);
  });
  it('gõ không dấu, nhiều từ, cả mã', () => {
    expect(codes('toan 6')).toEqual(['LC-TOAN-K06']);
    expect(codes('tieng anh')).toEqual(['LC-ANH-K07']);
    expect(codes('anh-k07')).toEqual(['LC-ANH-K07']);
    expect(codes('khong co')).toEqual([]);
  });
  it('lọc theo môn, khối; giá ghi theo hình thức và đơn vị', () => {
    expect(codes('', { ...NO_FILTERS, subject: 'Toán' })).toEqual(['LC-TOAN-K06']);
    expect(codes('', { ...NO_FILTERS, grade: '7' })).toEqual(['LC-ANH-K07']);
    expect(filterValues(rows, 'grade')).toEqual(['6', '7']);
    expect(rows[0]?.price).toBe('OFF 220.000 · ONL 120.000 đ/giờ');
  });
  it('không có Hay dùng, Gợi ý thì liệt kê tất cả', () => {
    expect(
      productGroups(rows, { popular: [], suggested: [] }, '', NO_FILTERS)[0]?.rows,
    ).toHaveLength(2);
  });
  it('khối chỉ có ở danh mục Khối của sản phẩm hiện tên, lọc và tìm được', () => {
    const own: Record<string, string> = { K05NC: '5NC', SAT: 'SAT' };
    const products = productRows(
      {
        ...data,
        packages: [pkg('LC-SAT', 'Luyện thi', 'ANH', 'SAT'), pkg('LC-NC', 'Toán', 'TOAN', 'K05NC')],
      },
      (catalog, code) => (catalog === 'PRODUCT_GRADE' ? own[code] : names[code]),
    );
    expect(products.map((r) => r.grade)).toEqual(['SAT', '5NC']);
    expect(filterValues(products, 'grade')).toEqual(['5NC', 'SAT']);
    expect(
      productGroups(products, data, '5nc', NO_FILTERS).flatMap((g) =>
        g.rows.map((r) => r.pkg.code),
      ),
    ).toEqual(['LC-NC']);
  });

  it('mở hộp: mặc định Môn = Toán nếu có; không có Toán thì không lọc', () => {
    expect(initialFilters(rows)).toEqual({ ...NO_FILTERS, subject: 'Toán' });
    expect(initialFilters(rows.filter((r) => r.subject !== 'Toán'))).toEqual(NO_FILTERS);
  });
  it('Môn mặc định vẫn hiện Hay dùng, Gợi ý nhưng chỉ trong môn Toán', () => {
    const f = initialFilters(rows);
    expect(productGroups(rows, data, '', f).map((g) => g.title)).toEqual(['Gợi ý theo cơ hội']);
    expect(codes('', f)).toEqual(['LC-TOAN-K06']);
  });
  it('sắp Khối tăng dần theo số (2 trước 10), rồi theo tên; không khối xuống cuối', () => {
    const many = productRows(
      {
        ...data,
        packages: [
          pkg('B', 'Toán B', 'TOAN', 'K10'),
          pkg('N', 'Toán N', 'TOAN', ''),
          pkg('A2', 'Toán A', 'TOAN', 'K02'),
          pkg('A1', 'Toán Z', 'TOAN', 'K02'),
        ],
      },
      (_c, code) => ({ ...names, K10: 'Khối 10', K02: 'Khối 2' })[code],
    );
    expect(sortByGrade(many).map((r) => r.pkg.code)).toEqual(['A2', 'A1', 'B', 'N']);
  });
});
