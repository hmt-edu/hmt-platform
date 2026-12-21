// Kiểm dongBoCs4 (việc 15.4) bằng SpreadsheetApp, UrlFetchApp giả trong vm. Dữ liệu giả, không địa chỉ hay khoá thật.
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
  status?: number;
  body?: unknown;
}

function chay(env: Env) {
  const toasts: string[] = [];
  const calls: { url: string; opts: Record<string, unknown> }[] = [];
  const ops: string[] = [];
  const written: unknown[][][] = [];
  const sheet = {
    getLastRow: () => env.lastRow ?? 2,
    getRange: (r: number, c: number, n: number, m: number) => ({
      clearContent: () => ops.push(`clear ${r},${c},${n},${m}`),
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
      fetch: (url: string, opts: Record<string, unknown>) => {
        calls.push({ url, opts });
        return {
          getResponseCode: () => env.status ?? 200,
          getContentText: () => JSON.stringify(env.body ?? {}),
        };
      },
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
  };
  runInNewContext(SRC, ctx);
  (ctx.dongBoCs4 as () => void)();
  return { toasts, calls, ops, written, ctx };
}

const KHOA = {
  SHEET_EXPORT_URL: 'https://vi-du.invalid/functions/v1/sheet-export',
  SHEET_EXPORT_TOKEN: 'khoa-gia',
};
const dong = (ma: string) => [ma, ...Array.from({ length: SO_COT - 1 }, () => null)];

function tabThangNay(): { thang: string; tab: string } {
  const p = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
  }).formatToParts(new Date());
  const y = p.find((x) => x.type === 'year')?.value ?? '';
  const m = p.find((x) => x.type === 'month')?.value ?? '';
  return { thang: `${y}-${m}`, tab: `Lead MKT T${m}-${y} · CS4 (tự động)` };
}

describe('dongBoCs4', () => {
  it('chưa cài khoá thì không gọi hệ thống', () => {
    const r = chay({ tabs: [tabThangNay().tab] });
    expect(r.calls).toHaveLength(0);
    expect(r.toasts[0]).toContain('Chưa cài');
  });

  it('chưa có tab tháng này thì không gọi, không tự tạo tab', () => {
    const r = chay({ props: KHOA, tabs: [] });
    expect(r.calls).toHaveLength(0);
    expect(r.toasts[0]).toContain('Tạo tab tháng mới');
  });

  it('gửi khoá ở header, cơ sở mặc định CS4, tháng hiện tại giờ Việt Nam; ghi đè từ dòng 3', () => {
    const t = tabThangNay();
    const r = chay({
      props: KHOA,
      tabs: [t.tab],
      lastRow: 10,
      body: { rows: [dong('CO-1'), dong('CO-2')] },
    });
    expect(r.calls).toHaveLength(1);
    const opts = r.calls[0]?.opts ?? {};
    expect((opts.headers as Record<string, string>)['x-sheet-export-token']).toBe('khoa-gia');
    expect(JSON.parse(String(opts.payload))).toEqual({ co_so: 'CS4', thang: t.thang });
    expect(r.ops).toEqual([`clear 3,1,8,${SO_COT}`, `set 3,1,2,${SO_COT}`]);
    expect(r.written[0]?.[0]?.[0]).toBe('CO-1');
    expect(r.written[0]?.[0]?.[1]).toBe('');
    expect(r.toasts.at(-1)).toContain('2 lead CS4');
  });

  it('hệ thống từ chối thì giữ nguyên dữ liệu cũ, báo câu của hệ thống', () => {
    const r = chay({
      props: { ...KHOA, SHEET_EXPORT_CO_SO: 'CS5' },
      tabs: [tabThangNay().tab],
      status: 403,
      body: {
        error: {
          code: 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT',
          message: 'Cơ sở này chưa được phép xuất sang Sheet.',
        },
      },
    });
    expect(r.ops).toHaveLength(0);
    expect(r.toasts[0]).toContain('chưa được phép');
  });

  it('dòng sai số cột thì dừng, không ghi gì', () => {
    expect(() =>
      chay({ props: KHOA, tabs: [tabThangNay().tab], body: { rows: [['CO-1', 'thiếu']] } }),
    ).toThrow(/26 cột/);
  });
});
