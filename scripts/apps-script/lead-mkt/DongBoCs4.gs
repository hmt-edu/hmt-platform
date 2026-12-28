/**
 * HMT · Lead MKT 2027: đồng bộ tab «CS4 (tự động)» từ hệ thống (việc 15.4, Q-92; Q-115 22/12/2026: MỘT tab cho mọi tháng).
 * Đặt cạnh LeadMkt.gs trong cùng dự án Apps Script của file Sheet. File này định nghĩa dongBoCs4() (LeadMkt.gs chỉ gọi tên trong menu).
 *
 * Cách chạy: mỗi giờ (caiLichDongBoCs4() tạo lịch một lần) gọi Function sheet-export của hệ thống cho TỪNG tháng, từ tháng bắt đầu
 * đến tháng hiện tại (hệ thống trả mỗi lần một tháng, đúng 26 cột của khuôn), gộp lại, thêm 3 cột Tháng · Cần xem · Nguồn dòng,
 * xoá phần dữ liệu cũ của tab (giữ dòng tiêu đề, định dạng) rồi ghi đè. Một tháng lỗi thì không ghi gì, giữ dữ liệu cũ.
 * Khoá: Script Properties của file thật (Tiện ích mở rộng › Apps Script › Cài đặt dự án › Thuộc tính tập lệnh), do anh Trường dán:
 *   SHEET_EXPORT_URL      địa chỉ Function sheet-export của môi trường
 *   SHEET_EXPORT_TOKEN    khoá riêng, trùng secret SHEET_EXPORT_TOKEN của Function (không nằm trong mã, không gửi qua thư)
 *   SHEET_EXPORT_CO_SO    mã cơ sở (bỏ trống = CS4; hệ thống chỉ cho các cơ sở trong tham số sheet_export_branches)
 *   SHEET_EXPORT_TU_THANG tháng lead sớm nhất cần lấy (yyyy-mm, ví dụ tháng của lead cũ sớm nhất đã nạp). Bắt buộc.
 * Không dùng alert/confirm/prompt: chỉ toast.
 */

var DONG_BO = {
  HEADER: 'x-sheet-export-token',
  SO_COT: 26, // hệ thống trả 26 cột của khuôn
  DONG_DAU: 3, // dòng dữ liệu đầu (dòng 1 nhóm cột, dòng 2 tiêu đề), trùng HMT.DONG_DAU
  HAU_TO: ' (tự động)',
  NGUON_DONG: 'hệ thống',
  MUI_GIO: 'Asia/Ho_Chi_Minh',
  SO_COT_TAB: 29, // 26 cột hệ thống + Tháng + Cần xem + Nguồn dòng
  // Cột «Cảnh báo» (Z): hệ thống trả trống (Sheet tự tính), tab có công thức mảng ở Z3. Không ghi, không xoá cột này.
  COT_CANH_BAO: 26,
  // Cột G «Hẹn test» (ô tick của LeadMkt.gs, chỗ cột Campaign cũ; tab tự động nhân bản từ tab mẫu nên có luật ô tick): không ghi,
  // không xoá, để chữ Campaign của hệ thống không thành ô tick sai. CS4 hẹn test trên hệ thống, không dùng ô tick này.
  COT_TICK: 7,
};

/**
 * Các đoạn cột liên tiếp [cột đầu, số cột] của 1..soCot, bỏ cột boQua (một số hoặc mảng số).
 * Ví dụ (29, 26) → [[1, 25], [27, 3]]; (29, [7, 26]) → [[1, 6], [8, 18], [27, 3]].
 */
function doanCotDb_(soCot, boQua) {
  var bo = [].concat(boQua);
  var out = [];
  var dau = 1;
  for (var c = 1; c <= soCot + 1; c++) {
    if (bo.indexOf(c) >= 0 || c === soCot + 1) {
      if (c > dau) out.push([dau, c - dau]);
      dau = c + 1;
    }
  }
  return out;
}

/**
 * Ghi một khối ô không bị kiểm dữ liệu chặn (tab nhân bản từ tab mẫu có kiểm dữ liệu CHẶN: ghi giá trị sai sẽ ném lỗi, dừng giữa chừng):
 * cất luật kiểm, gỡ, ghi, gắn lại đúng luật cũ.
 */
function ghiVungDb_(o, v) {
  var kiem = o.getDataValidations();
  o.clearDataValidations();
  o.setValues(v);
  o.setDataValidations(kiem);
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
  var sh = ss.getSheetByName(tab);
  if (!sh) {
    ss.toast('Chưa có tab «' + tab + '». Chạy HMT › Tạo tab cơ sở trước.', 'HMT', 8);
    return;
  }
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
  // Tab thiếu cột (nhân bản từ tab mẫu cũ 26 cột) thì thêm cột cho đủ.
  var co = sh.getMaxColumns();
  if (co < DONG_BO.SO_COT_TAB) sh.insertColumnsAfter(co, DONG_BO.SO_COT_TAB - co);
  var doan = doanCotDb_(DONG_BO.SO_COT_TAB, [DONG_BO.COT_TICK, DONG_BO.COT_CANH_BAO]);
  // Ghi đè: xoá chữ phần dữ liệu cũ (giữ định dạng, giữ cột Cảnh báo), rồi ghi dòng mới từ dòng đầu. Cột Tháng giữ dạng chữ.
  var cu = Math.max(sh.getLastRow() - DONG_BO.DONG_DAU + 1, 0);
  if (cu > 0) {
    doan.forEach(function (d) {
      sh.getRange(DONG_BO.DONG_DAU, d[0], cu, d[1]).clearContent();
    });
  }
  if (dong.length > 0) {
    sh.getRange(DONG_BO.DONG_DAU, DONG_BO.SO_COT + 1, dong.length, 1).setNumberFormat('@');
    doan.forEach(function (d) {
      ghiVungDb_(
        sh.getRange(DONG_BO.DONG_DAU, d[0], dong.length, d[1]),
        dong.map(function (r) {
          return r.slice(d[0] - 1, d[0] - 1 + d[1]);
        }),
      );
    });
  }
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
