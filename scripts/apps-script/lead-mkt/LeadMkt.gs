/**
 * HMT · Lead MKT 2027 (khuôn file theo dõi lead marketing, Q-92 / Q-94 anh chốt 21/12/2026).
 * Bản dựng thử trên file «THU_TEMPLATE_LEAD_MKT» (dữ liệu GIẢ). Nguồn chính: scripts/apps-script/lead-mkt/LeadMkt.gs (việc 15.3),
 * cách cài ở README.md cùng thư mục. Sửa ở repo rồi dán lại vào file, không sửa thẳng trên file.
 *
 * Tab trong file:
 *  - «MẪU Lead MKT (chuẩn)»: khuôn 26 cột, mọi tab tháng nhân bản từ đây.
 *  - «Lead MKT Tmm-yyyy»: CS1, CS2, ONLINE, CS5 nhập tay.
 *  - «Lead MKT Tmm-yyyy · CS4 (tự động)»: CS4 không nhập tay; script đọc hệ thống mỗi giờ và ghi đè (CHƯA NỐI, xem dongBoCs4).
 *  - «Báo cáo tháng»: gộp 2 tab của tháng ở ô C3 (qua tab ẩn _GOP), thẻ số, bảng, biểu đồ.
 *  - «DANH_MUC»: bảng gốc (loai, ten, cha, ma, dang_dung) + cột danh sách H:O (công thức FILTER).
 *
 * Luật: không dùng alert/confirm/prompt (chỉ toast). Không ghi số nghiệp vụ cứng: danh mục đọc từ tab DANH_MUC.
 * Simple trigger onOpen/onEdit chạy KHÔNG cần cấp quyền; các mục menu cần chủ file cấp quyền một lần.
 */

var HMT = {
  MAU: 'MẪU Lead MKT (chuẩn)',
  DM: 'DANH_MUC',
  BAO_CAO: 'Báo cáo tháng',
  TIEN_TO: 'Lead MKT ',
  HAU_TO_CS4: ' · CS4 (tự động)',
  DONG_DAU: 3, // dòng dữ liệu đầu (dòng 1 nhóm cột, dòng 2 tiêu đề)
  COT: { MA: 1, SOURCE: 4, CHANNEL: 5, MEDIUM: 6, SDT: 9, GIAI_DOAN: 17, NHOM_CON: 18 },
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
};

function onOpen() {
  SpreadsheetApp.getUi()
    .createMenu('HMT')
    .addItem('Tạo tab tháng mới', 'taoTabThangMoi')
    .addItem('Cập nhật danh mục', 'capNhatDanhMuc')
    .addSeparator()
    .addItem('Đồng bộ tab CS4 (chưa nối hệ thống)', 'dongBoCs4')
    .addToUi();
}

/** Tên tab tháng: «Lead MKT T01-2027». Trả {thang, nam} hoặc null. */
function docThang_(ten) {
  var m = /^Lead MKT T(\d{2})-(\d{4})$/.exec(ten);
  return m ? { thang: Number(m[1]), nam: Number(m[2]) } : null;
}

/** Tháng kế tiếp tháng mới nhất đang có; chưa có tháng nào thì lấy tháng của ngày hom. Trả {thang, nam}. */
function thangKe_(moiNhat, hom) {
  if (!moiNhat) return { thang: hom.getMonth() + 1, nam: hom.getFullYear() };
  return {
    thang: (moiNhat.thang % 12) + 1,
    nam: moiNhat.thang === 12 ? moiNhat.nam + 1 : moiNhat.nam,
  };
}

/** Mã tháng trong tên tab: «T01-2027». */
function maThang_(t) {
  return 'T' + ('0' + t.thang).slice(-2) + '-' + t.nam;
}

function laTabLead_(ten) {
  return ten === HMT.MAU || /^Lead MKT T\d{2}-\d{4}( · CS4 \(tự động\))?$/.test(ten);
}

/** Tạo cặp tab cho tháng kế tiếp tháng mới nhất đang có (không hỏi, không ghi đè tab đã có). */
function taoTabThangMoi() {
  var ss = SpreadsheetApp.getActive();
  var moiNhat = null;
  ss.getSheets().forEach(function (sh) {
    var t = docThang_(sh.getName());
    if (t && (!moiNhat || t.nam * 12 + t.thang > moiNhat.nam * 12 + moiNhat.thang)) moiNhat = t;
  });
  var ma = maThang_(thangKe_(moiNhat, new Date()));
  var tenTay = HMT.TIEN_TO + ma;
  var tenCs4 = tenTay + HMT.HAU_TO_CS4;
  if (ss.getSheetByName(tenTay) || ss.getSheetByName(tenCs4)) {
    ss.toast('Tab của tháng ' + ma + ' đã có, không tạo lại.', 'HMT', 6);
    return;
  }
  var mau = ss.getSheetByName(HMT.MAU);
  if (!mau) {
    ss.toast('Không thấy tab «' + HMT.MAU + '».', 'HMT', 8);
    return;
  }
  var tay = mau.copyTo(ss).setName(tenTay);
  var cs4 = mau.copyTo(ss).setName(tenCs4);
  [tay, cs4].forEach(function (sh) {
    sh.getRange(
      HMT.DONG_DAU,
      1,
      Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1),
      25,
    ).clearContent();
  });
  cs4.getRange('A1').setValue('TỰ ĐỘNG');
  var p = cs4
    .protect()
    .setDescription('Tab CS4 tự động: script đọc hệ thống mỗi giờ và ghi đè. Không sửa tay.');
  p.removeEditors(p.getEditors());
  // Thứ tự: ngay sau tab Báo cáo và tab mẫu.
  ss.setActiveSheet(cs4);
  ss.moveActiveSheet(3);
  ss.setActiveSheet(tay);
  ss.moveActiveSheet(3);
  var bc = ss.getSheetByName(HMT.BAO_CAO);
  if (bc) bc.getRange('C3').setValue(ma);
  ss.toast(
    'Đã tạo «' + tenTay + '» và «' + tenCs4 + '». Báo cáo chuyển sang tháng ' + ma + '.',
    'HMT',
    8,
  );
}

/** Gắn lại danh sách chọn cho mọi tab lead theo cột danh sách của DANH_MUC (sau khi sửa bảng gốc). */
function capNhatDanhMuc() {
  var ss = SpreadsheetApp.getActive();
  var dm = ss.getSheetByName(HMT.DM);
  if (!dm) {
    ss.toast('Không thấy tab DANH_MUC.', 'HMT', 8);
    return;
  }
  var gan = [
    [3, HMT.DS.CO_SO],
    [HMT.COT.SOURCE, HMT.DS.SOURCE],
    [HMT.COT.CHANNEL, HMT.DS.CHANNEL],
    [HMT.COT.MEDIUM, HMT.DS.MEDIUM],
    [11, HMT.DS.KHOI],
    [16, HMT.DS.NGUOI],
    [HMT.COT.GIAI_DOAN, HMT.DS.GIAI_DOAN],
    [HMT.COT.NHOM_CON, HMT.DS.NHOM_CON],
  ];
  var dem = 0;
  ss.getSheets().forEach(function (sh) {
    if (!laTabLead_(sh.getName()) || /CS4 \(tự động\)$/.test(sh.getName())) return;
    var n = Math.max(sh.getMaxRows() - HMT.DONG_DAU + 1, 1);
    gan.forEach(function (g) {
      var rule = SpreadsheetApp.newDataValidation()
        .requireValueInRange(dm.getRange(g[1] + '2:' + g[1] + '300'), true)
        .setAllowInvalid(false)
        .build();
      sh.getRange(HMT.DONG_DAU, g[0], n, 1).setDataValidation(rule);
    });
    dem++;
  });
  ss.toast('Đã gắn lại danh sách chọn cho ' + dem + ' tab.', 'HMT', 6);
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

/** Simple trigger: danh sách phụ thuộc (Source › Channel › Medium, Giai đoạn › Nhóm con) và mã lead tự điền. */
function onEdit(e) {
  if (!e || !e.range) return;
  var sh = e.range.getSheet();
  var ten = sh.getName();
  if (!laTabLead_(ten) || /CS4 \(tự động\)$/.test(ten)) return;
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
  } else if (c === HMT.COT.GIAI_DOAN) {
    sh.getRange(r, HMT.COT.NHOM_CON).clearContent();
    ganDsCon_(sh.getRange(r, HMT.COT.NHOM_CON), 'NHOM_CON', v);
  } else if (c === HMT.COT.SDT && v !== '' && sh.getRange(r, HMT.COT.MA).getValue() === '') {
    sh.getRange(r, HMT.COT.MA).setValue(maLeadMoi_(sh));
  }
}

/** Mã lead: MKT<yymm>-<số thứ tự 4 chữ số> theo tháng của tab, không trùng trong tab. */
function maLeadMoi_(sh) {
  var n = Math.max(sh.getLastRow() - HMT.DONG_DAU + 1, 1);
  var daCo = sh
    .getRange(HMT.DONG_DAU, HMT.COT.MA, n, 1)
    .getValues()
    .map(function (x) {
      return x[0];
    });
  return maTiepTheo_(sh.getName(), daCo);
}

/** Mã lead kế tiếp cho tab tên ten, biết các mã đã có trong cột Mã: số lớn nhất cùng tiền tố cộng 1 (lỗ hổng không lấp lại). */
function maTiepTheo_(ten, daCo) {
  var t = docThang_(ten);
  var tien = 'MKT' + (t ? String(t.nam).slice(-2) + ('0' + t.thang).slice(-2) : 'MAU') + '-';
  var lon = 0;
  daCo.forEach(function (x) {
    var s = String(x);
    if (s.indexOf(tien) === 0) lon = Math.max(lon, Number(s.slice(tien.length)) || 0);
  });
  return tien + ('000' + (lon + 1)).slice(-4);
}

/**
 * Tab CS4 tự động (Q-92): mỗi giờ đọc cơ hội CS4 của tháng từ hệ thống và ghi đè tab «Lead MKT Tmm-yyyy · CS4 (tự động)».
 * CHƯA NỐI: việc 15.4 (Code E). Cần chốt cách đọc (đề xuất: Edge Function chỉ đọc, trả đúng 25 cột khuôn này; khoá đặt ở Script Properties
 * của file thật do anh dán, không nằm trong mã; trigger giờ tạo bằng ScriptApp.newTrigger('dongBoCs4').timeBased().everyHours(1)).
 */
function dongBoCs4() {
  SpreadsheetApp.getActive().toast(
    'Đồng bộ CS4 chưa nối hệ thống. Tab CS4 trong file thử là dữ liệu giả.',
    'HMT',
    8,
  );
}
