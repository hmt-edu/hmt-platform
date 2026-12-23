import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import {
  batchOffsets,
  bundleTotals,
  isWaiting,
  metricInfo,
  mergeResults,
  planBundle,
  previewOfTab,
  problemsCsv,
  sendSplitting,
  stoppedAt,
  tabKey,
} from './bundleLogic';
import type { ImportResult } from './importFile';
import { readXlsx } from './xlsxRead';
import { HmtError } from '../../lib/db';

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
    // File mẫu chính thức phải đủ cột bắt buộc của mọi tab (bắt lỗi khi luật nạp thêm cột mà quên sửa file mẫu).
    expect(plan.tabs.filter((t) => t.missing.length > 0).map((t) => [t.kind, t.missing])).toEqual(
      [],
    );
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

describe('Nạp cả bộ: xem trước tách «Chờ tab trước» khỏi Lỗi, Hoãn', () => {
  const tab = (name: string, header: string[]) => ({
    name,
    table: { header, rows: [header.map(() => 'x')], lineNumbers: [2], delimiter: ',' as const },
  });
  const users = tab('00_NGUOIDUNG', ['username', 'ho_ten', 'vai_tro', 'co_so_truy_cap']);
  const parents = tab('01_PHUHUYNH', ['ma_cu', 'ho_ten', 'sdt', 'co_so']);
  const opps = tab('05_COHOI', ['ma_cu']);
  const line = (row: number, status: 'LOI' | 'HOAN', code: string | null, message: string) => ({
    row,
    label: '',
    initial: 'A',
    status,
    code: null,
    error_code: code,
    message,
  });
  const result = (rows: ReturnType<typeof line>[]): ImportResult => ({
    mode: 'XEM_TRUOC',
    kind: 'CO_HOI',
    total: rows.length + 1,
    imported: 1,
    duplicates: 0,
    errors: rows.filter((r) => r.status === 'LOI').length,
    deferred: rows.filter((r) => r.status === 'HOAN').length,
    rows,
  });

  it('người phụ trách chưa có tài khoản khi file có tab Người dùng, và Hoãn: là chờ tab trước, không cộng vào Lỗi', () => {
    const plan = planBundle([opps, users, parents], ORDER);
    expect(plan.tabs.map((t) => t.kind)).toEqual(['NGUOI_DUNG', 'PHU_HUYNH', 'CO_HOI']);
    const preview = previewOfTab(plan, 'CO_HOI', [
      result([
        line(
          2,
          'LOI',
          'HMT_NGUOI_PHU_TRACH_SAI',
          'Người phụ trách chưa có tài khoản (nạp Người dùng trước).',
        ),
        line(
          3,
          'LOI',
          'HMT_NGUOI_PHU_TRACH_SAI',
          'Người phụ trách không thuộc cơ sở của dòng này.',
        ),
        line(4, 'HOAN', null, 'Hoãn: chưa có Phụ huynh tương ứng.'),
        line(5, 'LOI', 'HMT_NAP_KHOI_SAI', 'Khối sai.'),
      ]),
    ]);
    expect(preview.waiting).toBe(2);
    expect(preview.result.errors).toBe(2);
    expect(preview.result.deferred).toBe(0);
    expect(preview.lines.map((l) => l.waiting)).toEqual([true, false, true, false]);
  });

  it('file không có tab đứng trước thì Lỗi, Hoãn giữ nguyên (lỗi thật)', () => {
    const plan = planBundle([parents, opps], ORDER);
    expect(isWaiting(line(2, 'HOAN', null, 'Hoãn'), 'PHU_HUYNH', plan)).toBe(false);
    // Hoãn vì Học sinh, mà file không có tab Học sinh: vẫn là Hoãn thật.
    expect(
      isWaiting(line(2, 'HOAN', null, 'Hoãn: chưa có Học sinh tương ứng.'), 'CO_HOI', plan),
    ).toBe(false);
    expect(
      isWaiting(
        line(2, 'LOI', 'HMT_NGUOI_PHU_TRACH_SAI', 'Người phụ trách chưa có tài khoản.'),
        'CO_HOI',
        plan,
      ),
    ).toBe(false);
  });
});

describe('sendSplitting: hết giờ thì chia đôi lô gửi lại (đo staging 23/12)', () => {
  const timeout = () => new HmtError('HMT_HET_GIO', 'Máy chủ xử lý quá lâu');

  it('không hết giờ: gửi một lần nguyên lô', async () => {
    const calls: [number, number[]][] = [];
    const out = await sendSplitting(10, [1, 2, 3], (at, rows) => {
      calls.push([at, rows]);
      return Promise.resolve(rows.length);
    });
    expect(calls).toEqual([[10, [1, 2, 3]]]);
    expect(out).toEqual([3]);
  });

  it('lô quá 2 dòng hết giờ: chia đôi, gửi đúng thứ tự, vị trí nối tiếp, không bỏ dòng nào', async () => {
    const calls: [number, number[]][] = [];
    const out = await sendSplitting(20, [1, 2, 3, 4, 5], (at, rows) => {
      calls.push([at, rows]);
      return rows.length > 2 ? Promise.reject(timeout()) : Promise.resolve(rows);
    });
    expect(calls).toEqual([
      [20, [1, 2, 3, 4, 5]],
      [20, [1, 2, 3]],
      [20, [1, 2]],
      [22, [3]],
      [23, [4, 5]],
    ]);
    expect(out.flat()).toEqual([1, 2, 3, 4, 5]);
  });

  it('bị chặn: lỗi khác hết giờ thì ném ra ngay, không gửi lại', async () => {
    let n = 0;
    await expect(
      sendSplitting(0, [1, 2, 3, 4], () => {
        n += 1;
        return Promise.reject(new HmtError('HMT_NAP_LO_SAI', 'Sai vị trí lô'));
      }),
    ).rejects.toMatchObject({ code: 'HMT_NAP_LO_SAI' });
    expect(n).toBe(1);
  });

  it('bị chặn: lô một dòng vẫn hết giờ thì ném lỗi hết giờ ra cho người nạp thấy', async () => {
    await expect(sendSplitting(0, [1, 2], () => Promise.reject(timeout()))).rejects.toMatchObject({
      code: 'HMT_HET_GIO',
    });
  });
});
