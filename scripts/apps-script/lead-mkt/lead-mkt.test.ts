// Kiểm script Apps Script «Lead MKT 2027» (việc 15.3, Q-92; Q-115 tab theo cơ sở) bằng SpreadsheetApp giả trong vm. Dữ liệu giả, không id file hay khoá.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { runInNewContext } from 'node:vm';
import { describe, expect, it } from 'vitest';

type Cell = { value: unknown; list: string[] | null; format: string | null };
type Ctx = Record<string, unknown> & {
  thangCuaNgay_: (v: unknown) => string;
  maTiepTheo_: (thang: string, daCo: unknown[]) => string;
  locCoSo_: (dong: unknown[][]) => string[];
  dsTabLead_: (coSo: string[]) => string[];
  laTabTay_: (ten: string, coSo: string[]) => boolean;
  chuCot_: (n: number) => string;
  congThucGop_: (tabs: string[]) => string;
  locDsCon_: (dong: unknown[][], loai: string, cha: string) => string[];
  onEdit: (e: unknown) => void;
};

const SRC = readFileSync(join(__dirname, 'LeadMkt.gs'), 'utf8');
const LOCKS = { taken: 0, released: 0 };

// Bảng gốc DANH_MUC giả: [loai, ten, cha, ma, dang_dung].
const DANH_MUC: unknown[][] = [
  ['CHANNEL', 'Inbox', 'Facebook Ads', 'INBOX', 'Có'],
  ['CHANNEL', 'Lead form', 'Facebook Ads', 'LEAD_FORM', 'Có'],
  ['CHANNEL', 'Kênh cũ', 'Facebook Ads', 'CU', 'Không'],
  ['MEDIUM', 'Page T1', 'Inbox', 'T1', 'Có'],
  ['NHOM_CON', 'Hẹn gọi lại', 'Đang chăm sóc', 'HEN', 'Có'],
];
// Cột danh sách «Cơ sở» (M) của DANH_MUC giả: giá trị công thức FILTER, có ô trống ở cuối.
const CO_SO: unknown[][] = [['CS1'], ['CS2'], ['CS4'], ['CS5'], ['ONLINE'], [''], ['']];

/** Sheet giả: ô theo (dòng, cột), danh sách chọn và định dạng theo ô. */
function fakeSheet(name: string, rows = 20) {
  const cells = new Map<string, Cell>();
  const cell = (r: number, c: number) => {
    const k = `${r}:${c}`;
    if (!cells.has(k)) cells.set(k, { value: '', list: null, format: null });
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
    const o = {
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
        return o;
      },
      setNumberFormat: (f: string) => (each((x) => (x.format = f)), o),
      clearContent: () => (each((x) => (x.value = '')), o),
      clearDataValidations: () => (each((x) => (x.list = null)), o),
      setDataValidation: (rule: { list: string[] }) => (each((x) => (x.list = rule.list)), o),
    };
    return o;
  }
  return { sheet, cell };
}

/** Các tab lead giả của file đang mở (cho mã lead toàn file). */
const TABS = new Map<string, ReturnType<typeof fakeSheet>['sheet']>();

function load(): Ctx {
  const dm = {
    getLastRow: () => CO_SO.length + 1,
    getRange: (_r: number, c: number) => ({ getValues: () => (c === 13 ? CO_SO : DANH_MUC) }),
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
        getSheetByName: (n: string) => (n === 'DANH_MUC' ? dm : (TABS.get(n) ?? null)),
        toast: () => undefined,
        getSpreadsheetTimeZone: () => 'Asia/Ho_Chi_Minh',
      }),
      newDataValidation: builder,
      flush: () => undefined,
    },
    // Ngày giờ giả cho «Ngày nhận trống thì lấy hôm nay» (homNay_): chỉ cần ra một ô ngày.
    Utilities: {
      formatDate: (d: Date) => d.toISOString().slice(0, 10),
      parseDate: (t: string) => new Date(t + 'T00:00:00+07:00'),
    },
    // Khoá tài liệu giả: ghi lại số lần lấy, nhả để bài kiểm onEdit cấp mã trong khoá.
    LockService: {
      getDocumentLock: () => ({
        tryLock: () => ((LOCKS.taken += 1), true),
        releaseLock: () => (LOCKS.released += 1),
      }),
    },
  };
  runInNewContext(SRC, ctx);
  return ctx as Ctx;
}

const edit = (sh: ReturnType<typeof fakeSheet>['sheet'], r: number, c: number, v: unknown) => {
  sh.getRange(r, c).setValue(v);
  return { range: sh.getRange(r, c) };
};

/** Tab cơ sở giả, đăng ký vào file. */
function tab(name: string) {
  const t = fakeSheet(name);
  TABS.set(name, t.sheet);
  return t;
}

const ctx = load();
const COT = {
  MA: 1,
  NGAY: 2,
  CO_SO: 3,
  SOURCE: 4,
  CHANNEL: 5,
  MEDIUM: 6,
  SDT: 9,
  GIAI_DOAN: 17,
  NHOM_CON: 18,
  THANG: 27,
};

describe('Lead MKT: tab theo cơ sở (Q-115)', () => {
  it('cơ sở đọc từ cột M của DANH_MUC, bỏ ô trống và trùng', () => {
    expect(ctx.locCoSo_(CO_SO)).toEqual(['CS1', 'CS2', 'CS4', 'CS5', 'ONLINE']);
    expect(ctx.locCoSo_([['CS1'], [' CS1 '], [null]])).toEqual(['CS1']);
  });
  it('tab lead: mỗi cơ sở nhập tay một tab, cơ sở tự động thành «CS4 (tự động)»', () => {
    const cs = ['CS1', 'CS2', 'CS4', 'CS5', 'ONLINE'];
    expect(ctx.dsTabLead_(cs)).toEqual(['CS1', 'CS2', 'CS5', 'ONLINE', 'CS4 (tự động)']);
    expect(ctx.laTabTay_('ONLINE', cs)).toBe(true);
    expect(ctx.laTabTay_('MẪU Lead MKT (chuẩn)', cs)).toBe(true);
    expect(ctx.laTabTay_('CS4 (tự động)', cs)).toBe(false);
    expect(ctx.laTabTay_('CS4', cs)).toBe(false);
    expect(ctx.laTabTay_('DANH_MUC', cs)).toBe(false);
  });
});

describe('Lead MKT: cột Tháng', () => {
  it('đọc tháng từ ô ngày, chữ dd/mm/yyyy (kèm giờ) và yyyy-mm-dd', () => {
    expect(ctx.thangCuaNgay_(new Date(2027, 0, 15))).toBe('2027-01');
    expect(ctx.thangCuaNgay_('05/03/2027 09:30')).toBe('2027-03');
    expect(ctx.thangCuaNgay_('2026-12-31')).toBe('2026-12');
  });
  it('ô trống hoặc sai dạng thì để trống', () => {
    expect(ctx.thangCuaNgay_('')).toBe('');
    expect(ctx.thangCuaNgay_('hôm qua')).toBe('');
    expect(ctx.thangCuaNgay_('05/13/2027')).toBe('');
  });
  it('sửa Ngày giờ nhận thì điền Tháng dạng chữ', () => {
    const { sheet, cell } = tab('CS1');
    ctx.onEdit(edit(sheet, 3, COT.NGAY, '20/02/2027 08:00'));
    expect(cell(3, COT.THANG).value).toBe('2027-02');
    expect(cell(3, COT.THANG).format).toBe('@');
  });
});

describe('Lead MKT: mã lead theo tháng của dòng, trên toàn file', () => {
  it('số lớn nhất cùng tiền tố tháng cộng 1, bốn chữ số; bỏ mã của tháng khác', () => {
    expect(ctx.maTiepTheo_('2027-01', ['MKT2701-0001', 'MKT2701-0007', 'MKT2612-0099', ''])).toBe(
      'MKT2701-0008',
    );
    expect(ctx.maTiepTheo_('2027-02', [])).toBe('MKT2702-0001');
  });
  it('nhập SĐT: mã theo tháng của Ngày giờ nhận, đếm cả mã ở tab cơ sở khác', () => {
    TABS.clear();
    const cs2 = tab('CS2');
    cs2.cell(3, COT.MA).value = 'MKT2701-0004';
    const online = tab('ONLINE');
    online.cell(3, COT.MA).value = 'MKT2702-0009';
    const cs1 = tab('CS1');
    cs1.cell(3, COT.NGAY).value = '15/01/2027';
    ctx.onEdit(edit(cs1.sheet, 3, COT.SDT, '0900000001'));
    expect(cs1.cell(3, COT.MA).value).toBe('MKT2701-0005');
    expect(cs1.cell(3, COT.THANG).value).toBe('2027-01');
  });
  it('nhập SĐT: cấp mã trong khoá tài liệu (cùng khoá với bảng Hẹn test), xong thì nhả khoá', () => {
    TABS.clear();
    const t = tab('CS1');
    const truoc = { ...LOCKS };
    ctx.onEdit(edit(t.sheet, 3, COT.SDT, '0900000001'));
    expect(LOCKS.taken - truoc.taken).toBe(1);
    expect(LOCKS.released - truoc.released).toBe(1);
  });
  it('nhập SĐT: cột Cơ sở trống thì điền tên tab, đã có thì giữ', () => {
    TABS.clear();
    const t = tab('CS5');
    ctx.onEdit(edit(t.sheet, 3, COT.SDT, '0900000002'));
    expect(t.cell(3, COT.CO_SO).value).toBe('CS5');
    t.cell(4, COT.CO_SO).value = 'CS1';
    ctx.onEdit(edit(t.sheet, 4, COT.SDT, '0900000003'));
    expect(t.cell(4, COT.CO_SO).value).toBe('CS1');
  });
  it('chặn: dòng đã có mã thì không ghi đè', () => {
    TABS.clear();
    const { sheet, cell } = tab('CS1');
    cell(3, COT.MA).value = 'MKT2701-0005';
    ctx.onEdit(edit(sheet, 3, COT.SDT, '0900000002'));
    expect(cell(3, COT.MA).value).toBe('MKT2701-0005');
  });
  it('chặn: tab tự động, tab không phải cơ sở, dòng tiêu đề và sửa nhiều ô cùng lúc thì không làm gì', () => {
    const tuDong = fakeSheet('CS4 (tự động)');
    ctx.onEdit(edit(tuDong.sheet, 3, COT.SDT, '0900000003'));
    expect(tuDong.cell(3, COT.MA).value).toBe('');
    const la = fakeSheet('Lead MKT T01-2027');
    ctx.onEdit(edit(la.sheet, 3, COT.SDT, '0900000004'));
    expect(la.cell(3, COT.MA).value).toBe('');
    const tay = fakeSheet('CS1');
    ctx.onEdit(edit(tay.sheet, 2, COT.SDT, 'SĐT'));
    expect(tay.cell(2, COT.MA).value).toBe('');
    ctx.onEdit({ range: tay.sheet.getRange(3, COT.SOURCE, 2, 1) });
    expect(tay.cell(3, COT.CHANNEL).list).toBeNull();
  });
});

describe('Lead MKT: danh sách phụ thuộc', () => {
  it('chỉ lấy mục đang dùng, đúng loại, đúng mục cha', () => {
    expect(ctx.locDsCon_(DANH_MUC, 'CHANNEL', 'Facebook Ads')).toEqual(['Inbox', 'Lead form']);
    expect(ctx.locDsCon_(DANH_MUC, 'CHANNEL', 'Hotline')).toEqual([]);
  });
  it('chọn Source thì xoá Channel, Medium cũ và gắn danh sách Channel theo Source', () => {
    const { sheet, cell } = fakeSheet('CS1');
    cell(3, COT.CHANNEL).value = 'Cũ';
    cell(3, COT.MEDIUM).value = 'Cũ';
    cell(3, COT.MEDIUM).list = ['Cũ'];
    ctx.onEdit(edit(sheet, 3, COT.SOURCE, 'Facebook Ads'));
    expect(cell(3, COT.CHANNEL)).toEqual({ value: '', list: ['Inbox', 'Lead form'], format: null });
    expect(cell(3, COT.MEDIUM)).toEqual({ value: '', list: null, format: null });
  });
  it('mục cha không có tầng dưới (Hotline) thì bỏ danh sách chọn', () => {
    const { sheet, cell } = fakeSheet('ONLINE');
    cell(4, COT.CHANNEL).list = ['Inbox'];
    ctx.onEdit(edit(sheet, 4, COT.SOURCE, 'Hotline'));
    expect(cell(4, COT.CHANNEL).list).toBeNull();
  });
  it('chọn Giai đoạn thì gắn danh sách Nhóm con', () => {
    const { sheet, cell } = fakeSheet('CS2');
    ctx.onEdit(edit(sheet, 5, COT.GIAI_DOAN, 'Đang chăm sóc'));
    expect(cell(5, COT.NHOM_CON).list).toEqual(['Hẹn gọi lại']);
  });
});

describe('Lead MKT: báo cáo theo Tháng + Cơ sở', () => {
  it('_GOP giữ lead không có SĐT nếu có mã lead (Col9 hoặc Col1), không chỉ lọc theo SĐT', () => {
    const f = ctx.congThucGop_(['CS1']);
    expect(f).toContain('where (Col9 is not null or Col1 is not null)');
    expect(f).not.toContain('where Col9 is not null"');
  });
  it('chữ cột: 29 → AC', () => {
    expect(ctx.chuCot_(13)).toBe('M');
    expect(ctx.chuCot_(29)).toBe('AC');
  });
  it('_GOP gộp mọi tab cơ sở, lọc theo ô Tháng (C3) và Cơ sở (C4, Tất cả = mọi cơ sở)', () => {
    const f = ctx.congThucGop_(['CS1', 'CS4 (tự động)']);
    expect(f).toBe(
      "=IFERROR(QUERY({'CS1'!A3:AC;'CS4 (tự động)'!A3:AC},\"select * where (Col9 is not null or Col1 is not null)\"" +
        '&IF(\'Báo cáo\'!C3="",""," and Col27 = \'"&SUBSTITUTE(\'Báo cáo\'!C3,"\'","\'\'")&"\'")' +
        '&IF(OR(\'Báo cáo\'!C4="",\'Báo cáo\'!C4="Tất cả"),""," and Col3 = \'"&SUBSTITUTE(\'Báo cáo\'!C4,"\'","\'\'")&"\'"),0),"")',
    );
  });
});

/** File giả cho taoTabCoSo + capNhatBaoCao: ghi lại thao tác theo tab; ô có công thức ở dòng 3 của tab mẫu. */
function fileGia(mauCols: number) {
  const ops: string[] = [];
  const tabs = new Map<string, ReturnType<typeof tabGia>>();
  function tabGia(ten: string, cols: number, congThuc: Record<number, string>) {
    let maxCols = cols;
    const ct = { ...congThuc };
    const t = {
      ct,
      getName: () => ten,
      getMaxRows: () => 100,
      getMaxColumns: () => maxCols,
      getSheetId: () => 1,
      insertColumnsAfter: (after: number, n: number) => {
        ops.push(`${ten}: insert ${after},${n}`);
        maxCols += n;
      },
      setName: (n: string) => {
        const moi = tabGia(n, maxCols, ct);
        tabs.set(n, moi);
        return moi;
      },
      copyTo: () => t,
      getFilter: () => null,
      hideSheet: () => ops.push(`${ten}: hide`),
      protect: () => {
        const p = { setDescription: () => p, removeEditors: () => p, getEditors: () => [] };
        return p;
      },
      getRange: (a: number | string, c = 1, n = 1, m = 1) => {
        const r = typeof a === 'string' ? a : `${a},${c},${n},${m}`;
        return {
          getFormulas: () => [
            Array.from({ length: m }, (_, j) => (a === 3 ? (ct[c + j] ?? '') : '')),
          ],
          clearContent: () => {
            ops.push(`${ten}: clear ${r}`);
            if (typeof a === 'number' && a <= 3 && a + n > 3)
              for (let j = c; j < c + m; j++) delete ct[j];
          },
          setFormula: (f: string) => {
            ops.push(`${ten}: formula ${r}`);
            if (a === 3) ct[c] = f;
          },
          setValues: () => {
            if (typeof a === 'number' && c + m - 1 > maxCols) throw new Error('quá số cột của tab');
            ops.push(`${ten}: values ${r}`);
          },
          setValue: () => ops.push(`${ten}: value ${r}`),
          getValue: () => '',
          setNumberFormat: () => undefined,
          setDataValidation: () => undefined,
          createFilter: () => undefined,
        };
      },
    };
    return t;
  }
  tabs.set(
    'MẪU Lead MKT (chuẩn)',
    tabGia('MẪU Lead MKT (chuẩn)', mauCols, { 26: '=ARRAYFORMULA(canh_bao)' }),
  );
  tabs.set('Báo cáo', tabGia('Báo cáo', 10, {}));
  tabs.set('_GOP', tabGia('_GOP', 32, {}));
  const dm = {
    getLastRow: () => CO_SO.length + 1,
    getRange: () => ({ getValues: () => [['CS1'], ['CS4']] }),
  };
  const b = {
    requireValueInList: () => b,
    setAllowInvalid: () => b,
    build: () => ({}),
  };
  const ss = {
    getSheetByName: (n: string) => (n === 'DANH_MUC' ? dm : (tabs.get(n) ?? null)),
    insertSheet: () => {
      throw new Error('không được tạo _GOP mới');
    },
    toast: () => undefined,
  };
  const c: Record<string, unknown> = {
    SpreadsheetApp: { getActive: () => ss, newDataValidation: () => b },
  };
  runInNewContext(SRC, c);
  return { ctx: c as Record<string, () => void>, ops, tabs };
}

describe('Lead MKT: tạo tab cơ sở không mất công thức Cảnh báo, tab mẫu 26 cột', () => {
  it('tab mới giữ công thức mảng Cảnh báo ở Z3 sau khi làm trống dữ liệu', () => {
    const f = fileGia(29);
    f.ctx.taoTabCoSo!();
    for (const ten of ['CS1', 'CS4 (tự động)']) {
      expect(f.tabs.get(ten)?.ct[26]).toBe('=ARRAYFORMULA(canh_bao)');
      expect(f.ops).toContain(`${ten}: formula 3,26,1,1`);
    }
  });
  it('tab mẫu 26 cột: tự thêm 3 cột trước khi ghi tiêu đề Tháng, Cần xem, Nguồn dòng', () => {
    const f = fileGia(26);
    f.ctx.taoTabCoSo!();
    expect(f.ops[0]).toBe('MẪU Lead MKT (chuẩn): insert 26,3');
    expect(f.ops).toContain('MẪU Lead MKT (chuẩn): values 2,27,1,3');
  });
  it('Cập nhật báo cáo chỉ ghi công thức _GOP!A1: không xoá, không chèn cột (giữ AD, AE, AF)', () => {
    const f = fileGia(29);
    f.ctx.taoTabCoSo!(); // tạo tab rồi tự gọi capNhatBaoCao
    f.ctx.capNhatBaoCao!();
    expect(f.ops.filter((o) => o.startsWith('_GOP:'))).toEqual([
      '_GOP: formula A1',
      '_GOP: hide',
      '_GOP: formula A1',
      '_GOP: hide',
    ]);
  });
});
