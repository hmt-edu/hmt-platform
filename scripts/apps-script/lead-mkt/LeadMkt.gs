/**
 * HMT · Lead MKT 2027 (khuôn file theo dõi lead marketing, Q-92 / Q-94 anh chốt 21/12/2026; Q-115 anh chốt 22/12/2026: TAB THEO CƠ SỞ).
 * Nguồn chính: scripts/apps-script/lead-mkt/LeadMkt.gs, cách cài ở README.md cùng thư mục. Sửa ở repo rồi dán lại vào file, không sửa thẳng trên file.
 *
 * Tab trong file:
 *  - «MẪU Lead MKT (chuẩn)»: khuôn cột (26 cột cũ + Tháng + Cần xem + Nguồn dòng), mọi tab cơ sở nhân bản từ đây.
 *  - Một tab mỗi cơ sở nhập tay, tên đúng tên cơ sở trong DANH_MUC (cột M «Cơ sở»), ví dụ «CS1», «ONLINE». Chứa cả lead cũ đã chuyển đổi
 *    (cột «Nguồn dòng» = «chuyển đổi», do ChuyenDoiLeadCu.gs đổ vào) và lead mới. Cột «Tháng» (yyyy-mm) tự điền theo «Ngày giờ nhận».
 *  - «CS4 (tự động)»: cơ sở tự động không nhập tay; DongBoCs4.gs ghi đè toàn bộ lead của cơ sở đó từ hệ thống, tab bị khoá.
 *  - «Báo cáo»: chọn Tháng (C3, yyyy-mm, trống = mọi tháng) và Cơ sở (C4, «Tất cả» hoặc một cơ sở); tab ẩn _GOP gộp các tab cơ sở theo hai ô này.
 *  - «DANH_MUC»: bảng gốc (loai, ten, cha, ma, dang_dung) + cột danh sách H:O (công thức FILTER).
 *
 * Luật: không dùng alert/confirm/prompt (chỉ toast). Không ghi danh mục cứng: cơ sở, nguồn, giai đoạn đọc từ tab DANH_MUC.
 * Simple trigger onOpen/onEdit chạy KHÔNG cần cấp quyền; các mục menu cần chủ file cấp quyền một lần.
 */

var HMT = {
  MAU: 'MẪU Lead MKT (chuẩn)',
  DM: 'DANH_MUC',
  BAO_CAO: 'Báo cáo',
  GOP: '_GOP',
  // Cơ sở có tab tự động (đồng bộ từ hệ thống, không nhập tay); trùng mặc định SHEET_EXPORT_CO_SO của DongBoCs4.gs.
  TU_DONG: 'CS4',
  HAU_TO_TU_DONG: ' (tự động)',
  DONG_DAU: 3, // dòng dữ liệu đầu (dòng 1 nhóm cột, dòng 2 tiêu đề)
  SO_COT: 29,
  COT: {
    MA: 1,
    NGAY: 2,
    CO_SO: 3,
    SOURCE: 4,
    CHANNEL: 5,
    MEDIUM: 6,
    TICK: 7, // ô tick «Hẹn test», dùng chỗ cột Campaign cũ (0/3.048 lead có điền) để không lệch số cột
    SDT: 9,
    CHOT: 24,
    GIAI_DOAN: 17,
    NHOM_CON: 18,
    // Cảnh báo: công thức mảng ở ô Z3 của tab mẫu (Sheet tự tính). Script không ghi, không xoá cột này.
    CANH_BAO: 26,
    THANG: 27,
    CAN_XEM: 28,
    NGUON_DONG: 29,
  },
  // Tiêu đề (dòng 2) của ba cột thêm sau 26 cột cũ.
  TIEU_DE_THEM: ['Tháng', 'Cần xem', 'Nguồn dòng'],
  // Cột danh sách trong DANH_MUC (công thức FILTER ở hàng 2).
  DS: {
    SOURCE: 'H',
    CHANNEL: 'I',
    MEDIUM: 'J',
    GIAI_DOAN: 'K',
    NHOM_CON: 'L',
    CO_SO: 'M',
    NGUOI: 'N',
    KHOI: 'O',
  },
  TAT_CA: 'Tất cả',
  // Cột ẩn khi làm việc (anh Trường 28/12/2026: ít cột cho dễ dùng). Chỉ ẨN, không xoá: script, báo cáo, đồng bộ CS4 vẫn đọc theo số cột.
  // Mã lead, Cơ sở, Source, Năm sinh, Trường, Phường/xã, Liên hệ 1–3, Ngày hẹn test, Ngày test, Ngày chốt, Tháng, Cần xem, Nguồn dòng.
  COT_AN: [1, 3, 4, 12, 13, 14, 19, 20, 21, 22, 23, 24, 27, 28, 29],
};

function onOpen() {
  SpreadsheetApp.getUi()
    .createMenu('HMT')
    .addItem('Hẹn test', 'moHenTest')
    .addSeparator()
    .addItem('Tạo tab cơ sở', 'taoTabCoSo')
    .addItem('Cập nhật danh mục', 'capNhatDanhMuc')
    .addItem('Thu gọn cột', 'thuGonCot')
    .addItem('Hiện đủ cột', 'hienDuCot')
    .addItem('Cập nhật báo cáo', 'capNhatBaoCao')
    .addSeparator()
    .addItem('Đồng bộ tab CS4', 'dongBoCs4')
    .addToUi();
}

/** Tên tab tự động: «CS4 (tự động)». */
function tenTabTuDong_() {
  return HMT.TU_DONG + HMT.HAU_TO_TU_DONG;
}

/** Số thứ tự cột từ chữ cột một ký tự («M» → 13). */
function soCot_(chu) {
  return chu.charCodeAt(0) - 64;
}

/** Chữ cột từ số thứ tự (13 → «M», 29 → «AC»). */
function chuCot_(n) {
  var s = '';
  while (n > 0) {
    var d = (n - 1) % 26;
    s = String.fromCharCode(65 + d) + s;
    n = Math.floor((n - 1) / 26);
  }
  return s;
}

/** Ghi tháng dạng chữ (Sheets không tự đổi «2027-01» thành ngày). */
function ghiThang_(o, thang) {
  o.setNumberFormat('@');
  o.setValue(thang);
}

/** Cơ sở đang dùng, theo cột danh sách «Cơ sở» của DANH_MUC (đọc giá trị công thức FILTER, bỏ ô trống, bỏ trùng). */
function dsCoSo_() {
  var dm = SpreadsheetApp.getActive().getSheetByName(HMT.DM);
  if (!dm) return [];
  var n = Math.max(dm.getLastRow() - 1, 1);
  return locCoSo_(dm.getRange(2, soCot_(HMT.DS.CO_SO), n, 1).getValues());
}

function locCoSo_(dong) {
  var out = [];
  dong.forEach(function (r) {
    var v = String(r[0] === null || r[0] === undefined ? '' : r[0]).trim();
    if (v && out.indexOf(v) < 0) out.push(v);
  });
  return out;
}

/** Tab cơ sở nhập tay: cơ sở trong DANH_MUC, trừ cơ sở tự động. */
function dsTabTay_(coSo) {
  return coSo.filter(function (c) {
    return c !== HMT.TU_DONG;
  });
}

/** Tab nhận sửa tay (danh sách phụ thuộc, mã lead): tab mẫu và tab cơ sở nhập tay. */
function laTabTay_(ten, coSo) {
  return ten === HMT.MAU || dsTabTay_(coSo).indexOf(ten) >= 0;
}

/** Mọi tab chứa lead: tab cơ sở nhập tay và tab tự động (dùng cho báo cáo, mã lead toàn file). */
function dsTabLead_(coSo) {
  var out = dsTabTay_(coSo);
  if (coSo.indexOf(HMT.TU_DONG) >= 0) out.push(tenTabTuDong_());
  return out;
}

var pad2_ = function (n) {
  return ('0' + n).slice(-2);
};

/**
 * Tháng (yyyy-mm) của ô «Ngày giờ nhận»: ô ngày của Sheet, chữ «dd/mm/yyyy[ hh:mm]» (khuôn hệ thống) hoặc «yyyy-mm-dd» (file chuyển đổi).
 * Không đọc được thì trả chuỗi rỗng.
 */
function thangCuaNgay_(v) {
  if (v === null || v === undefined || v === '') return '';
  if (Object.prototype.toString.call(v) === '[object Date]') {
    return isNaN(v.getTime()) ? '' : v.getFullYear() + '-' + pad2_(v.getMonth() + 1);
  }
  var s = String(v).trim();
  var m = /^(\d{4})-(\d{1,2})(-\d{1,2})?/.exec(s);
  if (m && +m[2] >= 1 && +m[2] <= 12) return m[1] + '-' + pad2_(+m[2]);
  m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})/.exec(s);
  if (m && +m[2] >= 1 && +m[2] <= 12) return m[3] + '-' + pad2_(+m[2]);
  return '';
}

/** 0 giờ hôm nay theo múi giờ của file (không theo múi giờ dự án script). */
function homNay_() {
  var tz = SpreadsheetApp.getActive().getSpreadsheetTimeZone();
  return Utilities.parseDate(Utilities.formatDate(new Date(), tz, 'yyyy-MM-dd'), tz, 'yyyy-MM-dd');
}

/** Tháng hiện tại yyyy-mm theo ngày hom. */
function thangHienTai_(hom) {
  return hom.getFullYear() + '-' + pad2_(hom.getMonth() + 1);
}

/**
 * Mã lead kế tiếp cho tháng yyyy-mm, biết mọi mã đang có trong file: MKT<yymm>-<4 số>, số lớn nhất cùng tiền tố cộng 1
 * (trên toàn file, không theo tab; lỗ hổng không lấp lại).
 */
function maTiepTheo_(thang, daCo) {
  var tien = 'MKT' + thang.slice(2, 4) + thang.slice(5, 7) + '-';
  var lon = 0;
  daCo.forEach(function (x) {
    var s = String(x);
    if (s.indexOf(tien) === 0) lon = Math.max(lon, Number(s.slice(tien.length)) || 0);
  });
  return tien + ('000' + (lon + 1)).slice(-4);
}

/** Mọi mã lead đang có ở các tab lead của file. */
function maToanFile_(ss, coSo) {
  var out = [];
  dsTabLead_(coSo).forEach(function (ten) {
    var sh = ss.getSheetByName(ten);
    if (!sh) return;
    var n = sh.getLastRow() - HMT.DONG_DAU + 1;
    if (n < 1) return;
    sh.getRange(HMT.DONG_DAU, HMT.COT.MA, n, 1)
      .getValues()
      .forEach(function (x) {
        out.push(x[0]);
      });
  });
  return out;
}

/** Tab thiếu cột (tab mẫu cũ 26 cột) thì thêm cột ở cuối cho đủ HMT.SO_COT, để ghi được cột 27–29. */
function damBaoSoCot_(sh) {
  var co = sh.getMaxColumns();
  if (co < HMT.SO_COT) sh.insertColumnsAfter(co, HMT.SO_COT - co);
}

/**
 * Công thức cần giữ ở dòng dữ liệu đầu khi làm trống tab mới (ví dụ công thức mảng Cảnh báo ở Z3).
 * dong: kết quả getFormulas() của dòng đó. Trả [[số cột, công thức]].
 */
function congThucGiu_(dong) {
  var out = [];
  dong.forEach(function (f, i) {
    if (f) out.push([i + 1, f]);
  });
  return out;
}

/** Ghi tiêu đề ba cột thêm (Tháng, Cần xem, Nguồn dòng) ở dòng 2 nếu tab chưa có. Tab thiếu cột thì thêm cột trước. */
function ganTieuDeThem_(sh) {
  damBaoSoCot_(sh);
  sh.getRange(HMT.DONG_DAU - 1, HMT.COT.THANG, 1, HMT.TIEU_DE_THEM.length).setValues([
    HMT.TIEU_DE_THEM,
  ]);
}

/** Bộ lọc theo Tháng: filter view (cần bật dịch vụ nâng cao Google Sheets API); chưa bật thì dùng bộ lọc thường của tab. */
function ganBoLoc_(ss, sh) {
  var vung = sh.getRange(HMT.DONG_DAU - 1, 1, Math.max(sh.getMaxRows() - 1, 2), HMT.SO_COT);
  if (typeof Sheets !== 'undefined' && Sheets.Spreadsheets) {
    Sheets.Spreadsheets.batchUpdate(
      {
        requests: [
          {
            addFilterView: {
              filter: {
                title: 'Theo Tháng',
                range: {
                  sheetId: sh.getSheetId(),
                  startRowIndex: HMT.DONG_DAU - 2,
                  startColumnIndex: 0,
                  endColumnIndex: HMT.SO_COT,
                },
                sortSpecs: [{ dimensionIndex: HMT.COT.THANG - 1, sortOrder: 'DESCENDING' }],
              },
            },
          },
        ],
      },
      ss.getId(),
    );
    return;
  }
  if (!sh.getFilter()) vung.createFilter();
}

/** Tạo đủ tab cơ sở còn thiếu (nhập tay + tab tự động) từ tab mẫu; tab đã có thì không ghi đè. */
function taoTabCoSo() {
  var ss = SpreadsheetApp.getActive();
  var mau = ss.getSheetByName(HMT.MAU);
  if (!mau) {
    ss.toast('Không thấy tab «' + HMT.MAU + '».', 'HMT', 8);
    return;
  }
  var coSo = dsCoSo_();
  if (coSo.length === 0) {
    ss.toast('DANH_MUC chưa có cơ sở nào (cột M).', 'HMT', 8);
    return;
  }
  ganTieuDeThem_(mau);
  var moi = [];
  dsTabLead_(coSo).forEach(function (ten) {
    if (ss.getSheetByName(ten)) return;
    var sh = mau.copyTo(ss).setName(ten);
    damBaoSoCot_(sh);
    // Làm trống phần dữ liệu nhưng giữ công thức ở dòng dữ liệu đầu (công thức mảng Cảnh báo Z3 của tab mẫu).
    var giu = congThucGiu_(sh.getRange(HMT.DONG_DAU, 1, 1, HMT.SO_COT).getFormulas()[0]);
    sh.getRange(
      HMT.DONG_DAU,
      1,
      Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1),
      HMT.SO_COT,
    ).clearContent();
    giu.forEach(function (g) {
      sh.getRange(HMT.DONG_DAU, g[0]).setFormula(g[1]);
    });
    if (ten === tenTabTuDong_()) {
      sh.getRange('A1').setValue('TỰ ĐỘNG');
      var p = sh
        .protect()
        .setDescription('Tab tự động: script ghi đè từ hệ thống mỗi giờ. Không sửa tay.');
      p.removeEditors(p.getEditors());
    }
    sh.getRange(
      HMT.DONG_DAU,
      HMT.COT.THANG,
      Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1),
      1,
    ).setNumberFormat('@');
    ganBoLoc_(ss, sh);
    moi.push(ten);
  });
  capNhatBaoCao();
  ss.toast(
    moi.length ? 'Đã tạo tab: ' + moi.join(', ') + '.' : 'Đủ tab cơ sở, không tạo thêm.',
    'HMT',
    8,
  );
}

/** Gắn lại danh sách chọn cho mọi tab nhập tay theo cột danh sách của DANH_MUC (sau khi sửa bảng gốc). */
function capNhatDanhMuc() {
  var ss = SpreadsheetApp.getActive();
  var dm = ss.getSheetByName(HMT.DM);
  if (!dm) {
    ss.toast('Không thấy tab DANH_MUC.', 'HMT', 8);
    return;
  }
  var gan = [
    [HMT.COT.CO_SO, HMT.DS.CO_SO],
    [HMT.COT.SOURCE, HMT.DS.SOURCE],
    [HMT.COT.CHANNEL, HMT.DS.CHANNEL],
    [11, HMT.DS.KHOI],
    [16, HMT.DS.NGUOI],
    [HMT.COT.GIAI_DOAN, HMT.DS.GIAI_DOAN],
  ];
  var coSo = dsCoSo_();
  var dem = 0;
  ss.getSheets().forEach(function (sh) {
    if (!laTabTay_(sh.getName(), coSo)) return;
    var n = Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1);
    gan.forEach(function (g) {
      var rule = SpreadsheetApp.newDataValidation()
        .requireValueInRange(dm.getRange(g[1] + '2:' + g[1] + '300'), true)
        .setAllowInvalid(false)
        .build();
      sh.getRange(HMT.DONG_DAU, g[0], n, 1).setDataValidation(rule);
    });
    ganPhuThuoc_(sh, dm);
    ganOTick_(sh);
    dem++;
  });
  ss.toast('Đã gắn lại danh sách chọn cho ' + dem + ' tab.', 'HMT', 6);
}

/** Chuỗi chọn cột trong QUERY: «Col27 = '2027-01'». Dấu nháy đơn trong giá trị được nhân đôi. */
function dieuKienQuery_(cot, o) {
  return 'Col' + cot + ' = \'"&SUBSTITUTE(' + o + ',"\'","\'\'")&"\'';
}

/**
 * Công thức của _GOP!A1: gộp các tab lead (dữ liệu từ dòng 3, đủ cột), lọc theo Tháng (Báo cáo!C3, trống = mọi tháng)
 * và Cơ sở (Báo cáo!C4, «Tất cả» hoặc trống = mọi cơ sở). Thẻ số, bảng, biểu đồ của tab Báo cáo đọc từ _GOP như trước.
 * Giữ dòng có SĐT HOẶC có mã lead: lead không có SĐT vẫn vào báo cáo (trước chỉ lọc theo SĐT nên rơi mất các lead này).
 * Chuỗi phải khớp công thức đang dùng trên file thật, để «Cập nhật báo cáo» không ghi đè lại bản cũ.
 */
function congThucGop_(tabs) {
  var cuoi = chuCot_(HMT.SO_COT);
  var mang = tabs
    .map(function (t) {
      return "'" + t.replace(/'/g, "''") + "'!A" + HMT.DONG_DAU + ':' + cuoi;
    })
    .join(';');
  var bc = "'" + HMT.BAO_CAO + "'!";
  return (
    '=IFERROR(QUERY({' +
    mang +
    '},"select * where (Col' +
    HMT.COT.SDT +
    ' is not null or Col' +
    HMT.COT.MA +
    ' is not null)"&IF(' +
    bc +
    'C3="",""," and ' +
    dieuKienQuery_(HMT.COT.THANG, bc + 'C3') +
    '")&IF(OR(' +
    bc +
    'C4="",' +
    bc +
    'C4="' +
    HMT.TAT_CA +
    '"),""," and ' +
    dieuKienQuery_(HMT.COT.CO_SO, bc + 'C4') +
    '"),0),"")'
  );
}

/**
 * Gắn lại _GOP theo các tab cơ sở hiện có và danh sách chọn ô Cơ sở (C4) của tab Báo cáo.
 * Chỉ ghi công thức ô _GOP!A1 (tràn ra A:AC). Cột AD, AE, AF của _GOP là công thức của tab Báo cáo (số giai đoạn, nguồn,
 * người phụ trách): không xoá, không chèn, không xoá cột ở _GOP.
 */
function capNhatBaoCao() {
  var ss = SpreadsheetApp.getActive();
  var bc = ss.getSheetByName(HMT.BAO_CAO);
  if (!bc) {
    ss.toast('Không thấy tab «' + HMT.BAO_CAO + '».', 'HMT', 8);
    return;
  }
  var coSo = dsCoSo_();
  var tabs = dsTabLead_(coSo).filter(function (t) {
    return ss.getSheetByName(t);
  });
  if (tabs.length === 0) {
    ss.toast('Chưa có tab cơ sở nào. Chạy HMT › Tạo tab cơ sở trước.', 'HMT', 8);
    return;
  }
  var gop = ss.getSheetByName(HMT.GOP) || ss.insertSheet(HMT.GOP);
  gop.getRange('A1').setFormula(congThucGop_(tabs));
  gop.hideSheet();
  bc.getRange('B3').setValue('Tháng (yyyy-mm, trống = mọi tháng)');
  bc.getRange('C3').setNumberFormat('@');
  bc.getRange('B4').setValue('Cơ sở');
  bc.getRange('C4').setDataValidation(
    SpreadsheetApp.newDataValidation()
      .requireValueInList([HMT.TAT_CA].concat(coSo), true)
      .setAllowInvalid(false)
      .build(),
  );
  if (bc.getRange('C4').getValue() === '') bc.getRange('C4').setValue(HMT.TAT_CA);
  ss.toast('Báo cáo đọc từ ' + tabs.length + ' tab cơ sở.', 'HMT', 6);
}

/**
 * Gắn danh sách phụ thuộc cho MỌI dòng của tab một lượt: Medium theo Channel, Nhóm con theo Giai đoạn của chính dòng đó.
 * Chưa chọn mục cha, hoặc mục cha không có tầng dưới (Zalo, Hotline…) thì ô con không có danh sách chọn.
 */
function ganPhuThuoc_(sh, dm) {
  var goc = dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5).getValues();
  var n = Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1);
  [
    ['MEDIUM', HMT.COT.CHANNEL, HMT.COT.MEDIUM],
    ['NHOM_CON', HMT.COT.GIAI_DOAN, HMT.COT.NHOM_CON],
  ].forEach(function (x) {
    var nho = {};
    var luat = sh
      .getRange(HMT.DONG_DAU, x[1], n, 1)
      .getValues()
      .map(function (r) {
        var cha = String(r[0]);
        if (!cha) return [null];
        if (!(cha in nho)) {
          var ds = locDsCon_(goc, x[0], cha);
          nho[cha] = ds.length
            ? SpreadsheetApp.newDataValidation()
                .requireValueInList(ds, true)
                .setAllowInvalid(false)
                .build()
            : null;
        }
        return [nho[cha]];
      });
    sh.getRange(HMT.DONG_DAU, x[2], n, 1).setDataValidations(luat);
  });
}

/** Cột G: ô tick «Hẹn test». Chỉ gắn luật ô tick, KHÔNG ghi FALSE (ghi FALSE làm mọi dòng trống thành «có dữ liệu»). */
function ganOTick_(sh) {
  var n = Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1);
  sh.getRange(HMT.DONG_DAU - 1, HMT.COT.TICK).setValue('Hẹn test');
  sh.getRange(HMT.DONG_DAU, HMT.COT.TICK, n, 1)
    .setDataValidation(SpreadsheetApp.newDataValidation().requireCheckbox().build())
    .setHorizontalAlignment('center');
  sh.setColumnWidth(HMT.COT.TICK, 70);
}

/** Source của một Channel (mỗi Channel thuộc đúng một Source) → người nhập chỉ chọn Channel, Source tự điền. */
function sourceCua_(dong, channel) {
  var x = dong.filter(function (r) {
    return r[0] === 'CHANNEL' && r[1] === channel && r[4] === 'Có';
  });
  return x.length === 1 ? x[0][2] : '';
}

/** Ẩn các cột ít dùng ở tab mẫu, tab cơ sở và tab tự động. */
function thuGonCot() {
  var ss = SpreadsheetApp.getActive();
  var coSo = dsCoSo_();
  [HMT.MAU].concat(dsTabLead_(coSo)).forEach(function (ten) {
    var sh = ss.getSheetByName(ten);
    if (!sh) return;
    HMT.COT_AN.forEach(function (c) {
      if (c <= sh.getMaxColumns()) sh.hideColumns(c);
    });
  });
  ss.toast('Đã thu gọn. Cần xem đủ thì chọn HMT › Hiện đủ cột.', 'HMT', 6);
}

/** Hiện đủ cột ở tab đang mở. */
function hienDuCot() {
  var sh = SpreadsheetApp.getActiveSheet();
  sh.showColumns(1, sh.getMaxColumns());
}

/** Danh sách con theo mục cha, lấy từ bảng gốc DANH_MUC (A loai, B ten, C cha, E dang_dung). */
function dsCon_(loai, cha) {
  var dm = SpreadsheetApp.getActive().getSheetByName(HMT.DM);
  return locDsCon_(dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5).getValues(), loai, cha);
}

/** Lọc bảng gốc DANH_MUC (mỗi dòng [loai, ten, cha, ma, dang_dung]): tên các mục đang dùng thuộc loại và mục cha cho trước. */
function locDsCon_(dong, loai, cha) {
  return dong
    .filter(function (r) {
      return r[0] === loai && r[2] === cha && r[4] === 'Có';
    })
    .map(function (r) {
      return r[1];
    });
}

function ganDsCon_(o, loai, cha) {
  if (!cha) {
    o.clearDataValidations();
    return;
  }
  var ds = dsCon_(loai, cha);
  if (ds.length === 0) {
    o.clearDataValidations(); // mục cha không có tầng dưới (ví dụ Hotline): để trống
    return;
  }
  o.setDataValidation(
    SpreadsheetApp.newDataValidation().requireValueInList(ds, true).setAllowInvalid(false).build(),
  );
}

/**
 * Simple trigger: danh sách phụ thuộc (Source › Channel › Medium, Giai đoạn › Nhóm con), cột Tháng theo Ngày giờ nhận,
 * và khi nhập SĐT ở dòng chưa có mã: điền Cơ sở (tên tab) nếu trống, Tháng, mã lead theo tháng của DÒNG.
 */
function onEdit(e) {
  if (!e || !e.range) return;
  var sh = e.range.getSheet();
  var coSo = dsCoSo_();
  if (!laTabTay_(sh.getName(), coSo)) return;
  if (e.range.getRow() < HMT.DONG_DAU || e.range.getNumRows() > 1 || e.range.getNumColumns() > 1)
    return;
  var r = e.range.getRow();
  var c = e.range.getColumn();
  var v = e.range.getValue();
  if (c === HMT.COT.SOURCE) {
    sh.getRange(r, HMT.COT.CHANNEL, 1, 2).clearContent();
    ganDsCon_(sh.getRange(r, HMT.COT.CHANNEL), 'CHANNEL', v);
    sh.getRange(r, HMT.COT.MEDIUM).clearDataValidations();
  } else if (c === HMT.COT.CHANNEL) {
    sh.getRange(r, HMT.COT.MEDIUM).clearContent();
    ganDsCon_(sh.getRange(r, HMT.COT.MEDIUM), 'MEDIUM', v);
    // Cột Source đang ẩn: điền theo Channel.
    var dm = SpreadsheetApp.getActive().getSheetByName(HMT.DM);
    var src = v
      ? sourceCua_(dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), 5).getValues(), v)
      : '';
    if (src || !v) sh.getRange(r, HMT.COT.SOURCE).setValue(src);
  } else if (c === HMT.COT.GIAI_DOAN) {
    sh.getRange(r, HMT.COT.NHOM_CON).clearContent();
    ganDsCon_(sh.getRange(r, HMT.COT.NHOM_CON), 'NHOM_CON', v);
    // Chọn «L8 · Đăng ký học» thì Ngày chốt (cột ẩn) tự ghi hôm nay; đã có ngày thì giữ.
    if (/^L8/.test(String(v)) && sh.getRange(r, HMT.COT.CHOT).getValue() === '') {
      sh.getRange(r, HMT.COT.CHOT).setNumberFormat('dd/mm/yyyy').setValue(homNay_());
    }
  } else if (c === HMT.COT.NGAY) {
    ghiThang_(sh.getRange(r, HMT.COT.THANG), thangCuaNgay_(v));
  } else if (c === HMT.COT.SDT && v !== '' && sh.getRange(r, HMT.COT.MA).getValue() === '') {
    // Chưa ghi ngày nhận thì lấy hôm nay.
    if (sh.getRange(r, HMT.COT.NGAY).getValue() === '') {
      sh.getRange(r, HMT.COT.NGAY).setNumberFormat('dd/mm/yyyy').setValue(homNay_());
    }
    // Cấp mã trong khoá tài liệu, cùng khoá với bảng Hẹn test (HenTest.gs cấp mã cho lead chưa có mã): hai người cùng lúc
    // không nhận trùng mã. Không lấy được khoá sau 10 giây thì vẫn cấp như cũ (simple trigger không được báo lỗi).
    var khoa = LockService.getDocumentLock();
    var coKhoa = khoa.tryLock(10000); // allow-number: chờ khoá tối đa 10 giây
    try {
      var thang =
        thangCuaNgay_(sh.getRange(r, HMT.COT.NGAY).getValue()) || thangHienTai_(new Date());
      ghiThang_(sh.getRange(r, HMT.COT.THANG), thang);
      if (sh.getName() !== HMT.MAU && sh.getRange(r, HMT.COT.CO_SO).getValue() === '') {
        sh.getRange(r, HMT.COT.CO_SO).setValue(sh.getName());
      }
      sh.getRange(r, HMT.COT.MA).setValue(
        maTiepTheo_(thang, maToanFile_(SpreadsheetApp.getActive(), coSo)),
      );
      SpreadsheetApp.flush();
    } finally {
      if (coKhoa) khoa.releaseLock();
    }
  }
}
