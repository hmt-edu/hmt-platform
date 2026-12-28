/** @OnlyCurrentDoc Chỉ xin quyền trên chính file này.
 * HMT · Lead MKT 2027 · bảng «Hẹn test» bên phải Google Sheet (Q-213 anh Trường chốt 28/12/2026).
 * Dùng chung dự án với LeadMkt.gs (HMT, dsCoSo_, dsTabTay_, ganDsCon_, maTiepTheo_, maToanFile_, thangCuaNgay_, thangHienTai_).
 *
 * Người dùng TICK ô «Hẹn test» ở dòng khách, chọn ngày giờ ở bảng, bấm «Hẹn test» (tick nhiều em thì làm lần lượt; hẹn xong ô tự bỏ tick). Script ghi một dòng vào tab «Hẹn test» và cập nhật dòng lead.
 * Mỗi dòng tab «Hẹn test» là MỘT lượt hẹn. Dời lịch: dòng cũ thành «Dời lịch», thêm dòng mới (cột «Dời từ» giữ mã cũ).
 * Tên cột nạp được vào Phiếu Test của HMT Platform (bộ nạp PHIEU_TEST, mig 151): xem HT.NAP.
 *
 * Luật: không alert/confirm/prompt. Luôn tìm dòng lead theo MÃ LEAD ngay trước khi ghi (người khác có thể vừa sắp xếp, chèn dòng).
 */

var HT = {
  TAB: 'Hẹn test',
  DONG_DAU: 3,
  COT: [
    'Mã hẹn',
    'Mã lead',
    'Cơ sở',
    'Cơ sở test',
    'Ngày test',
    'Giờ',
    'Học sinh',
    'Năm sinh',
    'Khối',
    'Trường',
    'Phụ huynh',
    'SĐT PH',
    'Nguồn',
    'Người phụ trách',
    'Môn',
    'Hình thức',
    'Cấp độ đề',
    'GV chấm',
    'Tình trạng',
    'Điểm',
    'Lý do huỷ',
    'Ghi chú',
    'Trạng thái phiếu',
    'Dời từ',
    'Tạo lúc',
    'Cập nhật lúc',
  ],
  RONG: [
    115, 130, 65, 80, 90, 55, 160, 70, 50, 130, 150, 100, 110, 160, 60, 95, 85, 130, 95, 55, 220,
    200, 120, 115, 130, 130,
  ],
  TT: { HEN: 'Đã hẹn', TEST: 'Đã test', DOI: 'Dời lịch', VANG: 'Không đến', HUY: 'Hủy' },
  // Cột tab → cột bộ nạp Phiếu Test. Dòng «Dời lịch» không nạp (trên hệ thống dời lịch là sửa giờ của chính phiếu đó).
  NAP: {
    'Mã hẹn': 'ma_cu',
    'SĐT PH': 'sdt_ph',
    'Ngày test': 'ngay_test',
    Giờ: 'gio_test',
    'Học sinh': 'ho_ten_hs',
    Khối: 'khoi',
    Môn: 'mon',
    Điểm: 'diem',
    'Trạng thái phiếu': 'trang_thai_phieu',
    'Lý do huỷ': 'ly_do_huy',
    'Ghi chú': 'ghi_chu',
    // Bộ nạp mig 815: Hình thức đúng tên danh mục TEST_MODE (Offline, Online), Cấp độ đề đúng tên TEST_LEVEL (Cơ bản, Nâng cao).
    // co_so_test: bộ nạp hiện CHƯA đọc cột này (phiếu lấy cơ sở theo cơ hội); giữ để đối soát, cần nạp thì thêm ở hàm nạp.
    'Hình thức': 'hinh_thuc_test',
    'Cấp độ đề': 'cap_de',
    'Cơ sở test': 'co_so_test',
    'GV chấm': 'gv_cham',
  },
  // Mặc định khi DANH_MUC chưa có loại GIO_TEST, MON.
  GIO: ['09:00', '14:00', '17:30', '18:00', '19:00', '19:30'],
  MON: ['Toán', 'Văn', 'Anh', 'Lý', 'Hóa', 'KHTN'],
  HINH_THUC: ['Offline', 'Online'],
  CAP_DO: ['Cơ bản', 'Nâng cao'],
  LEAD: { HS: 10, PH: 8, KHOI: 11, NAM_SINH: 12, TRUONG: 13, NGUOI: 16, HEN: 22, TEST: 23 },
  SO_NGAY_CU: 14, // số ngày lùi lại vẫn hiện lượt đã xong ở bảng
};

/** Menu HMT › Hẹn test. */
function moHenTest() {
  SpreadsheetApp.getUi().showSidebar(HtmlService.createHtmlOutput(htTrang_()).setTitle('Hẹn test'));
}

// ---------- Hàm thuần (có kiểm thử) ----------
function htSo_(ten) {
  return HT.COT.indexOf(ten);
}
/** Bậc giai đoạn: «L5 · Đồng ý…» → 5; trống → 0. */
function htBac_(giaiDoan) {
  var m = /^L(\d)/.exec(String(giaiDoan || ''));
  return m ? Number(m[1]) : 0;
}
/** Mã đứng đầu mục: «L5M · Huỷ test, lý do khác» → «L5M». */
function htMa_(ten) {
  var m = /^(L\d[A-Z]?)\b/.exec(String(ten || ''));
  return m ? m[1] : '';
}
/** Mã hẹn kế tiếp theo tháng yyyy-mm: HT<yymm>-<4 số>. */
function htMaTiep_(thang, daCo) {
  var tien = 'HT' + thang.slice(2, 4) + thang.slice(5, 7) + '-',
    lon = 0;
  daCo.forEach(function (x) {
    var s = String(x);
    if (s.indexOf(tien) === 0) lon = Math.max(lon, Number(s.slice(tien.length)) || 0);
  });
  return tien + ('000' + (lon + 1)).slice(-4);
}
/** Trạng thái phiếu theo chữ bộ nạp nhận: Nháp, Hoàn thành, Chờ GV chấm, Huỷ; trống = không nạp. */
function htTrangThaiPhieu_(tt, diem) {
  if (tt === HT.TT.HEN) return 'Nháp';
  if (tt === HT.TT.TEST)
    return diem === '' || diem === null || diem === undefined ? 'Chờ GV chấm' : 'Hoàn thành';
  if (tt === HT.TT.VANG || tt === HT.TT.HUY) return 'Huỷ';
  return '';
}
/** Điểm 0–10, một chữ số thập phân; nhận dấu phẩy. Trống → ''. Sai → ném lỗi. */
function htDiem_(v) {
  var s = String(v === null || v === undefined ? '' : v)
    .trim()
    .replace(',', '.');
  if (s === '') return '';
  if (!/^\d{1,2}(\.\d+)?$/.test(s) || Number(s) > 10) throw new Error('Điểm phải từ 0 đến 10.');
  return Math.round(Number(s) * 10) / 10;
}
/** Năm sinh đúng tuổi của khối trong năm học chứa ngày yyyy-mm-dd (năm học bắt đầu tháng 7): lớp 6 năm học 2026–2027 → 2015. */
function htNamSinh_(khoi, ngay) {
  var k = Number(khoi);
  if (!k) return '';
  var nam = Number(ngay.slice(0, 4)) - (Number(ngay.slice(5, 7)) >= 7 ? 0 : 1);
  return nam - k - 5;
}
/** SĐT phụ huynh về dạng 10 số: bỏ dấu cách, chấm, gạch; «+84»/«84» đầu thành «0»; 9 số (Sheet làm rơi số 0) thêm «0». */
function htSdt_(v) {
  var s = String(v === null || v === undefined ? '' : v).replace(/[\s.\-()]/g, '');
  if (/^\+?84\d{9}$/.test(s)) s = '0' + s.slice(-9);
  if (/^[1-9]\d{8}$/.test(s)) s = '0' + s;
  return s;
}
function htKiemNgayGio_(ngay, gio) {
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(ngay || '');
  var d = m && new Date(Date.UTC(+m[1], +m[2] - 1, +m[3]));
  if (!d || d.getUTCMonth() !== +m[2] - 1 || d.getUTCDate() !== +m[3])
    throw new Error('Chọn ngày test.');
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(gio || '')) throw new Error('Chọn giờ test.');
}

// ---------- Đọc, ghi Sheet ----------
function htTz_(ss) {
  return ss.getSpreadsheetTimeZone();
}
function htNgay_(v, tz) {
  return Object.prototype.toString.call(v) === '[object Date]' && !isNaN(v.getTime())
    ? Utilities.formatDate(v, tz, 'yyyy-MM-dd')
    : '';
}
function htLuc_(ss) {
  return Utilities.formatDate(new Date(), htTz_(ss), 'dd/MM/yyyy HH:mm');
}

/** Tab «Hẹn test»: chưa có thì tạo, lấy kiểu tiêu đề của tab mẫu. */
function htTab_(ss) {
  var sh = ss.getSheetByName(HT.TAB);
  if (sh) return sh;
  var n = HT.COT.length,
    mau = ss.getSheetByName(HMT.MAU),
    dangMo = ss.getActiveSheet();
  sh = ss.insertSheet(HT.TAB, ss.getNumSheets());
  ss.setActiveSheet(dangMo); // tạo tab làm màn hình nhảy sang tab mới: trả về tab cơ sở đang tick
  if (sh.getMaxColumns() < n) sh.insertColumnsAfter(sh.getMaxColumns(), n - sh.getMaxColumns());
  if (sh.getMaxColumns() > n) sh.deleteColumns(n + 1, sh.getMaxColumns() - n);
  if (mau) {
    mau
      .getRange(1, 1)
      .copyTo(sh.getRange(1, 1, 1, n), SpreadsheetApp.CopyPasteType.PASTE_FORMAT, false);
    mau
      .getRange(2, 1)
      .copyTo(sh.getRange(2, 1, 1, n), SpreadsheetApp.CopyPasteType.PASTE_FORMAT, false);
  }
  sh.getRange(1, 1)
    .setHorizontalAlignment('left')
    .setValue('LỊCH HẸN TEST · nhập ở menu HMT › Hẹn test, không gõ vào tab này');
  sh.getRange(2, 1, 1, n).setValues([HT.COT]);
  var than = sh.getRange(HT.DONG_DAU, 1, sh.getMaxRows() - HT.DONG_DAU + 1, n);
  than.setNumberFormat('@').setVerticalAlignment('middle');
  sh.getRange(
    HT.DONG_DAU,
    htSo_('Ngày test') + 1,
    sh.getMaxRows() - HT.DONG_DAU + 1,
    1,
  ).setNumberFormat('dd/mm/yyyy');
  sh.getRange(HT.DONG_DAU, htSo_('Điểm') + 1, sh.getMaxRows() - HT.DONG_DAU + 1, 1).setNumberFormat(
    '0.#',
  );
  HT.RONG.forEach(function (w, i) {
    sh.setColumnWidth(i + 1, w);
  });
  sh.setFrozenRows(2);
  var cot = sh.getRange(HT.DONG_DAU, htSo_('Tình trạng') + 1, sh.getMaxRows() - HT.DONG_DAU + 1, 1);
  sh.setConditionalFormatRules(
    [
      [HT.TT.HEN, '#dbeafe'],
      [HT.TT.TEST, '#dcfce7'],
      [HT.TT.DOI, '#e5e7eb'],
      [HT.TT.VANG, '#fef3c7'],
      [HT.TT.HUY, '#fee2e2'],
    ].map(function (x) {
      return SpreadsheetApp.newConditionalFormatRule()
        .whenTextEqualTo(x[0])
        .setBackground(x[1])
        .setRanges([cot])
        .build();
    }),
  );
  sh.protect()
    .setDescription('Tab do bảng Hẹn test ghi. Nhập ở menu HMT › Hẹn test.')
    .setWarningOnly(true);
  return sh;
}
/** Mọi lượt hẹn: [{dong, o: {tên cột: giá trị}}]. */
function htDocHen_(ss) {
  var sh = ss.getSheetByName(HT.TAB);
  if (!sh) return [];
  var n = sh.getLastRow() - HT.DONG_DAU + 1;
  if (n < 1) return [];
  var tz = htTz_(ss);
  return sh
    .getRange(HT.DONG_DAU, 1, n, HT.COT.length)
    .getValues()
    .map(function (r, i) {
      var o = {};
      HT.COT.forEach(function (c, j) {
        o[c] = c === 'Ngày test' ? htNgay_(r[j], tz) : r[j];
      });
      return { dong: HT.DONG_DAU + i, o: o };
    })
    .filter(function (x) {
      return x.o['Mã hẹn'];
    });
}
function htGhiO_(sh, dong, thay) {
  Object.keys(thay).forEach(function (c) {
    sh.getRange(dong, htSo_(c) + 1).setValue(thay[c]);
  });
}
/** Tìm dòng lead theo mã ở các tab nhập tay. Trả {sh, dong} hoặc null. */
function htTimLead_(ss, ma, tabTruoc) {
  if (!ma) return null;
  var tabs = dsTabTay_(dsCoSo_());
  if (tabTruoc && tabs.indexOf(tabTruoc) >= 0)
    tabs = [tabTruoc].concat(
      tabs.filter(function (t) {
        return t !== tabTruoc;
      }),
    );
  for (var i = 0; i < tabs.length; i++) {
    var sh = ss.getSheetByName(tabs[i]);
    if (!sh || sh.getLastRow() < HMT.DONG_DAU) continue;
    var f = sh
      .getRange(HMT.DONG_DAU, HMT.COT.MA, sh.getLastRow() - HMT.DONG_DAU + 1, 1)
      .createTextFinder(ma)
      .matchEntireCell(true)
      .findNext();
    if (f) return { sh: sh, dong: f.getRow() };
  }
  return null;
}
function htLead_(sh, dong) {
  var r = sh.getRange(dong, 1, 1, HMT.SO_COT).getValues()[0],
    o = function (c) {
      return String(r[c - 1] === null ? '' : r[c - 1]).trim();
    };
  return {
    tab: sh.getName(),
    dong: dong,
    ma: o(HMT.COT.MA),
    coSo: o(HMT.COT.CO_SO) || sh.getName(),
    nguon: o(HMT.COT.CHANNEL),
    sdt: o(HMT.COT.SDT),
    ph: o(HT.LEAD.PH),
    hs: o(HT.LEAD.HS),
    khoi: o(HT.LEAD.KHOI),
    namSinh: o(HT.LEAD.NAM_SINH),
    truong: o(HT.LEAD.TRUONG),
    nguoi: o(HT.LEAD.NGUOI),
    giaiDoan: o(HMT.COT.GIAI_DOAN),
    nhomCon: o(HMT.COT.NHOM_CON),
  };
}
/** Đặt giai đoạn + nhóm con (theo mã «L5A») và gắn lại danh sách nhóm con. */
function htDatGiaiDoan_(sh, dong, maNhom) {
  var dm = sh.getParent().getSheetByName(HMT.DM),
    v = dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5).getValues();
  var x = v.filter(function (r) {
    return r[0] === 'NHOM_CON' && r[3] === maNhom;
  })[0];
  if (!x) return;
  sh.getRange(dong, HMT.COT.GIAI_DOAN).setValue(x[2]);
  ganDsCon_(sh.getRange(dong, HMT.COT.NHOM_CON), 'NHOM_CON', x[2]);
  sh.getRange(dong, HMT.COT.NHOM_CON).setValue(x[1]);
}
function htNgayO_(ss, ngay) {
  return Utilities.parseDate(ngay, htTz_(ss), 'yyyy-MM-dd');
}
function htKhoa_(f) {
  var k = LockService.getDocumentLock();
  if (!k.tryLock(15000)) throw new Error('Có người khác đang ghi. Bấm lại sau vài giây.');
  try {
    var r = f();
    SpreadsheetApp.flush();
    return r;
  } finally {
    k.releaseLock();
  }
}

// ---------- Hàm bảng gọi ----------
/** Danh mục cho bảng (gọi một lần khi mở). */
function htMo() {
  var ss = SpreadsheetApp.getActive(),
    dm = ss.getSheetByName(HMT.DM),
    v = dm ? dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5).getValues() : [];
  var loai = function (l) {
      return v.filter(function (r) {
        return r[0] === l && r[4] === 'Có';
      });
    },
    ten = function (l) {
      return loai(l).map(function (r) {
        return String(r[1]);
      });
    };
  return {
    gio: ten('GIO_TEST').length ? ten('GIO_TEST') : HT.GIO,
    mon: ten('MON').length ? ten('MON') : HT.MON,
    hinhThuc: HT.HINH_THUC,
    capDo: HT.CAP_DO,
    khoi: ten('KHOI'),
    coSo: ten('CO_SO').filter(function (c) {
      return c !== 'ONLINE';
    }),
    nguoi: ten('NGUOI_PHU_TRACH'),
    lyDo: loai('NHOM_CON')
      .filter(function (r) {
        return /^L5[C-Z]$/.test(r[3]);
      })
      .map(function (r) {
        return String(r[1]);
      }),
    dl: htTai(),
  };
}
/** Khách đang tick ở tab đang mở (tối đa 30) + danh sách lượt hẹn. maMo: mã lead cần mở dù không tick (nút «Dời lịch»). */
function htTai(maMo, tabMo) {
  var ss = SpreadsheetApp.getActive(),
    sh = ss.getActiveSheet(),
    ten = sh.getName(),
    leads = [],
    loi = '';
  if (maMo) {
    var t = htTimLead_(ss, maMo, tabMo);
    if (t) leads.push(htLead_(t.sh, t.dong));
  } else if (dsTabTay_(dsCoSo_()).indexOf(ten) >= 0) {
    var n = sh.getLastRow() - HMT.DONG_DAU + 1;
    if (n > 0)
      sh.getRange(HMT.DONG_DAU, HMT.COT.TICK, n, 1)
        .getValues()
        .forEach(function (r, i) {
          if (r[0] !== true || leads.length >= 30) return;
          var l = htLead_(sh, HMT.DONG_DAU + i);
          if (l.sdt || l.ma || l.ph) leads.push(l);
        });
  } else if (ten === tenTabTuDong_()) loi = 'CS4 hẹn test trên hệ thống, không dùng bảng này.';
  var homNay = Utilities.formatDate(new Date(), htTz_(ss), 'yyyy-MM-dd');
  var moc = Utilities.formatDate(
    new Date(Date.now() - HT.SO_NGAY_CU * 864e5),
    htTz_(ss),
    'yyyy-MM-dd',
  );
  leads.forEach(function (l) {
    l.goiYNamSinh = l.namSinh ? '' : htNamSinh_(l.khoi, homNay);
  });
  var ds = htDocHen_(ss)
    .filter(function (x) {
      var tt = x.o['Tình trạng'];
      return (
        tt === HT.TT.HEN ||
        (tt === HT.TT.TEST && x.o['Điểm'] === '') ||
        (tt !== HT.TT.DOI && x.o['Ngày test'] >= moc)
      );
    })
    .map(function (x) {
      var y = x.o;
      return {
        ma: y['Mã hẹn'],
        lead: y['Mã lead'],
        cs: y['Cơ sở'],
        cst: y['Cơ sở test'],
        ngay: y['Ngày test'],
        gio: y['Giờ'],
        hs: y['Học sinh'],
        khoi: String(y['Khối']),
        ph: y['Phụ huynh'],
        sdt: String(y['SĐT PH']),
        nguoi: y['Người phụ trách'],
        mon: y['Môn'],
        ht: y['Hình thức'],
        tt: y['Tình trạng'],
        diem: y['Điểm'],
        lyDo: y['Lý do huỷ'],
      };
    });
  return { leads: leads, loi: loi, ds: ds, homNay: homNay };
}
/**
 * Tạo lượt hẹn. d = {tab, dong, ma, sdt, hs, khoi, namSinh, ngay, gio, coSoTest, hinhThuc, mon, capDo, gv, ghiChu, doiTu}.
 * doiTu có mã hẹn cũ thì dòng cũ thành «Dời lịch».
 */
function htHen(d) {
  htKiemNgayGio_(d.ngay, d.gio);
  return (
    htKhoa_(function () {
      var ss = SpreadsheetApp.getActive(),
        v;
      if (d.ma) v = htTimLead_(ss, d.ma, d.tab);
      else {
        // lead chưa có mã: phải đúng dòng, đúng SĐT lúc bấm chọn; cấp mã luôn
        var s0 = ss.getSheetByName(d.tab);
        if (
          s0 &&
          dsTabTay_(dsCoSo_()).indexOf(d.tab) >= 0 &&
          htLead_(s0, d.dong).sdt === d.sdt &&
          !htLead_(s0, d.dong).ma
        )
          v = { sh: s0, dong: d.dong };
      }
      if (!v) throw new Error('Không thấy dòng lead này nữa. Bấm lại vào dòng lead rồi thử lại.');
      var sh = v.sh,
        r = v.dong,
        l = htLead_(sh, r);
      var hs = l.hs || String(d.hs || '').trim(),
        khoi = l.khoi || String(d.khoi || ''),
        nam = l.namSinh || String(d.namSinh || '').trim();
      if (!l.sdt) throw new Error('Lead chưa có SĐT phụ huynh. Điền SĐT ở dòng lead trước.');
      // SĐT đi vào Phiếu Test (bộ nạp PHIEU_TEST đòi 10 số, đầu 0): sai thì chặn ngay lúc hẹn, không để tới lúc nạp.
      var sdt = htSdt_(l.sdt);
      if (!/^0\d{9}$/.test(sdt))
        throw new Error(
          'SĐT phụ huynh ở dòng lead cần đủ 10 số, bắt đầu bằng 0. Sửa ở dòng lead trước.',
        );
      if (!hs) throw new Error('Nhập tên học sinh.');
      if (!khoi) throw new Error('Chọn khối.');
      if (nam && !/^(19|20)\d{2}$/.test(nam)) throw new Error('Năm sinh gồm 4 số, ví dụ 2015.');
      var coSoTest =
        d.hinhThuc === 'Online' ? '' : d.coSoTest || (l.coSo === 'ONLINE' ? '' : l.coSo);
      if (d.hinhThuc !== 'Online' && !coSoTest) throw new Error('Chọn cơ sở test.');
      var tab = htTab_(ss),
        ds = htDocHen_(ss),
        luc = htLuc_(ss);
      if (!l.ma) {
        var th =
          thangCuaNgay_(sh.getRange(r, HMT.COT.NGAY).getValue()) || thangHienTai_(new Date());
        l.ma = maTiepTheo_(th, maToanFile_(ss, dsCoSo_()));
        sh.getRange(r, HMT.COT.MA).setValue(l.ma);
      }
      var dangMo = ds.filter(function (x) {
        return x.o['Mã lead'] === l.ma && x.o['Tình trạng'] === HT.TT.HEN;
      });
      var cu = d.doiTu
        ? dangMo.filter(function (x) {
            return x.o['Mã hẹn'] === d.doiTu;
          })[0]
        : null;
      if (d.doiTu && !cu)
        throw new Error('Lượt hẹn cũ vừa được người khác cập nhật. Xem lại danh sách.');
      if (!d.doiTu && dangMo.length)
        throw new Error('Em này đang có lịch hẹn. Bấm «Dời lịch» ở danh sách bên dưới.');
      if (!l.hs) sh.getRange(r, HT.LEAD.HS).setValue(hs);
      if (!l.khoi) sh.getRange(r, HT.LEAD.KHOI).setNumberFormat('@').setValue(String(khoi)); // danh sách Khối của DANH_MUC là chữ
      var truong = String(d.truong === undefined ? l.truong : d.truong).trim() || l.truong;
      if (truong !== l.truong) sh.getRange(r, HT.LEAD.TRUONG).setValue(truong);
      if (!l.namSinh && nam) sh.getRange(r, HT.LEAD.NAM_SINH).setValue(Number(nam));
      var o = {};
      HT.COT.forEach(function (c) {
        o[c] = '';
      });
      o['Mã hẹn'] = htMaTiep_(
        d.ngay.slice(0, 7),
        ds.map(function (x) {
          return x.o['Mã hẹn'];
        }),
      );
      o['Mã lead'] = l.ma;
      o['Cơ sở'] = l.coSo;
      o['Cơ sở test'] = coSoTest;
      o['Ngày test'] = htNgayO_(ss, d.ngay);
      o['Giờ'] = d.gio;
      o['Học sinh'] = hs;
      o['Năm sinh'] = nam;
      o['Khối'] = khoi;
      o['Trường'] = truong;
      o['Phụ huynh'] = l.ph;
      o['SĐT PH'] = sdt;
      o['Nguồn'] = l.nguon;
      o['Người phụ trách'] = l.nguoi;
      o['Môn'] = d.mon || 'Toán';
      o['Hình thức'] = d.hinhThuc || 'Offline';
      o['Cấp độ đề'] = d.capDo || 'Cơ bản';
      o['GV chấm'] = String(d.gv || '').trim();
      o['Ghi chú'] = String(d.ghiChu || '').trim();
      o['Tình trạng'] = HT.TT.HEN;
      o['Trạng thái phiếu'] = htTrangThaiPhieu_(HT.TT.HEN);
      o['Dời từ'] = d.doiTu || '';
      o['Tạo lúc'] = luc;
      o['Cập nhật lúc'] = luc;
      // Dòng mới nằm sau dòng cuối CÓ CHỮ của tab (không chỉ dòng có Mã hẹn), để không ghi đè dòng ai đó gõ tay bên dưới.
      var dongMoi = Math.max(tab.getLastRow(), HT.DONG_DAU - 1) + 1;
      if (dongMoi > tab.getMaxRows()) tab.insertRowsAfter(tab.getMaxRows(), 200);
      tab.getRange(dongMoi, 1, 1, HT.COT.length).setValues([
        HT.COT.map(function (c) {
          return o[c];
        }),
      ]);
      if (cu)
        htGhiO_(tab, cu.dong, {
          'Tình trạng': HT.TT.DOI,
          'Trạng thái phiếu': '',
          'Cập nhật lúc': luc,
        });
      sh.getRange(r, HT.LEAD.HEN).setNumberFormat('dd/mm/yyyy').setValue(htNgayO_(ss, d.ngay));
      if (htBac_(l.giaiDoan) <= 5 && htMa_(l.nhomCon) !== 'L5A') htDatGiaiDoan_(sh, r, 'L5A');
      if (sh.getName() !== HMT.MAU) sh.getRange(r, HMT.COT.TICK).clearContent();
      return o['Mã hẹn'];
    }) && htTai()
  );
}
/** Ghi kết quả. loai: TEST (kèm điểm, trống = chờ chấm), VANG, HUY (kèm lý do), LAI (đưa về Đã hẹn). */
function htKetQua(ma, loai, gt) {
  var diem = loai === 'TEST' ? htDiem_(gt) : '';
  if (loai === 'HUY' && !gt) throw new Error('Chọn lý do huỷ.');
  htKhoa_(function () {
    var ss = SpreadsheetApp.getActive(),
      tab = htTab_(ss),
      ds = htDocHen_(ss),
      x = ds.filter(function (y) {
        return y.o['Mã hẹn'] === ma;
      })[0];
    if (!x) throw new Error('Không thấy lượt hẹn ' + ma + '.');
    // Lead còn lượt khác đã test (ví dụ môn khác): không kéo giai đoạn, ngày test của lead lùi theo lượt này.
    var khac =
      ds.filter(function (y) {
        return (
          y.o['Mã lead'] === x.o['Mã lead'] &&
          y.o['Mã hẹn'] !== ma &&
          y.o['Tình trạng'] === HT.TT.TEST
        );
      }).length > 0;
    var tt = x.o['Tình trạng'],
      moi = loai === 'LAI' ? HT.TT.HEN : HT.TT[loai];
    if (
      tt === HT.TT.DOI ||
      (loai !== 'LAI' && tt !== HT.TT.HEN && !(loai === 'TEST' && tt === HT.TT.TEST))
    )
      throw new Error('Lượt hẹn này đã ghi «' + tt + '». Bấm «Sửa lại» trước.');
    var lyDo = loai === 'HUY' ? gt : loai === 'VANG' ? htLyDoKhac_(ss) : '',
      ghi = String(x.o['Ghi chú'] || '').replace(/(^| · )Không đến$/, '');
    if (loai === 'VANG') ghi = ghi ? ghi + ' · Không đến' : 'Không đến';
    htGhiO_(tab, x.dong, {
      'Tình trạng': moi,
      Điểm: diem,
      'Lý do huỷ': lyDo,
      'Ghi chú': ghi,
      'Trạng thái phiếu': htTrangThaiPhieu_(moi, diem),
      'Cập nhật lúc': htLuc_(ss),
    });
    var v = htTimLead_(ss, x.o['Mã lead'], x.o['Cơ sở']);
    if (!v) return true;
    var l = htLead_(v.sh, v.dong),
      bac = htBac_(l.giaiDoan),
      nhom = htMa_(l.nhomCon);
    if (loai === 'TEST') {
      v.sh
        .getRange(v.dong, HT.LEAD.TEST)
        .setNumberFormat('dd/mm/yyyy')
        .setValue(htNgayO_(ss, x.o['Ngày test']));
      if (bac <= 5 || nhom === 'L6A' || (nhom === 'L6B' && diem === '' && !khac))
        htDatGiaiDoan_(v.sh, v.dong, diem === '' ? 'L6A' : 'L6B');
    } else if (loai === 'HUY') {
      if (bac <= 5) htDatGiaiDoan_(v.sh, v.dong, htMa_(gt));
    } else if (loai === 'LAI') {
      if (tt === HT.TT.TEST && !khac) v.sh.getRange(v.dong, HT.LEAD.TEST).clearContent();
      if (bac <= 5 || (!khac && (nhom === 'L6A' || nhom === 'L6B')))
        htDatGiaiDoan_(v.sh, v.dong, 'L5A');
    }
    return true;
  });
  return htTai();
}
function htLyDoKhac_(ss) {
  var dm = ss.getSheetByName(HMT.DM),
    x = dm
      .getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5)
      .getValues()
      .filter(function (r) {
        return r[3] === 'L5M';
      })[0];
  return x ? x[1] : '';
}

// ---------- Giao diện bảng (một file để dán cho gọn) ----------
function htTrang_() {
  return `<!DOCTYPE html><html lang="vi"><head><base target="_top"><meta charset="utf-8"><style>
*{box-sizing:border-box}body{font:13px/1.45 Arial,sans-serif;color:#1f2937;margin:0;padding:12px;background:#fff}
h3{font-size:13px;margin:16px 0 6px}.nho{font-size:12px;color:#5b6472}.the{background:#f3f5f8;border-radius:8px;padding:9px 10px}.the b{font-size:14px}
label,.nhan{display:block;font-size:12px;color:#5b6472;margin:10px 0 4px}
input,select,textarea{width:100%;font:inherit;padding:6px 8px;border:1px solid #c3cad4;border-radius:6px;background:#fff;color:inherit}
.hang{display:flex;flex-wrap:wrap;gap:5px}.hang button{font:inherit;padding:5px 9px;border:1px solid #c3cad4;border-radius:6px;background:#fff;color:#1f2937;cursor:pointer}
.hang button:hover{background:#f3f5f8}.hang button[aria-pressed=true]{background:#dbeafe;border-color:#2563eb;color:#1e40af;font-weight:bold}
.hang i{font-style:normal;font-size:11px;color:#8a5a00;margin-left:4px}
.chinh{width:100%;margin-top:12px;font:bold 14px Arial;padding:9px;border:0;border-radius:6px;background:#1d4ed8;color:#fff;cursor:pointer}.chinh:hover{background:#1e40af}.chinh[aria-busy=true]{background:#93a3bd;cursor:progress}
.hai{display:grid;grid-template-columns:1fr 1fr;gap:8px}.loi{color:#b42318;min-height:18px;margin-top:8px}.ok{color:#18794e}
.dong{border-top:1px solid #e3e7ec;padding:9px 0}.dong b{font-size:13px}.dong .hang{margin-top:6px}.nut0{background:none;border:0;color:#1d4ed8;font:inherit;cursor:pointer;padding:0}
.vien{display:inline-block;font-size:12px;padding:2px 8px;border-radius:10px;background:#e5e7eb}.vien.test{background:#dcfce7;color:#14532d}.vien.vang{background:#fef3c7;color:#6b4a00}.vien.huy{background:#fee2e2;color:#7f1d1d}
.tre{color:#b42318}summary{cursor:pointer;color:#1d4ed8;margin-top:10px}[hidden]{display:none!important}button:focus-visible,input:focus-visible,select:focus-visible,summary:focus-visible{outline:2px solid #2563eb;outline-offset:1px}
</style></head><body>
<div id="tai" class="nho">Đang mở…</div><div id="than" hidden>
<div id="hangDoi" hidden><div class="nhan" id="soTick" style="margin-top:0"></div><div class="hang" id="tick" style="margin-bottom:10px"></div></div><div id="lead" class="the" aria-live="polite"></div>
<div id="form">
<div id="oHs"><label for="hs">Tên học sinh</label><input id="hs" autocomplete="off"></div>
<div class="hai"><div id="oKhoi"><label for="khoi">Khối</label><select id="khoi"></select></div><div id="oNam"><label for="nam">Năm sinh</label><input id="nam" inputmode="numeric" maxlength="4"></div></div>
<div class="nhan">Ngày test</div><div class="hang" id="ngay"></div><input type="date" id="ngayKhac" aria-label="Ngày khác" style="margin-top:6px">
<div class="nhan">Giờ test</div><div class="hang" id="gio"></div><input type="time" id="gioKhac" aria-label="Giờ khác" style="margin-top:6px">
<div class="nhan">Hình thức</div><div class="hang" id="ht"></div>
<div id="oCs"><div class="nhan">Cơ sở test</div><div class="hang" id="cs"></div></div>
<details id="them"><summary>Đổi môn, đề, cơ sở test, ghi chú</summary><div class="hai"><div><label for="mon">Môn</label><select id="mon"></select></div><div><label for="cap">Cấp độ đề</label><select id="cap"></select></div></div>
<label for="truong">Trường đang học (có thể để trống)</label><input id="truong" autocomplete="off"><label for="gv">GV chấm (có thể để trống)</label><input id="gv" autocomplete="off"><label for="ghi">Ghi chú</label><textarea id="ghi" rows="2"></textarea></details>
<button class="chinh" id="hen">Hẹn test</button><button class="nut0" id="thoiDoi" hidden style="margin-top:8px">Thôi, không dời nữa</button></div>
<div class="loi" id="bao" aria-live="polite"></div>
<h3>Lịch test</h3><select id="loc" aria-label="Lọc người phụ trách"></select><div id="ds"></div></div>
<script>
var $=function(i){return document.getElementById(i)},M,D,C={},viTri=0,giu=null,doi=null,ban=false,mo={},khoaLead='';
function el(t,c,x){var e=document.createElement(t);if(c)e.className=c;if(x!=null)e.textContent=x;return e}
function bao(x,ok){$('bao').textContent=x||'';$('bao').className='loi'+(ok?' ok':'')}
function goi(ten,ds,xong){if(ban)return;ban=true;$('hen').setAttribute('aria-busy','true');bao('Đang ghi…',true);
 var r=google.script.run.withSuccessHandler(function(k){ban=false;$('hen').removeAttribute('aria-busy');bao('');nhan(k);xong&&xong();ve()}).withFailureHandler(function(e){ban=false;$('hen').removeAttribute('aria-busy');bao(String(e&&e.message||e).replace(/^(Error|Exception): /,''))});r[ten].apply(r,ds)}
function nhan(k){var cu=D&&D.lead&&khoa(D.lead);D=k;viTri=0;k.leads.forEach(function(l,i){if(khoa(l)===cu)viTri=i});D.lead=k.leads[viTri]||null}
function khoa(l){return l.tab+'|'+(l.ma||l.dong)}
function ngayChu(s){return s.slice(8)+'/'+s.slice(5,7)}
function thu(s){return ['CN','T2','T3','T4','T5','T6','T7'][new Date(s+'T12:00:00Z').getUTCDay()]}
function cong(s,n){var d=new Date(s+'T12:00:00Z');d.setUTCDate(d.getUTCDate()+n);return d.toISOString().slice(0,10)}
function nhanh(){var h=D.homNay,a=[h,cong(h,1),cong(h,2)];for(var i=3;i<14&&a.length<7;i++){var n=cong(h,i);if(/T7|CN/.test(thu(n)))a.push(n)}return a.slice(0,6)}
function chon(o,ds,k){var b=$(o);b.textContent='';ds.forEach(function(x){var n=el('button','',x.t);n.type='button';if(x.p)n.appendChild(el('i','',x.p));n.setAttribute('aria-pressed',C[k]===x.v);n.onclick=function(){C[k]=x.v;bao('');veChon()};b.appendChild(n)})}
function dem(g){var l=D.lead,cs=C.cs||(l&&l.coSo);return D.ds.filter(function(x){return x.tt==='Đã hẹn'&&x.ngay===C.ngay&&x.gio===g&&C.ht!=='Online'&&x.cst===cs}).length}
function veChon(){chon('ngay',nhanh().map(function(n,i){return{v:n,t:(i===0?'Hôm nay ':thu(n)+' ')+ngayChu(n)}}),'ngay');
 chon('gio',M.gio.map(function(g){var n=C.ngay?dem(g):0;return{v:g,t:g,p:n?n+' em':''}}),'gio');chon('ht',M.hinhThuc.map(function(x){return{v:x,t:x==='Offline'?'Tại cơ sở':x}}),'ht');chon('cs',M.coSo.map(function(x){return{v:x,t:x}}),'cs');
 $('ngayKhac').value=C.ngay||'';$('gioKhac').value=C.gio||'';$('oCs').hidden=C.ht==='Online';if(D.lead&&D.lead.coSo!=='ONLINE')$('them').appendChild($('oCs'));else $('form').insertBefore($('oCs'),$('them'))}
function dien(o,ds,trong){var s=$(o);s.textContent='';if(trong!=null){var t=el('option','',trong);t.value='';s.appendChild(t)}ds.forEach(function(x){var p=el('option','',x);p.value=x;s.appendChild(p)})}
function moi(){var l=D.lead;C={ngay:giu&&giu.ngay||'',gio:'',ht:l&&l.coSo==='ONLINE'?'Online':'Offline',cs:l&&M.coSo.indexOf(l.coSo)>=0?l.coSo:''};doi=null;$('hs').value='';$('khoi').value='';$('nam').value=l&&l.goiYNamSinh||'';$('mon').value=M.mon[0];$('cap').value=M.capDo[0];$('truong').value=l&&l.truong||'';$('gv').value='';$('ghi').value='';$('them').open=false}
function coHen(){return D.lead&&D.lead.ma&&D.ds.filter(function(x){return x.lead===D.lead.ma&&x.tt==='Đã hẹn'})[0]}
function veLead(){var l=D.lead,b=$('lead'),h=coHen();$('hangDoi').hidden=!!doi||D.leads.length<2;$('soTick').textContent='Đang tick '+D.leads.length+' em';$('tick').textContent='';D.leads.forEach(function(x,i){var n=el('button','',x.hs||'PH '+x.ph);n.type='button';n.setAttribute('aria-pressed',i===viTri);n.onclick=function(){viTri=i;D.lead=D.leads[i];bao('');ve()};$('tick').appendChild(n)});b.textContent='';if(!l){b.appendChild(el('div','',D.loi||'Tick ô «Hẹn test» ở dòng khách cần hẹn, rồi đưa chuột về đây.'));$('form').hidden=true;return}
 b.appendChild(el('b','',l.hs||'Chưa có tên học sinh'));b.appendChild(el('div','nho',[l.khoi&&'Khối '+l.khoi,l.ph&&'PH '+l.ph,l.coSo].filter(Boolean).join(' · ')));b.appendChild(el('div','nho',[l.giaiDoan,l.nguoi].filter(Boolean).join(' · ')));
 $('form').hidden=!!h&&!doi;if(h&&!doi){b.appendChild(el('div','','Đã hẹn '+thu(h.ngay)+' '+ngayChu(h.ngay)+' lúc '+h.gio));var n=el('button','nut0','Dời lịch');n.onclick=function(){batDoi(h)};b.appendChild(n)}
 $('oHs').hidden=!!l.hs;$('oKhoi').hidden=!!l.khoi;$('oNam').hidden=!!l.namSinh;$('hen').textContent=doi?'Dời sang giờ này':'Hẹn test';$('thoiDoi').hidden=!doi}
function batDoi(x){moi();doi=x.ma;C.ht=x.ht;C.cs=x.cst||C.cs;$('mon').value=x.mon;C.gio=x.gio;bao('Chọn ngày giờ mới cho '+x.hs+'.',true);veLead();veChon();window.scrollTo(0,0)}
function doiTu(x){if(D.lead&&D.lead.ma===x.lead)return batDoi(x);goi('htTai',[x.lead,x.cs],function(){setTimeout(function(){if(D.lead)batDoi(x)},0)})}
function veDs(){var b=$('ds'),h=D.homNay,ng=$('loc').value;b.textContent='';var a=D.ds.filter(function(x){return !ng||x.nguoi===ng}).sort(function(p,q){return(p.ngay+p.gio).localeCompare(q.ngay+q.gio)});
 var nhom=[['Chưa ghi kết quả',function(x){return x.tt==='Đã hẹn'&&x.ngay<h}],['Hôm nay',function(x){return x.ngay===h}],['Sắp tới',function(x){return x.tt==='Đã hẹn'&&x.ngay>h}],['Chờ điểm',function(x){return x.ngay!==h&&x.tt==='Đã test'&&x.diem===''}],['Đã xong gần đây',function(x){return x.ngay!==h&&x.tt!=='Đã hẹn'&&!(x.tt==='Đã test'&&x.diem==='')}]];
 var co=0;nhom.forEach(function(n){var d=a.filter(n[1]);if(!d.length)return;co=1;var hop=n[0]==='Đã xong gần đây'?el('details'):el('div');hop.appendChild(el(hop.tagName==='DETAILS'?'summary':'h3',n[0]==='Chưa ghi kết quả'?'tre':'',n[0]+' ('+d.length+')'));d.forEach(function(x){hop.appendChild(mot(x))});b.appendChild(hop)});if(!co)b.appendChild(el('p','nho','Chưa có lịch test nào.'))}
function nut(h,t,f){var n=el('button','',t);n.type='button';n.onclick=f;h.appendChild(n);return n}
function mot(x){var d=el('div','dong');d.appendChild(el('b','',thu(x.ngay)+' '+ngayChu(x.ngay)+' '+x.gio+' · '+x.hs));d.appendChild(el('div','nho',['Khối '+x.khoi,x.mon,x.ht==='Online'?'Online':x.cst,'PH '+x.ph,x.sdt].filter(Boolean).join(' · ')));var h=el('div','hang');d.appendChild(h);
 var m=mo[x.ma];if(m==='diem'){var i=el('input');i.style.width='70px';i.placeholder='Điểm';i.setAttribute('aria-label','Điểm test '+x.hs);i.inputMode='decimal';h.appendChild(i);var luu=function(){var v=i.value.trim().replace(',','.');if(v!==''&&(isNaN(v)||v<0||v>10)){bao('Điểm phải từ 0 đến 10.');return}goi('htKetQua',[x.ma,'TEST',i.value],function(){delete mo[x.ma]})};i.onkeydown=function(e){if(e.key==='Enter')luu()};nut(h,'Lưu điểm',luu);if(x.tt==='Đã hẹn')nut(h,'Chưa có điểm',function(){i.value='';luu()});nut(h,'Thôi',function(){delete mo[x.ma];veDs()});setTimeout(function(){i.focus()},0);return d}
 if(m==='huy'){var s=el('select');s.setAttribute('aria-label','Lý do huỷ');var o=el('option','','Chọn lý do huỷ');o.value='';s.appendChild(o);M.lyDo.forEach(function(l){var p=el('option','',l.replace(/^L5. · Huỷ test,? ?/,'').replace(/^./,function(c){return c.toUpperCase()}));p.value=l;s.appendChild(p)});s.onchange=function(){if(s.value)goi('htKetQua',[x.ma,'HUY',s.value],function(){delete mo[x.ma]})};h.appendChild(s);nut(h,'Thôi',function(){delete mo[x.ma];veDs()});return d}
 if(x.tt==='Đã hẹn'){nut(h,'Đã test',function(){mo[x.ma]='diem';veDs()});nut(h,'Dời lịch',function(){doiTu(x)});nut(h,'Không đến',function(){goi('htKetQua',[x.ma,'VANG',''])});nut(h,'Hủy',function(){mo[x.ma]='huy';veDs()});return d}
 var c={'Đã test':'test','Không đến':'vang','Hủy':'huy'}[x.tt]||'';h.appendChild(el('span','vien '+c,x.tt==='Đã test'?(x.diem===''?'Đã test, chờ điểm':'Đã test · '+String(x.diem).replace('.',',')+' điểm'):x.tt));if(x.tt==='Đã test'&&x.diem==='')nut(h,'Nhập điểm',function(){mo[x.ma]='diem';veDs()});var su=el('button','nut0','Sửa lại');su.onclick=function(){goi('htKetQua',[x.ma,'LAI',''])};h.appendChild(su);return d}
function ve(){var l=D.lead,k=l?khoa(l):'';if(k!==khoaLead){khoaLead=k;moi()}veLead();veChon();if(!Object.keys(mo).length||!$('ds').contains(document.activeElement))veDs()}
var lan=0;function taiLai(){if(ban||doi||!M||Date.now()-lan<1500)return;lan=Date.now();google.script.run.withSuccessHandler(function(k){if(ban||doi)return;nhan(k);ve()}).withFailureHandler(function(){}).htTai()}
document.documentElement.addEventListener('mouseenter',taiLai);window.addEventListener('focus',taiLai);
$('ngayKhac').onchange=function(){C.ngay=this.value;veChon()};$('gioKhac').onchange=function(){C.gio=this.value;veChon()};$('hs').oninput=function(){bao('')};$('thoiDoi').onclick=function(){moi();bao('');lan=0;taiLai()};
$('khoi').onchange=function(){var h=D.homNay,n=+h.slice(0,4)-(+h.slice(5,7)>=7?0:1);if(this.value&&!D.lead.namSinh)$('nam').value=n-this.value-5};
$('loc').onchange=function(){try{localStorage.setItem('htLoc',this.value)}catch(e){}veDs()};
$('hen').onclick=function(){var l=D.lead;if(!l||ban)return;if(!l.hs&&!$('hs').value.trim()){bao('Nhập tên học sinh.');$('hs').focus();return}if(!l.khoi&&!$('khoi').value){bao('Chọn khối.');return}if(!C.ngay){bao('Chọn ngày test.');return}if(!C.gio){bao('Chọn giờ test.');return}if(C.ht!=='Online'&&!C.cs){bao('Chọn cơ sở test.');return}
 var laDoi=doi,d={tab:l.tab,dong:l.dong,ma:l.ma,sdt:l.sdt,hs:$('hs').value,khoi:$('khoi').value,namSinh:$('nam').value,ngay:C.ngay,gio:C.gio,coSoTest:C.cs,hinhThuc:C.ht,mon:$('mon').value,capDo:$('cap').value,gv:$('gv').value,truong:$('truong').value,ghiChu:$('ghi').value,doiTu:doi||''};
 giu={ngay:C.ngay};goi('htHen',[d],function(){doi=null;if(D.leads.length)khoaLead='';else giu=null;moi();setTimeout(function(){bao(laDoi?'Đã dời lịch test.':'Đã hẹn test.',true)},0)})};
google.script.run.withSuccessHandler(function(m){M=m;nhan(m.dl);dien('khoi',M.khoi,'Chọn');dien('mon',M.mon);dien('cap',M.capDo);dien('loc',M.nguoi,'Mọi người phụ trách');try{$('loc').value=localStorage.getItem('htLoc')||''}catch(e){}$('tai').hidden=true;$('than').hidden=false;ve()}).withFailureHandler(function(e){$('tai').textContent='Không mở được: '+(e&&e.message||e)}).htMo();
</script></body></html>`;
}
