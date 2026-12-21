// Kiểm script Apps Script «Lead MKT 2027» (việc 15.3, Q-92) bằng SpreadsheetApp giả trong vm. Dữ liệu giả, không id file hay khoá.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { describe, expect, it } from 'vitest';

type Cell = { value: unknown; list: string[] | null };
type Ctx = Record<string, unknown> & {
  docThang_: (ten: string) => { thang: number; nam: number } | null;
  laTabLead_: (ten: string) => boolean;
  thangKe_: (
    moiNhat: { thang: number; nam: number } | null,
    hom: Date,
  ) => { thang: number; nam: number };
  maThang_: (t: { thang: number; nam: number }) => string;
  maTiepTheo_: (ten: string, daCo: unknown[]) => string;
  locDsCon_: (dong: unknown[][], loai: string, cha: string) => string[];
  onEdit: (e: unknown) => void;
};

const SRC = readFileSync(join(__dirname, 'LeadMkt.gs'), 'utf8');

// Bảng gốc DANH_MUC giả: [loai, ten, cha, ma, dang_dung].
const DANH_MUC: unknown[][] = [
  ['CHANNEL', 'Inbox', 'Facebook Ads', 'INBOX', 'Có'],
  ['CHANNEL', 'Lead form', 'Facebook Ads', 'LEAD_FORM', 'Có'],
  ['CHANNEL', 'Kênh cũ', 'Facebook Ads', 'CU', 'Không'],
  ['MEDIUM', 'Page T1', 'Inbox', 'T1', 'Có'],
  ['NHOM_CON', 'Hẹn gọi lại', 'Đang chăm sóc', 'HEN', 'Có'],
];

/** Sheet giả: ô theo (dòng, cột), danh sách chọn theo ô. */
function fakeSheet(name: string, rows = 20) {
  const cells = new Map<string, Cell>();
  const cell = (r: number, c: number) => {
    const k = `${r}:${c}`;
    if (!cells.has(k)) cells.set(k, { value: '', list: null });
    return cells.get(k)!;
  };
  const sheet = {
    getName: () => name,
    getMaxRows: () => rows,
    getLastRow: () => {
      let last = 0;
      cells.forEach((v, k) => {
        if (v.value !== '') last = Math.max(last, Number(k.split(':')[0]));
      });
      return last;
    },
    getRange: (r: number, c: number, nr = 1, nc = 1) => range(r, c, nr, nc),
  };
  function range(r: number, c: number, nr: number, nc: number) {
    const each = (f: (x: Cell) => void) => {
      for (let i = 0; i < nr; i++) for (let j = 0; j < nc; j++) f(cell(r + i, c + j));
    };
    return {
      getSheet: () => sheet,
      getRow: () => r,
      getColumn: () => c,
      getNumRows: () => nr,
      getNumColumns: () => nc,
      getValue: () => cell(r, c).value,
      getValues: () =>
        Array.from({ length: nr }, (_, i) =>
          Array.from({ length: nc }, (_, j) => cell(r + i, c + j).value),
        ),
      setValue: (v: unknown) => {
        cell(r, c).value = v;
      },
      clearContent: () => each((x) => (x.value = '')),
      clearDataValidations: () => each((x) => (x.list = null)),
      setDataValidation: (rule: { list: string[] }) => each((x) => (x.list = rule.list)),
    };
  }
  return { sheet, cell };
}

function load(): Ctx {
  const dm = {
    getLastRow: () => DANH_MUC.length + 1,
    getRange: () => ({ getValues: () => DANH_MUC }),
  };
  const builder = () => {
    let list: string[] = [];
    const b = {
      requireValueInList: (l: string[]) => ((list = l), b),
      requireValueInRange: () => b,
      setAllowInvalid: () => b,
      build: () => ({ list }),
    };
    return b;
  };
  const ctx: Record<string, unknown> = {
    SpreadsheetApp: {
      getActive: () => ({
        getSheetByName: (n: string) => (n === 'DANH_MUC' ? dm : null),
        toast: () => undefined,
      }),
      newDataValidation: builder,
    },
  };
  runInNewContext(SRC, ctx);
  return ctx as Ctx;
}

const edit = (sh: ReturnType<typeof fakeSheet>['sheet'], r: number, c: number, v: unknown) => {
  sh.getRange(r, c).setValue(v);
  return { range: sh.getRange(r, c) };
};

const ctx = load();
const COT = { MA: 1, SOURCE: 4, CHANNEL: 5, MEDIUM: 6, SDT: 9, GIAI_DOAN: 17, NHOM_CON: 18 };

describe('Lead MKT: tên tab và tháng', () => {
  it('đọc tháng từ tên tab tháng, tab khác trả null', () => {
    expect(ctx.docThang_('Lead MKT T03-2027')).toEqual({ thang: 3, nam: 2027 });
    expect(ctx.docThang_('Lead MKT T03-2027 · CS4 (tự động)')).toBeNull();
    expect(ctx.docThang_('Báo cáo tháng')).toBeNull();
  });
  it('nhận đúng tab lead: tab mẫu, tab tháng, tab CS4 tự động', () => {
    expect(ctx.laTabLead_('MẪU Lead MKT (chuẩn)')).toBe(true);
    expect(ctx.laTabLead_('Lead MKT T12-2026')).toBe(true);
    expect(ctx.laTabLead_('Lead MKT T12-2026 · CS4 (tự động)')).toBe(true);
    expect(ctx.laTabLead_('DANH_MUC')).toBe(false);
  });
  it('tháng kế tiếp: tháng 12 sang tháng 1 năm sau; chưa có tháng nào thì lấy tháng hiện tại', () => {
    expect(ctx.maThang_(ctx.thangKe_({ thang: 12, nam: 2026 }, new Date(2026, 5, 1)))).toBe(
      'T01-2027',
    );
    expect(ctx.maThang_(ctx.thangKe_({ thang: 3, nam: 2027 }, new Date(2026, 5, 1)))).toBe(
      'T04-2027',
    );
    expect(ctx.maThang_(ctx.thangKe_(null, new Date(2026, 8, 15)))).toBe('T09-2026');
  });
});

describe('Lead MKT: mã lead', () => {
  it('số lớn nhất cùng tiền tố tháng cộng 1, bốn chữ số; bỏ mã của tháng khác', () => {
    expect(
      ctx.maTiepTheo_('Lead MKT T01-2027', ['MKT2701-0001', 'MKT2701-0007', 'MKT2612-0099', '']),
    ).toBe('MKT2701-0008');
  });
  it('tab chưa có mã nào bắt đầu từ 0001; tab mẫu dùng tiền tố MAU', () => {
    expect(ctx.maTiepTheo_('Lead MKT T02-2027', [])).toBe('MKT2702-0001');
    expect(ctx.maTiepTheo_('MẪU Lead MKT (chuẩn)', ['MKTMAU-0002'])).toBe('MKTMAU-0003');
  });
});

describe('Lead MKT: danh sách phụ thuộc', () => {
  it('chỉ lấy mục đang dùng, đúng loại, đúng mục cha', () => {
    expect(ctx.locDsCon_(DANH_MUC, 'CHANNEL', 'Facebook Ads')).toEqual(['Inbox', 'Lead form']);
    expect(ctx.locDsCon_(DANH_MUC, 'CHANNEL', 'Hotline')).toEqual([]);
  });
  it('chọn Source thì xoá Channel, Medium cũ và gắn danh sách Channel theo Source', () => {
    const { sheet, cell } = fakeSheet('Lead MKT T01-2027');
    cell(3, COT.CHANNEL).value = 'Cũ';
    cell(3, COT.MEDIUM).value = 'Cũ';
    cell(3, COT.MEDIUM).list = ['Cũ'];
    ctx.onEdit(edit(sheet, 3, COT.SOURCE, 'Facebook Ads'));
    expect(cell(3, COT.CHANNEL)).toEqual({ value: '', list: ['Inbox', 'Lead form'] });
    expect(cell(3, COT.MEDIUM)).toEqual({ value: '', list: null });
  });
  it('mục cha không có tầng dưới (Hotline) thì bỏ danh sách chọn', () => {
    const { sheet, cell } = fakeSheet('Lead MKT T01-2027');
    cell(4, COT.CHANNEL).list = ['Inbox'];
    ctx.onEdit(edit(sheet, 4, COT.SOURCE, 'Hotline'));
    expect(cell(4, COT.CHANNEL).list).toBeNull();
  });
  it('chọn Giai đoạn thì gắn danh sách Nhóm con', () => {
    const { sheet, cell } = fakeSheet('Lead MKT T01-2027');
    ctx.onEdit(edit(sheet, 5, COT.GIAI_DOAN, 'Đang chăm sóc'));
    expect(cell(5, COT.NHOM_CON).list).toEqual(['Hẹn gọi lại']);
  });
});

describe('Lead MKT: tự điền mã khi nhập SĐT', () => {
  it('nhập SĐT ở dòng chưa có mã thì điền mã kế tiếp', () => {
    const { sheet, cell } = fakeSheet('Lead MKT T01-2027');
    cell(3, COT.MA).value = 'MKT2701-0001';
    ctx.onEdit(edit(sheet, 4, COT.SDT, '0900000001'));
    expect(cell(4, COT.MA).value).toBe('MKT2701-0002');
  });
  it('chặn: dòng đã có mã thì không ghi đè', () => {
    const { sheet, cell } = fakeSheet('Lead MKT T01-2027');
    cell(3, COT.MA).value = 'MKT2701-0005';
    ctx.onEdit(edit(sheet, 3, COT.SDT, '0900000002'));
    expect(cell(3, COT.MA).value).toBe('MKT2701-0005');
  });
  it('chặn: tab CS4 tự động, dòng tiêu đề và sửa nhiều ô cùng lúc thì không làm gì', () => {
    const cs4 = fakeSheet('Lead MKT T01-2027 · CS4 (tự động)');
    ctx.onEdit(edit(cs4.sheet, 3, COT.SDT, '0900000003'));
    expect(cs4.cell(3, COT.MA).value).toBe('');
    const tay = fakeSheet('Lead MKT T01-2027');
    ctx.onEdit(edit(tay.sheet, 2, COT.SDT, 'SĐT'));
    expect(tay.cell(2, COT.MA).value).toBe('');
    ctx.onEdit({ range: tay.sheet.getRange(3, COT.SOURCE, 2, 1) });
    expect(tay.cell(3, COT.CHANNEL).list).toBeNull();
  });
});
