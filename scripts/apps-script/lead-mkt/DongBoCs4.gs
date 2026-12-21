/**
 * HMT · Lead MKT 2027: đồng bộ tab «Lead MKT Tmm-yyyy · CS4 (tự động)» từ hệ thống (việc 15.4, Q-92).
 * Đặt cạnh LeadMkt.gs (15.3) trong cùng dự án Apps Script của file Sheet. File này định nghĩa dongBoCs4();
 * bản giữ chỗ dongBoCs4() trong LeadMkt.gs phải bỏ khi dán file này (Apps Script lấy hàm khai báo sau cùng).
 *
 * Cách chạy: mỗi giờ (caiLichDongBoCs4() tạo lịch một lần) gọi Function sheet-export của hệ thống, nhận đúng 26 cột của khuôn,
 * xoá phần dữ liệu cũ của tab tháng này (giữ dòng tiêu đề, danh sách chọn, định dạng) rồi ghi đè.
 * Khoá: Script Properties của file thật (Tiện ích mở rộng › Apps Script › Cài đặt dự án › Thuộc tính tập lệnh), do anh Trường dán:
 *   SHEET_EXPORT_URL   địa chỉ Function sheet-export của môi trường
 *   SHEET_EXPORT_TOKEN khoá riêng, trùng secret SHEET_EXPORT_TOKEN của Function (không nằm trong mã, không gửi qua thư)
 *   SHEET_EXPORT_CO_SO mã cơ sở (bỏ trống = CS4; hệ thống chỉ cho các cơ sở trong tham số sheet_export_branches)
 * Không dùng alert/confirm/prompt: chỉ toast.
 */

var DONG_BO = {
  HEADER: 'x-sheet-export-token',
  SO_COT: 26, // khuôn «MẪU Lead MKT (chuẩn)» có 26 cột
  DONG_DAU: 3, // dòng dữ liệu đầu (dòng 1 nhóm cột, dòng 2 tiêu đề), trùng HMT.DONG_DAU
  TIEN_TO: 'Lead MKT ',
  HAU_TO: ' · CS4 (tự động)',
  MUI_GIO: 'Asia/Ho_Chi_Minh',
};

/** Tháng hiện tại giờ Việt Nam: { thang: 'yyyy-MM', tab: 'Lead MKT Tmm-yyyy · CS4 (tự động)' }. */
function thangDongBo_(hom) {
  var y = Utilities.formatDate(hom, DONG_BO.MUI_GIO, 'yyyy');
  var m = Utilities.formatDate(hom, DONG_BO.MUI_GIO, 'MM');
  return { thang: y + '-' + m, tab: DONG_BO.TIEN_TO + 'T' + m + '-' + y + DONG_BO.HAU_TO };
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
  var t = thangDongBo_(new Date());
  var sh = ss.getSheetByName(t.tab);
  if (!sh) {
    ss.toast('Chưa có tab «' + t.tab + '». Chạy HMT › Tạo tab tháng mới trước.', 'HMT', 8);
    return;
  }
  var res = UrlFetchApp.fetch(url, {
    method: 'post',
    contentType: 'application/json',
    headers: { 'x-sheet-export-token': khoa },
    payload: JSON.stringify({ co_so: coSo, thang: t.thang }),
    muteHttpExceptions: true,
  });
  var body = {};
  try {
    body = JSON.parse(res.getContentText());
  } catch (e) {
    body = {};
  }
  if (res.getResponseCode() !== 200 || body.error || !Array.isArray(body.rows)) {
    var loi = body.error && body.error.message ? body.error.message : 'Hệ thống chưa trả dữ liệu.';
    ss.toast('Chưa đồng bộ được: ' + loi, 'HMT', 10);
    return;
  }
  var dong = chuanHoaDong_(body.rows);
  // Ghi đè: xoá chữ phần dữ liệu cũ (giữ danh sách chọn, định dạng), rồi ghi dòng mới từ dòng đầu.
  var cu = Math.max(sh.getLastRow() - DONG_BO.DONG_DAU + 1, 0);
  if (cu > 0) sh.getRange(DONG_BO.DONG_DAU, 1, cu, DONG_BO.SO_COT).clearContent();
  if (dong.length > 0)
    sh.getRange(DONG_BO.DONG_DAU, 1, dong.length, DONG_BO.SO_COT).setValues(dong);
  ss.toast('Đã đồng bộ ' + dong.length + ' lead ' + coSo + ' tháng ' + t.thang + '.', 'HMT', 6);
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
