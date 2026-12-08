/**
 * Đọc tab cấu hình của bảng tính chuẩn bị và đọc các file Sheet nguồn (CHỈ ĐỌC, không ghi gì vào file nguồn).
 */

/** Khoá nguồn bắt buộc theo nhóm: thiếu tiêu đề thì soát khuôn báo THIẾU (bắt buộc). */
var KHOA_BAT_BUOC = {
  NGUOI_DUNG: ['username', 'ho_ten', 'vai_tro', 'co_so_truy_cap'],
  LOP: ['lop', 'lich_hoc', 'giao_vien', 'tinh_trang'],
  HOC_SINH: ['sdt1', 'ten_hs', 'ma_lop', 'tinh_trang', 'du_kien', 'da_hoc', 'con_lai'],
  HOC_PHI: ['sdt', 'ten_hs', 'con_phai_tt'],
  CO_HOI: ['ngay', 'sdt_ph', 'nguon', 'nguoi_phu_trach', 'tinh_trang'],
  PHIEU_TEST: ['ngay', 'sdt', 'ten_con', 'tinh_trang'],
};

/** Dòng (bỏ dòng tiêu đề) của một tab cấu hình dưới dạng đối tượng theo tên cột. Không có tab thì []. */
function bangCauHinh_(ss, ten) {
  var sh = ss.getSheetByName(ten);
  if (!sh) return [];
  var v = sh.getDataRange().getValues();
  if (v.length < 2) return [];
  var head = v[0].map(function (h) {
    return chu_(h).toLowerCase();
  });
  return v.slice(1).map(function (r) {
    var o = {};
    head.forEach(function (h, i) {
      if (h) o[h] = r[i];
    });
    return o;
  });
}

var co_ = function (x) {
  var k = khongDau_(x);
  return k === 'co' || k === 'x' || k === 'true' || k === 'yes';
};

/** Cơ sở đang bật trong CAU_HINH_CO_SO (một khuôn chung cho 5 cơ sở). */
function docCoSo_(ss) {
  return bangCauHinh_(ss, TAB.CO_SO)
    .filter(function (r) {
      return chu_(r.ma_co_so);
    })
    .map(function (r) {
      return {
        ma: chu_(r.ma_co_so).toUpperCase(),
        tenGoi: chu_(r.ten_goi)
          .split(';')
          .map(chu_)
          .filter(function (x) {
            return x;
          }),
        bat: co_(r.bat),
        file: {
          CAC_LOP: chu_(r.file_cac_lop),
          HEN_TEST: chu_(r.file_hen_test),
          HOC_PHI: chu_(r.file_hoc_phi),
          NGUOI_DUNG: chu_(r.file_nguoi_dung),
        },
        ngayChot: ngay_(r.ngay_chot).v,
        donVi: Number(r.don_vi_tien) > 0 ? Number(r.don_vi_tien) : 1000,
      };
    });
}

/** Ánh xạ cột nguồn theo nhóm. Một nhóm chỉ một file và một mẫu tên tab. */
function docCotNguon_(ss) {
  var rows = bangCauHinh_(ss, TAB.COT);
  var out = {};
  var loi = [];
  rows.forEach(function (r) {
    var nhom = chu_(r.nhom).toUpperCase();
    var khoa = chu_(r.khoa);
    if (!nhom || !khoa) return;
    var g = out[nhom];
    var file = chu_(r.file).toUpperCase();
    var tab = chu_(r.tab_nguon);
    var dong = Number(r.dong_tieu_de) > 0 ? Number(r.dong_tieu_de) : 1;
    if (!g) g = out[nhom] = { nhom: nhom, file: file, tabNguon: tab, dongTieuDe: dong, cot: [] };
    else if (g.file !== file || g.tabNguon !== tab || g.dongTieuDe !== dong) {
      loi.push(
        'Nhóm ' + nhom + ': khoá «' + khoa + '» khác file, tab hoặc dòng tiêu đề với các dòng trên',
      );
    }
    g.cot.push({
      khoa: khoa,
      tieuDe: chu_(r.tieu_de)
        .split(';')
        .map(chu_)
        .filter(function (x) {
          return x;
        }),
      dienTiep: co_(r.dien_tiep),
      gop: co_(r.gop),
    });
  });
  return { nhom: out, loi: loi };
}

/** Bảng quy đổi: quyDoi[muc][khongDau(cũ)] = { cu, moi, nhapTron }. */
function docQuyDoi_(ss) {
  var out = {};
  bangCauHinh_(ss, TAB.QUY_DOI).forEach(function (r) {
    var muc = chu_(r.muc).toUpperCase();
    var cu = chu_(r.gia_tri_cu);
    if (!muc || !cu) return;
    if (!out[muc]) out[muc] = {};
    out[muc][khongDau_(cu)] = { cu: cu, moi: chu_(r.gia_tri_moi), nhapTron: co_(r.nhap_tron) };
  });
  return out;
}

/** Id file từ id hoặc đường dẫn Google Sheet. */
function idFile_(x) {
  var s = chu_(x);
  var m = /\/d\/([A-Za-z0-9_-]{20,})/.exec(s);
  return m ? m[1] : s;
}

/** Mẫu tên tab (dấu * khớp mọi chữ, không phân biệt dấu, hoa thường) → RegExp. */
function mauTab_(mau) {
  var k = khongDau_(mau)
    .replace(/[.+?^${}()|[\]\\]/g, '\\$&')
    .replace(/\*/g, '.*');
  return new RegExp('^' + k + '$');
}

/** Tìm cột theo các tiêu đề có thể có (so không dấu, bỏ khoảng trắng). Trả mọi cột khớp (theo thứ tự tiêu đề). */
function timCot_(head, tieuDe) {
  var norm = head.map(function (h) {
    return khongDau_(h).replace(/\s/g, '');
  });
  var out = [];
  tieuDe.forEach(function (t) {
    var i = norm.indexOf(khongDau_(t).replace(/\s/g, ''));
    if (i >= 0 && out.indexOf(i) < 0) out.push(i);
  });
  return out;
}

/**
 * Đọc một nhóm nguồn của một cơ sở: mọi tab khớp mẫu, mỗi dòng có dữ liệu thành một đối tượng { _tab, _dong, khoa… }.
 * Trả kèm kết quả soát khuôn của nhóm (tab nào, khoá nào thiếu tiêu đề).
 */
function docNhom_(coSo, g) {
  var soat = [];
  var rows = [];
  var id = idFile_(coSo.file[g.file]);
  if (!id) {
    soat.push([coSo.ma, g.nhom, g.tabNguon, '', 'CHƯA KHAI FILE ' + g.file]);
    return { rows: rows, soat: soat };
  }
  var file;
  try {
    file = SpreadsheetApp.openById(id);
  } catch (e) {
    soat.push([coSo.ma, g.nhom, g.tabNguon, '', 'KHÔNG MỞ ĐƯỢC FILE ' + g.file]);
    return { rows: rows, soat: soat };
  }
  var re = mauTab_(g.tabNguon);
  var sheets = file.getSheets().filter(function (sh) {
    return re.test(khongDau_(sh.getName()));
  });
  if (!sheets.length) soat.push([coSo.ma, g.nhom, g.tabNguon, '', 'KHÔNG CÓ TAB']);
  var batBuoc = KHOA_BAT_BUOC[g.nhom] || [];
  sheets.forEach(function (sh) {
    var v = sh.getDataRange().getValues();
    var head = v[g.dongTieuDe - 1] || [];
    var cols = {};
    g.cot.forEach(function (c) {
      cols[c.khoa] = timCot_(head, c.tieuDe);
      if (!cols[c.khoa].length) {
        soat.push([
          coSo.ma,
          g.nhom,
          sh.getName(),
          c.khoa,
          batBuoc.indexOf(c.khoa) >= 0
            ? 'THIẾU TIÊU ĐỀ (bắt buộc): ' + c.tieuDe.join(' / ')
            : 'thiếu tiêu đề (không bắt buộc)',
        ]);
      }
    });
    var truoc = {};
    for (var r = g.dongTieuDe; r < v.length; r++) {
      var o = { _tab: sh.getName(), _dong: r + 1 };
      var coDuLieu = false;
      g.cot.forEach(function (c) {
        var idx = cols[c.khoa];
        var val = '';
        if (c.gop) {
          val = idx
            .map(function (i) {
              return chu_(v[r][i]);
            })
            .filter(function (x) {
              return x;
            })
            .join('\n');
        } else if (idx.length) {
          val = v[r][idx[0]];
        }
        if (val !== '' && val !== null) coDuLieu = true;
        // Điền tiếp xuống dưới (ô gộp, nhãn nhóm chỉ ghi ở dòng đầu nhóm).
        if (c.dienTiep && (val === '' || val === null))
          val = truoc[c.khoa] === undefined ? '' : truoc[c.khoa];
        else if (c.dienTiep) truoc[c.khoa] = val;
        o[c.khoa] = val;
      });
      if (coDuLieu) rows.push(o);
    }
    if (
      !soat.some(function (s) {
        return s[2] === sh.getName();
      })
    )
      soat.push([coSo.ma, g.nhom, sh.getName(), '', 'ĐỦ']);
  });
  return { rows: rows, soat: soat };
}
