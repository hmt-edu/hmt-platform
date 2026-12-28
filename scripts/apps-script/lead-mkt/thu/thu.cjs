// @ts-nocheck: bộ thử của Chat viết JS gọn, không kiểm kiểu.
// Thử bảng Hẹn test (Chat, 28/12): giao diện thật trong Chromium, SpreadsheetApp giả (gia.cjs). Chạy: node scripts/apps-script/lead-mkt/thu/thu.cjs. Dữ liệu giả.
const { chromium } = require('playwright');
const G = require('./gia.cjs');
const { S, ss, ctx, L } = G;
let hong = 0,
  dat = 0;
const ok = (t, x, y) => {
  if (x) dat++;
  else {
    hong++;
    console.log('  HỎNG', t, y === undefined ? '' : JSON.stringify(y));
  }
};
const C = ctx.HMT.COT;
const nem = (t, f, re) => {
  try {
    f();
    ok(t, false, 'khong nem loi');
  } catch (e) {
    ok(t, !re || re.test(e.message), e.message);
  }
};
const hen = (r) => {
  const o = {};
  ctx.HT.COT.forEach((c, i) => {
    const w = G.thuTu[r - 2];
    o[c] = w ? S[w[0]].getRange(w[1], i + 1).getValue() : '';
  });
  return o;
};
const lay = (t, r, c) => S[t].getRange(r, C[c]).getValue();
const dat1 = (t, r, o) => Object.keys(o).forEach((k) => S[t].getRange(r, C[k]).setValue(o[k]));
const sua = (t, r, c, v) => {
  const x = S[t].getRange(r, C[c]);
  x.setValue(v);
  ctx.onEdit({ range: x });
};
(async () => {
  // menu
  ctx.onOpen();
  ok(
    'quan tri thay 2 menu',
    G.menu.length === 2 && G.menu[0].t === 'Hẹn test' && G.menu[0].i.length === 1,
  );
  G.menu.length = 0;
  S['DANH_MUC']._bv = [{ canEdit: () => false, isWarningOnly: () => false }];
  ctx.onOpen();
  ok('nhan vien chi thay Hen test', G.menu.length === 1);
  for (const f of [
    'capNhatDanhMuc',
    'capNhatBaoCao',
    'taoTabCoSo',
    'chayDongBoCs4',
    'hienTabCauHinh',
    'anTabCauHinh',
    'chuyenKhuonGon',
  ])
    nem('chan ' + f, () => ctx[f](), /quản trị/);
  S['DANH_MUC']._bv = [];
  G.menu.length = 0;
  ctx.onOpen();
  ok('chua khoa DANH_MUC thi khong hien', G.menu.length === 1);
  S['DANH_MUC']._bv = [{ canEdit: () => true, isWarningOnly: () => false }];
  // chuyển khuôn 29 → 15
  {
    const s = (S['CS2'] = G.mk('CS2', 80, 29));
    s.getRange(2, 1).setValue('Mã lead');
    const d = new Date('2026-12-01T00:00:00+07:00');
    const h = (r, o) => Object.keys(o).forEach((k) => s.getRange(r, +k).setValue(o[k]));
    h(3, {
      1: 'CU-1',
      2: d,
      3: 'CS2',
      4: 'Marketing',
      5: 'Facebook Ads',
      6: 'Inbox',
      8: 'PH 1',
      9: '0911111111',
      10: 'HS 1',
      11: '8',
      13: 'THCS Mẫu',
      15: 'Toán',
      16: 'Tư vấn Hai',
      17: L[8],
      18: 'L8D · Đã chốt – đơn trên Sheet',
      25: 'gọi rồi',
    });
    h(5, {
      1: 'CU-2',
      2: d,
      5: 'Zalo',
      8: 'PH 2',
      9: '0922222222',
      13: 'Yên Hòa',
      25: 'học trường yên hòa',
      24: d,
    });
    h(6, { 27: '2026-12' });
    ctx.chuyenKhuonGon();
    ok(
      'chuyen du dong',
      lay('CS2', 2, 'MA') === 'CU-1' &&
        lay('CS2', 3, 'MA') === 'CU-2' &&
        lay('CS2', 4, 'MA') === '',
    );
    ok(
      'cot dung',
      lay('CS2', 2, 'CHANNEL') === 'Facebook Ads' &&
        lay('CS2', 2, 'SDT') === '0911111111' &&
        lay('CS2', 2, 'NHU_CAU') === 'Toán' &&
        lay('CS2', 2, 'NGAY') === d &&
        lay('CS2', 3, 'CHOT') === d,
    );
    ok(
      'truong vao ghi chu',
      lay('CS2', 2, 'GHI_CHU') === 'gọi rồi · Trường: THCS Mẫu' &&
        lay('CS2', 3, 'GHI_CHU') === 'học trường yên hòa',
    );
    ok(
      'con 18 cot, co source',
      s.getMaxColumns() === 18 && lay('CS2', 2, 'SOURCE') === 'Marketing',
    );
    ok(
      'medium theo dong',
      s._v['2:' + C.MEDIUM].ds.length === 2 &&
        s._v['3:' + C.MEDIUM] === null &&
        s._v['4:' + C.MEDIUM] === null,
    );
    ok('nguoi co so minh dung truoc', s._v['2:' + C.NGUOI].ds[0] === 'Tư vấn Hai');
    const t = lay('CS2', 2, 'GHI_CHU');
    ctx.chuyenKhuonGon();
    ok('chay lai khong doi', lay('CS2', 2, 'GHI_CHU') === t);
    ctx.capNhatDanhMuc();
    ok(
      'ngay van la ngay',
      lay('CS2', 2, 'NGAY') === d && lay('CS2', 3, 'CHOT') === d,
      lay('CS2', 2, 'NGAY'),
    );
    ok('cong thuc gop', /VSTACK/.test(S['_GOP']._f) && /CS4 \(tự động\)/.test(S['_GOP']._f));
  }
  ok('thang nam khi chuyen', lay('CS2', 2, 'THANG') === 12 && lay('CS2', 2, 'NAM') === 2026);
  // tách khách cũ 2026 ra tab riêng, chạy trên khuôn 15 cột đang có ở file thật
  {
    const G15 = [
      'Hẹn test',
      'Ngày nhận',
      'Channel',
      'Medium',
      'Tên phụ huynh',
      'SĐT',
      'Tên học sinh',
      'Khối',
      'Nhu cầu',
      'Phụ trách',
      'Giai đoạn',
      'Lý do',
      'Ghi chú',
      'Mã lead',
      'Ngày chốt',
    ];
    const cat = {};
    const giuS = { ...S };
    ['CS1', 'CS2', 'CS5', 'ONLINE', 'MẪU Lead MKT (chuẩn)'].forEach((n) => {
      S[n] = G.mk(n, 80, 15);
      S[n].getRange(1, 1, 1, 15).setValues([G15]);
    });
    ctx.NHO_ = {};
    delete S['Hẹn test CS2'];
    ['CS1', 'CS2', 'CS5', 'ONLINE'].forEach((c) => {
      S['Hẹn test ' + c] = G.mk('Hẹn test ' + c, 80, 29);
    });
    const d = new Date('2026-06-12T00:00:00+07:00');
    S['CS1'].getRange(2, 1, 3, 15).setValues([
      [
        '',
        d,
        'Facebook Ads',
        'Inbox',
        'PH 1',
        '0911111111',
        'HS 1',
        '1',
        'Toán',
        'Người Đã Nghỉ',
        L[8],
        'L8D · Đã chốt – đơn trên Sheet',
        'ghi chú',
        'CU-T6-2026-0001',
        d,
      ],
      [
        '',
        '',
        'Zalo',
        '',
        'PH 2',
        '0922222222',
        '',
        '8',
        '',
        'Tư vấn Một',
        L[4],
        '',
        '',
        'CU-T3-2026-0002',
        '',
      ],
      [
        '',
        d,
        'Zalo',
        '',
        'PH 3',
        '0933333333',
        '',
        '9',
        '',
        'Tư vấn Một',
        L[5],
        '',
        '',
        'CU-T6-2026-0003',
        '',
      ],
    ]);
    const co = JSON.stringify(S['CS1'].getRange(2, 1, 3, 15).getValues());
    ctx.tachNamCu();
    const m = S['CS1 2026'],
      v = m.getRange(2, 1, 3, 18).getValues();
    ok('du lieu nam yen', JSON.stringify(v.map((r) => [...r.slice(0, 2), ...r.slice(5)])) === co);
    ok('thang nam', v[0][2] === 6 && v[0][3] === 2026 && v[2][2] === 6);
    ok('source theo channel', v[0][4] === 'Marketing' && v[1][4] === 'Marketing');
    ok('thieu ngay lay theo ma', v[1][2] === 3 && v[1][3] === 2026, v[1]);
    ok(
      'nguoi nghi, khoi la nam trong danh sach tab cu',
      m._v['2:' + C.NGUOI].ds.includes('Người Đã Nghỉ') && m._v['2:' + C.KHOI].ds.includes('1'),
    );
    ok(
      'tab moi chi nguoi dang lam',
      !S['CS1']._v['2:' + C.NGUOI].ds.includes('Người Đã Nghỉ') &&
        !S['CS1']._v['2:' + C.KHOI].ds.includes('1'),
    );
    ok(
      '16 tab',
      ['CS1', 'CS2', 'CS5', 'ONLINE'].every(
        (c) => S[c] && S[c + ' 2026'] && S['Hẹn test ' + c] && S['Hẹn test ' + c + ' 2026'],
      ) && S['CS1'].getLastRow() === 1,
    );
    ok(
      'mau 17 cot',
      S['MẪU Lead MKT (chuẩn)'].getRange(1, 3).getValue() === 'Tháng' &&
        S['MẪU Lead MKT (chuẩn)'].getMaxColumns() === 18,
    );
    const f = S['_GOP']._f;
    ok(
      'bao cao gop ca hai nam, dung co so',
      f.includes("'CS1 2026'!B2:R") &&
        f.includes("'CS1'!B2:R") &&
        (f.match(/IF\(e="","CS1",""\)/g) || []).length === 2 &&
        !f.includes('"CS1 2026"'),
      f && f.slice(0, 400),
    );
    require('fs').writeFileSync(require('os').tmpdir() + '/hmt-hen-test-gop.txt', f);
    const truoc = JSON.stringify(Object.keys(S).sort()) + JSON.stringify(m._c);
    ctx.NHO_ = {};
    ctx.tachNamCu();
    ok(
      'chay lai khong doi',
      truoc === JSON.stringify(Object.keys(S).sort()) + JSON.stringify(m._c),
    );
    // hẹn khách cũ: vào tab hẹn 2026, cột Cơ sở vẫn CS1, sửa tay cập nhật đúng dòng lead
    G.thuTu.length = 0;
    ctx.NHO_ = {};
    const k = ctx.htHen({
      tab: 'CS1 2026',
      dong: 4,
      ma: 'CU-T6-2026-0003',
      hs: 'HS 3',
      namSinh: '2013',
      ngay: '2027-01-10',
      gio: '09:00',
      nguoi: 'Tư vấn Một',
      hinhThuc: 'Offline',
    });
    ok(
      'hen khach cu vao tab 2026',
      G.thuTu.length === 1 &&
        G.thuTu[0][0] === 'Hẹn test CS1 2026' &&
        hen(2)['Cơ sở'] === 'CS1' &&
        hen(2)['Cơ sở test'] === 'CS1',
      [G.thuTu, hen(2)],
    );
    ctx.NHO_ = {};
    const x = ctx.htDs().ds[0];
    ok('bang biet tab', x.cs === 'CS1' && x.tab === 'CS1 2026', x);
    ctx.htKetQua(k.ma, 'TEST', { diem: '8' }, x.tab);
    ok('lead cu len L6B', m.getRange(4, C.NHOM_CON).getValue().startsWith('L6B'));
    {
      const y = S['Hẹn test CS1 2026'].getRange(2, ctx.HT.COT.indexOf('Điểm') + 1);
      y.setValue('');
      ctx.onEdit({ range: y });
      ok('sua tay tab cu', m.getRange(4, C.NHOM_CON).getValue().startsWith('L6A'));
    }
    ss._act = 'CS1 2026';
    m.getRange(4, 1).setValue(true);
    const tk = ctx.htTick();
    ok(
      'tick tab cu',
      tk.cs === 'CS1' &&
        tk.leads.length === 1 &&
        tk.leads[0].tab === 'CS1 2026' &&
        tk.leads[0].coSo === 'CS1',
      tk,
    );
    ss._act = 'Hẹn test CS1 2026';
    ok('nhac dung tab', /«CS1 2026»/.test(ctx.htTick().loi));
    ss._act = 'CS1';
    // Tháng, Năm theo ngày; ngày 2026 ở tab mới thì nhắc
    const s = S['CS1'];
    sua('CS1', 2, 'NGAY', new Date('2027-02-03T00:00:00+07:00'));
    ok('doi ngay → thang nam', lay('CS1', 2, 'THANG') === 2 && lay('CS1', 2, 'NAM') === 2027);
    sua('CS1', 2, 'THANG', 9);
    ok('go tay thang bi tra lai', lay('CS1', 2, 'THANG') === 2);
    ss._t = '';
    sua('CS1', 2, 'NGAY', new Date('2026-12-30T00:00:00+07:00'));
    ok('ngay 2026 thi nhac', /CS1 2026/.test(ss._t), ss._t);
    sua('CS1', 2, 'NGAY', '');
    ok('xoa ngay', lay('CS1', 2, 'THANG') === '');
    sua('CS1', 3, 'SDT', '0900000123');
    ok(
      'sdt → ngay, thang, nam',
      lay('CS1', 3, 'THANG') ===
        new Date(lay('CS1', 3, 'NGAY').getTime() + 7 * 36e5).getUTCMonth() + 1 &&
        lay('CS1', 3, 'NAM') >= 2026,
    );
    // dán nhiều dòng: gắn lại danh sách, tính tháng năm
    s.getRange(5, 2, 2, 6).setValues([
      [new Date('2027-03-01T00:00:00+07:00'), '', '', '', 'Facebook Ads', 'Inbox'],
      [new Date('2027-04-01T00:00:00+07:00'), '', '', '', 'Cold Call', ''],
    ]);
    s._v['5:' + C.MEDIUM] = null;
    ctx.onEdit({ range: s.getRange(5, 2, 2, 6) });
    ok(
      'dan: thang nam, medium',
      lay('CS1', 5, 'THANG') === 3 &&
        lay('CS1', 6, 'THANG') === 4 &&
        s._v['5:' + C.MEDIUM].ds.length === 2 &&
        s._v['6:' + C.MEDIUM].ds.length === 1 &&
        lay('CS1', 5, 'SOURCE') === 'Marketing' &&
        lay('CS1', 6, 'SOURCE') === 'Telemarketing',
    );
    sua('CS1', 7, 'CHANNEL', 'Cold Call');
    ok('chon channel → source', lay('CS1', 7, 'SOURCE') === 'Telemarketing');
    sua('CS1', 7, 'SOURCE', 'Event');
    ok('go tay source tra lai', lay('CS1', 7, 'SOURCE') === 'Telemarketing');
    sua('CS1', 7, 'CHANNEL', '');
    ok('xoa channel', lay('CS1', 7, 'SOURCE') === '');
    // nâng 17 cột đang có ở file thật lên 18 bằng «Cập nhật danh mục»
    {
      const x = S['CS2 2026'];
      for (const k in x._c) delete x._c[k];
      x.deleteColumns(18, 1);
      x.getRange(1, 1, 1, 17).setValues([
        [
          'Hẹn test',
          'Ngày nhận',
          'Tháng',
          'Năm',
          'Channel',
          'Medium',
          'Tên phụ huynh',
          'SĐT',
          'Tên học sinh',
          'Khối',
          'Nhu cầu',
          'Phụ trách',
          'Giai đoạn',
          'Lý do',
          'Ghi chú',
          'Mã lead',
          'Ngày chốt',
        ],
      ]);
      const g = [
        [
          '',
          d,
          6,
          2026,
          'Facebook Ads',
          'Inbox',
          'PH 9',
          '0999999999',
          'HS 9',
          '8',
          'Toán',
          'Tư vấn Hai',
          L[5],
          'L5A · Đồng ý tham gia test',
          'g',
          'CU-9',
          d,
        ],
        [
          '',
          d,
          6,
          2026,
          'Cold Call',
          'Buy',
          'PH 8',
          '0999999998',
          '',
          '9',
          '',
          'Tư vấn Hai',
          L[4],
          '',
          '',
          'CU-8',
          '',
        ],
      ];
      x.getRange(2, 1, 2, 17).setValues(g);
      ctx.NHO_ = {};
      ctx.capNhatDanhMuc();
      const w = x.getRange(2, 1, 2, 18).getValues();
      ok(
        'nang 17 → 18',
        x.getMaxColumns() === 18 &&
          JSON.stringify(w.map((r) => [...r.slice(0, 4), ...r.slice(5)])) === JSON.stringify(g) &&
          w[0][4] === 'Marketing' &&
          w[1][4] === 'Telemarketing',
        w,
      );
      ok(
        'dropdown dung cot',
        x._v['2:' + C.MEDIUM].ds.includes('Inbox') &&
          x._v['2:' + C.NGUOI].ds.includes('Tư vấn Hai'),
      );
      const t1 = JSON.stringify(x._c);
      ctx.NHO_ = {};
      ctx.capNhatDanhMuc();
      ok('nang lai khong doi', JSON.stringify(x._c) === t1);
    }
    for (const n in S) delete S[n];
    Object.assign(S, giuS);
    G.thuTu.length = 0;
    for (const q in G.kho) delete G.kho[q];
    ctx.NHO_ = {};
    ['CS1', 'CS5', 'ONLINE'].forEach((n) => {
      if (S['Hẹn test ' + n]) delete S['Hẹn test ' + n];
    });
    ss._act = 'CS1';
  }
  // onEdit
  sua('CS5', 9, 'CHANNEL', 'Cold Call');
  ok('medium phu thuoc', S['CS5']._v['9:' + C.MEDIUM].ds.join() === 'Buy');
  sua('CS5', 9, 'CHANNEL', 'Zalo');
  ok('zalo khong medium', S['CS5']._v['9:' + C.MEDIUM] === null);
  sua('CS5', 9, 'SDT', '0900000099');
  ok(
    'ngay, ma tu dien',
    lay('CS5', 9, 'NGAY') !== '' && /^MKT\d{4}-0001$/.test(lay('CS5', 9, 'MA')),
  );
  sua('CS5', 9, 'GIAI_DOAN', L[8]);
  ok(
    'ngay chot, ly do',
    lay('CS5', 9, 'CHOT') !== '' && S['CS5']._v['9:' + C.NHOM_CON].ds[0].startsWith('L8D'),
  );
  for (const k in S['CS5']._c) delete S['CS5']._c[k];
  // hàm thuần
  ok(
    'nam sinh',
    ctx.htNamSinh_(6, '2026-12-28') === 2015 && ctx.htNamSinh_(6, '2027-08-01') === 2016,
  );
  ok(
    'sdt',
    ctx.htSdt_('+84 900 000 001') === '0900000001' && ctx.htSdt_(900000001) === '0900000001',
  );
  ok('diem', ctx.htDiem_('7,5') === 7.5);
  for (const x of ['11', 'a', '-1']) nem('diem ' + x, () => ctx.htDiem_(x));
  for (const x of [
    ['2026-02-30', '18:00'],
    ['2026-12-30', '25:00'],
  ])
    nem('ngay', () => ctx.htKiemNgayGio_(...x));
  // dữ liệu
  dat1('CS1', 2, {
    MA: 'MKT2612-0001',
    CHANNEL: 'Zalo',
    PH: 'Phụ huynh A',
    SDT: '0900 000 001',
    HS: 'Học sinh A',
    KHOI: '8',
    NGUOI: 'Tư vấn Một',
    GIAI_DOAN: L[5],
    NHOM_CON: 'L5A · x',
  });
  dat1('CS1', 3, {
    MA: 'MKT2612-0002',
    PH: 'Phụ huynh B',
    SDT: '0900000002',
    KHOI: '6',
    NGUOI: 'Tư vấn Hai',
    GIAI_DOAN: L[5],
  });
  dat1('CS1', 4, {
    PH: 'Phụ huynh C <b>x</b>',
    SDT: '0900000003',
    HS: 'Học sinh C',
    GIAI_DOAN: L[5],
    NGAY: new Date('2026-12-20T03:00:00Z'),
  });
  dat1('CS1', 5, {
    MA: 'MKT2612-0004',
    PH: 'Phụ huynh D',
    SDT: '0900000004',
    HS: 'Học sinh D',
    NGUOI: 'Tư vấn Một',
    KHOI: '7',
    GIAI_DOAN: L[8],
    NHOM_CON: 'L8D · x',
  });
  dat1('ONLINE', 2, {
    MA: 'MKT2612-0005',
    PH: 'Phụ huynh E',
    SDT: '0900000005',
    HS: 'Học sinh E',
    GIAI_DOAN: L[5],
    NGUOI: 'Tư vấn Một',
    KHOI: '9',
  });
  dat1('CS1', 6, {
    MA: 'MKT2612-0006',
    PH: 'Phụ huynh X',
    SDT: '12345',
    HS: 'Học sinh X',
    GIAI_DOAN: L[5],
    NGUOI: 'Tư vấn Một',
    KHOI: '9',
  });
  ok('nho ma lead', !!G.kho.MA);
  ctx.onEdit({ range: S['CS1'].getRange(2, 1, 5, 18) });
  ok('dan nhieu o thi bo nho ma', !G.kho.MA);
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 300, height: 900 } });
  const loiJs = [];
  p.on('pageerror', (e) => loiJs.push(e.message));
  let tre = 0,
    hongTiep = '';
  const dem = {};
  await p.exposeFunction('_goi', async (f, a) => {
    dem[f] = (dem[f] || 0) + 1;
    if (tre) await new Promise((r) => setTimeout(r, tre));
    if (hongTiep === f) {
      hongTiep = '';
      return { e: 'Có người khác đang ghi.' };
    }
    try {
      return { v: G.run(f, a) };
    } catch (e) {
      return { e: e.message };
    }
  });
  await p.addInitScript(() => {
    const mk = (o = {}) =>
      new Proxy(
        {},
        {
          get: (_, k) =>
            k === 'withSuccessHandler'
              ? (f) => mk({ ...o, s: f })
              : k === 'withFailureHandler'
                ? (f) => mk({ ...o, e: f })
                : (...a) => {
                    window
                      ._goi(k, a)
                      .then((r) => (r.e ? o.e && o.e(new Error(r.e)) : o.s && o.s(r.v)));
                  },
        },
      );
    window.google = { script: { run: mk() } };
  });
  require('fs').writeFileSync(require('os').tmpdir() + '/hmt-hen-test-trang.html', ctx.htTrang_());
  ss._act = 'CS1';
  await p.goto('file://' + require('os').tmpdir() + '/hmt-hen-test-trang.html');
  await p.waitForFunction(() => M && D.ds);
  const nhan = (o, t) =>
    o === 'gio' ? p.selectOption('#gio', t) : p.click(`#${o} button:has-text("${t}")`);
  const ng = async (k) => {
    const h = await p.evaluate(() => D.homNay);
    const d = new Date(h + 'T12:00:00Z');
    d.setUTCDate(d.getUTCDate() + k - 1);
    await p.fill('#ngay', d.toISOString().slice(0, 10));
  };
  const cho = async () => {
    await p.waitForTimeout(40);
    await p.waitForFunction(() => !hang.length && !dangTick && !dangDs);
    await p.waitForTimeout(20);
  };
  const the = (t) => p.locator('.dong', { hasText: t });
  const baoLa = async () => p.textContent('#bao');
  const doc = async (t, ...rs) => {
    ss._act = t;
    for (let i = 2; i < 20; i++) S[t].getRange(i, 1).clearContent();
    rs.forEach((r) => S[t].getRange(r, 1).setValue(true));
    await cho();
    await p.evaluate(() => {
      vuaGui = {};
      clearTimeout(henGio);
      hoiDen = 0;
      taiTick();
      taiDs();
    });
    await cho();
  };
  ok(
    'chua tick khong hen',
    (await p.isHidden('#form')) && (await p.textContent('#lead')).includes('Tick ô'),
  );
  await doc('CS1', 2);
  await p.screenshot({ path: require('os').tmpdir() + '/hmt-hen-test-a1.png' });
  await p.click('#hen');
  await cho();
  ok('nhac ngay', (await baoLa()) === 'Chọn ngày test.');
  await ng(2);
  await nhan('gio', '18:00');
  await p.click('#hen');
  await cho();
  let h = hen(2);
  ok(
    'tao hen',
    h['Mã lead'] === 'MKT2612-0001' &&
      h['Tình trạng'] === 'Đã hẹn' &&
      h['Giờ'] === '18:00' &&
      h['Trạng thái phiếu'] === 'Nháp' &&
      h['Cơ sở test'] === 'CS1' &&
      h['SĐT PH'] === '0900000001' &&
      h['Năm sinh'] === '2013' &&
      h['Cơ sở'] === 'CS1',
    h,
  );
  ok(
    'lead L5B, bo tick',
    lay('CS1', 2, 'NHOM_CON').startsWith('L5B') && lay('CS1', 2, 'TICK') === '',
  );
  await doc('CS1', 3);
  ok('hoi ten', (await p.isVisible('#hs')) && (await p.inputValue('#nam')) === '2015');
  await ng(2);
  ok('dem trung gio', (await p.textContent('#gio')).includes('18:00 · có 1 em'));
  await nhan('gio', '18:00');
  await p.click('#hen');
  await cho();
  ok('nhac ten', (await baoLa()) === 'Nhập tên học sinh.');
  await p.fill('#hs', 'Học sinh B');
  await p.click('#hen');
  await cho();
  ok('ghi ten', lay('CS1', 3, 'HS') === 'Học sinh B');
  await doc('CS1', 4);
  ok('khong chay html', (await p.textContent('#lead')).includes('<b>x</b>'));
  await p.evaluate(() => {
    $('nam').value = '';
  });
  await p.selectOption('#khoi', '7');
  ok('nam theo khoi', (await p.inputValue('#nam')) === '2014');
  await ng(1);
  await nhan('gio', '19:30');
  await p.click('#hen');
  await cho();
  ok(
    'nguoi trong thi giu nguoi vua chon va dien vao lead',
    lay('CS1', 4, 'NGUOI') === 'Tư vấn Hai' && hen(4)['Người phụ trách'] === 'Tư vấn Hai',
    lay('CS1', 4, 'NGUOI'),
  );
  ok(
    'cap ma',
    /^MKT2612-000[5-9]$/.test(lay('CS1', 4, 'MA')) && lay('CS1', 4, 'KHOI') === '7',
    lay('CS1', 4, 'MA'),
  );
  await doc('CS1', 6);
  ok(
    'chan SDT sai',
    (await p.isHidden('#form')) && (await p.textContent('#lead')).includes('10 số'),
  );
  nem(
    'may chu cung chan SDT sai',
    () =>
      ctx.htHen({
        ma: 'MKT2612-0006',
        tab: 'CS1',
        namSinh: '2012',
        ngay: '2026-12-30',
        gio: '09:00',
        hinhThuc: 'Online',
      }),
    /10 số/,
  );
  // chèn, đổi chỗ dòng lead rồi ghi kết quả
  {
    const c = S['CS1']._c;
    for (let k = 1; k <= 18; k++) {
      const x = c['2:' + k],
        y = c['5:' + k];
      c['2:' + k] = y === undefined ? '' : y;
      c['5:' + k] = x === undefined ? '' : x;
    }
  }
  await doc('CS1');
  await the('Học sinh A').getByText('Đã test', { exact: true }).click();
  const kq = '.dong .the ';
  await p.fill(kq + 'input >> nth=0', '12');
  await p.click('text=Lưu kết quả');
  await cho();
  ok('chan diem', (await p.textContent('.dong .the [role=alert]')).includes('0 đến 10'));
  await p.fill(kq + 'input >> nth=0', '7,5');
  await p.click('.dong .the summary');
  await p.click(kq + 'button:text-is("A")');
  await p.click(kq + 'button:text-is("Nâng cao")');
  await p.fill(kq + 'input >> nth=1', 'Thầy Mẫu');
  await p.fill(kq + 'textarea', 'Chắc Đại, yếu Hình');
  await p.screenshot({ path: require('os').tmpdir() + '/hmt-hen-test-a2.png', fullPage: true });
  await p.click('text=Lưu kết quả');
  await cho();
  h = hen(2);
  ok(
    'ket qua du',
    h['Điểm'] === 7.5 &&
      h['Trình độ đề xuất'] === 'A' &&
      h['Phân loại đề xuất'] === 'Nâng cao' &&
      h['GV chấm'] === 'Thầy Mẫu' &&
      h['Nhận xét'] === 'Chắc Đại, yếu Hình' &&
      h['Trạng thái phiếu'] === 'Hoàn thành',
    h,
  );
  ok(
    'dung dong L6B',
    lay('CS1', 5, 'NHOM_CON').startsWith('L6B') && lay('CS1', 2, 'GIAI_DOAN').startsWith('L8'),
  );
  await p.click('summary:has-text("Đã xong")').catch(() => {});
  await the('Học sinh A').getByText('Sửa kết quả').click();
  await cho();
  ok(
    'sua lai con so cu',
    (await p.inputValue(kq + 'input >> nth=0')) === '7,5' &&
      (await p.getAttribute(kq + 'button:text-is("A")', 'aria-pressed')) === 'true',
  );
  await p.fill(kq + 'input >> nth=0', '8');
  await p.click('text=Lưu kết quả');
  await cho();
  ok('sua diem giu nhan xet', hen(2)['Điểm'] === 8 && hen(2)['Nhận xét'] !== '');
  // dời
  await the('Học sinh B').getByText('Dời lịch').click();
  await cho();
  await cho();
  ok(
    'mo doi',
    (await p.textContent('#lead')).includes('Học sinh B') &&
      (await p.textContent('#hen')) === 'Dời sang giờ này',
  );
  await ng(3);
  await p.click('#hen');
  await cho();
  ok(
    'doi',
    hen(3)['Tình trạng'] === 'Dời lịch' &&
      hen(3)['Trạng thái phiếu'] === '' &&
      hen(5)['Dời từ'] === hen(3)['Mã hẹn'] &&
      hen(5)['Năm sinh'] === '2015',
    [hen(3), hen(5)],
  );
  await the('Học sinh B').getByText('Hủy').click();
  await p.selectOption('.dong select', { label: 'Con ốm' });
  await cho();
  ok(
    'huy',
    hen(5)['Tình trạng'] === 'Hủy' &&
      lay('CS1', 3, 'NHOM_CON').startsWith('L5H') &&
      hen(5)['Trạng thái phiếu'] === 'Huỷ',
    hen(5),
  );
  await the('Học sinh C').getByText('Vắng').click();
  await cho();
  ok(
    'khong den',
    hen(4)['Tình trạng'] === 'Không đến' &&
      hen(4)['Lý do huỷ'] === 'Huỷ test, lý do khác' &&
      lay('CS1', 4, 'NHOM_CON').startsWith('L5A'),
  );
  await the('Học sinh C').getByText('Đưa về Đã hẹn').click();
  await cho();
  ok(
    'dua ve',
    hen(4)['Tình trạng'] === 'Đã hẹn' &&
      hen(4)['Ghi chú'] === '' &&
      lay('CS1', 4, 'NHOM_CON').startsWith('L5B'),
  );
  await the('Học sinh C').getByText('Đã test', { exact: true }).click();
  await p.click('text=Chưa có điểm');
  await cho();
  ok(
    'cho cham',
    hen(4)['Trạng thái phiếu'] === 'Chờ GV chấm' && lay('CS1', 4, 'NHOM_CON').startsWith('L6A'),
  );
  await doc('CS1', 2);
  await ng(2);
  await nhan('gio', '14:00');
  await p.click('#hen');
  await cho();
  ok('giu L8', lay('CS1', 2, 'GIAI_DOAN').startsWith('L8') && hen(6)['Mã lead'] === 'MKT2612-0004');
  // lượt 2 của em đã test: đưa về / không kéo lùi
  await doc('CS1', 5);
  await ng(2);
  await nhan('gio', '09:00');
  await p.click('#hen');
  await cho();
  ctx.htKetQua(hen(7)['Mã hẹn'], 'TEST', { diem: '' });
  ctx.htKetQua(hen(7)['Mã hẹn'], 'LAI', {});
  ok('khong keo lui', lay('CS1', 5, 'NHOM_CON').startsWith('L6B'), lay('CS1', 5, 'NHOM_CON'));
  await doc('ONLINE', 2);
  ok('online', (await p.getAttribute('#cs button:has-text("Online")', 'aria-pressed')) === 'true');
  await ng(2);
  await nhan('gio', '14:00');
  await nhan('cs', 'CS2');
  await p.selectOption('#nguoi', 'Tư vấn Hai');
  await p.click('#hen');
  await cho();
  ok(
    'doi nguoi chi o luot hen',
    hen(8)['Người phụ trách'] === 'Tư vấn Hai' && lay('ONLINE', 2, 'NGUOI') === 'Tư vấn Một',
  );
  ok('online tai CS2', hen(8)['Cơ sở test'] === 'CS2' && hen(8)['Cơ sở'] === 'ONLINE');
  nem(
    'chan hen trung',
    () =>
      ctx.htHen({
        ma: 'MKT2612-0005',
        tab: 'ONLINE',
        namSinh: '2012',
        ngay: '2026-12-30',
        gio: '09:00',
        hinhThuc: 'Online',
      }),
    /đang có lịch/,
  );
  ss._act = 'CS4 (tự động)';
  await cho();
  await p.evaluate(() => {
    vuaGui = {};
    clearTimeout(henGio);
    hoiDen = 0;
    taiTick();
    taiDs();
  });
  await cho();
  ok('CS4 chan', (await p.textContent('#lead')).includes('CS4 hẹn test'));
  [
    [2, 'M'],
    [3, 'N'],
    [4, 'P'],
  ].forEach(([r, x], i) =>
    dat1('CS5', r, {
      MA: 'MKT2612-010' + i,
      PH: 'Phụ huynh ' + x,
      SDT: '090000010' + i,
      HS: 'Học sinh ' + x,
      GIAI_DOAN: L[5],
      NGUOI: 'Tư vấn Hai',
      KHOI: '8',
    }),
  );
  await doc('CS5', 2, 3, 4);
  ok('hang doi 3', (await p.textContent('#soTick')) === 'Đang tick 3 em, hẹn lần lượt');
  await p.click('#tick button:nth-child(2)');
  await ng(4);
  await nhan('gio', '09:00');
  await p.click('#hen');
  await cho();
  ok(
    'dung em N',
    lay('CS5', 3, 'TICK') === '' &&
      lay('CS5', 2, 'TICK') === true &&
      hen(9)['Học sinh'] === 'Học sinh N',
  );
  ok(
    'em ke, giu ngay',
    (await p.textContent('#lead')).includes('Học sinh M') && (await p.inputValue('#ngay')) !== '',
  );
  // sửa tay trong tab Hẹn test → lead đổi theo
  {
    const suaH = (r, c, v) => {
      const x = S[(G.thuTu[r - 2] || [])[0]].getRange(
        (G.thuTu[r - 2] || [])[1],
        ctx.HT.COT.indexOf(c) + 1,
      );
      x.setValue(v);
      ctx.onEdit({ range: x });
    };
    const nh = () => lay('CS5', 3, 'NHOM_CON');
    suaH(9, 'Điểm', 6.5);
    ok(
      'go diem → L6B',
      nh().startsWith('L6B') &&
        lay('CS5', 3, 'GIAI_DOAN').startsWith('L6') &&
        hen(9)['Tình trạng'] === 'Đã test' &&
        hen(9)['Trạng thái phiếu'] === 'Hoàn thành',
      [nh(), hen(9)],
    );
    suaH(9, 'Điểm', '');
    ok('xoa diem → L6A', nh().startsWith('L6A'), nh());
    suaH(9, 'Tình trạng', 'Đã hẹn');
    ok('tay ve hen → L5B', nh().startsWith('L5B'), nh());
    suaH(9, 'Tình trạng', 'Không đến');
    ok('tay vang → L5A', nh().startsWith('L5A'), nh());
    suaH(9, 'Tình trạng', 'Hủy');
    ok('tay huy → L5M', nh().startsWith('L5M'), nh());
    suaH(9, 'Ghi chú', 'x');
    ok('o khac khong dong', nh().startsWith('L5M'));
  }
  // ghi chú có ngày giờ
  {
    const g = ctx.ghiChuGio_,
      T = '28/12/26 20:05';
    ok('gc moi', g('', 'gọi rồi', T) === T + ': gọi rồi');
    ok('gc go de', g('cũ dài lắm', 'không nghe máy', T) === T + ': không nghe máy\ncũ dài lắm');
    ok(
      'gc viet them cuoi',
      g('cũ dài lắm', 'cũ dài lắm, gọi lại chiều', T) === T + ': gọi lại chiều\ncũ dài lắm',
    );
    ok(
      'gc viet them dau',
      g('cũ dài lắm', 'hẹn mai cũ dài lắm', T) === T + ': hẹn mai\ncũ dài lắm',
    );
    ok('gc sua chinh ta', g('goi roi nha ban', 'goi rồi nha ban', T) === 'goi rồi nha ban');
    ok('gc xoa het', g('cũ', '', T) === '');
    ok('gc xoa bot', g('a b c d e f g', 'a b', T) === 'a b');
    ok('gc da co gio', g('', T + ': x', T) === T + ': x');
    const x = S['CS5'].getRange(12, C.GHI_CHU);
    x.setValue('gọi lần 1');
    ctx.onEdit({ range: x });
    ok('gc onEdit', /^\d\d\/\d\d\/\d\d \d\d:\d\d: gọi lần 1$/.test(x.getValue()), x.getValue());
    x.setValue('');
  }
  // mượt: bấm là đổi ngay dù máy chủ chậm; lỗi thì trả lại; đang gõ không mất chỗ
  {
    dat1('CS5', 2, { GIAI_DOAN: L[5] });
    await doc('CS5', 2, 4);
    tre = 500;
    await ng(5);
    await nhan('gio', '10:00');
    const t0 = Date.now();
    await p.click('#hen');
    const thay = await the('Học sinh M').count(),
      ms = Date.now() - t0;
    ok(
      'hien ngay khi may chu cham',
      thay === 1 && ms < 300 && (await p.textContent('#lead')).includes('Học sinh P'),
      [thay, ms],
    );
    await ng(5);
    await nhan('gio', '10:00');
    await p.click('#hen');
    ok(
      'hen tiep em ke khi em truoc dang luu',
      (await p.textContent('#luu')).includes('Đang lưu 2'),
    );
    await cho();
    ok(
      'luu du 2',
      (await p.textContent('#luu')) === 'Đã lưu' &&
        [...Array(12)].map((_, i) => hen(9 + i)['Học sinh']).filter((x) => /Học sinh [MP]/.test(x))
          .length === 2,
    );
    tre = 300;
    hongTiep = 'htKetQua';
    await the('Học sinh M').getByText('Vắng').click();
    ok(
      'doi ngay',
      (await the('Học sinh M').count()) === 0 ||
        (await the('Học sinh M').textContent()).includes('Vắng'),
    );
    await cho();
    ok(
      'loi thi tra lai',
      (await the('Học sinh M').getByText('Đã test', { exact: true }).count()) === 1 &&
        (await baoLa()).includes('người khác'),
    );
    await the('Học sinh M').getByText('Vắng').click();
    await the('Học sinh P').getByText('Đã test', { exact: true }).click();
    await p.keyboard.type('8,');
    await p.waitForTimeout(500);
    await p.keyboard.type('5');
    ok('dang go khong mat cho', (await p.inputValue('.dong .the input >> nth=0')) === '8,5');
    await p.keyboard.press('Enter');
    await cho();
    tre = 0;
    const cp = [...Array(14)].map((_, i) => hen(9 + i)).find((x) => x['Học sinh'] === 'Học sinh P');
    ok('diem luu bang Enter', cp['Điểm'] === 8.5);
  }
  // không đọc xen giữa các lần ghi
  {
    const goc = ctx.SpreadsheetApp.getActive();
    let ghi = 0,
      xen = 0;
    const boc = (s) =>
      s &&
      new Proxy(s, {
        get: (t, k) =>
          k === 'getRange'
            ? (...a) => {
                const o = t.getRange(...a);
                return new Proxy(o, {
                  get: (q, m) => {
                    if (/^(set|clear)/.test(m)) ghi++;
                    if (/^getValue/.test(m) && ghi) xen++;
                    return q[m];
                  },
                });
              }
            : t[k],
      });
    const giuG = ss.getSheetByName;
    ss.getSheetByName = (n) => boc(S[n]);
    dat1('CS5', 5, {
      MA: '',
      PH: 'Phụ huynh Q',
      SDT: '0900000777',
      HS: 'Học sinh Q',
      GIAI_DOAN: L[5],
      KHOI: '8',
    });
    ctx.NHO_ = {};
    const k = ctx.htHen({
      tab: 'CS5',
      dong: 5,
      ma: '',
      sdt: '0900000777',
      namSinh: '2013',
      ngay: '2026-12-30',
      gio: '09:00',
      nguoi: 'Tư vấn Hai',
      hinhThuc: 'Offline',
    });
    ok('hen: khong doc xen ghi', ghi > 3 && xen === 0, [ghi, xen]);
    ok(
      'ma lead moi khong trung',
      /^MKT\d{4}-\d{4}$/.test(k.lead) &&
        ['CS1', 'CS2', 'CS5', 'ONLINE']
          .flatMap((t) => [...Array(30)].map((_, i) => lay(t, i + 2, 'MA')))
          .filter((x) => x === k.lead).length === 1,
      k,
    );
    ghi = xen = 0;
    ctx.htKetQua(k.ma, 'TEST', { diem: '9' });
    ok('diem: khong doc xen ghi', ghi > 3 && xen === 0, [ghi, xen]);
    ss.getSheetByName = giuG;
  }
  // phản biện của Code E: sửa tay có chữ cũ
  {
    const cot = (c) => ctx.HT.COT.indexOf(c) + 1,
      s2 = (r, c, v, truoc) => {
        const x = S[(G.thuTu[r - 2] || [])[0]].getRange((G.thuTu[r - 2] || [])[1], cot(c));
        x.setValue(v);
        ctx.onEdit({ range: x, oldValue: truoc });
      };
    const k1 = ctx.htHen({
      tab: 'CS5',
      dong: 0,
      ma: lay('CS5', 5, 'MA'),
      namSinh: '2013',
      ngay: '2026-12-31',
      gio: '09:00',
      nguoi: 'Tư vấn Hai',
      hinhThuc: 'Offline',
    });
    const r1 = [...Array(40)].map((_, i) => i + 2).find((r) => hen(r)['Mã hẹn'] === k1.ma);
    s2(r1, 'Tình trạng', 'Dời lịch', 'Đã hẹn');
    ok(
      'khong tu chon Doi lich',
      hen(r1)['Tình trạng'] === 'Đã hẹn' && /Dời lịch/.test(ss._t),
      ss._t,
    );
    s2(r1, 'Tình trạng', 'Hủy', 'Đã hẹn');
    ok(
      'huy thieu ly do: phieu trong, nhac',
      hen(r1)['Trạng thái phiếu'] === '' && /Lý do huỷ/.test(ss._t),
    );
    s2(r1, 'Lý do huỷ', 'Huỷ test, con ốm');
    ok(
      'chon ly do thi xong',
      (hen(r1)['Trạng thái phiếu'] === 'Huỷ' && lay('CS5', 5, 'NHOM_CON').startsWith('L5H')) ||
        hen(r1)['Trạng thái phiếu'] === 'Huỷ',
      [hen(r1), lay('CS5', 5, 'NHOM_CON')],
    );
    s2(r1, 'Lý do huỷ', 'Huỷ test, lý do khác');
    ok('ly do khac co ghi chu', hen(r1)['Ghi chú'] !== '');
  }
  // ô tính sẵn dòng đang tick
  {
    ss._act = 'CS5';
    const g = S['_GOP'];
    g.insertColumnsAfter(32, 3);
    g.getRange(1, 34).setValue('CS5');
    g.getRange(1, 35).setValue('·3');
    ctx.NHO_ = {};
    ok(
      'tick doc o tinh san',
      ctx
        .htTick()
        .leads.map((l) => l.dong)
        .join() === '3',
    );
    g.getRange(1, 35).setValue('·');
    ok('khong tick', ctx.htTick().leads.length === 0);
    g.getRange(1, 35).setValue('#REF!');
    S['CS5'].getRange(4, 1).setValue(true);
    ok(
      'o loi thi doc cot',
      ctx.htTick().leads.some((l) => l.dong === 4),
    );
    g.getRange(1, 34).setValue('');
  }
  // chỉ hẹn từ L5; mỗi cơ sở một tab; danh sách chọn
  {
    dat1('CS1', 9, {
      MA: 'MKT2612-0900',
      PH: 'Phụ huynh T',
      SDT: '0900000900',
      HS: 'Học sinh T',
      KHOI: '8',
      NGUOI: 'Tư vấn Một',
      GIAI_DOAN: L[4],
    });
    await doc('CS1', 9);
    ok(
      'L4 khong hien form',
      (await p.isHidden('#form')) && (await p.textContent('#lead')).includes('từ L5'),
    );
    nem(
      'may chu cung chan L4',
      () =>
        ctx.htHen({
          tab: 'CS1',
          dong: 9,
          ma: 'MKT2612-0900',
          namSinh: '2013',
          ngay: '2026-12-30',
          gio: '09:00',
          nguoi: 'Tư vấn Một',
          hinhThuc: 'Online',
        }),
      /L5/,
    );
    ss._t = '';
    const o = S['CS1'].getRange(9, 1);
    ctx.onEdit({ range: o });
    ok('tick L4 thi nhac', /L5/.test(ss._t));
    dat1('CS1', 9, { GIAI_DOAN: L[5] });
    await p.evaluate(() => taiTick());
    await cho();
    ok('len L5 form tu mo', await p.isVisible('#form'));
    ok(
      'tab rieng tung co so',
      !S['Hẹn test'] &&
        !!S['Hẹn test CS1'] &&
        !!S['Hẹn test CS5'] &&
        !!S['Hẹn test ONLINE'] &&
        G.thuTu.every(
          ([t, r]) => S[t].getRange(r, ctx.HT.COT.indexOf('Cơ sở') + 1).getValue() === t.slice(9),
        ),
    );
    const ma = G.thuTu.map(([t, r]) => S[t].getRange(r, 1).getValue());
    ok('ma hen khong trung giua cac tab', new Set(ma).size === ma.length, ma);
    const v = (c) => S['Hẹn test CS1']._v['2:' + (ctx.HT.COT.indexOf(c) + 1)];
    ok(
      'du danh sach chon',
      [
        'Tình trạng',
        'Giờ',
        'Khối',
        'Môn',
        'Cơ sở test',
        'Hình thức',
        'Cấp độ đề',
        'Người phụ trách',
        'Trình độ đề xuất',
        'Phân loại đề xuất',
        'Lý do huỷ',
      ].every((c) => v(c) && v(c).ds.length > 1),
      ['Giờ', 'Môn', 'Cơ sở test', 'Lý do huỷ'].map((c) => v(c) && v(c).ds),
    );
    ok('nguoi CS1 dung truoc', v('Người phụ trách').ds[0] === 'Tư vấn Một');
    ok(
      'chi hien lich co so dang mo',
      (await p.textContent('#tenLich')) === 'Lịch test CS1' &&
        (await p.textContent('#ds')).includes('Học sinh C') &&
        !(await p.textContent('#ds')).includes('Học sinh N'),
    );
    ss._act = 'CS2';
    await p.evaluate(() => taiTick());
    await cho();
    ok('CS2 thay khach ONLINE den test', (await p.textContent('#ds')).includes('khách ONLINE'));
    ss._act = 'Hẹn test CS1';
    await p.evaluate(() => taiTick());
    await cho();
    ok('o tab hen test van hien lich', (await p.textContent('#tenLich')) === 'Lịch test CS1');
    ss._act = 'CS5';
  }
  nem(
    'nguoi da nghi thi bao',
    () =>
      ctx.htHen({
        tab: 'CS1',
        dong: 9,
        ma: 'MKT2612-0900',
        namSinh: '2013',
        ngay: '2026-12-30',
        gio: '09:00',
        nguoi: 'Người Đã Nghỉ',
        hinhThuc: 'Online',
      }),
    /không còn trong danh sách/,
  );
  {
    G.kho.MA = '{}';
    ctx.onEdit({ range: S['CS1'].getRange(12, C.MA) });
    ok('go tay ma thi bo nho ma', !G.kho.MA);
  }
  {
    dat1('CS1', 10, {
      MA: 'MKT2612-0901',
      PH: 'Phụ huynh U',
      SDT: '0900000901',
      HS: 'Học sinh U',
      KHOI: '8',
      NGUOI: 'Tư vấn Một',
      GIAI_DOAN: L[4],
    });
    dat1('CS1', 11, {
      MA: 'MKT2612-0902',
      PH: 'Phụ huynh V',
      SDT: '0900000902',
      HS: 'Học sinh V',
      KHOI: '8',
      NGUOI: 'Tư vấn Một',
      GIAI_DOAN: L[5],
    });
    await doc('CS1');
    await doc('CS1', 10, 11);
    ok(
      'dung san o em hen duoc',
      (await p.isVisible('#form')) && (await p.textContent('#lead')).includes('Học sinh V'),
    );
    await p.click('#tick button:has-text("Học sinh U")');
    await p.evaluate(() => taiTick());
    await cho();
    ok('tu chon thi giu', (await p.textContent('#lead')).includes('Học sinh U'));
  }
  // sửa DANH_MUC là xoá nhớ
  {
    ctx.docDm_();
    ok('co nho', !!G.kho.DM);
    ctx.onEdit({ range: S['DANH_MUC'].getRange(5, 2) });
    ok('xoa nho', !G.kho.DM);
  }
  const nap = new Set(Object.keys(ctx.HT.NAP));
  ok(
    'NAP dung ten cot',
    [...nap].every((x) => ctx.HT.COT.includes(x)),
  );
  ok('khong loi js', !loiJs.length, loiJs);
  await b.close();
  console.log(dat + ' đạt, ' + hong + ' hỏng');
  require('fs').writeFileSync(require('os').tmpdir() + '/hmt-hen-test-gop.txt', S['_GOP']._f);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
