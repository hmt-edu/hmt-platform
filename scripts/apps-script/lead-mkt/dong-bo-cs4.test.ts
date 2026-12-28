// Kiểm dongBoCs4 (việc 15.4; Q-115 một tab mọi tháng) bằng SpreadsheetApp, UrlFetchApp giả trong vm. Dữ liệu giả, không địa chỉ hay khoá thật.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { describe, expect, it } from 'vitest';

const SRC = readFileSync(join(__dirname, 'DongBoCs4.gs'), 'utf8');
const SO_COT = 26;

interface Env {
  props?: Record<string, string>;
  tabs?: string[];
  /** Số cột của tab có sẵn (mặc định 29; tab nhân bản từ mẫu cũ 26; tab mẫu gọn 15). */
  maxCols?: number;
  /** Ô có sẵn trong tab (khoá «dòng:cột»), ví dụ dữ liệu cũ, công thức Cảnh báo, ô tick. */
  o?: Record<string, unknown>;
  /** Tab có sẵn mang luật kiểm dữ liệu (nhân bản từ tab mẫu): ghi vào ô có luật thì ném lỗi như Sheet thật. */
  coLuat?: boolean;
  /** Phản hồi theo tháng 'yyyy-mm' (mặc định 200, rows rỗng). */
  thang?: Record<string, { status?: number; body?: unknown }>;
  hom?: Date;
}

function chay(env: Env) {
  const toasts: string[] = [];
  const calls: {
    url: string;
    payload: Record<string, unknown>;
    headers: Record<string, string>;
  }[] = [];
  const ops: string[] = [];
  const created: string[] = [];
  const o = new Map<string, unknown>(Object.entries(env.o ?? {}));
  let luat = !!env.coLuat;
  let maxCols = env.maxCols ?? 29;
  let frozen = 0;
  const sheet = {
    getLastRow: () => {
      let m = 0;
      o.forEach((v, k) => {
        if (v !== '' && v !== null && v !== undefined) m = Math.max(m, Number(k.split(':')[0]));
      });
      return m;
    },
    getMaxRows: () => 1000,
    getMaxColumns: () => maxCols,
    insertColumnsAfter: (after: number, n: number) => {
      ops.push(`insert ${after},${n}`);
      maxCols += n;
    },
    deleteColumns: (from: number, n: number) => {
      ops.push(`delete ${from},${n}`);
      o.forEach((_, k) => {
        if (Number(k.split(':')[1]) >= from) o.delete(k);
      });
      maxCols -= n;
    },
    setConditionalFormatRules: () => ops.push('bo dinh dang dieu kien'),
    setFrozenRows: (n: number) => (frozen = n),
    getRange: (r: number, c: number, n = 1, m = 1) => {
      const each = (f: (k: string) => void) => {
        for (let i = 0; i < n; i++) for (let j = 0; j < m; j++) f(`${r + i}:${c + j}`);
      };
      const g = {
        breakApart: () => g,
        setFontWeight: () => g,
        clearContent: () => {
          ops.push(`clear ${r},${c},${n},${m}`);
          each((k) => o.delete(k));
          return g;
        },
        setNumberFormat: (f: string) => {
          ops.push(`format ${r},${c},${n},${m} ${f}`);
          return g;
        },
        clearDataValidations: () => {
          if (r === 1 && n >= 1000 && c === 1 && m >= 29) luat = false;
          return g;
        },
        setValue: (v: unknown) => {
          o.set(`${r}:${c}`, v);
          return g;
        },
        setValues: (v: unknown[][]) => {
          if (luat) throw new Error('vi phạm kiểm dữ liệu');
          if (c + m - 1 > maxCols) throw new Error('quá số cột của tab');
          if (v.length !== n || v.some((x) => x.length !== m)) throw new Error('lệch kích thước');
          ops.push(`set ${r},${c},${n},${m}`);
          v.forEach((x, i) => x.forEach((y, j) => o.set(`${r + i}:${c + j}`, y)));
          return g;
        },
      };
      return g;
    },
  };
  const tabs = new Set(env.tabs ?? []);
  const ctx: Record<string, unknown> = {
    // LeadMkt.gs (cùng dự án): bỏ số mã lead đang nhớ.
    xoaNho_: () => ops.push('xoa nho'),
    SpreadsheetApp: {
      getActive: () => ({
        toast: (m: string) => toasts.push(m),
        getSheetByName: (n: string) => (tabs.has(n) ? sheet : null),
        getNumSheets: () => tabs.size,
        insertSheet: (n: string) => {
          created.push(n);
          tabs.add(n);
          maxCols = 26;
          return sheet;
        },
      }),
    },
    PropertiesService: {
      getScriptProperties: () => ({ getProperty: (k: string) => env.props?.[k] ?? null }),
    },
    UrlFetchApp: {
      fetchAll: (reqs: { url: string; payload: string; headers: Record<string, string> }[]) =>
        reqs.map((q) => {
          const payload = JSON.parse(q.payload) as Record<string, unknown>;
          calls.push({ url: q.url, payload, headers: q.headers });
          const t = env.thang?.[String(payload.thang)] ?? {};
          return {
            getResponseCode: () => t.status ?? 200,
            getContentText: () => JSON.stringify(t.body ?? { rows: [] }),
          };
        }),
    },
    Utilities: {
      formatDate: (d: Date, tz: string, f: string) => {
        const p = new Intl.DateTimeFormat('en-CA', {
          timeZone: tz,
          year: 'numeric',
          month: '2-digit',
        }).formatToParts(d);
        return f === 'yyyy'
          ? p.find((x) => x.type === 'year')?.value
          : p.find((x) => x.type === 'month')?.value;
      },
    },
    Date: env.hom
      ? class extends Date {
          constructor() {
            super(env.hom!.getTime());
          }
        }
      : Date,
  };
  runInNewContext(SRC, ctx);
  (ctx.dongBoCs4 as () => void)();
  const cell = (r: number, c: number) => o.get(`${r}:${c}`) ?? '';
  return { toasts, calls, ops, created, cell, maxCols: () => maxCols, frozen: () => frozen, ctx };
}

const KHOA = {
  SHEET_EXPORT_URL: 'https://vi-du.invalid/functions/v1/sheet-export',
  SHEET_EXPORT_TOKEN: 'khoa-gia',
  SHEET_EXPORT_TU_THANG: '2026-11',
};
const TAB = 'CS4 (tự động)';
// 15/01/2027 trưa giờ Việt Nam.
const HOM = new Date(Date.UTC(2027, 0, 15, 5));
const dong = (ma: string) => [ma, ...Array.from({ length: SO_COT - 1 }, () => null)];

describe('dongBoCs4: một tab CS4 cho mọi tháng (Q-115)', () => {
  it('chưa cài khoá thì không gọi hệ thống', () => {
    const r = chay({ tabs: [TAB], hom: HOM });
    expect(r.calls).toHaveLength(0);
    expect(r.toasts[0]).toContain('Chưa cài');
  });

  it('chưa cài tháng bắt đầu (hoặc sai dạng) thì không gọi', () => {
    const r = chay({ props: { ...KHOA, SHEET_EXPORT_TU_THANG: '11/2026' }, tabs: [TAB], hom: HOM });
    expect(r.calls).toHaveLength(0);
    expect(r.toasts[0]).toContain('SHEET_EXPORT_TU_THANG');
  });

  it('chưa có tab «CS4 (tự động)»: tự tạo, dựng khuôn riêng 29 cột (không nhân bản tab mẫu)', () => {
    const r = chay({
      props: KHOA,
      tabs: [],
      hom: HOM,
      thang: { '2027-01': { body: { rows: [dong('CO-9')] } } },
    });
    expect(r.created).toEqual([TAB]);
    expect(r.maxCols()).toBe(29);
    expect(r.cell(2, 1)).toBe('Mã lead');
    expect(r.cell(2, 7)).toBe('Campaign');
    expect(r.cell(2, 29)).toBe('Nguồn dòng');
    expect(r.frozen()).toBe(2);
    expect(r.cell(3, 1)).toBe('CO-9');
    expect(r.toasts.at(-1)).toContain('1 lead CS4');
  });

  it('gọi từng tháng từ tháng bắt đầu đến tháng này, gộp, thêm Tháng + Nguồn dòng; ghi đè cả 29 cột từ dòng 3', () => {
    const cu: Record<string, unknown> = {};
    for (let i = 3; i <= 10; i++) cu[`${i}:1`] = `CU-${i}`;
    const r = chay({
      props: KHOA,
      tabs: [TAB],
      o: cu,
      hom: HOM,
      thang: {
        '2026-11': { body: { rows: [dong('CO-1')] } },
        '2027-01': { body: { rows: [dong('CO-2'), dong('CO-3')] } },
      },
    });
    expect(r.calls.map((c) => c.payload)).toEqual([
      { co_so: 'CS4', thang: '2026-11' },
      { co_so: 'CS4', thang: '2026-12' },
      { co_so: 'CS4', thang: '2027-01' },
    ]);
    expect(r.calls[0]?.headers['x-sheet-export-token']).toBe('khoa-gia');
    expect(r.ops).toContain('clear 3,1,8,29');
    expect(r.ops).toContain('format 3,27,3,1 @');
    expect(r.ops).toContain('set 3,1,3,29');
    expect([3, 4, 5, 6].map((i) => r.cell(i, 1))).toEqual(['CO-1', 'CO-2', 'CO-3', '']);
    expect([r.cell(3, 27), r.cell(3, 28), r.cell(3, 29)]).toEqual(['2026-11', '', 'hệ thống']);
    expect(r.cell(5, 27)).toBe('2027-01');
    expect(r.toasts.at(-1)).toContain('3 lead CS4');
    // Ghi xong mới bỏ số mã lead đang nhớ của LeadMkt.gs (mã không trùng).
    expect(r.ops.at(-1)).toBe('xoa nho');
  });

  it('tab cũ nhân bản từ mẫu (ô tick cột G, công thức Cảnh báo Z3, luật kiểm dữ liệu): gỡ hết, ghi cả cột G và Z', () => {
    const r = chay({
      props: KHOA,
      tabs: [TAB],
      coLuat: true,
      o: { '3:7': false, '4:7': false, '3:26': '=ARRAYFORMULA(...)' },
      hom: HOM,
      thang: {
        '2027-01': {
          body: { rows: [[...dong('CO-9').slice(0, 6), 'Chiến dịch Tết', ...dong('x').slice(7)]] },
        },
      },
    });
    expect(r.ops).toContain('bo dinh dang dieu kien');
    expect(r.cell(3, 7)).toBe('Chiến dịch Tết');
    expect(r.cell(4, 7)).toBe('');
    expect(r.cell(3, 26)).toBe('');
  });

  it('tab nhầm khuôn gọn 15 cột hoặc 26 cột: thêm cột cho đủ 29; thừa cột thì bỏ', () => {
    const it15 = chay({
      props: KHOA,
      tabs: [TAB],
      maxCols: 15,
      hom: HOM,
      thang: { '2027-01': { body: { rows: [dong('CO-9')] } } },
    });
    expect(it15.ops[0]).toBe('insert 15,14');
    expect(it15.cell(3, 29)).toBe('hệ thống');
    const it31 = chay({ props: KHOA, tabs: [TAB], maxCols: 31, hom: HOM });
    expect(it31.ops[0]).toBe('delete 30,2');
    expect(it31.maxCols()).toBe(29);
  });

  it('một tháng bị từ chối thì giữ nguyên dữ liệu cũ, báo câu của hệ thống và tháng lỗi', () => {
    const r = chay({
      props: { ...KHOA, SHEET_EXPORT_CO_SO: 'CS5' },
      tabs: ['CS5 (tự động)'],
      hom: HOM,
      thang: {
        '2026-12': {
          status: 403,
          body: {
            error: {
              code: 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT',
              message: 'Cơ sở này chưa được phép xuất sang Sheet.',
            },
          },
        },
      },
    });
    expect(r.ops).toHaveLength(0);
    expect(r.created).toHaveLength(0);
    expect(r.toasts[0]).toContain('2026-12');
    expect(r.toasts[0]).toContain('chưa được phép');
  });

  it('dòng sai số cột thì dừng, không ghi gì', () => {
    expect(() =>
      chay({
        props: KHOA,
        tabs: [TAB],
        hom: HOM,
        thang: { '2026-11': { body: { rows: [['CO-1', 'thiếu']] } } },
      }),
    ).toThrow(/26 cột/);
  });
});
