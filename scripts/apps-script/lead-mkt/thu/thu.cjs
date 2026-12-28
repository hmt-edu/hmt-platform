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
  ctx.HT.COT.forEach((c, i) => (o[c] = S['Hẹn test'].getRange(r, i + 1).getValue()));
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
    ok('con 15 cot', s.getMaxColumns() === 15);
    ok(
      'medium theo dong',
      s._v['2:4'].ds.length === 2 && s._v['3:4'] === null && s._v['4:4'] === null,
    );
    ok('nguoi co so minh dung truoc', s._v['2:10'].ds[0] === 'Tư vấn Hai');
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
  // onEdit
  sua('CS5', 9, 'CHANNEL', 'Cold Call');
  ok('medium phu thuoc', S['CS5']._v['9:4'].ds.join() === 'Buy');
  sua('CS5', 9, 'CHANNEL', 'Zalo');
  ok('zalo khong medium', S['CS5']._v['9:4'] === null);
  sua('CS5', 9, 'SDT', '0900000099');
  ok(
    'ngay, ma tu dien',
    lay('CS5', 9, 'NGAY') !== '' && /^MKT\d{4}-0001$/.test(lay('CS5', 9, 'MA')),
  );
  sua('CS5', 9, 'GIAI_DOAN', L[8]);
  ok(
    'ngay chot, ly do',
    lay('CS5', 9, 'CHOT') !== '' && S['CS5']._v['9:12'].ds[0].startsWith('L8D'),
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
    GIAI_DOAN: L[4],
    NHOM_CON: 'L4A · x',
  });
  dat1('CS1', 3, {
    MA: 'MKT2612-0002',
    PH: 'Phụ huynh B',
    SDT: '0900000002',
    KHOI: '6',
    NGUOI: 'Tư vấn Hai',
    GIAI_DOAN: L[4],
  });
  dat1('CS1', 4, {
    PH: 'Phụ huynh C <b>x</b>',
    SDT: '0900000003',
    HS: 'Học sinh C',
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
    NGUOI: 'Tư vấn Một',
    KHOI: '9',
  });
  dat1('CS1', 6, {
    MA: 'MKT2612-0006',
    PH: 'Phụ huynh X',
    SDT: '12345',
    HS: 'Học sinh X',
    NGUOI: 'Tư vấn Một',
    KHOI: '9',
  });
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 300, height: 900 } });
  const loiJs = [];
  p.on('pageerror', (e) => loiJs.push(e.message));
  await p.exposeFunction('_goi', (f, a) => {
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
  await p.waitForSelector('#than:not([hidden])');
  const nhan = (o, t) =>
    o === 'gio' ? p.selectOption('#gio', t) : p.click(`#${o} button:has-text("${t}")`);
  const ng = async (k) => {
    const h = await p.evaluate(() => D.homNay);
    const d = new Date(h + 'T12:00:00Z');
    d.setUTCDate(d.getUTCDate() + k - 1);
    await p.fill('#ngay', d.toISOString().slice(0, 10));
  };
  const cho = () => p.waitForTimeout(150);
  const the = (t) => p.locator('.dong', { hasText: t });
  const baoLa = async () => p.textContent('#bao');
  const doc = async (t, ...rs) => {
    ss._act = t;
    for (let i = 2; i < 20; i++) S[t].getRange(i, 1).clearContent();
    rs.forEach((r) => S[t].getRange(r, 1).setValue(true));
    await p.waitForTimeout(1600);
    await p.evaluate(() => document.documentElement.dispatchEvent(new Event('mouseenter')));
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
  await ng(1);
  await nhan('gio', '19:30');
  await p.click('#hen');
  await cho();
  ok('chan SDT sai', (await baoLa()).includes('10 số'));
  // chèn, đổi chỗ dòng lead rồi ghi kết quả
  {
    const c = S['CS1']._c;
    for (let k = 1; k <= 15; k++) {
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
  ok('chan diem', (await baoLa()).includes('0 đến 10'));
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
  await the('Học sinh C').getByText('Không đến').click();
  await cho();
  ok(
    'khong den',
    hen(4)['Tình trạng'] === 'Không đến' &&
      hen(4)['Lý do huỷ'].startsWith('L5M') &&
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
  await p.waitForTimeout(1600);
  await p.evaluate(() => document.documentElement.dispatchEvent(new Event('mouseenter')));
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
      NGUOI: 'Tư vấn Hai',
      KHOI: '8',
    }),
  );
  await doc('CS5', 2, 3, 4);
  ok('hang doi 3', (await p.textContent('#soTick')) === 'Đang tick 3 em');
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
      const x = S['Hẹn test'].getRange(r, ctx.HT.COT.indexOf(c) + 1);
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
