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
  const sheet = {
    getLastRow: () => env.lastRow ?? 2,
    getRange: (r: number, c: number, n: number, m: number) => ({
      clearContent: () => ops.push(`clear ${r},${c},${n},${m}`),
      setNumberFormat: (f: string) => ops.push(`format ${r},${c},${n},${m} ${f}`),
      setValues: (v: unknown[][]) => {
        ops.push(`set ${r},${c},${n},${m}`);
        written.push(v);
      },
    }),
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
    expect(r.ops).toEqual([`clear 3,1,8,29`, `format 3,27,3,1 @`, `set 3,1,3,29`]);
    const rows = r.written[0] ?? [];
    expect(rows.map((x) => [x[0], x[26], x[27], x[28]])).toEqual([
      ['CO-1', '2026-11', '', 'hệ thống'],
      ['CO-2', '2027-01', '', 'hệ thống'],
      ['CO-3', '2027-01', '', 'hệ thống'],
    ]);
    expect(rows[0]?.[1]).toBe('');
    expect(r.toasts.at(-1)).toContain('3 lead CS4');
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
