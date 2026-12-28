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
  lastRow?: number;
  /** Số cột của tab (mặc định 29; tab mẫu cũ 26). */
  maxCols?: number;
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
  const written: unknown[][][] = [];
  let maxCols = env.maxCols ?? 29;
  const sheet = {
    getLastRow: () => env.lastRow ?? 2,
    getMaxColumns: () => maxCols,
    insertColumnsAfter: (after: number, n: number) => {
      ops.push(`insert ${after},${n}`);
      maxCols += n;
    },
    getRange: (r: number, c: number, n: number, m: number) => {
      // Kiểm dữ liệu CHẶN giả: ô có luật thì setValues ném lỗi như Sheet thật.
      let kiem = true;
      return {
        clearContent: () => ops.push(`clear ${r},${c},${n},${m}`),
        setNumberFormat: (f: string) => ops.push(`format ${r},${c},${n},${m} ${f}`),
        getDataValidations: () => 'luat-cu',
        clearDataValidations: () => (kiem = false),
        setDataValidations: (v: unknown) => ops.push(`validations ${r},${c} ${String(v)}`),
        setValues: (v: unknown[][]) => {
          if (kiem) throw new Error('vi phạm kiểm dữ liệu');
          if (c + m - 1 > maxCols) throw new Error('quá số cột của tab');
          ops.push(`set ${r},${c},${n},${m}`);
          written.push(v);
        },
      };
    },
  };
  const ctx: Record<string, unknown> = {
    SpreadsheetApp: {
      getActive: () => ({
        toast: (m: string) => toasts.push(m),
        getSheetByName: (n: string) => ((env.tabs ?? []).includes(n) ? sheet : null),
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
  return { toasts, calls, ops, written, ctx };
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

  it('chưa có tab «CS4 (tự động)» thì không gọi, không tự tạo tab', () => {
    const r = chay({ props: KHOA, tabs: [], hom: HOM });
    expect(r.calls).toHaveLength(0);
    expect(r.toasts[0]).toContain('Tạo tab cơ sở');
  });

  it('gọi từng tháng từ tháng bắt đầu đến tháng này, gộp, thêm Tháng + Nguồn dòng; ghi đè từ dòng 3', () => {
    const r = chay({
      props: KHOA,
      tabs: [TAB],
      lastRow: 10,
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
    // Bỏ cột ô tick «Hẹn test» (G = 7) và Cảnh báo (Z = 26) cả khi xoá lẫn khi ghi; gỡ kiểm dữ liệu rồi gắn lại luật cũ.
    expect(r.ops).toEqual([
      `clear 3,1,8,6`,
      `clear 3,8,8,18`,
      `clear 3,27,8,3`,
      `format 3,27,3,1 @`,
      `set 3,1,3,6`,
      `validations 3,1 luat-cu`,
      `set 3,8,3,18`,
      `validations 3,8 luat-cu`,
      `set 3,27,3,3`,
      `validations 3,27 luat-cu`,
    ]);
    const rows = r.written[0] ?? [];
    expect(rows.map((x) => x[0])).toEqual(['CO-1', 'CO-2', 'CO-3']);
    expect(rows[0]).toHaveLength(6);
    expect(rows[0]?.[1]).toBe('');
    expect(r.written[1]?.[0]).toHaveLength(18);
    expect(r.written[2]).toEqual([
      ['2026-11', '', 'hệ thống'],
      ['2027-01', '', 'hệ thống'],
      ['2027-01', '', 'hệ thống'],
    ]);
    expect(r.toasts.at(-1)).toContain('3 lead CS4');
  });

  it('tab mẫu cũ 26 cột: tự thêm 3 cột rồi ghi được Tháng, Cần xem, Nguồn dòng', () => {
    const r = chay({
      props: KHOA,
      tabs: [TAB],
      maxCols: 26,
      hom: HOM,
      thang: { '2027-01': { body: { rows: [dong('CO-9')] } } },
    });
    expect(r.ops[0]).toBe('insert 26,3');
    expect(r.ops).toContain('set 3,27,1,3');
    expect(r.toasts.at(-1)).toContain('1 lead CS4');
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
