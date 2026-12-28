/**
 * HMT · Lead MKT 2027 · khuôn gọn (anh Trường 28/12/2026: «cột nào mà thừa thì em xoá đi», menu cấu hình chỉ quản trị thấy).
 * Nguồn chính: scripts/apps-script/lead-mkt/LeadMkt.gs. Sửa ở repo rồi dán lại vào file, không sửa thẳng trên file.
 *
 * Tab:
 *  - Một tab mỗi cơ sở nhập tay (CS1, CS2, CS5, ONLINE), nhân bản từ «MẪU Lead MKT (chuẩn)»: 13 cột nhìn thấy + 2 cột máy tự ghi (ẩn).
 *    Dòng 1 tiêu đề, dữ liệu từ dòng 2.
 *  - «CS4 (tự động)»: DongBoCs4.gs ghi đè từ hệ thống, vẫn khuôn 29 cột cũ, dữ liệu từ dòng 3. Không nhập tay.
 *  - «Hẹn test»: HenTest.gs ghi. «Báo cáo»: đọc tab ẩn _GOP.
 *  - _GOP: ghép các tab về đúng 29 cột cũ, nên tab Báo cáo không phải sửa. Source, Cơ sở, Tháng, Cảnh báo tính tại đây, không bắt người nhập giữ.
 *  - DANH_MUC, MẪU: khoá + ẩn. Ai sửa được DANH_MUC là quản trị (thêm người ở phần bảo vệ tab đó).
 *
 * Luật: không alert/confirm/prompt. Danh mục đọc từ DANH_MUC. onOpen/onEdit là simple trigger, không cần cấp quyền.
 */

var HMT = {
  MAU: 'MẪU Lead MKT (chuẩn)',
  DM: 'DANH_MUC',
  BAO_CAO: 'Báo cáo',
  GOP: '_GOP',
  TU_DONG: 'CS4',
  HAU_TO_TU_DONG: ' (tự động)',
  DONG_DAU: 2, // tab nhập tay: dòng dữ liệu đầu
  DONG_DAU_TU_DONG: 3, // tab tự động: khuôn cũ 2 dòng tiêu đề
  SO_COT_CU: 29,
  SO_COT: 15,
  COT: {
    TICK: 1,
    NGAY: 2,
    CHANNEL: 3,
    MEDIUM: 4,
    PH: 5,
    SDT: 6,
    HS: 7,
    KHOI: 8,
    NHU_CAU: 9,
    NGUOI: 10,
    GIAI_DOAN: 11,
    NHOM_CON: 12,
    GHI_CHU: 13,
    MA: 14,
    CHOT: 15,
  },
  TIEU_DE: [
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
  ],
  RONG: [66, 84, 108, 86, 135, 92, 135, 48, 150, 135, 160, 175, 260, 115, 84],
  COT_AN: [14, 15],
  SO_DONG: 3000,
  COT_TICK_GOP: 34, // _GOP!AH:AI, xem capNhatBaoCao
  // Cột của khuôn 29 cột cũ (dùng khi chuyển khuôn và ở _GOP).
  CU: {
    MA: 1,
    NGAY: 2,
    CHANNEL: 5,
    MEDIUM: 6,
    PH: 8,
    SDT: 9,
    HS: 10,
    KHOI: 11,
    TRUONG: 13,
    NHU_CAU: 15,
    NGUOI: 16,
    GIAI_DOAN: 17,
    NHOM_CON: 18,
    CHOT: 24,
    GHI_CHU: 25,
  },
  CU_NOI: [
    ['Trường', 13],
    ['NS', 12],
    ['Phường', 14],
    ['Campaign', 7],
    ['LH 1', 19],
    ['LH 2', 20],
    ['LH 3', 21],
    ['Hẹn test', 22],
    ['Đã test', 23],
  ],
  DS: { CHANNEL: 'I', GIAI_DOAN: 'K', CO_SO: 'M', KHOI: 'O' },
  TAT_CA: 'Tất cả',
};

// ---------- Menu ----------
/** Người dùng chỉ thấy menu «Hẹn test». Menu cấu hình chỉ hiện với quản trị. */
function onOpen() {
  var ui = SpreadsheetApp.getUi();
  ui.createMenu('Hẹn test').addItem('Mở bảng hẹn test', 'moHenTest').addToUi();
  if (!laQuanTri_()) return;
  ui.createMenu('Quản trị')
    .addItem('Cập nhật danh mục, danh sách chọn', 'capNhatDanhMuc')
    .addItem('Cập nhật báo cáo', 'capNhatBaoCao')
    .addItem('Tạo tab cơ sở còn thiếu', 'taoTabCoSo')
    .addItem('Đồng bộ tab CS4', 'chayDongBoCs4')
    .addSeparator()
    .addItem('Hiện tab cấu hình', 'hienTabCauHinh')
    .addItem('Ẩn tab cấu hình', 'anTabCauHinh')
    .addToUi();
}
/** Quản trị = người sửa được tab DANH_MUC đang khoá. Không đọc được thì coi là không phải. */
function laQuanTri_() {
  try {
    var dm = SpreadsheetApp.getActive().getSheetByName(HMT.DM);
    var p = dm ? dm.getProtections(SpreadsheetApp.ProtectionType.SHEET) : [];
    return (
      p.length > 0 &&
      p.every(function (x) {
        return x.canEdit() && !x.isWarningOnly();
      })
    );
  } catch (e) {
    return false;
  }
}
/** Chặn cả khi gọi thẳng hàm, không chỉ giấu menu. */
function chiQuanTri_() {
  if (!laQuanTri_()) throw new Error('Mục này chỉ quản trị dùng được.');
}
function chayDongBoCs4() {
  chiQuanTri_();
  if (typeof dongBoCs4 !== 'function')
    return SpreadsheetApp.getActive().toast('File này chưa cài đồng bộ CS4.', 'HMT', 6);
  dongBoCs4();
  xoaNho_();
}
function hienTabCauHinh() {
  chiQuanTri_();
  [HMT.DM, HMT.MAU].forEach(function (t) {
    var s = SpreadsheetApp.getActive().getSheetByName(t);
    if (s) s.showSheet();
  });
}
function anTabCauHinh() {
  chiQuanTri_();
  [HMT.DM, HMT.MAU].forEach(function (t) {
    var s = SpreadsheetApp.getActive().getSheetByName(t);
    if (s) s.hideSheet();
  });
}

// ---------- Tab ----------
function tenTabTuDong_() {
  return HMT.TU_DONG + HMT.HAU_TO_TU_DONG;
}
function soCot_(chu) {
  return chu.charCodeAt(0) - 64;
}
function locCoSo_(dong) {
  var out = [];
  dong.forEach(function (r) {
    var v = String(r[0] === null || r[0] === undefined ? '' : r[0]).trim();
    if (v && out.indexOf(v) < 0) out.push(v);
  });
  return out;
}
/** Danh mục: đọc một lần, nhớ trong lần chạy và nhớ chung 10 phút (sửa tab DANH_MUC là xoá nhớ). {loai: [[loại, tên, cha, mã, Có]], coSo: [..]} */
var NHO_ = {};
function boNho_() {
  try {
    return CacheService.getDocumentCache();
  } catch (e) {
    return null;
  }
}
function xoaNho_() {
  NHO_ = {};
  var b = boNho_();
  if (b) b.removeAll(['DM', 'MA']);
}
function docDm_() {
  if (NHO_.dm) return NHO_.dm;
  var b = boNho_(),
    s = b && b.get('DM');
  if (s) return (NHO_.dm = JSON.parse(s));
  var dm = SpreadsheetApp.getActive().getSheetByName(HMT.DM),
    k = { loai: [], coSo: [] };
  if (dm) {
    var v = dm.getRange(2, 1, Math.max(dm.getLastRow() - 1, 1), soCot_(HMT.DS.CO_SO)).getValues();
    k.loai = v
      .filter(function (r) {
        return r[0] !== '';
      })
      .map(function (r) {
        return r.slice(0, 5).map(String);
      });
    k.coSo = locCoSo_(
      v.map(function (r) {
        return [r[r.length - 1]];
      }),
    );
  }
  try {
    if (b && k.coSo.length) b.put('DM', JSON.stringify(k), 600);
  } catch (e) {
    NHO_.dm = k;
  } // danh mục quá lớn thì thôi, không nhớ chung
  return (NHO_.dm = k);
}
function dsCoSo_() {
  return docDm_().coSo;
}
function dsTabTay_(coSo) {
  return coSo.filter(function (c) {
    return c !== HMT.TU_DONG;
  });
}
function laTabTay_(ten, coSo) {
  return ten === HMT.MAU || dsTabTay_(coSo).indexOf(ten) >= 0;
}
function docDanhMuc_() {
  return docDm_().loai;
}
/** Tên mục đang dùng thuộc loại và mục cha (cha = undefined: mọi mục của loại). */
function locDsCon_(dong, loai, cha) {
  return dong
    .filter(function (r) {
      return r[0] === loai && (cha === undefined || r[2] === cha) && r[4] === 'Có';
    })
    .map(function (r) {
      return String(r[1]);
    });
}

// ---------- Ngày, mã ----------
var pad2_ = function (n) {
  return ('0' + n).slice(-2);
};
/** Tháng yyyy-mm của ô ngày: ô ngày thật, «dd/mm/yyyy», «yyyy-mm-dd». Không đọc được → ''. */
function thangCuaNgay_(v) {
  if (v === null || v === undefined || v === '') return '';
  if (Object.prototype.toString.call(v) === '[object Date]')
    return isNaN(v.getTime())
      ? ''
      : Utilities.formatDate(v, SpreadsheetApp.getActive().getSpreadsheetTimeZone(), 'yyyy-MM');
  var s = String(v).trim(),
    m = /^(\d{4})-(\d{1,2})(-\d{1,2})?/.exec(s);
  if (m && +m[2] >= 1 && +m[2] <= 12) return m[1] + '-' + pad2_(+m[2]);
  m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})/.exec(s);
  return m && +m[2] >= 1 && +m[2] <= 12 ? m[3] + '-' + pad2_(+m[2]) : '';
}
/** 0 giờ hôm nay theo múi giờ của file. */
function homNay_() {
  var tz = SpreadsheetApp.getActive().getSpreadsheetTimeZone();
  return Utilities.parseDate(Utilities.formatDate(new Date(), tz, 'yyyy-MM-dd'), tz, 'yyyy-MM-dd');
}
/** Mã lead kế tiếp MKT<yymm>-<4 số>: số lớn nhất cùng tháng trên toàn file cộng 1. */
function maTiepTheo_(thang, daCo) {
  var tien = 'MKT' + thang.slice(2, 4) + thang.slice(5, 7) + '-',
    lon = 0;
  daCo.forEach(function (x) {
    var s = String(x);
    if (s.indexOf(tien) === 0) lon = Math.max(lon, Number(s.slice(tien.length)) || 0);
  });
  return tien + ('000' + (lon + 1)).slice(-4);
}
function maToanFile_(ss, coSo) {
  var out = [],
    doc = function (ten, cot, dau) {
      var sh = ss.getSheetByName(ten),
        n = sh ? sh.getLastRow() - dau + 1 : 0;
      if (n > 0)
        sh.getRange(dau, cot, n, 1)
          .getValues()
          .forEach(function (x) {
            if (x[0]) out.push(x[0]);
          });
    };
  dsTabTay_(coSo).forEach(function (t) {
    doc(t, HMT.COT.MA, HMT.DONG_DAU);
  });
  if (coSo.indexOf(HMT.TU_DONG) >= 0) doc(tenTabTuDong_(), HMT.CU.MA, HMT.DONG_DAU_TU_DONG);
  return out;
}
/** Mã lead kế tiếp cho dòng có ngày nhận ngay (chỉ đọc, chưa ghi). Người gọi phải đang giữ khoá tài liệu. Nhớ số cuối để khỏi đọc lại cả file. */
function maMoi_(ss, ngay) {
  var thang = thangCuaNgay_(ngay) || thangCuaNgay_(homNay_()),
    b = boNho_(),
    nho = {};
  try {
    nho = JSON.parse((b && b.get('MA')) || '{}');
  } catch (e) {
    nho = {};
  }
  var ma = maTiepTheo_(thang, nho[thang] ? [nho[thang]] : maToanFile_(ss, dsCoSo_()));
  nho[thang] = ma;
  if (b) b.put('MA', JSON.stringify(nho), 21600);
  return ma;
}

// ---------- Danh sách chọn ----------
function luatDs_(ds, choKhac) {
  return ds.length
    ? SpreadsheetApp.newDataValidation()
        .requireValueInList(ds, true)
        .setAllowInvalid(!!choKhac)
        .build()
    : null;
}
function ganDsCon_(o, loai, cha) {
  var ds = cha ? locDsCon_(docDanhMuc_(SpreadsheetApp.getActive()), loai, cha) : [];
  if (ds.length) o.setDataValidation(luatDs_(ds));
  else o.clearDataValidations();
}
/** Người phụ trách của cơ sở đứng trước, người cơ sở khác đứng sau. */
function dsNguoi_(goc, coSo) {
  var a = locDsCon_(goc, 'NGUOI_PHU_TRACH', coSo);
  return a.concat(
    locDsCon_(goc, 'NGUOI_PHU_TRACH').filter(function (x) {
      return a.indexOf(x) < 0;
    }),
  );
}
/** Tiêu đề, độ rộng, định dạng, danh sách chọn cho MỌI dòng của một tab nhập tay. Medium theo Channel, Lý do theo Giai đoạn của chính dòng đó. */
function dungKhuon_(ss, sh, xoaCotThua) {
  var C = HMT.COT,
    d = HMT.DONG_DAU,
    goc = docDanhMuc_(ss);
  if (sh.getMaxRows() < HMT.SO_DONG)
    sh.insertRowsAfter(sh.getMaxRows(), HMT.SO_DONG - sh.getMaxRows());
  if (sh.getMaxColumns() < HMT.SO_COT)
    sh.insertColumnsAfter(sh.getMaxColumns(), HMT.SO_COT - sh.getMaxColumns());
  if (xoaCotThua && sh.getMaxColumns() > HMT.SO_COT)
    sh.deleteColumns(HMT.SO_COT + 1, sh.getMaxColumns() - HMT.SO_COT);
  var n = sh.getMaxRows() - d + 1,
    cot = function (c) {
      return sh.getRange(d, c, n, 1);
    };
  sh.getRange(1, 1, 1, HMT.SO_COT)
    .setValues([HMT.TIEU_DE])
    .setBackground('#fdece1')
    .setFontColor('#1f2937')
    .setFontWeight('bold')
    .setFontSize(10)
    .setHorizontalAlignment('left')
    .setVerticalAlignment('middle')
    .setWrap(true);
  sh.setRowHeight(1, 32);
  sh.setRowHeightsForced(d, n, 21); // cố định: ghi chú nhiều dòng không làm dòng cao lên
  sh.setFrozenRows(1);
  HMT.RONG.forEach(function (w, i) {
    sh.setColumnWidth(i + 1, w);
  });
  sh.getRange(d, 1, n, HMT.SO_COT)
    .setFontWeight('normal')
    .setFontSize(10)
    .setFontColor('#1f2937')
    .setBackground(null)
    .setVerticalAlignment('middle')
    .setHorizontalAlignment('left')
    .setWrapStrategy(SpreadsheetApp.WrapStrategy.CLIP)
    .clearDataValidations();
  // Định dạng chữ CHỈ cho cột chữ: setNumberFormat('@') lên ô ngày đang có dữ liệu sẽ biến ngày thành chữ, hỏng cột Tháng của báo cáo.
  sh.getRange(d, C.CHANNEL, n, C.MA - C.CHANNEL + 1).setNumberFormat('@');
  cot(C.TICK)
    .setNumberFormat('General')
    .setHorizontalAlignment('center')
    .setDataValidation(SpreadsheetApp.newDataValidation().requireCheckbox().build());
  [C.NGAY, C.CHOT].forEach(function (c) {
    cot(c)
      .setNumberFormat('dd/mm/yyyy')
      .setDataValidation(
        SpreadsheetApp.newDataValidation()
          .requireDate()
          .setAllowInvalid(false)
          .setHelpText('Ngày, ví dụ 05/01/2027')
          .build(),
      );
  });
  cot(C.CHANNEL).setDataValidation(luatDs_(locDsCon_(goc, 'CHANNEL')));
  cot(C.KHOI).setDataValidation(luatDs_(locDsCon_(goc, 'KHOI')));
  cot(C.NGUOI).setDataValidation(luatDs_(dsNguoi_(goc, sh.getName())));
  cot(C.GIAI_DOAN).setDataValidation(luatDs_(locDsCon_(goc, 'GIAI_DOAN')));
  [
    ['MEDIUM', C.CHANNEL, C.MEDIUM],
    ['NHOM_CON', C.GIAI_DOAN, C.NHOM_CON],
  ].forEach(function (x) {
    var nho = {};
    cot(x[2]).setDataValidations(
      cot(x[1])
        .getValues()
        .map(function (r) {
          var cha = String(r[0]);
          if (!cha) return [null];
          if (!(cha in nho)) nho[cha] = luatDs_(locDsCon_(goc, x[0], cha));
          return [nho[cha]];
        }),
    );
  });
  // SĐT trùng trong tab hoặc sai dạng thì tô đỏ, thay cho cột «Cảnh báo».
  sh.setConditionalFormatRules([
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=IF($F2="",FALSE,NOT(REGEXMATCH($F2&"","^0\\d{9}$")))')
      .setBackground('#fecaca')
      .setRanges([cot(C.SDT)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=IF($F2="",FALSE,COUNTIF($F$2:$F,$F2)>1)')
      .setBackground('#fde68a')
      .setRanges([cot(C.SDT)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=LEFT($K2,2)="L8"')
      .setBackground('#dcfce7')
      .setRanges([cot(C.GIAI_DOAN)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=LEFT($K2,2)="L3"')
      .setFontColor('#9ca3af')
      .setRanges([cot(C.GIAI_DOAN)])
      .build(),
  ]);
  cot(C.GHI_CHU).setVerticalAlignment('top'); // ghi chú nhiều dòng: dòng mới nhất nằm trên cùng, luôn thấy
  HMT.COT_AN.forEach(function (c) {
    sh.hideColumns(c);
  });
}

/** Quản trị: áp lại khuôn + danh sách chọn cho tab mẫu và mọi tab nhập tay (sau khi sửa DANH_MUC). Không đổi dữ liệu. */
function capNhatDanhMuc() {
  chiQuanTri_();
  xoaNho_();
  var ss = SpreadsheetApp.getActive(),
    dem = 0;
  [HMT.MAU].concat(dsTabTay_(dsCoSo_())).forEach(function (t) {
    var sh = ss.getSheetByName(t);
    if (!sh) return;
    if (laKhuonCu_(sh))
      throw new Error('Tab «' + t + '» còn khuôn 29 cột. Chạy chuyenKhuonGon trước.');
    dungKhuon_(ss, sh);
    dem++;
  });
  dsTabTay_(dsCoSo_()).forEach(function (cs) {
    var h = ss.getSheetByName(htTenTab_(cs));
    if (h) {
      htDungTab_(h, cs);
      dem++;
    }
  });
  ss.toast('Đã cập nhật ' + dem + ' tab.', 'HMT', 6);
}
function taoTabCoSo() {
  chiQuanTri_();
  xoaNho_();
  var ss = SpreadsheetApp.getActive(),
    moi = [];
  dsTabTay_(dsCoSo_()).forEach(function (t) {
    if (ss.getSheetByName(t)) return;
    dungKhuon_(ss, ss.insertSheet(t, ss.getNumSheets()), true);
    moi.push(t);
  });
  dsTabTay_(dsCoSo_()).forEach(function (cs) {
    if (!ss.getSheetByName(htTenTab_(cs))) {
      htTab_(ss, cs);
      moi.push(htTenTab_(cs));
    }
  });
  capNhatBaoCao();
  ss.toast(
    moi.length ? 'Đã tạo tab: ' + moi.join(', ') + '.' : 'Đủ tab cơ sở, không tạo thêm.',
    'HMT',
    6,
  );
}

// ---------- Chuyển khuôn 29 cột → 15 cột (chạy MỘT lần, từ trình soạn script; đã sao lưu file trước) ----------
/** Nhận khuôn cũ bằng tiêu đề (dòng 2 có «Mã lead», A1 chưa phải «Hẹn test»), không bằng số cột. */
function laKhuonCu_(sh) {
  return (
    String(sh.getRange(1, 1).getValue()) !== HMT.TIEU_DE[0] &&
    String(sh.getRange(2, 1).getValue()) === 'Mã lead'
  );
}
/** Ngày gõ thành chữ (dd/mm/yyyy, yyyy-mm-dd) → ô ngày thật; không đọc được thì giữ nguyên. */
function ngayO_(v) {
  if (v === '' || v === null || Object.prototype.toString.call(v) === '[object Date]') return v;
  var s = String(v).trim(),
    m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})$/.exec(s),
    n = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(s);
  var x = m ? [m[3], m[2], m[1]] : n ? [n[1], n[2], n[3]] : null;
  if (!x || +x[1] < 1 || +x[1] > 12 || +x[2] < 1 || +x[2] > 31) return v;
  return Utilities.parseDate(
    x[0] + '-' + pad2_(+x[1]) + '-' + pad2_(+x[2]),
    SpreadsheetApp.getActive().getSpreadsheetTimeZone(),
    'yyyy-MM-dd',
  );
}
/** Một dòng khuôn cũ → khuôn gọn. Cột bị xoá mà có chữ (Trường, Năm sinh, Phường, Liên hệ, Campaign…) thì nối vào cuối Ghi chú, không mất gì. */
function dongGon_(r) {
  var U = HMT.CU,
    C = HMT.COT,
    o = [],
    g = String(r[U.GHI_CHU - 1] || ''),
    sdt = htSdt_(r[U.SDT - 1]);
  for (var i = 0; i < HMT.SO_COT; i++) o.push('');
  [
    'NGAY',
    'CHANNEL',
    'MEDIUM',
    'PH',
    'SDT',
    'HS',
    'KHOI',
    'NHU_CAU',
    'NGUOI',
    'GIAI_DOAN',
    'NHOM_CON',
    'MA',
    'CHOT',
  ].forEach(function (k) {
    o[C[k] - 1] = r[U[k] - 1];
  });
  o[C.NGAY - 1] = ngayO_(o[C.NGAY - 1]);
  o[C.CHOT - 1] = ngayO_(o[C.CHOT - 1]);
  o[C.SDT - 1] = /^0\d{9}$/.test(sdt)
    ? sdt
    : String(r[U.SDT - 1] === null ? '' : r[U.SDT - 1]).trim();
  HMT.CU_NOI.forEach(function (x) {
    var v = r[x[1] - 1];
    if (v === '' || v === null || v === undefined) return;
    if (Object.prototype.toString.call(v) === '[object Date]')
      v = Utilities.formatDate(
        v,
        SpreadsheetApp.getActive().getSpreadsheetTimeZone(),
        'dd/MM/yyyy',
      );
    v = String(v).trim();
    if (!v || (x[0] === 'Trường' && g.toLowerCase().indexOf(v.toLowerCase()) >= 0)) return;
    g += (g ? ' · ' : '') + x[0] + ': ' + v;
  });
  o[C.GHI_CHU - 1] = g;
  return o;
}
/**
 * Chuyển từng tab, đọc từ BẢN SAO «<tab> (đang chuyển)» nên đứt giữa chừng vẫn chạy lại được, không mất dữ liệu.
 * Xong tab nào thì bản sao đổi tên thành «<tab> (khuôn cũ)» và ẩn; quản trị xoá sau khi đối đủ.
 */
function chuyenKhuonGon() {
  chiQuanTri_();
  xoaNho_();
  var ss = SpreadsheetApp.getActive(),
    kq = [];
  dsTabTay_(dsCoSo_())
    .concat([HMT.MAU])
    .forEach(function (t) {
      var sh = ss.getSheetByName(t),
        tam = t + ' (đang chuyển)',
        cu = ss.getSheetByName(tam);
      if (!sh || (!cu && !laKhuonCu_(sh))) return;
      if (!cu) {
        cu = sh.copyTo(ss).setName(tam);
        cu.hideSheet();
        SpreadsheetApp.flush();
      }
      var n = Math.max(cu.getLastRow() - 2, 0),
        U = HMT.CU;
      var moi = (n ? cu.getRange(3, 1, n, HMT.SO_COT_CU).getValues() : [])
        .filter(function (r) {
          return [U.MA, U.PH, U.SDT, U.HS, U.GHI_CHU].some(function (c) {
            return String(r[c - 1]).trim() !== '';
          });
        })
        .map(dongGon_);
      if (sh.getFilter()) sh.getFilter().remove();
      sh.getProtections(SpreadsheetApp.ProtectionType.RANGE).forEach(function (p) {
        p.remove();
      });
      sh.showColumns(1, sh.getMaxColumns());
      sh.getRange(1, 1, sh.getMaxRows(), sh.getMaxColumns())
        .breakApart()
        .clear()
        .clearDataValidations();
      if (sh.getMaxRows() < moi.length + 1)
        sh.insertRowsAfter(sh.getMaxRows(), moi.length + 1 - sh.getMaxRows());
      if (moi.length) {
        sh.getRange(HMT.DONG_DAU, 1, moi.length, HMT.SO_COT).setNumberFormat('@');
        [HMT.COT.NGAY, HMT.COT.CHOT].forEach(function (c) {
          sh.getRange(HMT.DONG_DAU, c, moi.length, 1).setNumberFormat('dd/mm/yyyy');
        });
        sh.getRange(HMT.DONG_DAU, 1, moi.length, HMT.SO_COT).setValues(moi);
      }
      dungKhuon_(ss, sh, true);
      SpreadsheetApp.flush();
      var ten = t + ' (khuôn cũ)',
        so = 2;
      while (ss.getSheetByName(ten)) ten = t + ' (khuôn cũ ' + so++ + ')';
      cu.setName(ten);
      kq.push(t + ' ' + moi.length);
    });
  dsTabTay_(dsCoSo_()).forEach(function (cs) {
    if (ss.getSheetByName(cs)) htTab_(ss, cs);
  });
  capNhatBaoCao();
  console.log('Chuyển khuôn: ' + kq.join(', '));
  ss.toast('Đã chuyển: ' + kq.join(', '), 'HMT', 10);
}

// ---------- Báo cáo ----------
/** Một tab nhập tay → 29 cột cũ. Source tra theo Channel, Cơ sở = tên tab, Tháng theo Ngày nhận, Cảnh báo tính lại. */
function gopTab_(ten) {
  var t = "'" + ten.replace(/'/g, "''") + "'!",
    d = HMT.DONG_DAU,
    c = function (i) {
      return 'CHOOSECOLS(t,' + (i - 1) + ')';
    },
    C = HMT.COT; // lấy từ cột B: tick ở cột A không làm báo cáo tính lại
  var e = 'e',
    cb =
      'REGEXREPLACE(IF((' +
      c(C.SDT) +
      '<>"")*(IFERROR(VLOOKUP(' +
      c(C.SDT) +
      '&"",dem,2,FALSE),0)>1),"Trùng SĐT · ","")&IF(REGEXMATCH(' +
      c(C.SDT) +
      '&"","^0\\d{9}$"),"","SĐT sai · ")' +
      '&IF((IFERROR(VALUE(MID(' +
      c(C.GIAI_DOAN) +
      ',2,1)),0)>=5)*(' +
      c(C.HS) +
      '=""),"Thiếu tên HS (từ L5) · ","")&IF((LEFT(' +
      c(C.GIAI_DOAN) +
      ',2)="L8")*(' +
      c(C.CHOT) +
      '=""),"Thiếu ngày chốt · ",""),"( · )$","")';
  var cot = [
    c(C.MA),
    c(C.NGAY),
    'IF(e="","' + ten + '","")',
    'IFERROR(VLOOKUP(' + c(C.CHANNEL) + ',ch,2,FALSE),"")',
    c(C.CHANNEL),
    c(C.MEDIUM),
    e,
    c(C.PH),
    c(C.SDT),
    c(C.HS),
    c(C.KHOI),
    e,
    e,
    e,
    c(C.NHU_CAU),
    c(C.NGUOI),
    c(C.GIAI_DOAN),
    c(C.NHOM_CON),
    e,
    e,
    e,
    e,
    e,
    c(C.CHOT),
    c(C.GHI_CHU),
    cb,
    'IF(' + c(C.NGAY) + '="","",TEXT(' + c(C.NGAY) + ',"yyyy-mm"))',
    e,
    e,
  ];
  return (
    'IFERROR(LET(t,FILTER(' +
    t +
    'B' +
    d +
    ':O,(' +
    t +
    'F' +
    d +
    ':F<>"")+(' +
    t +
    'N' +
    d +
    ':N<>"")),e,IF(' +
    c(C.MA) +
    '="","",""),dem,QUERY(' +
    t +
    'F' +
    d +
    ':F,"select F,count(F) where F is not null group by F label count(F) \'\'",0),HSTACK(' +
    cot.join(',') +
    ')),"")'
  );
}
/** Công thức _GOP!A1: xếp chồng các tab rồi lọc theo Tháng (Báo cáo!C3) và Cơ sở (C4). */
function congThucGop_(tabTay, coTuDong) {
  var bc = "'" + HMT.BAO_CAO + "'!",
    ds = tabTay.map(gopTab_);
  if (coTuDong) {
    var a = "'" + tenTabTuDong_() + "'!",
      d = HMT.DONG_DAU_TU_DONG;
    ds.push(
      'IFERROR(FILTER(' +
        a +
        'A' +
        d +
        ':AC,(' +
        a +
        'I' +
        d +
        ':I<>"")+(' +
        a +
        'A' +
        d +
        ':A<>"")),"")',
    );
  }
  return (
    '=ARRAYFORMULA(IFERROR(LET(ch,FILTER({' +
    HMT.DM +
    '!B2:B,' +
    HMT.DM +
    '!C2:C},' +
    HMT.DM +
    '!A2:A="CHANNEL"),s,IFERROR(VSTACK(' +
    ds.join(',') +
    '),""),FILTER(s,CHOOSECOLS(s,1)&CHOOSECOLS(s,9)<>"",IF(' +
    bc +
    'C3="",CHOOSECOLS(s,1)=CHOOSECOLS(s,1),CHOOSECOLS(s,27)=' +
    bc +
    'C3),IF(OR(' +
    bc +
    'C4="",' +
    bc +
    'C4="' +
    HMT.TAT_CA +
    '"),CHOOSECOLS(s,1)=CHOOSECOLS(s,1),CHOOSECOLS(s,3)=' +
    bc +
    'C4))),""))'
  );
}
/** Chỉ ghi _GOP!A1. Cột AD, AE, AF của _GOP là công thức của tab Báo cáo: không đụng. */
function capNhatBaoCao() {
  chiQuanTri_();
  var ss = SpreadsheetApp.getActive(),
    bc = ss.getSheetByName(HMT.BAO_CAO),
    gop = ss.getSheetByName(HMT.GOP),
    coSo = dsCoSo_();
  if (!bc || !gop) return ss.toast('File này không có tab Báo cáo.', 'HMT', 6);
  var tabs = dsTabTay_(coSo).filter(function (t) {
    return ss.getSheetByName(t);
  });
  gop.getRange('A1').setFormula(congThucGop_(tabs, !!ss.getSheetByName(tenTabTuDong_())));
  gop.getRange(1, 2, gop.getMaxRows(), 1).setNumberFormat('dd/mm/yyyy');
  // Cột AH, AI: tên tab + các dòng đang tick «Hẹn test». Bảng chỉ đọc mấy ô này thay vì đọc 3.000 ô tick mỗi lần.
  if (gop.getMaxColumns() < HMT.COT_TICK_GOP + 1)
    gop.insertColumnsAfter(gop.getMaxColumns(), HMT.COT_TICK_GOP + 1 - gop.getMaxColumns());
  gop.getRange(1, HMT.COT_TICK_GOP, 30, 2).clearContent();
  tabs.forEach(function (x, i) {
    var a = "'" + x.replace(/'/g, "''") + "'!A" + HMT.DONG_DAU + ':A';
    gop.getRange(i + 1, HMT.COT_TICK_GOP).setValue(x);
    gop
      .getRange(i + 1, HMT.COT_TICK_GOP + 1)
      .setFormula('="·"&IFERROR(TEXTJOIN(",",TRUE,FILTER(ROW(' + a + '),' + a + '=TRUE)),"")');
  });
  gop.hideSheet();
  bc.getRange('C3').setNumberFormat('@');
  bc.getRange('C4').setDataValidation(luatDs_([HMT.TAT_CA].concat(coSo)));
  if (bc.getRange('C4').getValue() === '') bc.getRange('C4').setValue(HMT.TAT_CA);
  ss.toast('Đã cập nhật báo cáo.', 'HMT', 6);
}

// ---------- Khi người dùng sửa ô ----------
/**
 * Ghi chú có ngày giờ. cu: chữ trước khi sửa, moi: chữ vừa nhập, luc: «28/12/26 20:05».
 * Gõ mới, viết thêm hoặc gõ đè: phần mới đứng đầu kèm ngày giờ, ghi chú cũ giữ bên dưới. Sửa chữ hay xoá bớt trong ghi chú cũ: giữ nguyên như người dùng gõ.
 */
function ghiChuGio_(cu, moi, luc) {
  cu = String(cu === null || cu === undefined ? '' : cu).trim();
  moi = String(moi === null || moi === undefined ? '' : moi).trim();
  if (!moi || moi === cu) return moi;
  var them = moi;
  if (cu) {
    if (moi.indexOf(cu) === 0) them = moi.slice(cu.length);
    else if (moi.length > cu.length && moi.slice(-cu.length) === cu)
      them = moi.slice(0, -cu.length);
    else {
      var ngan = Math.min(cu.length, moi.length),
        p = 0,
        s = 0;
      while (p < ngan && cu[p] === moi[p]) p++;
      while (s < ngan - p && cu[cu.length - 1 - s] === moi[moi.length - 1 - s]) s++;
      if (p + s >= moi.length || p + s >= cu.length / 2) return moi;
    }
  }
  them = them.replace(/^[\s·,;-]+|\s+$/g, '');
  if (!them || /^\d{2}\/\d{2}\/\d{2} \d{2}:\d{2}: /.test(them)) return moi;
  return luc + ': ' + them + (cu ? '\n' + cu : '');
}
/** Channel → danh sách Medium; Giai đoạn → danh sách Lý do, L8 → Ngày chốt; nhập SĐT → Ngày nhận hôm nay (nếu trống) + mã lead; Ghi chú → thêm ngày giờ. */
function onEdit(e) {
  if (!e || !e.range) return;
  var o = e.range,
    r = o.getRow(),
    c = o.getColumn(),
    sh = o.getSheet(),
    ten = sh.getName(),
    C = HMT.COT;
  if (ten === HMT.DM) return xoaNho_();
  if (htCoSoCuaTab_(ten)) return htSuaTay_(sh, o, e.oldValue);
  if (o.getNumRows() > 1 || o.getNumColumns() > 1) {
    // dán nhiều ô: có thể kèm mã lead, bỏ số mã đang nhớ để lần cấp sau đọc lại cả file
    var b = c + o.getNumColumns() > C.MA && boNho_();
    if (b) b.remove('MA');
    return;
  }
  if (r < HMT.DONG_DAU) return;
  if (c === C.MA) {
    var k = boNho_();
    if (k) k.remove('MA');
    return;
  } // gõ tay mã lead: bỏ số mã đang nhớ
  if (
    [C.TICK, C.CHANNEL, C.GIAI_DOAN, C.SDT, C.GHI_CHU].indexOf(c) < 0 ||
    !laTabTay_(ten, dsCoSo_())
  )
    return;
  var ss = SpreadsheetApp.getActive(),
    d = sh.getRange(r, 1, 1, HMT.SO_COT).getValues()[0],
    v = d[c - 1]; // đọc cả dòng một lần, rồi mới ghi
  if (c === C.TICK) {
    if (v === true && htBac_(d[C.GIAI_DOAN - 1]) < HT.BAC_TOI_THIEU)
      ss.toast(
        'Khách này chưa tới L5. Chuyển Giai đoạn sang L5 rồi mới hẹn test được.',
        'Hẹn test',
        6,
      );
  } else if (c === C.GHI_CHU) {
    var g = ghiChuGio_(
      e.oldValue,
      v,
      Utilities.formatDate(new Date(), ss.getSpreadsheetTimeZone(), 'dd/MM/yy HH:mm'),
    );
    if (g !== String(v)) o.setValue(g);
  } else if (c === C.CHANNEL) {
    sh.getRange(r, C.MEDIUM).clearContent();
    ganDsCon_(sh.getRange(r, C.MEDIUM), 'MEDIUM', v);
  } else if (c === C.GIAI_DOAN) {
    sh.getRange(r, C.NHOM_CON).clearContent();
    ganDsCon_(sh.getRange(r, C.NHOM_CON), 'NHOM_CON', v);
    if (/^L8/.test(String(v)) && d[C.CHOT - 1] === '') sh.getRange(r, C.CHOT).setValue(homNay_());
  } else if (v !== '' && d[C.MA - 1] === '') {
    var ngay = d[C.NGAY - 1] === '' ? homNay_() : d[C.NGAY - 1];
    if (ten === HMT.MAU) return;
    // Cùng khoá với bảng Hẹn test để hai người không nhận trùng mã; chờ 10 giây không được thì vẫn cấp.
    var khoa = LockService.getDocumentLock(),
      co = khoa.tryLock(10000);
    try {
      var ma = maMoi_(ss, ngay);
      if (d[C.NGAY - 1] === '') sh.getRange(r, C.NGAY).setValue(ngay);
      sh.getRange(r, C.MA).setValue(ma);
      SpreadsheetApp.flush();
    } finally {
      if (co) khoa.releaseLock();
    }
  }
}
