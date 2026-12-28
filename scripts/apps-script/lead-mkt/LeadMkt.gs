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
  SO_COT: 18,
  NAM_CU: '2026', // khách cũ nằm ở tab riêng «CS1 2026», «Hẹn test CS1 2026»; tab «CS1» chỉ khách từ 01/01/2027 (anh Trường 28/12/2026)
  COT: {
    TICK: 1,
    NGAY: 2,
    THANG: 3,
    NAM: 4,
    SOURCE: 5,
    CHANNEL: 6,
    MEDIUM: 7,
    PH: 8,
    SDT: 9,
    HS: 10,
    KHOI: 11,
    NHU_CAU: 12,
    NGUOI: 13,
    GIAI_DOAN: 14,
    NHOM_CON: 15,
    GHI_CHU: 16,
    MA: 17,
    CHOT: 18,
  },
  TIEU_DE: [
    'Hẹn test',
    'Ngày nhận',
    'Tháng',
    'Năm',
    'Source',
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
  RONG: [84, 104, 74, 68, 104, 116, 92, 135, 96, 135, 72, 150, 135, 160, 175, 260, 115, 84],
  COT_AN: [17, 18],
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
function chuCot_(so) {
  return String.fromCharCode(64 + so);
}
/** Cơ sở của một tab nhập tay: «CS1 2026» → «CS1», «CS1» → «CS1». */
function coSoTab_(ten) {
  return String(ten).replace(/ \d{4}$/, '');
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
/** Tab đang dùng (mỗi cơ sở nhập tay một tab). */
function dsTabMoi_(coSo) {
  return coSo.filter(function (c) {
    return c !== HMT.TU_DONG;
  });
}
/** Mọi tab nhập tay: tab đang dùng rồi tới tab khách cũ «<cơ sở> 2026». */
function dsTabTay_(coSo) {
  var a = dsTabMoi_(coSo);
  return a.concat(
    a.map(function (c) {
      return c + ' ' + HMT.NAM_CU;
    }),
  );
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
/** Danh sách + các giá trị ĐANG CÓ trong cột mà danh sách không còn (nhân viên đã nghỉ, khối lạ): khách cũ không bị báo đỏ, vẫn lọc được. */
function themDangCo_(ds, o) {
  var co = {};
  ds.forEach(function (x) {
    co[x] = 1;
  });
  ds = ds.slice();
  o.getValues().forEach(function (r) {
    var v = String(r[0]).trim();
    if (v && !co[v]) {
      co[v] = 1;
      ds.push(v);
    }
  });
  return ds;
}
/** Danh sách chọn cho n dòng từ dòng r. giuCu: nhận cả giá trị cũ đang có trong cột. Medium theo Channel, Lý do theo Giai đoạn của chính dòng đó. */
function ganDsVung_(sh, r, n, goc, giuCu) {
  var C = HMT.COT,
    cot = function (c) {
      return sh.getRange(r, c, n, 1);
    },
    ds = function (c, a) {
      return luatDs_(giuCu ? themDangCo_(a, cot(c)) : a);
    };
  cot(C.CHANNEL).setDataValidation(ds(C.CHANNEL, locDsCon_(goc, 'CHANNEL')));
  cot(C.KHOI).setDataValidation(ds(C.KHOI, locDsCon_(goc, 'KHOI')));
  cot(C.NGUOI).setDataValidation(ds(C.NGUOI, dsNguoi_(goc, coSoTab_(sh.getName()))));
  cot(C.GIAI_DOAN).setDataValidation(ds(C.GIAI_DOAN, locDsCon_(goc, 'GIAI_DOAN')));
  [
    ['MEDIUM', C.CHANNEL, C.MEDIUM],
    ['NHOM_CON', C.GIAI_DOAN, C.NHOM_CON],
  ].forEach(function (x) {
    var nho = {};
    cot(x[2]).setDataValidations(
      cot(x[1])
        .getValues()
        .map(function (v) {
          var cha = String(v[0]);
          if (!cha) return [null];
          if (!(cha in nho)) nho[cha] = luatDs_(locDsCon_(goc, x[0], cha));
          return [nho[cha]];
        }),
    );
  });
}
/** Tháng, Năm (số) của ô ngày; không đọc được thì trống. */
function thangNam_(v) {
  var t = thangCuaNgay_(v);
  return t ? [Number(t.slice(5)), Number(t.slice(0, 4))] : ['', ''];
}
/** Tính lại Tháng, Năm theo Ngày nhận cho n dòng từ dòng r. Khách cũ thiếu ngày: lấy tháng trong mã lead chuyển đổi (CU-T12-2026-…). */
function ghiThangNam_(sh, r, n) {
  var C = HMT.COT;
  if (n < 1) return;
  sh.getRange(r, C.THANG, n, 2).setValues(
    sh
      .getRange(r, 1, n, HMT.SO_COT)
      .getValues()
      .map(function (d) {
        var x = thangNam_(d[C.NGAY - 1]),
          m = x[0] ? null : /^CU-T(\d{1,2})-(\d{4})-/.exec(String(d[C.MA - 1]));
        return m ? [Number(m[1]), Number(m[2])] : x;
      }),
  );
}
/** Source của Channel (mỗi Channel thuộc đúng một Source trong DANH_MUC). */
function sourceCua_(channel) {
  var x =
    channel &&
    docDanhMuc_().filter(function (r) {
      return r[0] === 'CHANNEL' && r[1] === String(channel);
    })[0];
  return x ? x[2] : '';
}
/** Tính lại Source theo Channel cho n dòng từ dòng r. */
function ghiSource_(sh, r, n) {
  if (n < 1) return;
  var nho = {};
  sh.getRange(r, HMT.COT.SOURCE, n, 1).setValues(
    sh
      .getRange(r, HMT.COT.CHANNEL, n, 1)
      .getValues()
      .map(function (v) {
        var c = String(v[0]);
        if (!(c in nho)) nho[c] = sourceCua_(c);
        return [nho[c]];
      }),
  );
}
/** Tab đang ở khuôn 15 hoặc 17 cột: chèn thêm cột Tháng, Năm, Source (dữ liệu các cột khác nằm yên). */
function themCotMoi_(sh) {
  if (!sh) return;
  var C = HMT.COT,
    la = function (c) {
      return String(sh.getRange(1, c).getValue()) === 'Channel';
    };
  if (!la(C.THANG) && !la(C.SOURCE)) return;
  if (sh.getFilter()) sh.getFilter().remove();
  sh.showColumns(1, sh.getMaxColumns());
  if (la(C.THANG)) sh.insertColumnsAfter(C.NGAY, 2);
  if (la(C.SOURCE)) sh.insertColumnsAfter(C.NAM, 1);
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
  sh.getRange(d, C.SOURCE, n, C.MA - C.SOURCE + 1).setNumberFormat('@');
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
  ganDsVung_(sh, d, n, goc, true);
  cot(C.SOURCE).setFontColor('#6b7280'); // máy tự điền theo Channel
  sh.getRange(d, C.THANG, n, 2)
    .setNumberFormat('0')
    .setHorizontalAlignment('center')
    .setFontColor('#6b7280'); // máy tự điền theo Ngày nhận
  // SĐT trùng trong tab hoặc sai dạng thì tô đỏ, thay cho cột «Cảnh báo».
  var S = chuCot_(C.SDT),
    G = chuCot_(C.GIAI_DOAN);
  sh.setConditionalFormatRules([
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=IF($' + S + '2="",FALSE,NOT(REGEXMATCH($' + S + '2&"","^0\\d{9}$")))')
      .setBackground('#fecaca')
      .setRanges([cot(C.SDT)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied(
        '=IF($' + S + '2="",FALSE,COUNTIF($' + S + '$2:$' + S + ',$' + S + '2)>1)',
      )
      .setBackground('#fde68a')
      .setRanges([cot(C.SDT)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=LEFT($' + G + '2,2)="L8"')
      .setBackground('#dcfce7')
      .setRanges([cot(C.GIAI_DOAN)])
      .build(),
    SpreadsheetApp.newConditionalFormatRule()
      .whenFormulaSatisfied('=LEFT($' + G + '2,2)="L3"')
      .setFontColor('#9ca3af')
      .setRanges([cot(C.GIAI_DOAN)])
      .build(),
  ]);
  cot(C.GHI_CHU).setVerticalAlignment('top'); // ghi chú nhiều dòng: dòng mới nhất nằm trên cùng, luôn thấy
  HMT.COT_AN.forEach(function (c) {
    sh.hideColumns(c);
  });
  if (!sh.getFilter()) sh.getRange(1, 1, sh.getMaxRows(), HMT.SO_COT).createFilter(); // nút lọc ở tiêu đề: tìm theo Tháng, Năm, Phụ trách…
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
    themCotMoi_(sh);
    dungKhuon_(ss, sh);
    dem++;
    ghiSource_(sh, HMT.DONG_DAU, sh.getLastRow() - HMT.DONG_DAU + 1);
  });
  dsTabTay_(dsCoSo_()).forEach(function (cs) {
    var h = ss.getSheetByName(htTenTab_(cs));
    if (h) {
      htDungTab_(h, cs);
      dem++;
    }
  });
  capNhatBaoCao();
  console.log('Đã cập nhật ' + dem + ' tab');
  ss.toast('Đã cập nhật ' + dem + ' tab.', 'HMT', 6);
}
function taoTabCoSo() {
  chiQuanTri_();
  xoaNho_();
  var ss = SpreadsheetApp.getActive(),
    moi = [];
  dsTabMoi_(dsCoSo_()).forEach(function (t) {
    if (ss.getSheetByName(t)) return;
    dungKhuon_(ss, ss.insertSheet(t, ss.getNumSheets()), true);
    moi.push(t);
  });
  dsTabMoi_(dsCoSo_()).forEach(function (cs) {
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
  var tn = thangNam_(o[C.NGAY - 1]);
  o[C.THANG - 1] = tn[0];
  o[C.NAM - 1] = tn[1];
  o[C.SOURCE - 1] = sourceCua_(o[C.CHANNEL - 1]);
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

// ---------- Tách khách cũ ra tab riêng (28/12/2026; chạy lại được) ----------
/**
 * «CS1» → «CS1 2026», «Hẹn test CS1» → «Hẹn test CS1 2026» (đổi tên, dữ liệu nằm yên), thêm cột Tháng, Năm; rồi tạo «CS1», «Hẹn test CS1» trống cho khách 2027.
 */
function tachNamCu() {
  chiQuanTri_();
  xoaNho_();
  var ss = SpreadsheetApp.getActive(),
    kq = [],
    ds = dsTabMoi_(dsCoSo_());
  ds.forEach(function (c) {
    var cu = c + ' ' + HMT.NAM_CU,
      sh = ss.getSheetByName(c),
      h = ss.getSheetByName(htTenTab_(c));
    if (sh && !ss.getSheetByName(cu)) {
      sh.setName(cu);
      if (h && !ss.getSheetByName(htTenTab_(cu))) h.setName(htTenTab_(cu));
    }
    sh = ss.getSheetByName(cu);
    if (!sh) return;
    if (laKhuonCu_(sh))
      throw new Error('Tab «' + cu + '» còn khuôn 29 cột. Chạy chuyenKhuonGon trước.');
    themCotMoi_(sh);
    dungKhuon_(ss, sh);
    ghiThangNam_(sh, HMT.DONG_DAU, sh.getLastRow() - HMT.DONG_DAU + 1);
    ghiSource_(sh, HMT.DONG_DAU, sh.getLastRow() - HMT.DONG_DAU + 1);
    htTab_(ss, cu);
    kq.push(cu);
  });
  var mau = ss.getSheetByName(HMT.MAU);
  if (mau) {
    themCotMoi_(mau);
    dungKhuon_(ss, mau);
  }
  ds.forEach(function (c) {
    if (!ss.getSheetByName(c))
      dungKhuon_(ss, ss.insertSheet(c, ss.getSheetByName(HMT.BAO_CAO) ? 1 : 0), true);
    htTab_(ss, c);
  });
  capNhatBaoCao();
  console.log('Đã tách: ' + kq.join(', '));
}

// ---------- Báo cáo ----------
/** Một tab nhập tay → 29 cột cũ. Source tra theo Channel, Cơ sở = tên tab, Tháng theo Ngày nhận, Cảnh báo tính lại. */
function gopTab_(ten) {
  var t = "'" + ten.replace(/'/g, "''") + "'!",
    d = HMT.DONG_DAU,
    c = function (i) {
      return 'CHOOSECOLS(t,' + (i - 1) + ')';
    },
    C = HMT.COT,
    S = chuCot_(C.SDT),
    M = chuCot_(C.MA); // lấy từ cột B: tick ở cột A không làm báo cáo tính lại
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
    'IF(e="","' + coSoTab_(ten) + '","")',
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
    ':' +
    chuCot_(HMT.SO_COT) +
    ',(' +
    t +
    S +
    d +
    ':' +
    S +
    '<>"")+(' +
    t +
    M +
    d +
    ':' +
    M +
    '<>"")),e,IF(' +
    c(C.MA) +
    '="","",""),dem,QUERY(' +
    t +
    S +
    d +
    ':' +
    S +
    ',"select ' +
    S +
    ',count(' +
    S +
    ') where ' +
    S +
    ' is not null group by ' +
    S +
    ' label count(' +
    S +
    ") ''\",0),HSTACK(" +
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
    'C3="",CHOOSECOLS(s,1)=CHOOSECOLS(s,1),LEFT(CHOOSECOLS(s,27),LEN(' +
    bc +
    'C3))=' +
    bc +
    'C3&""),IF(OR(' +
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
    // Dán đè cả danh sách chọn của ô: gắn lại danh sách và tính Tháng, Năm cho đúng các dòng vừa dán.
    var r1 = Math.max(r, HMT.DONG_DAU),
      n = r + o.getNumRows() - r1,
      c2 = c + o.getNumColumns() - 1;
    if (n < 1 || n > 500 || !laTabTay_(ten, dsCoSo_())) return;
    if (c <= C.NAM && c2 >= C.NGAY) ghiThangNam_(sh, r1, n);
    if (c <= C.CHANNEL && c2 >= C.SOURCE) ghiSource_(sh, r1, n);
    if (c <= C.NHOM_CON && c2 >= C.CHANNEL) ganDsVung_(sh, r1, n, docDanhMuc_(), false);
    return;
  }
  if (r < HMT.DONG_DAU) return;
  if (c === C.MA) {
    var k = boNho_();
    if (k) k.remove('MA');
    return;
  } // gõ tay mã lead: bỏ số mã đang nhớ
  if (
    [C.TICK, C.NGAY, C.THANG, C.NAM, C.SOURCE, C.CHANNEL, C.GIAI_DOAN, C.SDT, C.GHI_CHU].indexOf(
      c,
    ) < 0 ||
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
  } else if (c === C.NGAY || c === C.THANG || c === C.NAM) {
    // Tháng, Năm luôn theo Ngày nhận
    var tn = thangNam_(d[C.NGAY - 1]);
    if (d[C.THANG - 1] !== tn[0] || d[C.NAM - 1] !== tn[1])
      sh.getRange(r, C.THANG, 1, 2).setValues([tn]);
    if (tn[1] && tn[1] <= Number(HMT.NAM_CU) && ten === coSoTab_(ten) && ten !== HMT.MAU)
      ss.toast(
        'Khách nhận năm ' + tn[1] + ' thì ghi ở tab «' + ten + ' ' + HMT.NAM_CU + '».',
        'HMT',
        8,
      );
  } else if (c === C.GHI_CHU) {
    var g = ghiChuGio_(
      e.oldValue,
      v,
      Utilities.formatDate(new Date(), ss.getSpreadsheetTimeZone(), 'dd/MM/yy HH:mm'),
    );
    if (g !== String(v)) o.setValue(g);
  } else if (c === C.SOURCE) {
    // Source luôn theo Channel
    var sr = sourceCua_(d[C.CHANNEL - 1]);
    if (String(v) !== sr) {
      o.setValue(sr);
      if (v !== '' && !sr) ss.toast('Chọn Channel, Source sẽ tự điền.', 'HMT', 6);
    }
  } else if (c === C.CHANNEL) {
    sh.getRange(r, C.SOURCE).setValue(sourceCua_(v));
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
      if (d[C.NGAY - 1] === '')
        sh.getRange(r, C.NGAY, 1, 3).setValues([[ngay].concat(thangNam_(ngay))]);
      sh.getRange(r, C.MA).setValue(ma);
      SpreadsheetApp.flush();
    } finally {
      if (co) khoa.releaseLock();
    }
  }
}
