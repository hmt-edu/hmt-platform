// @ts-nocheck: bộ thử của Chat viết JS gọn, không kiểm kiểu.
// SpreadsheetApp giả; UI chạy thật trong Chromium, google.script.run nối vào vm.
const fs = require('fs'),
  vm = require('vm');
const chuoi = () =>
  new Proxy(
    {},
    {
      get: (t, k, p) =>
        k === 'build'
          ? () => ({ ds: t.ds })
          : k === 'requireValueInList'
            ? (d) => {
                t.ds = d;
                return p;
              }
            : () => p,
      set: (t, k, v) => ((t[k] = v), true),
    },
  );
function mk(name, rows = 80, cols = 18) {
  const c = {};
  let fm = {};
  const sh0 = {
    _n: name,
    _c: c,
    _v: {},
    _an: [],
    _fm: fm,
    getName: () => sh0._n,
    getParent: () => ss,
    getMaxRows: () => rows,
    getMaxColumns: () => cols,
    insertColumnsAfter(a, n) {
      for (const K of [c, sh0._v]) {
        const x = Object.entries(K).map(([k, v]) => [k.split(':').map(Number), v]);
        for (const k in K) delete K[k];
        x.forEach(([[r, k], v]) => (K[r + ':' + (k > a ? k + n : k)] = v));
      }
      cols += n;
    },
    deleteColumns(a, n) {
      for (const k in c) if (+k.split(':')[1] >= a) delete c[k];
      cols -= n;
    },
    insertRowsAfter(a, n) {
      rows += n;
    },
    setColumnWidth(a) {
      if (a > cols) throw new Error('cot ngoai gioi han');
    },
    hideColumns(a, n) {
      if (a + (n || 1) - 1 > cols) throw new Error('cot ngoai gioi han');
      sh0._an.push(a);
    },
    showColumns() {
      sh0._an = [];
    },
    getFilter: () => null,
    protect: () => chuoi(),
    getProtections: () => sh0._bv || [],
    hideSheet() {
      sh0._hs = 1;
    },
    setName(n) {
      delete S[sh0._n];
      sh0._n = n;
      S[n] = sh;
      return sh;
    },
    copyTo() {
      const m = mk('Bản sao ' + sh0._n, rows, cols);
      Object.assign(m._c, c);
      S[m._n] = m;
      return m;
    },
    showSheet() {
      sh0._hs = 0;
    },
    getLastRow() {
      let m = 0;
      for (const k in c) if (c[k] !== '' && c[k] != null) m = Math.max(m, +k.split(':')[0]);
      return m;
    },
    getActiveRange: () => null,
    getRange(r, k, nr = 1, nk = 1) {
      if (typeof r === 'string')
        return new Proxy(
          {},
          {
            get: (_, m) =>
              m === 'setFormula'
                ? (f) => {
                    sh0._f = f;
                    return chuoi();
                  }
                : m === 'getValue'
                  ? () => ''
                  : () => chuoi(),
          },
        );
      const g = (i, j) => {
        const v = c[r + i + ':' + (k + j)];
        return v === undefined ? '' : v;
      };
      const o = {
        getRow: () => r,
        getColumn: () => k,
        getNumRows: () => nr,
        getNumColumns: () => nk,
        getSheet: () => sh,
        getValue: () => g(0, 0),
        getValues: () =>
          Array.from({ length: nr }, (_, i) => Array.from({ length: nk }, (_, j) => g(i, j))),
        setNumberFormat(f) {
          if (f === '@')
            for (let i = 0; i < nr; i++)
              for (let j = 0; j < nk; j++) {
                const q = r + i + ':' + (k + j);
                if (c[q] instanceof Date) c[q] = 'ngay thanh chu';
              }
          return P;
        },
        setValue(v) {
          c[r + ':' + k] = v;
          return P;
        },
        setValues(a) {
          if (a.length !== nr || a[0].length !== nk) throw new Error('lech kich thuoc');
          a.forEach((x, i) => x.forEach((v, j) => (c[r + i + ':' + (k + j)] = v)));
          if (sh0._n.startsWith('Hẹn test ') && r > 1 && nk === 29) thuTu.push([sh0._n, r]);
          return P;
        },
        clearContent() {
          for (let i = 0; i < nr; i++) for (let j = 0; j < nk; j++) delete c[r + i + ':' + (k + j)];
          return P;
        },
        clear() {
          return o.clearContent();
        },
        setDataValidation(v) {
          sh0._v[r + ':' + k] = v;
          return P;
        },
        clearDataValidations() {
          if (nr === 1 && nk === 1) sh0._v[r + ':' + k] = null;
          return P;
        },
        setDataValidations(a) {
          a.forEach((x, i) => x.forEach((v, j) => (sh0._v[r + i + ':' + (k + j)] = v)));
          return P;
        },
        createTextFinder: (t) => ({
          matchEntireCell() {
            return this;
          },
          findNext() {
            for (let i = 0; i < nr; i++) if (String(g(i, 0)) === t) return sh.getRange(r + i, k);
            return null;
          },
        }),
      };
      const P = new Proxy(o, { get: (t, m) => (m in t ? t[m] : () => P) });
      return P;
    },
  };
  const sh = new Proxy(sh0, { get: (t, m) => (m in t ? t[m] : () => undefined) });
  return sh;
}
const thuTu = [];
const S = {};
const ss = {
  _act: null,
  getSheetByName: (n) => S[n] || null,
  getSheets: () => Object.values(S),
  getNumSheets: () => 9,
  insertSheet(n) {
    if (S[n]) throw new Error('trung ten tab');
    S[n] = mk(n, 80, 26);
    ss._act = n;
    return S[n];
  },
  getActiveSheet: () => S[ss._act],
  setActiveSheet(s) {
    ss._act = s._n;
  },
  getSpreadsheetTimeZone: () => 'Asia/Saigon',
  toast(m) {
    ss._t = m;
  },
};
const p2 = (n) => ('0' + n).slice(-2);
const Utilities = {
  formatDate(d, tz, f) {
    const x = new Date(d.getTime() + 7 * 36e5);
    if (f === 'Z') return '+0700';
    return f
      .replace('yyyy', x.getUTCFullYear())
      .replace('yy', String(x.getUTCFullYear()).slice(2))
      .replace('yyyy', x.getUTCFullYear())
      .replace('MM', p2(x.getUTCMonth() + 1))
      .replace('dd', p2(x.getUTCDate()))
      .replace('HH', p2(x.getUTCHours()))
      .replace('mm', p2(x.getUTCMinutes()));
  },
  parseDate: (s) => new Date(s + 'T00:00:00+07:00'),
};
const kho = {};
const menu = [];
const ui = {
  createMenu: (t) => {
    const m = {
      t,
      i: [],
      addItem(a, f) {
        m.i.push([a, f]);
        return m;
      },
      addSeparator() {
        return m;
      },
      addToUi() {
        menu.push(m);
      },
    };
    return m;
  },
};
const ctx = {
  SpreadsheetApp: {
    getActive: () => ss,
    flush() {},
    WrapStrategy: {},
    ProtectionType: {},
    newConditionalFormatRule: chuoi,
    newDataValidation: chuoi,
    getUi: () => ui,
  },
  Utilities,
  LockService: { getDocumentLock: () => ({ tryLock: () => true, releaseLock() {} }) },
  console: { log() {} },
  Date,
  CacheService: {
    getDocumentCache: () => ({
      get: (k) => kho[k] || null,
      put(k, v) {
        kho[k] = v;
      },
      remove(k) {
        delete kho[k];
      },
      removeAll(a) {
        a.forEach((k) => delete kho[k]);
      },
    }),
  },
};
vm.createContext(ctx);
vm.runInContext(
  fs.readFileSync(__dirname + '/../LeadMkt.gs', 'utf8') +
    '\n' +
    fs.readFileSync(__dirname + '/../HenTest.gs', 'utf8'),
  ctx,
);
const dm = (S['DANH_MUC'] = mk('DANH_MUC', 300, 16));
dm._bv = [{ canEdit: () => true, isWarningOnly: () => false }];
let i = 2;
const add = (a, b, c = '', d = '') => dm.getRange(i++, 1, 1, 5).setValues([[a, b, c, d, 'Có']]);
const L = [
  '',
  '',
  'L2 · Chưa liên hệ được',
  'L3 · Không có nhu cầu',
  'L4 · Khách hàng tiềm năng',
  'L5 · Đồng ý tham gia test',
  'L6 · Đã tham gia test',
  'L7 · Tư vấn',
  'L8 · Đăng ký học',
];
[
  ['L4A · Tiềm năng, cần gửi thêm thông tin', 4],
  ['L5A · Đồng ý tham gia test', 5],
  ['L5B · Đồng ý tham gia test, đã xếp lớp thành công', 5],
  ['L5C · Huỷ test, không liên hệ được', 5],
  ['L5H · Huỷ test, con ốm', 5],
  ['L5M · Huỷ test, lý do khác', 5],
  ['L6A · Đã tham gia test, chưa có kết quả test', 6],
  ['L6B · Đã tham gia test, có kết quả test, cần phân loại', 6],
  ['L8D · Đã chốt – đơn trên Sheet', 8],
].forEach(([t, l]) => add('NHOM_CON', t, L[l], t.slice(0, 3)));
L.filter(Boolean).forEach((x) => add('GIAI_DOAN', x));
[
  ['CHANNEL', 'Facebook Ads', 'Marketing'],
  ['CHANNEL', 'Zalo', 'Marketing'],
  ['CHANNEL', 'Cold Call', 'Telemarketing'],
  ['MEDIUM', 'Inbox', 'Facebook Ads'],
  ['MEDIUM', 'Chat', 'Facebook Ads'],
  ['MEDIUM', 'Buy', 'Cold Call'],
].forEach((x) => add(...x));
['CS1', 'CS2', 'CS4', 'CS5', 'ONLINE'].forEach((c, k) => {
  add('CO_SO', c);
  dm.getRange(2 + k, 13).setValue(c);
});
for (let k = 2; k <= 12; k++) add('KHOI', String(k));
add('NGUOI_PHU_TRACH', 'Tư vấn Một', 'CS1');
add('NGUOI_PHU_TRACH', 'Tư vấn Hai', 'CS2');
S['MẪU Lead MKT (chuẩn)'] = mk('MẪU Lead MKT (chuẩn)');
['CS1', 'CS2', 'CS5', 'ONLINE'].forEach((n) => (S[n] = mk(n)));
S['CS4 (tự động)'] = mk('CS4 (tự động)', 80, 29);
S['Báo cáo'] = mk('Báo cáo');
S['_GOP'] = mk('_GOP', 80, 32);
ss._act = 'CS1';
module.exports = {
  thuTu,
  ctx,
  S,
  ss,
  mk,
  menu,
  L,
  kho,
  run: (f, a) => {
    ctx.NHO_ = {};
    const r = ctx[f](...a);
    return r === undefined ? null : JSON.parse(JSON.stringify(r));
  },
};
