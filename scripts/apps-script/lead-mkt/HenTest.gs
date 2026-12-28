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
  DONG_DAU: 2,
  COT: [
    'Mã hẹn',
    'Tình trạng',
    'Ngày test',
    'Giờ',
    'Học sinh',
    'Khối',
    'Môn',
    'Cơ sở test',
    'Hình thức',
    'Cấp độ đề',
    'Phụ huynh',
    'SĐT PH',
    'Người phụ trách',
    'Điểm',
    'Trình độ đề xuất',
    'Phân loại đề xuất',
    'GV chấm',
    'Nhận xét',
    'Lý do huỷ',
    'Ghi chú',
    'Cơ sở',
    'Nguồn',
    'Năm sinh',
    'Trường',
    'Mã lead',
    'Trạng thái phiếu',
    'Dời từ',
    'Tạo lúc',
    'Cập nhật lúc',
  ],
  RONG: [
    100, 85, 85, 50, 145, 48, 60, 80, 80, 85, 135, 95, 135, 50, 85, 90, 120, 220, 200, 160, 60, 100,
    70, 120, 115, 110, 100, 125, 125,
  ],
  COT_AN_TU: 'Cơ sở', // từ cột này trở đi là phần máy dùng, ẩn
  TT: { HEN: 'Đã hẹn', TEST: 'Đã test', DOI: 'Dời lịch', VANG: 'Không đến', HUY: 'Hủy' },
  // Cột tab → cột bộ nạp Phiếu Test của HMT Platform. Dòng «Dời lịch» không nạp (trên hệ thống dời lịch là sửa giờ của chính phiếu đó).
  NAP: {
    'Mã hẹn': 'ma_cu',
    'SĐT PH': 'sdt_ph',
    'Ngày test': 'ngay_test',
    Giờ: 'gio_test',
    'Học sinh': 'ho_ten_hs',
    Khối: 'khoi',
    Môn: 'mon',
    'Hình thức': 'hinh_thuc_test',
    'Cấp độ đề': 'cap_de',
    'Cơ sở test': 'co_so_test',
    Điểm: 'diem',
    'Trình độ đề xuất': 'trinh_do',
    'Phân loại đề xuất': 'phan_loai',
    'GV chấm': 'gv_cham',
    'Nhận xét': 'nhan_xet',
    'Trạng thái phiếu': 'trang_thai_phieu',
    'Lý do huỷ': 'ly_do_huy',
    'Ghi chú': 'ghi_chu',
  },
  // Mặc định khi DANH_MUC chưa có loại GIO_TEST, MON.
  GIO: ['09:00', '14:00', '17:30', '18:00', '19:00', '19:30'],
  MON: ['Toán', 'Văn', 'Anh', 'Lý', 'Hóa', 'KHTN'],
  HINH_THUC: ['Offline', 'Online'],
  CAP_DO: ['Cơ bản', 'Nâng cao'],
  TRINH_DO: ['S', 'A', 'B', 'C'],
  PHAN_LOAI: ['Cơ bản', 'Nâng cao'],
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
/** SĐT về 10 số bắt đầu bằng 0: bỏ dấu cách, chấm, gạch; +84 → 0; rơi số 0 đầu thì thêm lại. */
function htSdt_(v) {
  var s = String(v === null || v === undefined ? '' : v).replace(/[\s.\-()]/g, '');
  if (/^\+?84\d{9}$/.test(s)) s = '0' + s.slice(-9);
  if (/^[1-9]\d{8}$/.test(s)) s = '0' + s;
  return s;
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
    dangMo = ss.getActiveSheet();
  sh = ss.insertSheet(HT.TAB, ss.getNumSheets());
  ss.setActiveSheet(dangMo); // tạo tab làm màn hình nhảy sang tab mới: trả về tab cơ sở đang tick
  if (sh.getMaxColumns() < n) sh.insertColumnsAfter(sh.getMaxColumns(), n - sh.getMaxColumns());
  if (sh.getMaxColumns() > n) sh.deleteColumns(n + 1, sh.getMaxColumns() - n);
  sh.getRange(1, 1, 1, n)
    .setValues([HT.COT])
    .setBackground('#fdece1')
    .setFontColor('#1f2937')
    .setFontWeight('bold')
    .setVerticalAlignment('middle')
    .setWrap(true);
  var m = sh.getMaxRows() - HT.DONG_DAU + 1;
  sh.getRange(HT.DONG_DAU, 1, m, n)
    .setNumberFormat('@')
    .setVerticalAlignment('middle')
    .setWrapStrategy(SpreadsheetApp.WrapStrategy.CLIP);
  sh.getRange(HT.DONG_DAU, htSo_('Ngày test') + 1, m, 1).setNumberFormat('dd/mm/yyyy');
  sh.getRange(HT.DONG_DAU, htSo_('Điểm') + 1, m, 1).setNumberFormat('0.#');
  HT.RONG.forEach(function (w, i) {
    sh.setColumnWidth(i + 1, w);
  });
  sh.setFrozenRows(1);
  var cot = sh.getRange(HT.DONG_DAU, htSo_('Tình trạng') + 1, m, 1);
  cot.setDataValidation(luatDs_([HT.TT.HEN, HT.TT.TEST, HT.TT.VANG, HT.TT.HUY, HT.TT.DOI]));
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
  var an = htSo_(HT.COT_AN_TU) + 1;
  sh.hideColumns(an, n - an + 1);
  sh.protect()
    .setDescription('Tab do bảng Hẹn test ghi. Nhập ở menu Hẹn test.')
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
    C = HMT.COT,
    o = function (c) {
      return String(r[c - 1] === null ? '' : r[c - 1]).trim();
    };
  return {
    tab: sh.getName(),
    dong: dong,
    ma: o(C.MA),
    coSo: sh.getName(),
    nguon: o(C.CHANNEL),
    sdt: o(C.SDT),
    ph: o(C.PH),
    hs: o(C.HS),
    khoi: o(C.KHOI),
    nguoi: o(C.NGUOI),
    giaiDoan: o(C.GIAI_DOAN),
    nhomCon: o(C.NHOM_CON),
    namSinh: '',
    truong: (/(?:^|· )Trường: ([^·\n]+)/.exec(o(C.GHI_CHU)) || ['', ''])[1].trim(),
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
    trinhDo: HT.TRINH_DO,
    phanLoai: HT.PHAN_LOAI,
    khoi: ten('KHOI'),
    coSo: ten('CO_SO').filter(function (c) {
      return c !== 'ONLINE';
    }),
    nguoi: ten('NGUOI_PHU_TRACH'),
    nguoiCs: dsTabTay_(dsCoSo_()).reduce(function (k, c) {
      k[c] = dsNguoi_(v, c);
      return k;
    }, {}), // người của cơ sở mình đứng trước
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
  var tatCa = htDocHen_(ss);
  leads.forEach(function (l) {
    // năm sinh, trường không còn ở tab lead: lấy lại từ lượt hẹn gần nhất của chính lead đó
    var cu = l.ma
      ? tatCa
          .filter(function (x) {
            return x.o['Mã lead'] === l.ma;
          })
          .pop()
      : null;
    l.namSinh = cu ? String(cu.o['Năm sinh']) : '';
    l.truong = (cu && String(cu.o['Trường'])) || l.truong;
    l.goiYNamSinh = l.namSinh || htNamSinh_(l.khoi, homNay);
  });
  var ds = tatCa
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
        trinhDo: y['Trình độ đề xuất'],
        phanLoai: y['Phân loại đề xuất'],
        gv: y['GV chấm'],
        nhanXet: y['Nhận xét'],
        cap: y['Cấp độ đề'],
        cs0: y['Cơ sở'],
        nam: String(y['Năm sinh']),
        truong: y['Trường'],
        ghi: y['Ghi chú'],
      };
    });
  return { leads: leads, loi: loi, ds: ds, homNay: homNay };
}
/**
 * Tạo lượt hẹn. d = {tab, dong, ma, sdt, hs, khoi, namSinh, ngay, gio, coSoTest, nguoi, hinhThuc, mon, capDo, truong, ghiChu, doiTu}.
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
        nam = String(d.namSinh || '').trim();
      if (!l.sdt) throw new Error('Lead chưa có SĐT phụ huynh. Điền SĐT ở dòng lead trước.');
      // SĐT đi vào Phiếu Test (bộ nạp đòi 10 số, đầu 0): sai thì chặn ngay lúc hẹn.
      var sdt = htSdt_(l.sdt);
      if (!/^0\d{9}$/.test(sdt))
        throw new Error(
          'SĐT phụ huynh ở dòng lead cần đủ 10 số, bắt đầu bằng 0. Sửa ở dòng lead trước.',
        );
      if (!hs) throw new Error('Nhập tên học sinh.');
      if (!khoi) throw new Error('Chọn khối.');
      if (!/^(19|20)\d{2}$/.test(nam)) throw new Error('Năm sinh gồm 4 số, ví dụ 2015.');
      var coSoTest =
        d.hinhThuc === 'Online' ? '' : d.coSoTest || (l.coSo === 'ONLINE' ? '' : l.coSo);
      if (d.hinhThuc !== 'Online' && !coSoTest) throw new Error('Chọn cơ sở test.');
      // Người phụ trách lượt test: mặc định là người phụ trách lead, đổi được. Không đổi người phụ trách của lead (chỉ điền khi lead đang trống).
      var nguoi = String(d.nguoi || '').trim() || l.nguoi;
      if (!nguoi) throw new Error('Chọn người phụ trách.');
      if (
        nguoi !== l.nguoi &&
        locDsCon_(docDanhMuc_(ss), 'NGUOI_PHU_TRACH').indexOf(nguoi) < 0 &&
        !d.doiTu
      )
        throw new Error('Người phụ trách không có trong danh mục.');
      var tab = htTab_(ss),
        ds = htDocHen_(ss),
        luc = htLuc_(ss);
      if (!l.ma) l.ma = capMa_(ss, sh, r);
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
      if (!l.hs) sh.getRange(r, HMT.COT.HS).setValue(hs);
      if (!l.khoi) sh.getRange(r, HMT.COT.KHOI).setValue(String(khoi)); // danh sách Khối của DANH_MUC là chữ
      if (!l.nguoi) sh.getRange(r, HMT.COT.NGUOI).setValue(nguoi);
      var truong = String(d.truong || '').trim();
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
      o['Người phụ trách'] = nguoi;
      o['Môn'] = d.mon || 'Toán';
      o['Hình thức'] = d.hinhThuc || 'Offline';
      o['Cấp độ đề'] = d.capDo || 'Cơ bản';
      o['Ghi chú'] = String(d.ghiChu || '').trim();
      o['Tình trạng'] = HT.TT.HEN;
      o['Trạng thái phiếu'] = htTrangThaiPhieu_(HT.TT.HEN);
      o['Dời từ'] = d.doiTu || '';
      o['Tạo lúc'] = luc;
      o['Cập nhật lúc'] = luc;
      var dongMoi = Math.max(tab.getLastRow(), HT.DONG_DAU - 1) + 1; // sau dòng cuối CÓ CHỮ, không ghi đè dòng ai đó gõ tay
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
      if (htBac_(l.giaiDoan) <= 5 && htMa_(l.nhomCon) !== 'L5B') htDatGiaiDoan_(sh, r, 'L5B'); // như hệ thống: còn phiếu có lịch → L5B
      if (sh.getName() !== HMT.MAU) sh.getRange(r, HMT.COT.TICK).clearContent();
      return o['Mã hẹn'];
    }) && htTai()
  );
}
/** Ghi kết quả. loai: TEST (gt = {diem, trinhDo, phanLoai, gv, nhanXet}; điểm trống = chờ chấm), VANG, HUY (gt.lyDo), LAI (đưa về Đã hẹn). */
function htKetQua(ma, loai, gt) {
  gt = gt || {};
  var diem = loai === 'TEST' ? htDiem_(gt.diem) : '',
    chu = function (k) {
      return loai === 'TEST' ? String(gt[k] || '').trim() : '';
    };
  if (loai === 'HUY' && !gt.lyDo) throw new Error('Chọn lý do huỷ.');
  if (chu('trinhDo') && HT.TRINH_DO.indexOf(chu('trinhDo')) < 0)
    throw new Error('Trình độ đề xuất không đúng.');
  if (chu('phanLoai') && HT.PHAN_LOAI.indexOf(chu('phanLoai')) < 0)
    throw new Error('Phân loại đề xuất không đúng.');
  htKhoa_(function () {
    var ss = SpreadsheetApp.getActive(),
      tab = htTab_(ss),
      ds = htDocHen_(ss),
      x = ds.filter(function (y) {
        return y.o['Mã hẹn'] === ma;
      })[0];
    if (!x) throw new Error('Không thấy lượt hẹn ' + ma + '.');
    var tt = x.o['Tình trạng'],
      moi = loai === 'LAI' ? HT.TT.HEN : HT.TT[loai];
    if (
      tt === HT.TT.DOI ||
      (loai !== 'LAI' && tt !== HT.TT.HEN && !(loai === 'TEST' && tt === HT.TT.TEST))
    )
      throw new Error('Lượt hẹn này đã ghi «' + tt + '». Bấm «Đưa về Đã hẹn» trước.');
    var ghi = String(x.o['Ghi chú'] || '').replace(/(^| · )Không đến$/, '');
    if (loai === 'VANG') ghi = ghi ? ghi + ' · Không đến' : 'Không đến';
    htGhiO_(tab, x.dong, {
      'Tình trạng': moi,
      Điểm: diem,
      'Trình độ đề xuất': chu('trinhDo'),
      'Phân loại đề xuất': chu('phanLoai'),
      'GV chấm': chu('gv'),
      'Nhận xét': chu('nhanXet'),
      'Lý do huỷ': loai === 'HUY' ? gt.lyDo : loai === 'VANG' ? htLyDoKhac_(ss) : '',
      'Ghi chú': ghi,
      'Trạng thái phiếu': htTrangThaiPhieu_(moi, diem),
      'Cập nhật lúc': htLuc_(ss),
    });
    htCapNhatLead_(ss, x, ds, loai, diem, gt.lyDo);
    return true;
  });
  return htTai();
}
/** Cập nhật Giai đoạn + Lý do ở dòng lead theo tình trạng của lượt hẹn x. */
function htCapNhatLead_(ss, x, ds, loai, diem, lyDo) {
  var v = htTimLead_(ss, x.o['Mã lead'], x.o['Cơ sở']);
  if (!v) return;
  // Lead còn lượt khác đã test (ví dụ môn khác): không kéo giai đoạn của lead lùi theo lượt này.
  var khac = ds.some(function (y) {
    return (
      y.o['Mã lead'] === x.o['Mã lead'] &&
      y.o['Mã hẹn'] !== x.o['Mã hẹn'] &&
      y.o['Tình trạng'] === HT.TT.TEST
    );
  });
  var l = htLead_(v.sh, v.dong),
    bac = htBac_(l.giaiDoan),
    nhom = htMa_(l.nhomCon),
    datTest = !khac && (nhom === 'L6A' || nhom === 'L6B');
  if (loai === 'TEST') {
    if (bac <= 5 || nhom === 'L6A' || (nhom === 'L6B' && diem === '' && !khac))
      htDatGiaiDoan_(v.sh, v.dong, diem === '' ? 'L6A' : 'L6B');
  } else if (loai === 'HUY') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, htMa_(lyDo) || 'L5M');
  } else if (loai === 'VANG') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, 'L5A');
  } // hết lịch, còn theo tiếp
  else if (loai === 'LAI') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, 'L5B');
  }
}
/** Sửa tay một ô ngay trong tab «Hẹn test» (Tình trạng, Điểm, Lý do huỷ): cập nhật Trạng thái phiếu và Giai đoạn, Lý do của lead như khi bấm ở bảng. */
function htSuaTay_(sh, dong, cot) {
  var ten = HT.COT[cot - 1];
  if (dong < HT.DONG_DAU || ['Tình trạng', 'Điểm', 'Lý do huỷ'].indexOf(ten) < 0) return;
  htKhoa_(function () {
    var ss = SpreadsheetApp.getActive(),
      ds = htDocHen_(ss),
      x = ds.filter(function (y) {
        return y.dong === dong;
      })[0];
    if (!x) return;
    var tt = x.o['Tình trạng'],
      diem;
    try {
      diem = htDiem_(x.o['Điểm']);
    } catch (e) {
      ss.toast(e.message, 'Hẹn test', 6);
      return;
    }
    if (ten === 'Điểm' && diem !== '' && tt === HT.TT.HEN) tt = HT.TT.TEST; // gõ điểm cho em đang hẹn = em đã test
    var loai = { 'Đã hẹn': 'LAI', 'Đã test': 'TEST', 'Không đến': 'VANG', Hủy: 'HUY' }[tt];
    if (!loai) return;
    htGhiO_(sh, dong, {
      'Tình trạng': tt,
      Điểm: diem,
      'Trạng thái phiếu': htTrangThaiPhieu_(tt, diem),
      'Cập nhật lúc': htLuc_(ss),
    });
    htCapNhatLead_(ss, x, ds, loai, diem, x.o['Lý do huỷ']);
  });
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
<div id="oKhoi"><label for="khoi">Khối</label><select id="khoi"></select></div>
<div class="hai"><div><label for="ngay">Ngày test</label><input type="date" id="ngay"></div><div><label for="gio">Giờ</label><select id="gio"></select></div></div>
<div class="nhan">Cơ sở test</div><div class="hang" id="cs"></div>
<div class="hai"><div><label for="nguoi">Người phụ trách</label><select id="nguoi"></select></div><div><label for="mon">Môn</label><select id="mon"></select></div></div>
<details id="them"><summary>Thêm: cấp độ đề, năm sinh, ghi chú</summary><div class="hai"><div><label for="cap">Cấp độ đề</label><select id="cap"></select></div><div><label for="nam">Năm sinh</label><input id="nam" inputmode="numeric" maxlength="4"></div></div>
<label for="ghi">Ghi chú</label><textarea id="ghi" rows="2"></textarea></details>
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
function dem(g){return D.ds.filter(function(x){return x.tt==='Đã hẹn'&&x.ngay===$('ngay').value&&x.gio===g&&x.cst===C.cs&&C.cs!=='Online'}).length}
function dsGio(them){var a=M.gio.slice();for(var p=480;p<=1230;p+=30)a.push(('0'+Math.floor(p/60)).slice(-2)+':'+('0'+p%60).slice(-2));if(them)a.push(them);return a.filter(function(x,i){return a.indexOf(x)===i}).sort()}
function veChon(){var v=C.gio,s=$('gio');s.textContent='';var t=el('option','','Chọn giờ');t.value='';s.appendChild(t);dsGio(v).forEach(function(g){var n=$('ngay').value?dem(g):0,p=el('option','',g+(n?' · có '+n+' em':''));p.value=g;s.appendChild(p)});s.value=v||'';
 var b=$('cs');b.textContent='';M.coSo.concat('Online').forEach(function(x){var n=el('button','',x);n.type='button';n.setAttribute('aria-pressed',C.cs===x);n.onclick=function(){C.cs=x;bao('');veChon()};b.appendChild(n)})}
function dien(o,ds,trong){var s=$(o);s.textContent='';if(trong!=null){var t=el('option','',trong);t.value='';s.appendChild(t)}ds.forEach(function(x){var p=el('option','',x);p.value=x;s.appendChild(p)})}
function dienNguoi(x){var l=D.lead,a=(l&&M.nguoiCs[l.coSo]||M.nguoi).slice();if(x&&a.indexOf(x)<0)a.unshift(x);dien('nguoi',a,'Chọn người phụ trách');$('nguoi').value=x||''}
function moi(){var l=D.lead;dienNguoi(l&&l.nguoi||giu&&giu.nguoi||'');C={gio:'',cs:l&&l.coSo==='ONLINE'?'Online':l&&M.coSo.indexOf(l.coSo)>=0?l.coSo:'',truong:l&&l.truong||''};$('ngay').value=giu&&giu.ngay||'';doi=null;$('hs').value='';$('khoi').value='';$('nam').value=l&&l.goiYNamSinh||'';$('mon').value=M.mon[0];$('cap').value=M.capDo[0];$('ghi').value='';$('them').open=false}
function coHen(){return D.lead&&D.lead.ma&&D.ds.filter(function(x){return x.lead===D.lead.ma&&x.tt==='Đã hẹn'})[0]}
function veLead(){var l=D.lead,b=$('lead'),h=coHen();$('hangDoi').hidden=!!doi||D.leads.length<2;$('soTick').textContent='Đang tick '+D.leads.length+' em';$('tick').textContent='';D.leads.forEach(function(x,i){var n=el('button','',x.hs||'PH '+x.ph);n.type='button';n.setAttribute('aria-pressed',i===viTri);n.onclick=function(){viTri=i;D.lead=D.leads[i];bao('');ve()};$('tick').appendChild(n)});b.textContent='';if(!l){b.appendChild(el('div','',D.loi||'Tick ô «Hẹn test» ở dòng khách cần hẹn, rồi đưa chuột về đây.'));$('form').hidden=true;return}
 b.appendChild(el('b','',l.hs||'Chưa có tên học sinh'));b.appendChild(el('div','nho',[l.khoi&&'Khối '+l.khoi,l.ph&&'PH '+l.ph,l.coSo].filter(Boolean).join(' · ')));b.appendChild(el('div','nho',[l.giaiDoan,l.nguoi].filter(Boolean).join(' · ')));
 $('form').hidden=!!h&&!doi;if(h&&!doi){b.appendChild(el('div','','Đã hẹn '+thu(h.ngay)+' '+ngayChu(h.ngay)+' lúc '+h.gio));var n=el('button','nut0','Dời lịch');n.onclick=function(){batDoi(h)};b.appendChild(n)}
 $('oHs').hidden=!!l.hs;$('oKhoi').hidden=!!l.khoi;$('hen').textContent=doi?'Dời sang giờ này':'Hẹn test';$('thoiDoi').hidden=!doi}
function batDoi(x){moi();doi=x.ma;dienNguoi(x.nguoi||(D.lead&&D.lead.nguoi)||'');C.cs=x.ht==='Online'?'Online':x.cst||C.cs;$('mon').value=x.mon;C.gio=x.gio;$('cap').value=x.cap||M.capDo[0];$('ghi').value=x.ghi||'';C.truong=x.truong||C.truong;if(x.nam)$('nam').value=x.nam;bao('Chọn ngày giờ mới cho '+x.hs+'.',true);veLead();veChon();window.scrollTo(0,0)}
function doiTu(x){if(D.lead&&D.lead.ma===x.lead)return batDoi(x);goi('htTai',[x.lead,x.cs],function(){setTimeout(function(){if(D.lead)batDoi(x)},0)})}
function veDs(){var b=$('ds'),h=D.homNay,ng=$('loc').value;b.textContent='';var a=D.ds.filter(function(x){return !ng||x.nguoi===ng}).sort(function(p,q){return(p.ngay+p.gio).localeCompare(q.ngay+q.gio)});
 var nhom=[['Chưa ghi kết quả',function(x){return x.tt==='Đã hẹn'&&x.ngay<h}],['Hôm nay',function(x){return x.ngay===h}],['Sắp tới',function(x){return x.tt==='Đã hẹn'&&x.ngay>h}],['Chờ điểm',function(x){return x.ngay!==h&&x.tt==='Đã test'&&x.diem===''}],['Đã xong gần đây',function(x){return x.ngay!==h&&x.tt!=='Đã hẹn'&&!(x.tt==='Đã test'&&x.diem==='')}]];
 var co=0;nhom.forEach(function(n){var d=a.filter(n[1]);if(!d.length)return;co=1;var hop=n[0]==='Đã xong gần đây'?el('details'):el('div');hop.appendChild(el(hop.tagName==='DETAILS'?'summary':'h3',n[0]==='Chưa ghi kết quả'?'tre':'',n[0]+' ('+d.length+')'));d.forEach(function(x){hop.appendChild(mot(x))});if(hop.tagName==='DETAILS'){hop.open=moXong||d.some(function(x){return mo[x.ma]});hop.ontoggle=function(){moXong=hop.open}}b.appendChild(hop)});if(!co)b.appendChild(el('p','nho','Chưa có lịch test nào.'))}
function nut(h,t,f){var n=el('button','',t);n.type='button';n.onclick=f;h.appendChild(n);return n}
function mot(x){var d=el('div','dong');d.appendChild(el('b','',thu(x.ngay)+' '+ngayChu(x.ngay)+' '+x.gio+' · '+x.hs));d.appendChild(el('div','nho',['Khối '+x.khoi,x.mon,x.ht==='Online'?'Online':x.cst,'PH '+x.ph,x.sdt,x.nguoi&&'Phụ trách '+x.nguoi].filter(Boolean).join(' · ')));var h=el('div','hang');d.appendChild(h);
 var m=mo[x.ma];if(m){if(m.loai==='diem'){d.appendChild(kq(x,m));return d}}
 if(m&&m.loai==='huy'){var s=el('select');s.setAttribute('aria-label','Lý do huỷ');var o=el('option','','Chọn lý do huỷ');o.value='';s.appendChild(o);M.lyDo.forEach(function(l){var p=el('option','',l.replace(/^L5. · Huỷ test,? ?/,'').replace(/^./,function(c){return c.toUpperCase()}));p.value=l;s.appendChild(p)});s.onchange=function(){if(s.value)goi('htKetQua',[x.ma,'HUY',{lyDo:s.value}],function(){delete mo[x.ma]})};h.appendChild(s);nut(h,'Thôi',function(){delete mo[x.ma];veDs()});return d}
 if(x.tt==='Đã hẹn'){nut(h,'Đã test',function(){moKq(x)});nut(h,'Dời lịch',function(){doiTu(x)});nut(h,'Không đến',function(){goi('htKetQua',[x.ma,'VANG',{}])});nut(h,'Hủy',function(){mo[x.ma]={loai:'huy'};veDs()});return d}
 var c={'Đã test':'test','Không đến':'vang','Hủy':'huy'}[x.tt]||'';h.appendChild(el('span','vien '+c,x.tt==='Đã test'?(x.diem===''?'Đã test, chờ điểm':'Đã test · '+String(x.diem).replace('.',',')+' điểm'):x.tt));if(x.tt==='Đã test'){if(x.trinhDo||x.phanLoai||x.nhanXet)d.insertBefore(el('div','nho',[x.trinhDo&&'Trình độ '+x.trinhDo,x.phanLoai,x.nhanXet].filter(Boolean).join(' · ')),h);nut(h,x.diem===''?'Nhập kết quả':'Sửa kết quả',function(){moKq(x)})}var su=el('button','nut0','Đưa về Đã hẹn');su.onclick=function(){goi('htKetQua',[x.ma,'LAI',{}])};h.appendChild(su);return d}
function moKq(x){mo[x.ma]={loai:'diem',diem:x.diem===''?'':String(x.diem).replace('.',','),trinhDo:x.trinhDo||'',phanLoai:x.phanLoai||'',gv:x.gv||'',nhanXet:x.nhanXet||''};veDs();var o=$('kq-'+x.ma);if(o)o.focus()}
function kq(x,m){var b=el('div','the');b.style.marginTop='8px';var id='kq-'+x.ma;var o=function(nhanO,k,the,i){var n=el('label','',nhanO);n.htmlFor=i;b.appendChild(n);var e=el(the);e.id=i;e.value=m[k];e.oninput=function(){m[k]=e.value;bao('')};b.appendChild(e);return e};
 var di=o('Điểm (0–10)','diem','input',id);di.inputMode='decimal';di.style.width='90px';di.onkeydown=function(e){if(e.key==='Enter')luu()};
 var nx=o('Nhận xét','nhanXet','textarea',id+'-nx');nx.rows=2;
 var goc=b,them=el('details');them.appendChild(el('summary','','Thêm: trình độ, phân loại, giáo viên chấm'));them.open=!!(m.trinhDo||m.phanLoai||m.gv);goc.appendChild(them);b=them;
 [['Trình độ đề xuất','trinhDo',M.trinhDo],['Phân loại đề xuất','phanLoai',M.phanLoai]].forEach(function(g){b.appendChild(el('div','nhan',g[0]));var h=el('div','hang');g[2].forEach(function(v){var n=el('button','',v);n.type='button';n.setAttribute('aria-pressed',m[g[1]]===v);n.onclick=function(){m[g[1]]=m[g[1]]===v?'':v;Array.prototype.forEach.call(h.children,function(c){c.setAttribute('aria-pressed',c.textContent===m[g[1]])})};h.appendChild(n)});b.appendChild(h)});
 o('Giáo viên chấm','gv','input',id+'-gv');b=goc;
 var luu=function(rong){var v=rong===true?'':m.diem.trim().replace(',','.');if(rong!==true&&v===''){bao('Nhập điểm, hoặc bấm «Chưa có điểm».');return}if(v!==''&&(isNaN(v)||v<0||v>10)){bao('Điểm phải từ 0 đến 10.');return}goi('htKetQua',[x.ma,'TEST',{diem:v,trinhDo:m.trinhDo,phanLoai:m.phanLoai,gv:m.gv,nhanXet:m.nhanXet}],function(){delete mo[x.ma]})};
 var h=el('div','hang');h.style.marginTop='10px';nut(h,'Lưu kết quả',function(){luu()});if(x.tt==='Đã hẹn')nut(h,'Chưa có điểm',function(){luu(true)});nut(h,'Thôi',function(){delete mo[x.ma];veDs()});b.appendChild(h);return b}
function ve(){var l=D.lead,k=l?khoa(l):'';if(k!==khoaLead){khoaLead=k;moi()}veLead();veChon();if(!Object.keys(mo).length||!$('ds').contains(document.activeElement))veDs()}
var moXong=false,lan=0;function taiLai(){if(ban||doi||!M||Date.now()-lan<1500)return;lan=Date.now();google.script.run.withSuccessHandler(function(k){if(ban||doi)return;nhan(k);ve()}).withFailureHandler(function(){}).htTai()}
document.documentElement.addEventListener('mouseenter',taiLai);window.addEventListener('focus',taiLai);
$('ngay').onchange=function(){bao('');veChon()};$('gio').onchange=function(){C.gio=this.value;bao('')};$('hs').oninput=function(){bao('')};$('thoiDoi').onclick=function(){moi();bao('');lan=0;taiLai()};
$('khoi').onchange=function(){var h=D.homNay,n=+h.slice(0,4)-(+h.slice(5,7)>=7?0:1);if(this.value)$('nam').value=n-this.value-5};
$('loc').onchange=function(){try{localStorage.setItem('htLoc',this.value)}catch(e){}veDs()};
$('hen').onclick=function(){var l=D.lead;if(!l||ban)return;if(!l.hs&&!$('hs').value.trim()){bao('Nhập tên học sinh.');$('hs').focus();return}if(!l.khoi&&!$('khoi').value){bao('Chọn khối.');return}if(!/^(19|20)\\d{2}$/.test($('nam').value.trim())){$('them').open=true;bao('Năm sinh gồm 4 số, ví dụ 2015.');$('nam').focus();return}if(!$('ngay').value){bao('Chọn ngày test.');return}if(!C.gio){bao('Chọn giờ test.');return}if(!C.cs){bao('Chọn cơ sở test.');return}if(!$('nguoi').value){bao('Chọn người phụ trách.');$('nguoi').focus();return}
 var laDoi=doi,d={tab:l.tab,dong:l.dong,ma:l.ma,sdt:l.sdt,hs:$('hs').value,khoi:$('khoi').value,namSinh:$('nam').value,ngay:$('ngay').value,gio:C.gio,coSoTest:C.cs==='Online'?'':C.cs,nguoi:$('nguoi').value,hinhThuc:C.cs==='Online'?'Online':'Offline',mon:$('mon').value,capDo:$('cap').value,truong:C.truong,ghiChu:$('ghi').value,doiTu:doi||''};
 giu={ngay:$('ngay').value,nguoi:$('nguoi').value};goi('htHen',[d],function(){doi=null;if(D.leads.length)khoaLead='';else giu.ngay='';moi();setTimeout(function(){bao(laDoi?'Đã dời lịch test.':'Đã hẹn test.',true)},0)})};
google.script.run.withSuccessHandler(function(m){M=m;nhan(m.dl);dien('khoi',M.khoi,'Chọn');dien('mon',M.mon);dien('cap',M.capDo);dien('loc',M.nguoi,'Mọi người phụ trách');try{$('loc').value=localStorage.getItem('htLoc')||''}catch(e){}$('tai').hidden=true;$('than').hidden=false;ve()}).withFailureHandler(function(e){$('tai').textContent='Không mở được: '+(e&&e.message||e)}).htMo();
</script></body></html>`;
}
