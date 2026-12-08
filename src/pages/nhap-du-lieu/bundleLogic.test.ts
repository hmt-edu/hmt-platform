import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import {
  batchOffsets,
  bundleTotals,
  metricInfo,
  mergeResults,
  planBundle,
  problemsCsv,
  stoppedAt,
  tabKey,
} from './bundleLogic';
import type { ImportResult } from './importFile';
import { readXlsx } from './xlsxRead';

const ORDER = [
  'NGUOI_DUNG',
  'LOP',
  'PHU_HUYNH',
  'HOC_SINH',
  'GHI_DANH',
  'SO_DU',
  'CO_HOI',
  'PHIEU_TEST',
];
const sample = async () =>
  readXlsx(
    new Uint8Array(readFileSync('docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx')).buffer,
  );

describe('Nạp cả bộ: nhận tab của file', () => {
  it('tên tab bỏ số thứ tự đầu và gạch dưới', () => {
    expect(tabKey('01_PHUHUYNH')).toBe('PHUHUYNH');
    expect(tabKey('00_NGUOIDUNG')).toBe('NGUOIDUNG');
    expect(tabKey('DOI_SOAT')).toBe('DOISOAT');
  });

  it('file mẫu: 8 tab nạp đúng thứ tự máy chủ (không theo thứ tự trong file), tab khác Bỏ qua, có Đối soát và cơ sở', async () => {
    const plan = planBundle(await sample(), ORDER);
    expect(plan.tabs.map((t) => t.kind)).toEqual(ORDER);
    expect(plan.tabs.every((t) => t.missing.length === 0)).toBe(true);
    expect(plan.skipped).toEqual(['0_DOC_TRUOC', '07_BUOIHOC', '08_DIEMDANH', 'MO_TA_COT']);
    expect(plan.reconcile?.[0]).toEqual({
      co_so: 'CS5',
      chi_so: 'so_phu_huynh',
      gia_tri: '3',
      don_vi: 'ban_ghi',
    });
    expect(plan.branches).toEqual(['CS5']);
    expect(bundleTotals(plan).HOC_SINH).toBe(4);
  });

  it('tab thiếu cột bắt buộc thì ghi tên cột thiếu; hai tab cùng loại thì tab sau Bỏ qua', () => {
    const table = (header: string[]) => ({
      header,
      rows: [header.map(() => 'x')],
      lineNumbers: [2],
      delimiter: ',' as const,
    });
    const plan = planBundle(
      [
        { name: '01_PHUHUYNH', table: table(['ma_cu', 'ho_ten', 'co_so']) },
        { name: '01_PHUHUYNH (2)', table: table(['ma_cu']) },
      ],
      ORDER,
    );
    expect(plan.tabs[0]?.missing).toEqual(['sdt']);
    expect(plan.skipped).toEqual(['01_PHUHUYNH (2)']);
    expect(plan.reconcile).toBeNull();
  });
});

describe('Nạp cả bộ: lô và tiến độ', () => {
  it('cắt lô theo số dòng tối đa, bắt đầu từ dòng đã xong (tiếp tục lần dở không nạp lại)', () => {
    expect(batchOffsets(1200, 0, 500)).toEqual([0, 500, 1000]);
    expect(batchOffsets(1200, 500, 500)).toEqual([500, 1000]);
    expect(batchOffsets(1200, 1200, 500)).toEqual([]);
  });

  it('chỗ dừng là tab dở đầu tiên theo thứ tự, kèm lô', () => {
    const totals = { PHU_HUYNH: 10, GHI_DANH: 25, CO_HOI: 3 };
    const progress = {
      PHU_HUYNH: { done: 10, imported: 10, duplicates: 0, errors: 0, deferred: 0 },
      GHI_DANH: { done: 10, imported: 9, duplicates: 0, errors: 1, deferred: 0 },
    };
    expect(stoppedAt(totals, progress, ORDER, 5)).toEqual({
      kind: 'GHI_DANH',
      batch: 3,
      batches: 5,
    });
    expect(stoppedAt({ PHU_HUYNH: 1 }, { PHU_HUYNH: progress.PHU_HUYNH }, ORDER, 5)).toBeNull();
  });

  it('gộp kết quả xem trước các lô', () => {
    const part = (n: number): ImportResult => ({
      mode: 'XEM_TRUOC',
      kind: 'HOC_SINH',
      total: n,
      imported: n - 1,
      duplicates: 0,
      errors: 0,
      deferred: 1,
      rows: [],
    });
    const merged = mergeResults('HOC_SINH', [part(3), part(2)]);
    expect([merged.total, merged.imported, merged.deferred]).toEqual([5, 3, 2]);
  });
});

describe('Nạp cả bộ: đối soát và danh sách cần sửa', () => {
  it('chỉ số đối soát có tên và tab chứa dòng gây chênh', () => {
    expect(metricInfo('so_hoc_sinh')).toEqual({ label: 'Số học sinh', tabs: ['HOC_SINH'] });
    expect(metricInfo('so_co_hoi_L5').tabs).toEqual(['CO_HOI']);
    expect(metricInfo('la').tabs).toEqual([]);
  });

  it('danh sách cần sửa: tab, dòng, kết quả, lý do kèm ô gốc của đúng dòng đó', async () => {
    const plan = planBundle(await sample(), ORDER);
    const csv = problemsCsv(plan, [
      {
        kind: 'HOC_SINH',
        row: 3,
        status: 'HOAN',
        error_code: 'HMT_NAP_HOAN',
        column: 'sdt_ph',
        message: 'Chưa có phụ huynh.',
      },
    ]);
    const [head, line] = csv.replace(/^\uFEFF/, '').split('\r\n');
    expect(head?.startsWith('tab,dong,ket_qua,ly_do,ma_cu,ho_ten')).toBe(true);
    expect(line).toContain('02_HOCSINH,3,Hoãn,Cột sdt_ph: Chưa có phụ huynh.');
    expect(line).toContain('2016-09-21');
  });
});
