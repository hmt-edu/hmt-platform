/**
 * HMT · Lead MKT 2027: đồng bộ tab «CS4 (tự động)» từ hệ thống (việc 15.4, Q-92; Q-115 22/12/2026: MỘT tab cho mọi tháng).
 * Đặt cạnh LeadMkt.gs trong cùng dự án Apps Script của file Sheet. File này định nghĩa dongBoCs4() (LeadMkt.gs chỉ gọi tên trong menu).
 *
 * Cách chạy: mỗi giờ (caiLichDongBoCs4() tạo lịch một lần) gọi Function sheet-export của hệ thống cho TỪNG tháng, từ tháng bắt đầu
 * đến tháng hiện tại (hệ thống trả mỗi lần một tháng, đúng 26 cột của khuôn), gộp lại, thêm 3 cột Tháng · Cần xem · Nguồn dòng,
 * xoá phần dữ liệu cũ của tab rồi ghi đè. Một tháng lỗi thì không ghi gì, giữ dữ liệu cũ.
 * Tab «CS4 (tự động)» có khuôn RIÊNG 29 cột (dungTabCs4_), dữ liệu từ dòng 3; chưa có tab thì tự tạo. Không nhân bản tab mẫu (15 cột),
 * không có ô tick, không có công thức Cảnh báo: công thức _GOP của LeadMkt.gs đọc thẳng A3:AC của tab này.
 * Khoá: Script Properties của file thật (Tiện ích mở rộng › Apps Script › Cài đặt dự án › Thuộc tính tập lệnh), do anh Trường dán:
 *   SHEET_EXPORT_URL      địa chỉ Function sheet-export của môi trường
 *   SHEET_EXPORT_TOKEN    khoá riêng, trùng secret SHEET_EXPORT_TOKEN của Function (không nằm trong mã, không gửi qua thư)
 *   SHEET_EXPORT_CO_SO    mã cơ sở (bỏ trống = CS4; hệ thống chỉ cho các cơ sở trong tham số sheet_export_branches)
 *   SHEET_EXPORT_TU_THANG tháng lead sớm nhất cần lấy (yyyy-mm, ví dụ tháng của lead cũ sớm nhất đã nạp). Bắt buộc.
 * Không dùng alert/confirm/prompt: chỉ toast.
 */

var DONG_BO = {
  HEADER: 'x-sheet-export-token',
  SO_COT: 26, // hệ thống trả 26 cột của khuôn (mig 920, app.sheet_lead_row)
  DONG_DAU: 3, // dòng dữ liệu đầu (dòng 1 ghi chú, dòng 2 tiêu đề), trùng HMT.DONG_DAU_TU_DONG của LeadMkt.gs
  HAU_TO: ' (tự động)',
  NGUON_DONG: 'hệ thống',
  MUI_GIO: 'Asia/Ho_Chi_Minh',
  SO_COT_TAB: 29, // 26 cột hệ thống + Tháng + Cần xem + Nguồn dòng; công thức _GOP của LeadMkt.gs đọc A3:AC
  // Tiêu đề 29 cột, đúng thứ tự cột của app.sheet_lead_row (mig 920) và ba cột thêm.
  TIEU_DE: [
    'Mã lead',
    'Ngày giờ nhận',
    'Cơ sở',
    'Source',
    'Channel',
    'Medium',
    'Campaign',
    'Họ tên PH',
    'SĐT PH',
    'Họ tên HS',
    'Khối',
    'Năm sinh HS',
    'Trường',
    'Phường/xã',
    'Nhu cầu',
    'Người phụ trách',
    'Giai đoạn',
    'Nhóm con / Lý do',
    'Liên hệ lần 1',
    'Liên hệ lần 2',
    'Liên hệ lần 3',
    'Ngày hẹn test',
    'Ngày test',
    'Ngày chốt',
    'Ghi chú',
    'Cảnh báo',
    'Tháng',
    'Cần xem',
    'Nguồn dòng',
  ],
  GHI_CHU_TAB:
    'Tab tự động: hệ thống ghi đè mỗi giờ (menu Quản trị › Đồng bộ tab CS4). Không nhập tay ở tab này.',
};

/**
 * Dựng khuôn RIÊNG của tab tự động (khuôn gọn 28/12: tab mẫu chỉ còn 15 cột, không nhân bản mẫu nữa): đúng 29 cột, dòng 1 ghi chú,
 * dòng 2 tiêu đề, cố định 2 dòng đầu. Gỡ mọi danh sách chọn, ô tick, định dạng có điều kiện còn sót của tab nhân bản từ mẫu cũ,
 * nên ghi giá trị của hệ thống không bị kiểm dữ liệu chặn. Chạy mỗi lần đồng bộ, không đổi dữ liệu.
 */
function dungTabCs4_(sh) {
  var n = DONG_BO.SO_COT_TAB;
  var co = sh.getMaxColumns();
  if (co < n) sh.insertColumnsAfter(co, n - co);
  if (co > n) sh.deleteColumns(n + 1, co - n);
  var tat = sh.getRange(1, 1, sh.getMaxRows(), n);
  tat.clearDataValidations();
  sh.setConditionalFormatRules([]);
  sh.getRange(1, 1, 1, n).breakApart().clearContent();
  sh.getRange(1, 1).setValue(DONG_BO.GHI_CHU_TAB);
  sh.getRange(2, 1, 1, n).setValues([DONG_BO.TIEU_DE]).setFontWeight('bold');
  sh.setFrozenRows(2);
}

/** Tháng hiện tại giờ Việt Nam: 'yyyy-MM'. */
function thangNay_(hom) {
  return (
    Utilities.formatDate(hom, DONG_BO.MUI_GIO, 'yyyy') +
    '-' +
    Utilities.formatDate(hom, DONG_BO.MUI_GIO, 'MM')
  );
}

/** Các tháng 'yyyy-mm' từ tuThang đến denThang (gồm cả hai). Sai dạng hoặc tuThang sau denThang thì trả []. */
function dsThang_(tuThang, denThang) {
  var a = /^(\d{4})-(\d{2})$/.exec(String(tuThang || '').trim());
  var b = /^(\d{4})-(\d{2})$/.exec(denThang);
  if (!a || !b || +a[2] < 1 || +a[2] > 12) return [];
  var out = [];
  var y = +a[1];
  var m = +a[2];
  while (y * 12 + m <= +b[1] * 12 + +b[2]) {
    out.push(y + '-' + ('0' + m).slice(-2));
    m++;
    if (m > 12) {
      m = 1;
      y++;
    }
  }
  return out;
}

/** Dòng nhận về → mảng đủ 26 ô, ô trống là ''. Dòng sai số cột thì báo lỗi (khuôn hệ thống và Sheet lệch nhau). */
function chuanHoaDong_(rows) {
  return rows.map(function (r, i) {
    if (!Array.isArray(r) || r.length !== DONG_BO.SO_COT) {
      throw new Error(
        'Dòng ' +
          (i + 1) +
          ' không đủ ' +
          DONG_BO.SO_COT +
          ' cột: khuôn hệ thống và Sheet lệch nhau.',
      );
    }
    return r.map(function (v) {
      return v === null || v === undefined ? '' : v;
    });
  });
}

/** Đọc một phản hồi; lỗi thì trả { loi }. */
function docPhanHoi_(res) {
  var body = {};
  try {
    body = JSON.parse(res.getContentText());
  } catch (e) {
    body = {};
  }
  if (res.getResponseCode() !== 200 || body.error || !Array.isArray(body.rows)) {
    return {
      loi: body.error && body.error.message ? body.error.message : 'Hệ thống chưa trả dữ liệu.',
    };
  }
  return { rows: body.rows };
}

function dongBoCs4() {
  var ss = SpreadsheetApp.getActive();
  var props = PropertiesService.getScriptProperties();
  var url = props.getProperty('SHEET_EXPORT_URL');
  var khoa = props.getProperty('SHEET_EXPORT_TOKEN');
  var coSo = props.getProperty('SHEET_EXPORT_CO_SO') || 'CS4';
  if (!url || !khoa) {
    ss.toast('Chưa cài địa chỉ hoặc khoá đồng bộ (Thuộc tính tập lệnh). Chưa đồng bộ.', 'HMT', 8);
    return;
  }
  var thang = dsThang_(props.getProperty('SHEET_EXPORT_TU_THANG'), thangNay_(new Date()));
  if (thang.length === 0) {
    ss.toast('Chưa cài tháng bắt đầu SHEET_EXPORT_TU_THANG (yyyy-mm). Chưa đồng bộ.', 'HMT', 8);
    return;
  }
  var tab = coSo + DONG_BO.HAU_TO;
  var res = UrlFetchApp.fetchAll(
    thang.map(function (t) {
      return {
        url: url,
        method: 'post',
        contentType: 'application/json',
        headers: { 'x-sheet-export-token': khoa },
        payload: JSON.stringify({ co_so: coSo, thang: t }),
        muteHttpExceptions: true,
      };
    }),
  );
  var dong = [];
  for (var i = 0; i < res.length; i++) {
    var p = docPhanHoi_(res[i]);
    if (p.loi) {
      ss.toast('Chưa đồng bộ được (tháng ' + thang[i] + '): ' + p.loi, 'HMT', 10);
      return;
    }
    chuanHoaDong_(p.rows).forEach(function (r) {
      dong.push(r.concat([thang[i], '', DONG_BO.NGUON_DONG]));
    });
  }
  // Chỉ sau khi mọi tháng trả đủ mới đụng tab: chưa có thì tạo (cuối file), có rồi thì dựng lại khuôn riêng.
  var sh = ss.getSheetByName(tab) || ss.insertSheet(tab, ss.getNumSheets());
  dungTabCs4_(sh);
  // Ghi đè: xoá chữ phần dữ liệu cũ, rồi ghi cả 29 cột từ dòng đầu một lần. Cột Tháng giữ dạng chữ (yyyy-mm).
  var cu = Math.max(sh.getLastRow() - DONG_BO.DONG_DAU + 1, 0);
  if (cu > 0) sh.getRange(DONG_BO.DONG_DAU, 1, cu, DONG_BO.SO_COT_TAB).clearContent();
  if (dong.length > 0) {
    sh.getRange(DONG_BO.DONG_DAU, DONG_BO.SO_COT + 1, dong.length, 1).setNumberFormat('@');
    sh.getRange(DONG_BO.DONG_DAU, 1, dong.length, DONG_BO.SO_COT_TAB).setValues(dong);
  }
  // LeadMkt.gs nhớ danh mục và số mã lead cuối (CacheService): tab tự động vừa đổi thì bỏ nhớ, lần cấp mã sau đọc lại cả file.
  if (typeof xoaNho_ === 'function') xoaNho_();
  ss.toast(
    'Đã đồng bộ ' +
      dong.length +
      ' lead ' +
      coSo +
      ' (' +
      thang[0] +
      ' đến ' +
      thang[thang.length - 1] +
      ').',
    'HMT',
    6,
  );
}

/** Tạo lịch chạy dongBoCs4 mỗi giờ (chạy tay một lần; đã có lịch thì không tạo thêm). */
function caiLichDongBoCs4() {
  var co = ScriptApp.getProjectTriggers().some(function (tr) {
    return tr.getHandlerFunction() === 'dongBoCs4';
  });
  if (!co) ScriptApp.newTrigger('dongBoCs4').timeBased().everyHours(1).create();
  SpreadsheetApp.getActive().toast(
    co ? 'Lịch đồng bộ CS4 đã có.' : 'Đã đặt lịch đồng bộ CS4 mỗi giờ.',
    'HMT',
    6,
  );
}
