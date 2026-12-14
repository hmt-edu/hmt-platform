/**
 * Menu và các việc chạy trên bảng tính chuẩn bị. Chỉ ĐỌC file nguồn; chỉ ghi vào bảng tính chuẩn bị và file xuất mới.
 * Không có nút «tạo bản ẩn danh» (chờ anh duyệt riêng).
 */

function onOpen() {
  SpreadsheetApp.getUi()
    .createMenu('HMT chuẩn bị nạp')
    .addItem('1. Tạo tab cấu hình (nếu chưa có)', 'taoCauHinh')
    .addItem('2. Soát khuôn nguồn và khuôn nạp', 'soatKhuon')
    .addItem('3. Gom và làm sạch', 'gomVaLamSach')
    .addItem('4. Xuất file nạp (bảng tính mới)', 'xuatFileNap')
    .addToUi();
}

/** Cột số (giờ, tiền, điểm, số buổi): để Sheet giữ dạng số; cột khác định dạng chữ để Sheet không tự đổi SĐT, mã, ngày. */
var COT_SO_ =
  /^(gio_|so_buoi|tong_so_buoi|thoi_luong|si_so|hoc_phi|cong_no|tien_|diem$|gia_tri$|don_vi_tien$|dong_tieu_de$|dong_du_lieu$|nguon_dong$)/;

/** Ghi bảng (dòng tiêu đề + dòng) vào một tab, xoá nội dung cũ. */
function ghiTab_(ss, ten, head, rows) {
  var sh = ss.getSheetByName(ten) || ss.insertSheet(ten);
  sh.clearContents();
  var data = [head].concat(rows);
  head.forEach(function (h, i) {
    if (!COT_SO_.test(h)) sh.getRange(1, i + 1, data.length, 1).setNumberFormat('@');
  });
  sh.getRange(1, 1, data.length, head.length).setValues(
    data.map(function (r) {
      return head.map(function (_h, i) {
        return r[i] === undefined || r[i] === null ? '' : r[i];
      });
    }),
  );
  return sh;
}

/** Ghi các tab nạp (theo khuôn) và DOI_SOAT từ kết quả gom. */
function ghiTabNap_(ss, kq) {
  KHUON_NAP.forEach(function (k) {
    var cot = khuonTab_(k.tab).cot;
    ghiTab_(
      ss,
      k.tab,
      cot,
      kq.tab[k.tab].map(function (r) {
        return cot.map(function (c) {
          return r[c];
        });
      }),
    );
  });
  ghiTab_(ss, TAB.DOI_SOAT, ['co_so', 'chi_so', 'gia_tri', 'don_vi'], doiSoat_(kq));
  // Phase 1 (CS4): truy vết từng dòng nguồn và số liệu phụ; không nằm trong file nạp.
  if (kq.truyVet.length) {
    ghiTab_(ss, TAB.TRUY_VET, COT_TRUY_VET, kq.truyVet);
    ghiTab_(ss, TAB.DOI_SOAT_P1, ['co_so', 'chi_so', 'gia_tri'], doiSoatPhase1_(kq));
  }
}

function taoCauHinh() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var tao = [];
  if (!ss.getSheetByName(TAB.CO_SO)) {
    ghiTab_(
      ss,
      TAB.CO_SO,
      COT_CO_SO,
      ['CS1', 'CS2', 'CS3', 'CS4', 'CS5'].map(function (m) {
        return [m, '', 'Không', '', '', '', '', '', 1000, '', '', '', ''];
      }),
    );
    tao.push(TAB.CO_SO);
  }
  if (!ss.getSheetByName(TAB.COT)) {
    ghiTab_(
      ss,
      TAB.COT,
      COT_COT_NGUON,
      COT_NGUON_MAU.map(function (r) {
        var x = r.slice(0, 10);
        while (x.length < 10) x.push('');
        x.push(DONG_DU_LIEU_MAU[r[0]] || '');
        return x;
      }),
    );
    tao.push(TAB.COT);
  }
  if (!ss.getSheetByName(TAB.QUY_DOI)) {
    ghiTab_(ss, TAB.QUY_DOI, COT_QUY_DOI, QUY_DOI_MAU);
    tao.push(TAB.QUY_DOI);
  }
  SpreadsheetApp.getActive().toast(
    tao.length ? 'Đã tạo: ' + tao.join(', ') : 'Các tab cấu hình đã có, không ghi đè.',
    'HMT chuẩn bị nạp',
    8,
  );
}

/** Đọc mọi nguồn của các cơ sở đang bật. */
function docTatCa_(ss) {
  var coSo = docCoSo_(ss);
  var cot = docCotNguon_(ss);
  var nguon = {};
  var soat = cot.loi.map(function (l) {
    return ['', 'COT_NGUON', '', '', l];
  });
  coSo
    .filter(function (c) {
      return c.bat;
    })
    .forEach(function (c) {
      nguon[c.ma] = {};
      Object.keys(cot.nhom).forEach(function (n) {
        var r = docNhom_(c, cot.nhom[n]);
        nguon[c.ma][n] = r.rows;
        soat = soat.concat(r.soat);
      });
    });
  return { coSo: coSo, nguon: nguon, soat: soat };
}

/**
 * Soát khuôn: (1) file nguồn của từng cơ sở có đủ tab, tiêu đề cột; (2) khuôn nạp của script so với khuôn hệ thống
 * (tab KHUON_HE_THONG: anh dán tiêu đề file mẫu tải từ màn Nhập, mỗi dòng: tên tab, rồi các tên cột); (3) các tab nạp đang có
 * đúng tiêu đề.
 */
function soatKhuon() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var d = docTatCa_(ss);
  var out = d.soat.slice();
  if (
    !d.coSo.some(function (c) {
      return c.bat;
    })
  )
    out.push(['', TAB.CO_SO, '', '', 'Chưa bật cơ sở nào (cột bat = Có)']);
  out = out.concat(soatKhuonHeThong_(ss));
  ghiTab_(ss, TAB.SOAT, ['co_so', 'nhom_hoac_tab', 'tab_nguon', 'khoa_hoac_cot', 'ket_qua'], out);
  ss.toast('Xem tab ' + TAB.SOAT, 'Soát khuôn xong', 8);
}

function soatKhuonHeThong_(ss) {
  var out = [];
  var sh = ss.getSheetByName(TAB.KHUON_HT);
  if (sh) {
    sh.getDataRange()
      .getValues()
      .forEach(function (r) {
        var tab = chu_(r[0]);
        if (!tab) return;
        var k = KHUON_NAP.filter(function (x) {
          return x.tab === tab;
        })[0];
        if (!k) {
          out.push(['', tab, '', '', 'Tab hệ thống không có trong khuôn script']);
          return;
        }
        var cotScript = khuonTab_(tab).cot;
        var cotHt = r
          .slice(1)
          .map(function (c) {
            return chu_(c).toLowerCase();
          })
          .filter(function (c) {
            return c;
          });
        cotHt
          .filter(function (c) {
            return cotScript.indexOf(c) < 0;
          })
          .forEach(function (c) {
            out.push([
              '',
              tab,
              '',
              c,
              'Hệ thống có cột này, script chưa xuất: báo Code B sửa khuôn',
            ]);
          });
        cotScript
          .filter(function (c) {
            return cotHt.indexOf(c) < 0 && c !== 'nguon_tab' && c !== 'nguon_dong';
          })
          .forEach(function (c) {
            out.push(['', tab, '', c, 'Script xuất cột hệ thống không nhận (bị bỏ qua khi nạp)']);
          });
      });
  } else out.push(['', TAB.KHUON_HT, '', '', 'Chưa có tab: bỏ qua so với khuôn hệ thống']);
  KHUON_NAP.forEach(function (k) {
    var t = ss.getSheetByName(k.tab);
    if (!t) return;
    var head = t
      .getRange(1, 1, 1, Math.max(t.getLastColumn(), 1))
      .getValues()[0]
      .map(function (h) {
        return chu_(h);
      });
    khuonTab_(k.tab).batBuoc.forEach(function (c) {
      if (head.indexOf(c) < 0) out.push(['', k.tab, '', c, 'Tab nạp thiếu cột bắt buộc']);
    });
  });
  return out;
}

/** Gom, làm sạch, ghi các tab nạp + DOI_SOAT + CAN_NGUOI_XEM. */
function gomVaLamSach() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var d = docTatCa_(ss);
  var bat = d.coSo.filter(function (c) {
    return c.bat;
  });
  if (!bat.length) {
    ss.toast('Chưa bật cơ sở nào ở ' + TAB.CO_SO, 'HMT chuẩn bị nạp', 8);
    return;
  }
  var kq = gomTatCa_(bat, d.nguon, docQuyDoi_(ss));
  ghiTabNap_(ss, kq);
  ghiTab_(ss, TAB.XEM, ['co_so', 'tab_nap', 'nguon', 'cot', 'gia_tri', 'muc', 'van_de'], kq.xem);
  var sua = kq.xem.filter(function (x) {
    return x[5] === 'Sửa';
  }).length;
  ss.toast(
    'Cần sửa: ' + sua + ' · Lưu ý: ' + (kq.xem.length - sua) + '. Xem tab ' + TAB.XEM,
    'Gom xong',
    10,
  );
}

/** Xuất các tab nạp + DOI_SOAT sang một bảng tính MỚI cùng thư mục (để tải về .xlsx rồi «Nạp cả bộ»). */
function xuatFileNap() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var ten = 'HMT_FILE_NAP_' + Utilities.formatDate(new Date(), 'Asia/Ho_Chi_Minh', 'yyyyMMdd_HHmm');
  var moi = SpreadsheetApp.create(ten);
  KHUON_NAP.map(function (k) {
    return k.tab;
  })
    .concat([TAB.DOI_SOAT])
    .forEach(function (t) {
      var src = ss.getSheetByName(t);
      if (!src) return;
      src.copyTo(moi).setName(t);
    });
  var dau = moi.getSheets()[0];
  if (
    dau &&
    KHUON_NAP.every(function (k) {
      return k.tab !== dau.getName();
    }) &&
    dau.getName() !== TAB.DOI_SOAT
  )
    moi.deleteSheet(dau);
  var cha = DriveApp.getFileById(ss.getId()).getParents();
  if (cha.hasNext()) DriveApp.getFileById(moi.getId()).moveTo(cha.next());
  SpreadsheetApp.getUi().alert(
    'Đã xuất «' +
      ten +
      '» cùng thư mục. Mở file, Tệp › Tải xuống › Microsoft Excel (.xlsx), rồi nạp ở màn Nhập dữ liệu › Nạp cả bộ.',
  );
}
