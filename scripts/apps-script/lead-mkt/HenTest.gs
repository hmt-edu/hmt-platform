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
  TIEN_TO: 'Hẹn test ', // mỗi cơ sở một tab: «Hẹn test CS1», «Hẹn test CS2»…; CS4 hẹn trên hệ thống nên không có tab
  BAC_TOI_THIEU: 5, // chỉ hẹn test khi lead từ L5 (như Phiếu Test trên HMT Platform)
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
    100, 92, 85, 68, 145, 56, 68, 88, 82, 90, 135, 95, 170, 50, 85, 90, 120, 220, 200, 160, 60, 100,
    70, 120, 115, 110, 100, 125, 125,
  ],
  SUA_DUOC: [
    'Tình trạng',
    'Ngày test',
    'Giờ',
    'Khối',
    'Môn',
    'Cơ sở test',
    'Hình thức',
    'Cấp độ đề',
    'Người phụ trách',
    'Điểm',
    'Trình độ đề xuất',
    'Phân loại đề xuất',
    'GV chấm',
    'Nhận xét',
    'Lý do huỷ',
    'Ghi chú',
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
/** Lệch múi giờ của file (mili giây), tính một lần: đổi ngày cho hàng trăm dòng mà không gọi dịch vụ từng dòng. Việt Nam không đổi giờ theo mùa. */
function htLech_(ss) {
  if (NHO_.lech === undefined) {
    var z = /^([+-])(\d{2})(\d{2})$/.exec(Utilities.formatDate(new Date(), htTz_(ss), 'Z'));
    NHO_.lech = z ? (z[1] === '-' ? -1 : 1) * (z[2] * 60 + +z[3]) * 6e4 : 7 * 36e5;
  }
  return NHO_.lech;
}
function htNgay_(v, lech) {
  return Object.prototype.toString.call(v) === '[object Date]' && !isNaN(v.getTime())
    ? new Date(v.getTime() + lech).toISOString().slice(0, 10)
    : '';
}
function htLuc_(ss) {
  return Utilities.formatDate(new Date(), htTz_(ss), 'dd/MM/yyyy HH:mm');
}

/** Tên tab hẹn test của một tab lead («CS1» → «Hẹn test CS1», «CS1 2026» → «Hẹn test CS1 2026»), và ngược lại (không phải tab hẹn test thì ''). */
function htTenTab_(coSo) {
  return HT.TIEN_TO + coSo;
}
function htCoSoCuaTab_(ten) {
  return ten.indexOf(HT.TIEN_TO) === 0 ? ten.slice(HT.TIEN_TO.length) : '';
}
/** Tab «Hẹn test <cơ sở>»: chưa có thì tạo ngay sau tab lead của cơ sở đó. */
function htTab_(ss, coSo) {
  var sh = ss.getSheetByName(htTenTab_(coSo));
  if (sh) return sh;
  var dangMo = ss.getActiveSheet(),
    lead = ss.getSheetByName(coSo);
  sh = ss.insertSheet(htTenTab_(coSo), lead ? lead.getIndex() : ss.getNumSheets());
  ss.setActiveSheet(dangMo); // tạo tab làm màn hình nhảy sang tab mới: trả về tab đang mở
  htDungTab_(sh, coSo);
  return sh;
}
/** Tiêu đề, định dạng, danh sách chọn cho mọi dòng của một tab hẹn test. Chạy lại được, không đổi dữ liệu. */
function htDungTab_(sh, coSo) {
  var n = HT.COT.length,
    goc = docDanhMuc_(),
    d = HT.DONG_DAU;
  coSo = coSoTab_(coSo);
  if (sh.getMaxColumns() < n) sh.insertColumnsAfter(sh.getMaxColumns(), n - sh.getMaxColumns());
  sh.getRange(1, 1, 1, n)
    .setValues([HT.COT])
    .setBackground('#fdece1')
    .setFontColor('#1f2937')
    .setFontWeight('bold')
    .setVerticalAlignment('middle')
    .setWrap(true);
  var m = sh.getMaxRows() - d + 1,
    cot = function (ten) {
      return sh.getRange(d, htSo_(ten) + 1, m, 1);
    };
  sh.getRange(d, 1, m, n)
    .setVerticalAlignment('middle')
    .setWrapStrategy(SpreadsheetApp.WrapStrategy.CLIP);
  // Định dạng chữ chỉ đặt cho cột chữ, chừa Ngày test và Điểm: đặt lên ô ngày đang có dữ liệu sẽ biến ngày thành chữ.
  HT.COT.forEach(function (c) {
    cot(c).setNumberFormat(c === 'Ngày test' ? 'dd/mm/yyyy' : c === 'Điểm' ? '0.#' : '@');
  });
  HT.RONG.forEach(function (w, i) {
    sh.setColumnWidth(i + 1, w);
  });
  sh.setFrozenRows(1);
  sh.setFrozenColumns(htSo_('Học sinh') + 1);
  // Danh sách chọn: gõ ngoài danh sách thì Sheet chặn, để sau này nạp vào hệ thống không phải dọn lại.
  var ds = {
    'Tình trạng': [HT.TT.HEN, HT.TT.TEST, HT.TT.VANG, HT.TT.HUY, HT.TT.DOI],
    Giờ: htDsGio_(goc),
    Khối: locDsCon_(goc, 'KHOI'),
    Môn: htDsMon_(goc),
    'Cơ sở test': locDsCon_(goc, 'CO_SO').filter(function (c) {
      return c !== 'ONLINE';
    }),
    'Hình thức': HT.HINH_THUC,
    'Cấp độ đề': HT.CAP_DO,
    'Người phụ trách': dsNguoi_(goc, coSo),
    'Trình độ đề xuất': HT.TRINH_DO,
    'Phân loại đề xuất': HT.PHAN_LOAI,
    'Lý do huỷ': goc
      .filter(function (r) {
        return r[0] === 'NHOM_CON' && r[4] === 'Có' && /^L5[C-Z]$/.test(r[3]);
      })
      .map(function (r) {
        return htLyDoTen_(r[1]);
      }),
  };
  ['Khối', 'Người phụ trách'].forEach(function (c) {
    ds[c] = themDangCo_(ds[c], cot(c));
  });
  Object.keys(ds).forEach(function (c) {
    if (ds[c].length) cot(c).setDataValidation(luatDs_(ds[c]));
  });
  cot('Ngày test').setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireDate()
      .setAllowInvalid(false)
      .setHelpText('Ngày, ví dụ 05/01/2027')
      .build(),
  );
  cot('Điểm').setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireNumberBetween(0, 10)
      .setAllowInvalid(false)
      .setHelpText('Điểm từ 0 đến 10')
      .build(),
  );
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
        .setRanges([cot('Tình trạng')])
        .build();
    }),
  );
  var an = htSo_(HT.COT_AN_TU) + 1;
  sh.hideColumns(an, n - an + 1);
  // Cột người dùng được sửa thì sửa thẳng; các cột máy tự ghi thì nhắc trước khi sửa.
  sh.getProtections(SpreadsheetApp.ProtectionType.SHEET).forEach(function (p) {
    p.remove();
  });
  sh.protect()
    .setDescription('Cột do bảng Hẹn test tự ghi')
    .setWarningOnly(true)
    .setUnprotectedRanges(HT.SUA_DUOC.map(cot));
}
function htDsMon_(goc) {
  var a = locDsCon_(goc, 'MON');
  return a.length ? a : HT.MON;
}
/** Giờ chọn được: giờ hay dùng + mỗi 30 phút từ 8:00 đến 20:30. */
function htDsGio_(goc) {
  var a = locDsCon_(goc, 'GIO_TEST');
  a = (a.length ? a : HT.GIO).slice();
  for (var p = 480; p <= 1230; p += 30) a.push(pad2_(Math.floor(p / 60)) + ':' + pad2_(p % 60));
  return a
    .filter(function (x, i) {
      return a.indexOf(x) === i;
    })
    .sort();
}
/** Lượt hẹn ở mọi tab hẹn test (chi: chỉ một cơ sở): [{sh, dong, o: {tên cột: giá trị}}]. */
function htDocHen_(ss, chi) {
  var out = [],
    lech = htLech_(ss),
    n = HT.COT.length;
  (chi ? [chi] : dsTabTay_(dsCoSo_())).forEach(function (cs) {
    var sh = ss.getSheetByName(htTenTab_(cs)),
      m = sh ? sh.getLastRow() - HT.DONG_DAU + 1 : 0;
    if (m > 0)
      sh.getRange(HT.DONG_DAU, 1, m, n)
        .getValues()
        .forEach(function (r, i) {
          if (!r[0]) return;
          var o = {};
          HT.COT.forEach(function (c, j) {
            o[c] = c === 'Ngày test' ? htNgay_(r[j], lech) : r[j];
          });
          out.push({ sh: sh, dong: HT.DONG_DAU + i, o: o });
        });
  });
  return out;
}
function htGhiO_(sh, dong, thay) {
  Object.keys(thay).forEach(function (c) {
    sh.getRange(dong, htSo_(c) + 1).setValue(thay[c]);
  });
}
/** Tìm lead theo mã ở các tab nhập tay. dongTruoc: dòng đoán trước, đúng thì khỏi dò. Trả {sh, dong, l} hoặc null. */
function htTimLead_(ss, ma, tabTruoc, dongTruoc) {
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
    if (!sh) continue;
    if (i === 0 && dongTruoc >= HMT.DONG_DAU) {
      var l = htLead_(sh, dongTruoc);
      if (l.ma === ma) return { sh: sh, dong: dongTruoc, l: l };
    }
    var n = sh.getLastRow() - HMT.DONG_DAU + 1;
    if (n < 1) continue;
    var v = sh.getRange(HMT.DONG_DAU, HMT.COT.MA, n, 1).getValues();
    for (var k = 0; k < n; k++)
      if (String(v[k][0]) === ma)
        return { sh: sh, dong: HMT.DONG_DAU + k, l: htLead_(sh, HMT.DONG_DAU + k) };
  }
  return null;
}
function htLead_(sh, dong) {
  return htLeadTu_(sh.getName(), dong, sh.getRange(dong, 1, 1, HMT.SO_COT).getValues()[0]);
}
function htLeadTu_(ten, dong, r) {
  var C = HMT.COT,
    o = function (c) {
      return String(r[c - 1] === null ? '' : r[c - 1]).trim();
    };
  return {
    tab: ten,
    dong: dong,
    ma: o(C.MA),
    coSo: coSoTab_(ten),
    nguon: o(C.CHANNEL),
    sdt: o(C.SDT),
    sdtDung: /^0\d{9}$/.test(htSdt_(o(C.SDT))),
    ph: o(C.PH),
    hs: o(C.HS),
    khoi: o(C.KHOI),
    nguoi: o(C.NGUOI),
    giaiDoan: o(C.GIAI_DOAN),
    nhomCon: o(C.NHOM_CON),
    ngay: r[C.NGAY - 1],
    namSinh: (/(?:^|· |\n)NS: (\d{4})/.exec(o(C.GHI_CHU)) || ['', ''])[1],
    truong: (/(?:^|· |\n)Trường: ([^·\n]+)/.exec(o(C.GHI_CHU)) || ['', ''])[1].trim(),
  };
}
/** Đặt giai đoạn + nhóm con (theo mã «L5A») và gắn lại danh sách nhóm con. */
function htDatGiaiDoan_(sh, dong, maNhom) {
  var x = docDanhMuc_().filter(function (r) {
    return r[0] === 'NHOM_CON' && r[3] === maNhom;
  })[0];
  if (!x) return;
  ganDsCon_(sh.getRange(dong, HMT.COT.NHOM_CON), 'NHOM_CON', x[2]);
  sh.getRange(dong, HMT.COT.GIAI_DOAN, 1, 2).setValues([[x[2], x[1]]]);
}
function htNgayO_(ss, ngay) {
  return Utilities.parseDate(ngay, htTz_(ss), 'yyyy-MM-dd');
}
function htKhoa_(f) {
  var k = LockService.getDocumentLock();
  if (!k.tryLock(28000)) throw new Error('Có người khác đang ghi. Bấm lại sau vài giây.');
  try {
    var r = f();
    SpreadsheetApp.flush();
    return r;
  } finally {
    k.releaseLock();
  }
}

// ---------- Hàm bảng gọi (đọc hết rồi mới ghi: đọc xen giữa hai lần ghi làm Sheet tính lại cả báo cáo, rất chậm) ----------
/** Danh mục cho bảng (gọi một lần khi mở) + khách đang tick. */
function htMo() {
  var v = docDanhMuc_(),
    loai = function (l) {
      return v.filter(function (r) {
        return r[0] === l && r[4] === 'Có';
      });
    },
    ten = function (l) {
      return loai(l).map(function (r) {
        return r[1];
      });
    };
  return {
    gio: htDsGio_(v),
    mon: htDsMon_(v),
    capDo: HT.CAP_DO,
    trinhDo: HT.TRINH_DO,
    phanLoai: HT.PHAN_LOAI,
    khoi: ten('KHOI'),
    coSo: ten('CO_SO').filter(function (c) {
      return c !== 'ONLINE';
    }),
    nguoi: ten('NGUOI_PHU_TRACH'),
    nguoiCs: dsTabMoi_(dsCoSo_()).reduce(function (k, c) {
      k[c] = dsNguoi_(v, c);
      return k;
    }, {}), // người của cơ sở mình đứng trước
    lyDo: loai('NHOM_CON')
      .filter(function (r) {
        return /^L5[C-Z]$/.test(r[3]);
      })
      .map(function (r) {
        return r[1];
      }),
    tick: htTick(),
  };
}
/** Khách đang tick ở tab đang mở (tối đa 30). Nhẹ: chỉ đọc cột tick và khối dòng có tick. */
function htTick() {
  var ss = SpreadsheetApp.getActive(),
    sh = ss.getActiveSheet(),
    ten = sh.getName(),
    leads = [],
    loi = '',
    cs = '';
  if (dsTabTay_(dsCoSo_()).indexOf(ten) >= 0) {
    cs = coSoTab_(ten);
    var d = htDongTick_(ss, sh, ten);
    if (d.length) {
      var v = sh.getRange(d[0], 1, d[d.length - 1] - d[0] + 1, HMT.SO_COT).getValues();
      d.forEach(function (dong) {
        var l = htLeadTu_(ten, dong, v[dong - d[0]]);
        delete l.ngay;
        if (leads.length < 30 && (l.sdt || l.ma || l.ph)) leads.push(l);
      });
    }
  } else if (ten === tenTabTuDong_()) loi = 'CS4 hẹn test trên hệ thống, không dùng bảng này.';
  else if (htCoSoCuaTab_(ten)) {
    cs = coSoTab_(ten.slice(HT.TIEN_TO.length));
    loi = 'Sang tab «' + htCoSoCuaTab_(ten) + '», tick ô «Hẹn test» ở dòng khách cần hẹn.';
  }
  return { cs: cs, leads: leads, loi: loi, homNay: htHomNay_(ss) };
}
/** Các dòng đang tick của một tab: đọc ô Sheet tính sẵn ở _GOP; chưa có ô đó thì đọc cả cột tick. */
function htDongTick_(ss, sh, ten) {
  var gop = ss.getSheetByName(HMT.GOP),
    o =
      gop && gop.getMaxColumns() > HMT.COT_TICK_GOP
        ? gop
            .getRange(1, HMT.COT_TICK_GOP, 30, 2)
            .getValues()
            .filter(function (r) {
              return r[0] === ten;
            })[0]
        : null;
  if (o && String(o[1]).charAt(0) === '·')
    return String(o[1]).slice(1).split(',').filter(String).map(Number);
  var n = sh.getLastRow() - HMT.DONG_DAU + 1,
    d = [];
  if (n > 0)
    sh.getRange(HMT.DONG_DAU, HMT.COT.TICK, n, 1)
      .getValues()
      .forEach(function (r, i) {
        if (r[0] === true) d.push(HMT.DONG_DAU + i);
      });
  return d;
}
function htHomNay_(ss) {
  return new Date(Date.now() + htLech_(ss)).toISOString().slice(0, 10);
}
/** Lịch test: mọi lượt đang hẹn hoặc chờ điểm + lượt xong trong SO_NGAY_CU ngày. */
function htDs() {
  var ss = SpreadsheetApp.getActive(),
    moc = new Date(Date.now() + htLech_(ss) - HT.SO_NGAY_CU * 864e5).toISOString().slice(0, 10);
  return {
    homNay: htHomNay_(ss),
    ds: htDocHen_(ss)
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
          tab: htCoSoCuaTab_(x.sh.getName()),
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
          nam: String(y['Năm sinh']),
          truong: y['Trường'],
          ghi: y['Ghi chú'],
        };
      }),
  };
}
/**
 * Tạo lượt hẹn, trả {ma, lead}. d = {tab, dong, ma, sdt, hs, khoi, namSinh, ngay, gio, coSoTest, nguoi, hinhThuc, mon, capDo, truong, ghiChu, doiTu}.
 * doiTu có mã hẹn cũ thì dòng cũ thành «Dời lịch».
 */
function htHen(d) {
  htKiemNgayGio_(d.ngay, d.gio);
  return htKhoa_(function () {
    // ----- đọc
    var ss = SpreadsheetApp.getActive(),
      v = null,
      C = HMT.COT;
    if (d.ma) v = htTimLead_(ss, d.ma, d.tab, d.dong);
    else {
      // lead chưa có mã: phải đúng dòng, đúng SĐT lúc bấm chọn; cấp mã luôn
      var s0 = dsTabTay_(dsCoSo_()).indexOf(d.tab) >= 0 ? ss.getSheetByName(d.tab) : null,
        l0 = s0 && htLead_(s0, d.dong);
      if (l0 && l0.sdt === d.sdt && !l0.ma) v = { sh: s0, dong: d.dong, l: l0 };
    }
    if (!v) throw new Error('Không thấy dòng lead này nữa. Tick lại dòng lead rồi thử lại.');
    var sh = v.sh,
      r = v.dong,
      l = v.l;
    var hs = l.hs || String(d.hs || '').trim(),
      khoi = l.khoi || String(d.khoi || ''),
      nam = String(d.namSinh || '').trim();
    if (!d.doiTu && htBac_(l.giaiDoan) < HT.BAC_TOI_THIEU)
      throw new Error('Chỉ hẹn test khi lead từ L5. Chuyển Giai đoạn sang L5 rồi hẹn.');
    if (!l.sdt) throw new Error('Lead chưa có SĐT phụ huynh. Điền SĐT ở dòng lead trước.');
    // SĐT đi vào Phiếu Test (bộ nạp đòi 10 số, đầu 0): sai thì chặn ngay lúc hẹn.
    if (!l.sdtDung)
      throw new Error(
        'SĐT phụ huynh ở dòng lead cần đủ 10 số, bắt đầu bằng 0. Sửa ở dòng lead trước.',
      );
    if (!hs) throw new Error('Nhập tên học sinh.');
    if (!khoi) throw new Error('Chọn khối.');
    if (!/^(19|20)\d{2}$/.test(nam)) throw new Error('Năm sinh gồm 4 số, ví dụ 2015.');
    var coSoTest = d.hinhThuc === 'Online' ? '' : d.coSoTest || (l.coSo === 'ONLINE' ? '' : l.coSo);
    if (d.hinhThuc !== 'Online' && !coSoTest) throw new Error('Chọn cơ sở test.');
    // Người phụ trách lượt test: mặc định là người phụ trách lead, đổi được. Không đổi người phụ trách của lead (chỉ điền khi lead đang trống).
    var nguoi = String(d.nguoi || '').trim() || l.nguoi;
    if (!nguoi) throw new Error('Chọn người phụ trách.');
    var goc = docDanhMuc_(); // tab hẹn test chỉ nhận giá trị trong danh sách chọn: kiểm trước để báo cho rõ
    if (locDsCon_(goc, 'NGUOI_PHU_TRACH').indexOf(nguoi) < 0)
      throw new Error('«' + nguoi + '» không còn trong danh sách phụ trách. Chọn người khác.');
    if (locDsCon_(goc, 'KHOI').indexOf(String(khoi)) < 0)
      throw new Error('Khối «' + khoi + '» không có trong danh mục. Sửa ở dòng lead rồi hẹn.');
    if (htDsGio_(goc).indexOf(d.gio) < 0) throw new Error('Chọn giờ test trong danh sách.');
    var tab = htTab_(ss, l.tab),
      ds = htDocHen_(ss),
      luc = htLuc_(ss),
      dongMoi = Math.max(tab.getLastRow(), HT.DONG_DAU - 1) + 1,
      toiDa = tab.getMaxRows(); // sau dòng cuối CÓ CHỮ, không ghi đè dòng ai đó gõ tay
    var dangMo = l.ma
      ? ds.filter(function (x) {
          return x.o['Mã lead'] === l.ma && x.o['Tình trạng'] === HT.TT.HEN;
        })
      : [];
    var cu = d.doiTu
      ? dangMo.filter(function (x) {
          return x.o['Mã hẹn'] === d.doiTu;
        })[0]
      : null;
    if (d.doiTu && !cu)
      throw new Error('Lượt hẹn cũ vừa được người khác cập nhật. Xem lại danh sách.');
    if (!d.doiTu && dangMo.length)
      throw new Error('Em này đang có lịch hẹn. Bấm «Dời lịch» ở danh sách bên dưới.');
    var maLead = l.ma || maMoi_(ss, l.ngay),
      o = {};
    HT.COT.forEach(function (c) {
      o[c] = '';
    });
    o['Mã hẹn'] = htMaTiep_(
      d.ngay.slice(0, 7),
      ds.map(function (x) {
        return x.o['Mã hẹn'];
      }),
    );
    o['Mã lead'] = maLead;
    o['Cơ sở'] = l.coSo;
    o['Cơ sở test'] = coSoTest;
    o['Ngày test'] = htNgayO_(ss, d.ngay);
    o['Giờ'] = d.gio;
    o['Học sinh'] = hs;
    o['Năm sinh'] = nam;
    o['Khối'] = khoi;
    o['Trường'] = String(d.truong || '').trim();
    o['Phụ huynh'] = l.ph;
    o['SĐT PH'] = htSdt_(l.sdt);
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
    // ----- ghi
    if (dongMoi > toiDa) tab.insertRowsAfter(toiDa, 200);
    tab.getRange(dongMoi, 1, 1, HT.COT.length).setValues([
      HT.COT.map(function (c) {
        return o[c];
      }),
    ]);
    if (cu)
      htGhiO_(cu.sh, cu.dong, {
        'Tình trạng': HT.TT.DOI,
        'Trạng thái phiếu': '',
        'Cập nhật lúc': luc,
      });
    if (!l.ma) sh.getRange(r, C.MA).setValue(maLead);
    if (!l.hs) sh.getRange(r, C.HS).setValue(hs);
    if (!l.khoi) sh.getRange(r, C.KHOI).setValue(String(khoi)); // danh sách Khối của DANH_MUC là chữ
    if (!l.nguoi) sh.getRange(r, C.NGUOI).setValue(nguoi);
    if (htBac_(l.giaiDoan) <= 5 && htMa_(l.nhomCon) !== 'L5B') htDatGiaiDoan_(sh, r, 'L5B'); // như hệ thống: còn phiếu có lịch → L5B
    sh.getRange(r, C.TICK).clearContent();
    return { ma: o['Mã hẹn'], lead: maLead };
  });
}
/** Ghi kết quả. coSo: tab lead của lượt hẹn, «CS1» hoặc «CS1 2026» (chỉ đọc tab đó cho nhanh). loai: TEST (gt = {diem, trinhDo, phanLoai, gv, nhanXet}; điểm trống = chờ chấm), VANG, HUY (gt.lyDo), LAI (đưa về Đã hẹn). */
function htKetQua(ma, loai, gt, coSo) {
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
  return htKhoa_(function () {
    var ss = SpreadsheetApp.getActive(),
      laNo = function (y) {
        return y.o['Mã hẹn'] === ma;
      },
      ds = htDocHen_(ss, coSo),
      x = ds.filter(laNo)[0];
    if (!x && coSo) {
      ds = htDocHen_(ss);
      x = ds.filter(laNo)[0];
    }
    if (!x) throw new Error('Không thấy lượt hẹn ' + ma + '.');
    var tt = x.o['Tình trạng'],
      moi = loai === 'LAI' ? HT.TT.HEN : HT.TT[loai];
    if (
      tt === HT.TT.DOI ||
      (loai !== 'LAI' && tt !== HT.TT.HEN && !(loai === 'TEST' && tt === HT.TT.TEST))
    )
      throw new Error('Lượt hẹn này đã ghi «' + tt + '». Bấm «Đưa về Đã hẹn» trước.');
    var v = htTimLead_(ss, x.o['Mã lead'], htCoSoCuaTab_(x.sh.getName())); // đọc xong lead rồi mới ghi
    htGhiO_(x.sh, x.dong, {
      'Tình trạng': moi,
      Điểm: diem,
      'Trình độ đề xuất': chu('trinhDo'),
      'Phân loại đề xuất': chu('phanLoai'),
      'GV chấm': chu('gv'),
      'Nhận xét': chu('nhanXet'),
      'Lý do huỷ':
        loai === 'HUY' ? htLyDoTen_(gt.lyDo) : loai === 'VANG' ? htLyDoTen_(htLyDoKhac_()) : '',
      'Ghi chú': htGhiHuy_(x.o['Ghi chú'], loai, gt.lyDo),
      'Trạng thái phiếu': htTrangThaiPhieu_(moi, diem),
      'Cập nhật lúc': htLuc_(ss),
    });
    htCapNhatLead_(v, x, ds, loai, diem, gt.lyDo);
    return { ma: ma };
  });
}
/** Cập nhật Giai đoạn + Lý do ở dòng lead theo tình trạng của lượt hẹn x. */
function htCapNhatLead_(v, x, ds, loai, diem, lyDo) {
  if (!v) return;
  // Lead còn lượt khác đã test (ví dụ môn khác): không kéo giai đoạn của lead lùi theo lượt này.
  var khac = ds.some(function (y) {
    return (
      y.o['Mã lead'] === x.o['Mã lead'] &&
      y.o['Mã hẹn'] !== x.o['Mã hẹn'] &&
      y.o['Tình trạng'] === HT.TT.TEST
    );
  });
  var l = v.l,
    bac = htBac_(l.giaiDoan),
    nhom = htMa_(l.nhomCon),
    datTest = !khac && (nhom === 'L6A' || nhom === 'L6B');
  if (loai === 'TEST') {
    if (bac <= 5 || nhom === 'L6A' || (nhom === 'L6B' && diem === '' && !khac))
      htDatGiaiDoan_(v.sh, v.dong, diem === '' ? 'L6A' : 'L6B');
  } else if (loai === 'HUY') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, htLyDoMa_(lyDo));
  } else if (loai === 'VANG') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, 'L5A');
  } // hết lịch, còn theo tiếp
  else if (loai === 'LAI') {
    if (bac <= 5 || datTest) htDatGiaiDoan_(v.sh, v.dong, 'L5B');
  }
}
/**
 * Sửa tay hoặc dán ngay trong tab «Hẹn test» (cột Tình trạng, Điểm, Lý do huỷ): cập nhật Trạng thái phiếu và Giai đoạn, Lý do của lead như khi bấm ở bảng.
 * truoc: chữ cũ của ô (chỉ có khi sửa một ô).
 */
function htSuaTay_(sh, vung, truoc) {
  var c1 = vung.getColumn(),
    c2 = c1 + vung.getNumColumns() - 1,
    r1 = Math.max(vung.getRow(), HT.DONG_DAU),
    r2 = vung.getRow() + vung.getNumRows() - 1;
  var cham = ['Tình trạng', 'Điểm', 'Lý do huỷ'].filter(function (t) {
    var k = htSo_(t) + 1;
    return k >= c1 && k <= c2;
  });
  if (!cham.length || r2 < r1) return;
  var ss = SpreadsheetApp.getActive(),
    bao = function (x) {
      ss.toast(x, 'Hẹn test', 8);
    },
    cotTt = htSo_('Tình trạng') + 1;
  if (r2 - r1 + 1 > 100) return bao('Dán tối đa 100 dòng một lần để lead cập nhật theo.');
  var suaTt = cham[0] === 'Tình trạng',
    traLai = function (r, x, vi) {
      if (truoc !== undefined && c1 === c2 && r1 === r2) sh.getRange(r, cotTt).setValue(truoc);
      bao(vi);
    };
  try {
    htKhoa_(function () {
      var ds = htDocHen_(ss, htCoSoCuaTab_(sh.getName())),
        viec = [];
      ds.filter(function (x) {
        return x.dong >= r1 && x.dong <= r2;
      }).forEach(function (x) {
        // đọc và tính hết trước
        var tt = x.o['Tình trạng'],
          lyDo = x.o['Lý do huỷ'],
          diem;
        if (
          ds.some(function (y) {
            return y.o['Dời từ'] === x.o['Mã hẹn'];
          })
        ) {
          // lượt đã dời sang lịch khác: giữ nguyên «Dời lịch»
          if (tt !== HT.TT.DOI)
            viec.push({ x: x, ghi: { 'Tình trạng': HT.TT.DOI, 'Trạng thái phiếu': '' } });
          return bao('Lượt này đã dời sang lịch khác, không sửa tay được.');
        }
        if (suaTt && tt === HT.TT.DOI)
          return traLai(x.dong, x, 'Dời lịch: dùng nút «Dời lịch» ở bảng Hẹn test, không sửa tay.');
        try {
          diem = htDiem_(x.o['Điểm']);
        } catch (e) {
          return bao(x.o['Học sinh'] + ': ' + e.message);
        }
        if (cham.indexOf('Điểm') >= 0 && diem !== '' && tt === HT.TT.HEN) tt = HT.TT.TEST; // gõ điểm cho em đang hẹn = em đã test
        var loai = { 'Đã hẹn': 'LAI', 'Đã test': 'TEST', 'Không đến': 'VANG', Hủy: 'HUY' }[tt];
        if (!loai) return;
        if (
          suaTt &&
          loai === 'LAI' &&
          ds.some(function (y) {
            return y !== x && y.o['Mã lead'] === x.o['Mã lead'] && y.o['Tình trạng'] === HT.TT.HEN;
          })
        )
          return traLai(x.dong, x, x.o['Học sinh'] + ' đang có một lịch hẹn khác.');
        if (loai === 'VANG' && !lyDo) lyDo = htLyDoKhac_();
        if (loai === 'HUY' && !lyDo) {
          viec.push({ x: x, ghi: { 'Trạng thái phiếu': '', 'Cập nhật lúc': htLuc_(ss) } });
          return bao('Chọn «Lý do huỷ» cho ' + x.o['Học sinh'] + '.');
        }
        var ghi = {
          'Tình trạng': tt,
          Điểm: diem,
          'Trạng thái phiếu': htTrangThaiPhieu_(tt, diem),
          'Cập nhật lúc': htLuc_(ss),
        };
        if (loai === 'HUY' || loai === 'VANG') {
          ghi['Lý do huỷ'] = htLyDoTen_(lyDo);
          ghi['Ghi chú'] = htGhiHuy_(x.o['Ghi chú'], loai, lyDo);
        }
        viec.push({
          x: x,
          v: htTimLead_(ss, x.o['Mã lead'], htCoSoCuaTab_(x.sh.getName())),
          loai: loai,
          diem: diem,
          lyDo: lyDo,
          ghi: ghi,
        });
      });
      viec.forEach(function (w) {
        htGhiO_(sh, w.x.dong, w.ghi);
        if (w.loai) htCapNhatLead_(w.v, w.x, ds, w.loai, w.diem, w.lyDo);
      });
    });
  } catch (e) {
    bao('Lead chưa cập nhật theo: ' + e.message);
  }
}
/** Lý do huỷ ghi ở tab: bỏ mã đầu («L5H · Huỷ test, con ốm» → «Huỷ test, con ốm»), đúng tên danh mục mà bộ nạp Phiếu Test đọc. */
function htLyDoTen_(x) {
  return String(x || '').replace(/^L\d[A-Z] · /, '');
}
/** Tên hoặc «mã · tên» → mã nhóm con. */
function htLyDoMa_(x) {
  var r = htMa_(x)
    ? null
    : docDanhMuc_().filter(function (y) {
        return y[0] === 'NHOM_CON' && htLyDoTen_(y[1]) === String(x);
      })[0];
  return htMa_(x) || (r ? r[3] : 'L5M');
}
/** Ghi chú khi vắng, huỷ: bộ nạp đòi có ghi chú với «lý do khác». */
function htGhiHuy_(ghi, loai, lyDo) {
  ghi = String(ghi || '').replace(/(^| · )Không đến$/, '');
  if (loai === 'VANG') return ghi ? ghi + ' · Không đến' : 'Không đến';
  return ghi || (loai === 'HUY' && htLyDoMa_(lyDo) === 'L5M' ? 'Huỷ, chưa ghi rõ lý do' : '');
}
function htLyDoKhac_() {
  var x = docDanhMuc_().filter(function (r) {
    return r[3] === 'L5M';
  })[0];
  return x ? x[1] : '';
}

// ---------- Giao diện bảng (một file để dán cho gọn) ----------
function htTrang_() {
  return `<!DOCTYPE html><html lang="vi"><head><base target="_top"><meta charset="utf-8"><style>
*{box-sizing:border-box}body{font:13px/1.45 Arial,sans-serif;color:#1f2937;margin:0;padding:10px;background:#fff}
h3{font-size:13px;margin:18px 0 6px}.nho{font-size:12px;color:#5b6472}.the{background:#f3f5f8;border-radius:8px;padding:9px 10px}.the b{font-size:14px}
label,.nhan{display:block;font-size:12px;color:#5b6472;margin:10px 0 4px}
input,select,textarea{width:100%;height:32px;font:inherit;padding:5px 8px;border:1px solid #c3cad4;border-radius:6px;background:#fff;color:inherit}textarea{height:auto;resize:vertical}
input[aria-invalid=true],select[aria-invalid=true]{border-color:#b42318;background:#fff5f4}
.hang{display:flex;flex-wrap:wrap;gap:5px}.hang button{font:inherit;min-height:30px;padding:4px 10px;border:1px solid #c3cad4;border-radius:6px;background:#fff;color:#1f2937;cursor:pointer}
.hang button:hover{background:#f3f5f8}.hang button[aria-pressed=true]{background:#dbeafe;border-color:#2563eb;color:#1e40af;font-weight:bold}
#cs{gap:4px}#cs button{flex:1 1 auto;padding:4px 5px}.dong .hang{gap:4px}.dong .hang button{padding:4px 7px}.hang button.manh{background:#1d4ed8;border-color:#1d4ed8;color:#fff}.hang button.manh:hover{background:#1e40af}
#tick button.mo{color:#6b7280;border-style:dashed}.chinh{width:100%;margin-top:14px;font:bold 14px Arial;padding:9px;border:0;border-radius:6px;background:#1d4ed8;color:#fff;cursor:pointer}.chinh:hover{background:#1e40af}
.hai{display:grid;grid-template-columns:1fr 1fr;gap:8px}.hai>div{min-width:0}
#bao{min-height:18px;margin-top:8px;color:#b42318}#bao.ok{color:#18794e}
.dau{display:flex;justify-content:space-between;align-items:baseline}#luu{font-size:12px;color:#5b6472}
.dong{border-top:1px solid #e3e7ec;padding:9px 6px;margin:0 -6px}.dong b{font-size:13px}.dong .hang{margin-top:6px}.nut0{background:none;border:0;color:#1d4ed8;font:inherit;cursor:pointer;padding:4px 0}
.vien{display:inline-block;align-self:center;font-size:12px;padding:2px 8px;border-radius:10px;background:#e5e7eb}.vien.test{background:#dcfce7;color:#14532d}.vien.vang{background:#fef3c7;color:#6b4a00}.vien.huy{background:#fee2e2;color:#7f1d1d}
.tre{color:#b42318}summary{cursor:pointer;color:#1d4ed8;margin-top:12px}[hidden]{display:none!important}
button:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible,summary:focus-visible{outline:2px solid #2563eb;outline-offset:1px}
.xam{height:12px;border-radius:6px;background:#e9edf2;margin:9px 0}
@media (prefers-reduced-motion:no-preference){.moi{animation:sang 1.8s ease-out}@keyframes sang{from{background:#dcfce7}to{background:transparent}}.xam{animation:nhip 1.2s ease-in-out infinite alternate}@keyframes nhip{to{opacity:.45}}}
</style></head><body>
<div id="hangDoi" hidden><div class="nhan" id="soTick" style="margin-top:0"></div><div class="hang" id="tick" style="margin-bottom:10px"></div></div>
<div id="lead" class="the" aria-live="polite"><div class="xam" style="width:55%"></div><div class="xam" style="width:80%"></div></div>
<div id="form" hidden>
<div id="oHs"><label for="hs">Tên học sinh</label><input id="hs" autocomplete="off"></div>
<div id="oKhoi"><label for="khoi">Khối</label><select id="khoi"></select></div>
<div class="hai"><div><label for="ngay">Ngày test</label><input type="date" id="ngay"></div><div><label for="gio">Giờ</label><select id="gio"></select></div></div>
<div class="nhan">Cơ sở test</div><div class="hang" id="cs"></div>
<div class="hai"><div><label for="nguoi">Người phụ trách</label><select id="nguoi"></select></div><div><label for="mon">Môn</label><select id="mon"></select></div></div>
<details id="them"><summary>Thêm: cấp độ đề, năm sinh, ghi chú</summary><div class="hai"><div><label for="cap">Cấp độ đề</label><select id="cap"></select></div><div><label for="nam">Năm sinh</label><input id="nam" inputmode="numeric" maxlength="4"></div></div>
<label for="ghi">Ghi chú</label><textarea id="ghi" rows="2"></textarea></details>
<button class="chinh" id="hen">Hẹn test</button><button class="nut0" id="thoiDoi" hidden>Thôi, không dời nữa</button></div>
<div id="bao" role="status"></div>
<div class="dau"><h3 id="tenLich">Lịch test</h3><span id="luu" role="status"></span></div>
<div class="hai"><select id="loc" aria-label="Lọc người phụ trách"></select><input id="tim" type="search" placeholder="Tìm tên, SĐT" aria-label="Tìm tên hoặc SĐT" autocomplete="off"></div>
<div id="ds"><div class="xam" style="width:70%;margin-top:16px"></div><div class="xam" style="width:90%"></div><div class="xam" style="width:60%"></div></div>
<script>
var $=function(i){return document.getElementById(i)},M=null,D={cs:'',leads:[],loi:'',ds:null,homNay:''},C={},viTri=0,leadDoi=null,doi=null,giu={},mo={},khoaLead='',hang=[],soViec=0,tuChon=false,soTam=0,vuaGui={},moXong=false,hienHet={},moiNhat='',lanDs=0,canVe=false,dangDs=false,dangTick=false,hoiDen=0,henGio=0;
function el(t,c,x){var e=document.createElement(t);if(c)e.className=c;if(x!=null)e.textContent=x;return e}
function bao(x,ok){$('bao').textContent=x||'';$('bao').className=ok?'ok':''}
function loiChu(e){return String(e&&e.message||e).replace(/^(Error|Exception|Lỗi): /,'')}
function lead(){return leadDoi||D.leads[viTri]||null}
function duBac(l){return +(/^L([0-9])/.exec(l.giaiDoan)||[0,0])[1]>=5}
/* Tick nhiều em: đứng sẵn ở em hẹn được (từ L5), trừ khi người dùng tự bấm chọn em khác. */
function chonSan(){if(!tuChon&&D.leads[viTri]&&!duBac(D.leads[viTri]))for(var i=0;i<D.leads.length;i++)if(duBac(D.leads[i])){viTri=i;return}}
function khoa(l){return l.tab+'|'+(l.ma||l.dong)}
function ngayChu(s){return s.slice(8)+'/'+s.slice(5,7)}
function thu(s){return ['CN','T2','T3','T4','T5','T6','T7'][new Date(s+'T12:00:00Z').getUTCDay()]}
/* Việc lưu: gửi đi NGAY từng việc (đóng bảng thì máy chủ vẫn làm nốt), máy chủ tự xếp lượt; màn hình đã đổi trước đó, việc nào lỗi thì trả lại việc đó. Một em đang lưu thì nút của em đó tạm ẩn nên các việc không phụ thuộc nhau. */
function gui(ham,ds,ok,hong){soViec++;var v={ok:ok,hong:hong};hang.push(v);veLuu();var r=google.script.run.withSuccessHandler(function(k){het(v,k)}).withFailureHandler(function(e){het(v,null,loiChu(e))});r[ham].apply(r,ds)}
function veLuu(){$('luu').textContent=hang.length?'Đang lưu '+hang.length+'…':soViec?'Đã lưu':''}
function het(v,k,loi){hang.splice(hang.indexOf(v),1);if(loi){v.hong();bao(loi)}else if(v.ok)v.ok(k);ve();if(loi)veDs(true);veLuu();if(!hang.length)setTimeout(taiDs,loi?0:4000)}
/* Tải: khách đang tick (nhẹ, tự làm khi người dùng đang ở bảng tính) và danh sách lịch. */
function taiTick(){if(dangTick||!M)return;dangTick=true;google.script.run.withSuccessHandler(function(k){dangTick=false;nhanTick(k)}).withFailureHandler(function(){dangTick=false}).htTick()}
function nhanTick(k){D.homNay=k.homNay;if(k.cs!==D.cs){D.cs=k.cs;hienHet={};veDs()}var a=k.leads.filter(function(l){return !vuaGui[khoa(l)]}),cu=D.leads[viTri],moi=JSON.stringify(a);if(moi===JSON.stringify(D.leads)&&k.loi===D.loi)return;hoiDen=Date.now()+60000;D.leads=a;D.loi=k.loi;viTri=0;if(cu)a.forEach(function(l,i){if(khoa(l)===khoa(cu))viTri=i});if(!cu||khoa(a[viTri]||{})!==khoa(cu))tuChon=false;chonSan();if(!leadDoi)ve();else veHang()}
function taiDs(){if(dangDs||hang.length)return;dangDs=true;lanDs=Date.now();var luc=soViec;google.script.run.withSuccessHandler(function(k){dangDs=false;if(luc!==soViec)return;D.ds=k.ds;D.homNay=k.homNay;veLead();if(!$('form').contains(document.activeElement))veChon();veDs()}).withFailureHandler(function(e){dangDs=false;if(!D.ds){$('ds').textContent='';$('ds').appendChild(el('p','nho','Chưa tải được lịch. Đưa chuột ra rồi vào lại để thử lần nữa.'))}}).htDs()}
function vong(){clearTimeout(henGio);if(document.hidden||document.hasFocus()||Date.now()>hoiDen)return;taiTick();henGio=setTimeout(vong,900)}
window.addEventListener('blur',function(){hoiDen=Date.now()+60000;clearTimeout(henGio);henGio=setTimeout(vong,600)});
document.documentElement.addEventListener('mouseenter',function(){hoiDen=Date.now()+60000;taiTick();if(Date.now()-lanDs>45000)taiDs()});
/* Vẽ */
function dem(g){return (D.ds||[]).filter(function(x){return x.tt==='Đã hẹn'&&x.ngay===$('ngay').value&&x.gio===g&&x.cst===C.cs&&C.cs!=='Online'}).length}
function dsGio(them){var a=M.gio.slice();return a}
function veChon(){var s=$('gio');s.textContent='';var t=el('option','','Chọn giờ');t.value='';s.appendChild(t);dsGio(C.gio).forEach(function(g){var n=$('ngay').value?dem(g):0,p=el('option','',g+(n?' · có '+n+' em':''));p.value=g;s.appendChild(p)});s.value=C.gio||'';
 var b=$('cs');b.textContent='';M.coSo.concat('Online').forEach(function(x){var n=el('button','',x);n.type='button';n.setAttribute('aria-pressed',C.cs===x);n.onclick=function(){C.cs=x;bao('');Array.prototype.forEach.call(b.children,function(c){c.setAttribute('aria-pressed',c.textContent===x)});veChon();Array.prototype.forEach.call(b.children,function(c){if(c.textContent===x)c.focus()})};b.appendChild(n)})}
function dien(o,ds,trong){var s=$(o);s.textContent='';if(trong!=null){var t=el('option','',trong);t.value='';s.appendChild(t)}ds.forEach(function(x){var p=el('option','',x);p.value=x;s.appendChild(p)})}
function dienNguoi(x){var l=lead(),a=(l&&M.nguoiCs[l.coSo]||M.nguoi).slice();if(x&&a.indexOf(x)<0)x='';dien('nguoi',a,'Chọn người phụ trách');$('nguoi').value=x||''}
function namTheo(k){var h=D.homNay;k=+k;return k?+h.slice(0,4)-(+h.slice(5,7)>=7?0:1)-k-5:''}
function moi(){var l=lead(),c=l&&l.ma?(D.ds||[]).filter(function(x){return x.lead===l.ma}).pop():null;doi=null;if(l)dienNguoi(l.nguoi||giu.nguoi||'');C={gio:'',cs:l&&l.coSo==='ONLINE'?'Online':l&&M.coSo.indexOf(l.coSo)>=0?l.coSo:'',truong:l&&l.truong||c&&c.truong||''};
 $('ngay').value=giu.ngay||'';$('hs').value='';$('khoi').value='';$('nam').value=c&&c.nam||l&&(l.namSinh||namTheo(l.khoi))||'';$('mon').value=M.mon[0];$('cap').value=M.capDo[0];$('ghi').value='';$('them').open=false;xoaSai()}
function coHen(l){return l.ma&&(D.ds||[]).filter(function(x){return x.lead===l.ma&&x.tt==='Đã hẹn'})[0]}
function veHang(){$('hangDoi').hidden=!!doi||D.leads.length<2;$('soTick').textContent='Đang tick '+D.leads.length+' em, hẹn lần lượt';$('tick').textContent='';D.leads.forEach(function(x,i){var n=el('button','',x.hs||'PH '+x.ph);n.type='button';n.setAttribute('aria-pressed',i===viTri);n.onclick=function(){viTri=i;tuChon=true;bao('');ve()};if(!duBac(x)){n.className='mo';n.title='Chưa tới L5'}$('tick').appendChild(n)})}
function veLead(){if(!M)return;var l=lead(),b=$('lead');veHang();b.textContent='';if(!l){b.appendChild(el('div','',D.loi||'Tick ô «Hẹn test» ở dòng khách cần hẹn, khách sẽ hiện ở đây.'));$('form').hidden=true;return}
 var h=coHen(l);b.appendChild(el('b','',l.hs||'Chưa có tên học sinh'));b.appendChild(el('div','nho',[l.khoi&&'Khối '+l.khoi,l.ph&&'PH '+l.ph,l.coSo].filter(Boolean).join(' · ')));if(l.giaiDoan)b.appendChild(el('div','nho',l.giaiDoan));
 var sai=!leadDoi&&!duBac(l)?'Chỉ hẹn test khi khách từ L5. Chuyển Giai đoạn sang L5, form sẽ tự mở.':!l.sdt?'Dòng lead chưa có SĐT phụ huynh. Điền SĐT rồi hẹn.':l.sdtDung===false?'SĐT phụ huynh cần đủ 10 số, bắt đầu bằng 0. Sửa ở dòng lead rồi hẹn.':'';
 if(sai)b.appendChild(el('div','tre',sai));$('form').hidden=!!sai||(!!h&&!doi);
 if(h&&!doi){b.appendChild(el('div','','Đã hẹn '+thu(h.ngay)+' '+ngayChu(h.ngay)+' lúc '+h.gio));if(!h.dangLuu){var n=el('button','nut0','Dời lịch');n.onclick=function(){batDoi(h)};b.appendChild(n)}}
 $('oHs').hidden=!!l.hs;$('oKhoi').hidden=!!l.khoi;$('hen').textContent=doi?'Dời sang giờ này':'Hẹn test';$('thoiDoi').hidden=!doi}
function batDoi(x){leadDoi={tab:x.tab||x.cs,dong:0,ma:x.lead,coSo:x.cs,sdt:x.sdt,ph:x.ph,hs:x.hs,khoi:x.khoi,nguoi:x.nguoi,giaiDoan:'',truong:x.truong};khoaLead=khoa(leadDoi);moi();doi=x.ma;dienNguoi(x.nguoi);C.cs=x.ht==='Online'?'Online':x.cst||C.cs;C.gio=x.gio;$('ngay').value=x.ngay;$('mon').value=x.mon;$('cap').value=x.cap||M.capDo[0];$('ghi').value=x.ghi||'';if(x.nam)$('nam').value=x.nam;bao('Chọn ngày giờ mới cho '+x.hs+'.',true);veLead();veChon();window.scrollTo(0,0);$('ngay').focus()}
function thoiDoi(){leadDoi=null;doi=null;khoaLead='';ve()}
function nut(h,t,f,c){var n=el('button',c||'',t);n.type='button';n.onclick=f;h.appendChild(n);return n}
function veDs(ep){if(!M||!D.ds)return;var b=$('ds');if(!ep&&Object.keys(mo).length&&b.contains(document.activeElement)){canVe=true;return}canVe=false;$('tenLich').textContent='Lịch test'+(D.cs?' '+D.cs:' mọi cơ sở');var h=D.homNay,ng=$('loc').value,tim=$('tim').value.trim().toLowerCase();b.textContent='';
 var a=D.ds.filter(function(x){return(!D.cs||x.cs===D.cs||x.cst===D.cs)&&(!ng||x.nguoi===ng)&&(!tim||(x.hs+' '+x.ph+' '+x.sdt).toLowerCase().indexOf(tim)>=0)}).sort(function(p,q){return(p.ngay+p.gio).localeCompare(q.ngay+q.gio)});
 var nhom=[['Chưa ghi kết quả',function(x){return x.tt==='Đã hẹn'&&x.ngay<h}],['Hôm nay',function(x){return x.ngay===h}],['Sắp tới',function(x){return x.tt==='Đã hẹn'&&x.ngay>h}],['Chờ điểm',function(x){return x.ngay!==h&&x.tt==='Đã test'&&x.diem===''}],['Đã xong gần đây',function(x){return x.ngay!==h&&x.tt!=='Đã hẹn'&&!(x.tt==='Đã test'&&x.diem==='')}]];
 var co=0;nhom.forEach(function(n){var d=a.filter(n[1]);if(!d.length)return;co=1;var xong=n[0]==='Đã xong gần đây',hop=el(xong?'details':'div');hop.appendChild(el(xong?'summary':'h3',n[0]==='Chưa ghi kết quả'?'tre':'',n[0]+' ('+d.length+')'));
  if(xong){d.reverse();hop.open=moXong||!!tim||d.some(function(x){return mo[x.ma]});hop.ontoggle=function(){moXong=hop.open}}
  var gh=hienHet[n[0]]||10;d.slice(0,gh).forEach(function(x){hop.appendChild(mot(x))});if(d.length>gh){var t=el('button','nut0','Xem thêm '+(d.length-gh)+' em');t.onclick=function(){hienHet[n[0]]=gh+30;veDs(true)};hop.appendChild(t)}b.appendChild(hop)});
 if(!co)b.appendChild(el('p','nho',tim||ng?'Không có lịch nào khớp.':'Chưa có lịch test nào.'))}
function sang(ma){moiNhat=ma;setTimeout(function(){if(moiNhat===ma)moiNhat=''},900)}
$('ds').addEventListener('focusout',function(){setTimeout(function(){if(canVe)veDs()},0)});
function mot(x){var d=el('div','dong'+(x.ma===moiNhat?' moi':''));d.appendChild(el('b','',thu(x.ngay)+' '+ngayChu(x.ngay)+' '+x.gio+' · '+x.hs));d.appendChild(el('div','nho',['Khối '+x.khoi,x.mon,x.ht==='Online'?'Online':x.cst,x.sdt].concat(D.cs&&x.cs!==D.cs?['khách '+x.cs]:[]).filter(Boolean).join(' · ')));d.appendChild(el('div','nho',['PH '+x.ph,x.nguoi].filter(Boolean).join(' · ')));
 var h=el('div','hang');d.appendChild(h);var m=mo[x.ma];if(m&&m.loai==='diem'){d.appendChild(kq(x,m));return d}
 if(m&&m.loai==='huy'){var s=el('select');s.id='huy-'+x.ma;s.setAttribute('aria-label','Lý do huỷ');var o=el('option','','Chọn lý do huỷ');o.value='';s.appendChild(o);M.lyDo.forEach(function(l){var p=el('option','',l.replace(/^L5. · Huỷ test,? ?/,'').replace(/^./,function(c){return c.toUpperCase()}));p.value=l;s.appendChild(p)});s.onchange=function(){if(s.value)ghi(x,'HUY',{lyDo:s.value})};h.appendChild(s);nut(h,'Thôi',function(){delete mo[x.ma];veDs(true)});return d}
 if(x.tt==='Đã hẹn'){if(x.dangLuu){h.appendChild(el('span','nho','Đang lưu…'));return d}nut(h,'Đã test',function(){moKq(x)},x.ngay<=D.homNay?'manh':'');nut(h,'Dời lịch',function(){batDoi(x)});nut(h,'Vắng',function(){ghi(x,'VANG',{})}).title='Hẹn nhưng không đến';nut(h,'Hủy',function(){mo[x.ma]={loai:'huy'};veDs(true);$('huy-'+x.ma).focus()});return d}
 var c={'Đã test':'test','Không đến':'vang','Hủy':'huy'}[x.tt]||'';h.appendChild(el('span','vien '+c,x.tt==='Đã test'?(x.diem===''?'Đã test, chờ điểm':'Đã test · '+String(x.diem).replace('.',',')+' điểm'):x.tt==='Không đến'?'Vắng':x.tt));
 if(x.tt==='Đã test'&&(x.trinhDo||x.phanLoai||x.nhanXet))d.insertBefore(el('div','nho',[x.trinhDo&&'Trình độ '+x.trinhDo,x.phanLoai,x.nhanXet].filter(Boolean).join(' · ')),h);if(x.dangLuu)return d;
 if(x.tt==='Đã test')nut(h,x.diem===''?'Nhập kết quả':'Sửa kết quả',function(){moKq(x)});var su=el('button','nut0','Đưa về Đã hẹn');su.onclick=function(){ghi(x,'LAI',{})};h.appendChild(su);return d}
/* Ghi kết quả: đổi màn hình ngay, lưu ngầm */
function ghi(x,loai,gt){x=D.ds.filter(function(y){return y.ma===x.ma})[0]||x;var cu={},moCu=mo[x.ma];for(var k in x)cu[k]=x[k];x.tt={TEST:'Đã test',VANG:'Không đến',HUY:'Hủy',LAI:'Đã hẹn'}[loai];['diem','trinhDo','phanLoai','gv','nhanXet','lyDo'].forEach(function(k){x[k]=gt[k]===undefined?'':gt[k]});if(x.diem!=='')x.diem=+x.diem;x.dangLuu=true;delete mo[x.ma];sang(x.ma);bao('');veLead();veDs(true);
 gui('htKetQua',[x.ma,loai,gt,x.tab||x.cs],function(){x.dangLuu=false},function(){for(var k in x)delete x[k];for(k in cu)x[k]=cu[k];if(moCu)mo[x.ma]=moCu})}
function moKq(x){mo[x.ma]={loai:'diem',diem:x.diem===''?'':String(x.diem).replace('.',','),trinhDo:x.trinhDo||'',phanLoai:x.phanLoai||'',gv:x.gv||'',nhanXet:x.nhanXet||''};veDs(true);var o=$('kq-'+x.ma);if(o){o.focus();o.closest('.dong').scrollIntoView({block:'nearest'})}}
function kq(x,m){var b=el('div','the');b.style.marginTop='8px';var id='kq-'+x.ma;var o=function(nhanO,k,the,i){var n=el('label','',nhanO);n.htmlFor=i;b.appendChild(n);var e=el(the);e.id=i;e.value=m[k];e.oninput=function(){m[k]=e.value;e.removeAttribute('aria-invalid');loi.textContent=''};b.appendChild(e);return e},loi=el('div','tre');loi.setAttribute('role','alert');
 var di=o('Điểm (0–10)','diem','input',id);di.inputMode='decimal';di.style.width='90px';di.onkeydown=function(e){if(e.key==='Enter')luu()};var nx=o('Nhận xét','nhanXet','textarea',id+'-nx');nx.rows=2;
 var goc=b,them=el('details');them.appendChild(el('summary','','Thêm: trình độ, phân loại, giáo viên chấm'));them.open=!!(m.trinhDo||m.phanLoai||m.gv);goc.appendChild(them);b=them;
 [['Trình độ đề xuất','trinhDo',M.trinhDo],['Phân loại đề xuất','phanLoai',M.phanLoai]].forEach(function(g){b.appendChild(el('div','nhan',g[0]));var h=el('div','hang');g[2].forEach(function(v){var n=el('button','',v);n.type='button';n.setAttribute('aria-pressed',m[g[1]]===v);n.onclick=function(){m[g[1]]=m[g[1]]===v?'':v;Array.prototype.forEach.call(h.children,function(c){c.setAttribute('aria-pressed',c.textContent===m[g[1]])})};h.appendChild(n)});b.appendChild(h)});
 o('Giáo viên chấm','gv','input',id+'-gv');b=goc;b.appendChild(loi);
 var luu=function(rong){var v=rong===true?'':m.diem.trim().replace(',','.'),e=rong!==true&&v===''?'Nhập điểm, hoặc bấm «Chưa có điểm».':v!==''&&(isNaN(v)||v<0||v>10)?'Điểm phải từ 0 đến 10.':'';if(e){loi.textContent=e;di.setAttribute('aria-invalid','true');di.focus();return}ghi(x,'TEST',{diem:v===''?'':Math.round(v*10)/10,trinhDo:m.trinhDo,phanLoai:m.phanLoai,gv:m.gv.trim(),nhanXet:m.nhanXet.trim()})};
 var h=el('div','hang');h.style.marginTop='10px';nut(h,'Lưu kết quả',function(){luu()},'manh');if(x.tt==='Đã hẹn')nut(h,'Chưa có điểm',function(){luu(true)});nut(h,'Thôi',function(){delete mo[x.ma];veDs(true)});b.appendChild(h);return b}
function ve(){var l=lead(),k=l?khoa(l):'';if(k!==khoaLead){khoaLead=k;moi();veChon()}veLead();veDs()}
/* Hẹn */
function xoaSai(){['hs','khoi','ngay','gio','nguoi','nam'].forEach(function(i){$(i).removeAttribute('aria-invalid')})}
function sai(o,x){bao(x);if(o==='nam')$('them').open=true;$(o).setAttribute('aria-invalid','true');$(o).focus();return true}
['hs','khoi','ngay','gio','nguoi','nam'].forEach(function(i){$(i).addEventListener('input',function(){$(i).removeAttribute('aria-invalid');bao('')})});
$('ngay').onchange=function(){veChon()};$('gio').onchange=function(){C.gio=this.value};$('khoi').onchange=function(){$('nam').value=namTheo(this.value)};$('thoiDoi').onclick=function(){bao('');thoiDoi()};
$('loc').onchange=function(){try{localStorage.setItem('htLoc',this.value)}catch(e){}veDs(true)};$('tim').oninput=function(){veDs(true)};
$('hen').onclick=function(){var l=lead();if(!l)return;xoaSai();var hs=l.hs||$('hs').value.trim(),khoi=l.khoi||$('khoi').value,ngay=$('ngay').value,nguoi=$('nguoi').value,nam=$('nam').value.trim();
 if(!hs&&sai('hs','Nhập tên học sinh.')||!khoi&&sai('khoi','Chọn khối.')||!ngay&&sai('ngay','Chọn ngày test.')||!C.gio&&sai('gio','Chọn giờ test.'))return;if(!C.cs){bao('Chọn cơ sở test.');return}if(!nguoi&&sai('nguoi','Chọn người phụ trách.')||!/^(19|20)[0-9]{2}$/.test(nam)&&sai('nam','Năm sinh gồm 4 số, ví dụ 2015.'))return;
 var on=C.cs==='Online',cu=doi?D.ds.filter(function(x){return x.ma===doi})[0]:null,k=khoa(l),tuTick=!leadDoi;
 var d={tab:l.tab,dong:l.dong,ma:l.ma,sdt:l.sdt,hs:hs,khoi:khoi,namSinh:nam,ngay:ngay,gio:C.gio,coSoTest:on?'':C.cs,nguoi:nguoi,hinhThuc:on?'Online':'Offline',mon:$('mon').value,capDo:$('cap').value,truong:C.truong,ghiChu:$('ghi').value,doiTu:doi||''};
 var x={ma:'tam'+(++soTam),lead:l.ma||k,cs:l.coSo,tab:l.tab,cst:d.coSoTest,ngay:ngay,gio:C.gio,hs:hs,khoi:khoi,ph:l.ph,sdt:l.sdt,nguoi:nguoi,mon:d.mon,ht:d.hinhThuc,tt:'Đã hẹn',diem:'',lyDo:'',cap:d.capDo,nam:nam,truong:C.truong,ghi:d.ghiChu,dangLuu:true};
 D.ds=(D.ds||[]).filter(function(y){return y!==cu});D.ds.push(x);sang(x.ma);giu={ngay:D.leads.length>1&&tuTick?ngay:'',nguoi:nguoi};
 if(tuTick){vuaGui[k]=1;D.leads=D.leads.filter(function(y){return y!==l});viTri=0;tuChon=false;chonSan()}leadDoi=null;doi=null;khoaLead='-';
 gui('htHen',[d],function(r){x.ma=r.ma;x.lead=r.lead;x.dangLuu=false;setTimeout(function(){delete vuaGui[k]},9000)},function(){D.ds=D.ds.filter(function(y){return y!==x});if(cu)D.ds.push(cu);delete vuaGui[k];if(tuTick&&D.leads.indexOf(l)<0)D.leads.unshift(l)});
 ve();veDs(true);bao((cu?'Đã dời ':'Đã hẹn ')+hs+': '+thu(ngay)+' '+ngayChu(ngay)+' lúc '+d.gio+'.',true)};
google.script.run.withSuccessHandler(function(m){M=m;D.cs=m.tick.cs;D.leads=m.tick.leads;D.loi=m.tick.loi;D.homNay=m.tick.homNay;chonSan();dien('khoi',M.khoi,'Chọn');dien('mon',M.mon);dien('cap',M.capDo);dien('loc',M.nguoi,'Mọi người');try{$('loc').value=localStorage.getItem('htLoc')||''}catch(e){}if(!$('loc').value)$('loc').value='';ve();hoiDen=Date.now()+60000;vong()}).withFailureHandler(function(e){$('lead').textContent='Không mở được: '+loiChu(e)}).htMo();taiDs();
</script></body></html>`;
}
