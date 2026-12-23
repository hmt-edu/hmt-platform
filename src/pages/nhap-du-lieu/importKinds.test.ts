import { describe, expect, it } from 'vitest';
import {
  missingPrerequisites,
  importLastText,
  columnRows,
  IMPORT_KIND_ROWS,
  IMPORT_KINDS,
  kindConfig,
  sampleCsvText,
} from './importKinds';

describe('Bảng chọn loại QT-18 (Q-209)', () => {
  it('đủ 8 loại theo thứ tự nạp đã chốt', () => {
    expect(IMPORT_KIND_ROWS.map((r) => r.title)).toEqual([
      'Người dùng',
      'Lớp',
      'Phụ huynh',
      'Học sinh',
      'Ghi danh',
      'Số dư',
      'Cơ hội',
      'Phiếu Test',
    ]);
  });

  it('loại chưa có hàm nạp là "Sắp có" (kind null), loại có hàm trỏ đúng cấu hình', () => {
    const soon = IMPORT_KIND_ROWS.filter((r) => r.kind === null).map((r) => r.title);
    expect(soon).toEqual([]);
    for (const row of IMPORT_KIND_ROWS) {
      if (row.kind) expect(kindConfig(row.kind).title).toBe(row.title);
    }
    expect(IMPORT_KIND_ROWS.filter((r) => r.kind !== null)).toHaveLength(IMPORT_KINDS.length);
  });
});

describe('Loại đào tạo (D1e)', () => {
  it('Lớp, Ghi danh, Phiếu test, Số dư gọi hàm nạp đào tạo; không loại nào chặn cả loại (R-V2-30 sửa 08/12)', () => {
    expect(kindConfig('LOP').training).toBe(true);
    expect(kindConfig('GHI_DANH').training).toBe(true);
    expect(kindConfig('PHIEU_TEST').training).toBe(true);
    expect(kindConfig('SO_DU').training).toBe(true);
    expect(IMPORT_KINDS.some((k) => 'blockOnError' in k)).toBe(false);
    expect(kindConfig('PHU_HUYNH').training).toBeFalsy();
  });
});

describe('Tải file mẫu', () => {
  it('có dòng tên cột đúng cột hàm nạp nhận và một dòng ví dụ giả, không trùng cột', () => {
    for (const config of IMPORT_KINDS) {
      const [header, example, rest] = sampleCsvText(config).split('\n');
      const cols = (header ?? '').split(',');
      expect(new Set(cols).size).toBe(cols.length);
      for (const required of config.required) expect(cols).toContain(required);
      expect((example ?? '').split(',')).toHaveLength(cols.length);
      expect(rest).toBe('');
    }
  });

  it('không chứa số điện thoại thật: chỉ số mẫu 0900000001', () => {
    const text = IMPORT_KINDS.map((c) => sampleCsvText(c)).join('\n');
    const phones = text.match(/(?<![0-9])0[0-9]{9}(?![0-9])/g) ?? [];
    expect(new Set(phones)).toEqual(new Set(['0900000001']));
  });

  it('bảng «Cột nhận»: đủ mọi cột của loại, cột bắt buộc ghi Bắt buộc, ví dụ khớp file mẫu', () => {
    for (const config of IMPORT_KINDS) {
      const rows = columnRows(config);
      expect(rows.map((r) => r.name)).toEqual(Array.from(new Set(config.columns)));
      for (const r of rows) {
        expect(r.meaning.length).toBeGreaterThan(0);
        expect(r.meaning).not.toBe(r.name); // mọi cột đều có ý nghĩa tiếng Việt
        expect(r.required).toBe(config.required.includes(r.name));
      }
    }
  });
});

describe('importLastText (QT-L5: lần nạp gần nhất)', () => {
  it('chưa nạp lần nào', () => {
    expect(importLastText(undefined)).toBe('Chưa nạp');
  });
  it('số dòng đã nạp trên tổng và người nạp', () => {
    expect(importLastText({ rows_total: 20, imported_count: 18, importer_name: 'Giả A' })).toBe(
      '18/20 dòng · Giả A',
    );
    expect(importLastText({ rows_total: 5, imported_count: 5, importer_name: null })).toBe(
      '5/5 dòng',
    );
  });
});

describe('missingPrerequisites (QT-L5: loại còn thiếu điều kiện trước)', () => {
  const ghiDanh = IMPORT_KIND_ROWS.find((r) => r.kind === 'GHI_DANH');
  it('nêu loại cần nạp trước mà chưa nạp', () => {
    expect(ghiDanh && missingPrerequisites(ghiDanh, new Set(['LOP']))).toEqual(['Học sinh']);
  });
  it('đủ điều kiện thì không nêu gì', () => {
    expect(ghiDanh && missingPrerequisites(ghiDanh, new Set(['LOP', 'HOC_SINH']))).toEqual([]);
  });
  it('đang tải hoặc lỗi thì không kết luận', () => {
    expect(ghiDanh && missingPrerequisites(ghiDanh, null)).toEqual([]);
  });
  it('mỗi loại cần nạp trước đều là một loại có trong bảng', () => {
    const kinds = new Set(IMPORT_KIND_ROWS.map((r) => r.kind));
    for (const row of IMPORT_KIND_ROWS)
      for (const k of row.needsKinds) expect(kinds.has(k)).toBe(true);
  });
});
