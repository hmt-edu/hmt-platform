/**
 * Làm sạch từng ô (hàm thuần, không đọc bảng tính; có kiểm thử ở chuan-bi-nap.test.ts).
 * Mỗi hàm trả { v: giá trị sạch, loi: '' hoặc câu báo }. loi khác rỗng thì dòng vào tab CAN_NGUOI_XEM.
 */

function ok_(v) {
  return { v: v, loi: '' };
}
function hong_(v, loi) {
  return { v: v, loi: loi };
}

/** Chữ: bỏ khoảng trắng thừa, chuẩn NFC (regex lịch học của hệ thống cần chữ dựng sẵn). */
function chu_(x) {
  if (x === null || x === undefined) return '';
  return String(x).normalize('NFC').replace(/\s+/g, ' ').trim();
}

/** Bỏ dấu, chữ thường: để so khớp. */
function khongDau_(x) {
  return chu_(x)
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'd')
    .toLowerCase();
}

var pad2_ = function (n) {
  return (n < 10 ? '0' : '') + n;
};

/** Một SĐT: bỏ ký tự không phải số, +84/84 → 0, 9 số bắt đầu 3, 5, 7, 8, 9 (đầu số di động, Sheet làm mất số 0) → thêm 0; 9 số đầu khác là số sai. Phải 10 số bắt đầu 0. */
function sdt_(x) {
  var s = chu_(x);
  if (!s) return ok_('');
  var d = s.replace(/\D/g, '');
  if (d.length === 11 && d.indexOf('84') === 0) d = '0' + d.slice(2);
  if (/^[35789]\d{8}$/.test(d)) d = '0' + d;
  if (!/^0\d{9}$/.test(d)) return hong_(d, 'SĐT không đúng 10 số');
  return ok_(d);
}

/** Ô có thể chứa hai SĐT («0912…, 0987…» hoặc «0912… - 0987…»): trả danh sách. */
function nhieuSdt_(x) {
  var s = chu_(x);
  if (!s) return [];
  var parts = s
    .split(/[,;/|]|\s-\s|\s{2,}/)
    .map(chu_)
    .filter(function (p) {
      return p;
    });
  // Một ô dạng số liền (Sheet lưu số) thì không tách.
  if (parts.length <= 1) return [sdt_(s)];
  return parts.map(sdt_);
}

/** Ngày → yyyy-mm-dd. Nhận ô ngày, yyyy-mm-dd, dd/mm/yyyy, d/m/yy, dd-mm-yyyy. namMacDinh: dùng khi ô chỉ có ngày/tháng. */
function ngay_(x, namMacDinh) {
  if (x === null || x === undefined || x === '') return ok_('');
  if (Object.prototype.toString.call(x) === '[object Date]') {
    if (isNaN(x.getTime())) return hong_('', 'Ngày không đọc được');
    return ok_(x.getFullYear() + '-' + pad2_(x.getMonth() + 1) + '-' + pad2_(x.getDate()));
  }
  var s = chu_(x);
  var m = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(s);
  var y, mo, d;
  if (m) {
    y = +m[1];
    mo = +m[2];
    d = +m[3];
  } else if ((m = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2}|\d{4})$/.exec(s))) {
    d = +m[1];
    mo = +m[2];
    y = +m[3];
    if (y < 100) y += 2000;
  } else if ((m = /^(\d{1,2})[/.-](\d{1,2})$/.exec(s)) && namMacDinh) {
    d = +m[1];
    mo = +m[2];
    y = namMacDinh;
  } else return hong_(s, 'Ngày sai dạng (cần ngày/tháng/năm)');
  var t = new Date(y, mo - 1, d);
  if (t.getFullYear() !== y || t.getMonth() !== mo - 1 || t.getDate() !== d)
    return hong_(s, 'Ngày không có thật');
  return ok_(y + '-' + pad2_(mo) + '-' + pad2_(d));
}

/** Ngày sinh: như ngày, nhưng nhận cả chỉ năm (hệ thống nạp, đánh dấu thiếu ngày sinh). */
function ngaySinh_(x) {
  var s = chu_(x);
  if (/^\d{4}$/.test(s))
    return hong_(s, 'Chỉ có năm sinh (vẫn nạp, hệ thống đánh dấu thiếu ngày sinh)');
  var r = ngay_(x);
  if (!r.v && !r.loi) return hong_('', 'Thiếu ngày sinh');
  return r;
}

/** Số giờ hoặc số thường: dấu phẩy thập phân được; «==» hoặc trống là 0 khi choTrongLa0. */
function so_(x, choTrongLa0) {
  if (typeof x === 'number') return ok_(x);
  var s = chu_(x);
  if (!s || s === '==' || s === '-') return choTrongLa0 ? ok_(0) : ok_('');
  var n = Number(s.replace(/\s/g, '').replace(',', '.'));
  if (!isFinite(n)) return hong_(s, 'Không phải số');
  return ok_(n);
}

/** Tiền trong Sheet (nghìn đồng) → đồng: bỏ dấu ngăn nghìn, nhân donVi, làm tròn đồng. */
function tien_(x, donVi) {
  if (typeof x === 'number') return ok_(Math.round(x * donVi));
  var s = chu_(x).replace(/[đ₫\s]/gi, '');
  if (!s || s === '==' || s === '-') return ok_(0);
  // «1.234.567» hoặc «1,234,567»: dấu ngăn nghìn. «12,5»: dấu thập phân.
  if (/^-?\d{1,3}([.,]\d{3})+$/.test(s)) s = s.replace(/[.,]/g, '');
  else s = s.replace(',', '.');
  var n = Number(s);
  if (!isFinite(n)) return hong_(chu_(x), 'Tiền không đọc được');
  return ok_(Math.round(n * donVi));
}

/** Cơ sở: mã (CS1…) hoặc tên gọi khai ở CAU_HINH_CO_SO (cột ten_goi). coSo: [{ma, tenGoi:[...]}]. */
function coSo_(x, coSo) {
  var k = khongDau_(x).replace(/\s/g, '');
  if (!k) return hong_('', 'Thiếu cơ sở');
  for (var i = 0; i < coSo.length; i++) {
    var c = coSo[i];
    if (khongDau_(c.ma).replace(/\s/g, '') === k) return ok_(c.ma);
    for (var j = 0; j < c.tenGoi.length; j++) {
      if (khongDau_(c.tenGoi[j]).replace(/\s/g, '') === k) return ok_(c.ma);
    }
  }
  return hong_(chu_(x), 'Cơ sở không có trong CAU_HINH_CO_SO');
}

/** Giờ test: «17h30» → 17:30; «18h» → 18:00; «16h -16h30» → 16:00 (giờ đầu); ô giờ → hh:mm. */
function gioTest_(x) {
  if (x === null || x === undefined || x === '') return ok_('');
  if (Object.prototype.toString.call(x) === '[object Date]')
    return ok_(pad2_(x.getHours()) + ':' + pad2_(x.getMinutes()));
  var s = chu_(x).toLowerCase();
  var m = /^(\d{1,2})\s*[h:g]\s*(\d{2})?/.exec(s);
  if (!m) return hong_(chu_(x), 'Giờ test không đọc được');
  var h = +m[1],
    mi = m[2] ? +m[2] : 0;
  if (h > 23 || mi > 59) return hong_(chu_(x), 'Giờ test không có thật');
  return ok_(pad2_(h) + ':' + pad2_(mi));
}

/** Điểm: «7,5đ» → 7.5. Ô bị Sheet đổi thành ngày (04/05/2026) → 4.5 (ngày.tháng) kèm báo để xem lại. */
function diem_(x) {
  if (x === null || x === undefined || x === '') return ok_('');
  if (Object.prototype.toString.call(x) === '[object Date]') {
    return hong_(
      Number(x.getDate() + '.' + (x.getMonth() + 1)),
      'Ô điểm bị Sheet đổi thành ngày, đã đọc là ngày.tháng',
    );
  }
  var r = so_(chu_(x).replace(/đ|điểm/gi, ''));
  if (r.loi) return hong_(chu_(x), 'Điểm không đọc được');
  if (r.v !== '' && (r.v < 0 || r.v > 10)) return hong_(r.v, 'Điểm ngoài 0–10');
  return r;
}

/** Thứ trong lịch: «Thứ 7», «T7», «thu 7» → «Thứ 7»; «CN», «Chủ nhật» → «CN». */
function thu_(x) {
  var k = khongDau_(x).replace(/\s/g, '');
  var m = /^(thu|t)([2-7])$/.exec(k);
  if (m) return 'Thứ ' + m[2];
  if (k === 'cn' || k === 'chunhat') return 'CN';
  return '';
}

/** Giờ trong lịch: «14h30», «14h», «14:30» → «14h30». */
function gioLich_(x) {
  var m = /^(\d{1,2})\s*[h:]\s*(\d{2})?$/.exec(chu_(x).toLowerCase());
  if (!m || +m[1] > 23 || (m[2] && +m[2] > 59)) return '';
  return pad2_(+m[1]) + 'h' + (m[2] || '00');
}

/** Lịch học về đúng dạng hệ thống đọc: «Thứ 7 (14h30-17h00); CN (08h00-10h00)». Trả thêm thời lượng một khung (giờ). */
function lich_(x) {
  var s = chu_(x);
  if (!s) return hong_('', 'Thiếu lịch học');
  var parts = s
    .split(/;|\n/)
    .map(chu_)
    .filter(function (p) {
      return p;
    });
  var out = [];
  for (var i = 0; i < parts.length; i++) {
    var m =
      /^(.+?)\s*\(?\s*(\d{1,2}\s*[h:]\s*\d{0,2})\s*-\s*(\d{1,2}\s*[h:]\s*\d{0,2})\s*\)?$/.exec(
        parts[i],
      );
    var day = m ? thu_(m[1]) : '';
    var a = m ? gioLich_(m[2].replace(/\s/g, '')) : '';
    var b = m ? gioLich_(m[3].replace(/\s/g, '')) : '';
    if (!day || !a || !b || b <= a) return hong_(s, 'Lịch học không đọc được: «' + parts[i] + '»');
    out.push(day + ' (' + a + '-' + b + ')');
  }
  return ok_(out.join('; '));
}

/** Phần trước dấu «-»: «2007-Nguyễn…» → 2007 (mã giáo viên, mã nhân viên). */
function maTruocGach_(x) {
  var s = chu_(x);
  var i = s.indexOf('-');
  return chu_(i > 0 ? s.slice(0, i) : s);
}

/** Khối từ mã lớp cũ: 4M1 → 4, 10M1 → 10. */
function khoiTuMaLop_(x) {
  var m = /^(\d{1,2})/.exec(chu_(x));
  if (!m || +m[1] < 1 || +m[1] > 12) return hong_('', 'Không tách được khối từ mã lớp');
  return ok_(String(+m[1]));
}

/** Giới tính: Nam / Nữ / trống. */
function gioiTinh_(x) {
  var k = khongDau_(x);
  if (!k) return ok_('');
  if (k === 'nam' || k === 'm' || k === 'trai') return ok_('Nam');
  if (k === 'nu' || k === 'f' || k === 'gai') return ok_('Nữ');
  return hong_(chu_(x), 'Giới tính không phải Nam/Nữ');
}

/**
 * Quy đổi theo tab QUY_DOI: quyDoi[muc][khongDau(gia_tri_cu)] = gia_tri_moi. Không có mục quy đổi thì giữ nguyên.
 * batBuoc: không khớp thì báo.
 */
function quyDoi_(quyDoi, muc, x, batBuoc) {
  var s = chu_(x);
  if (!s) return ok_('');
  var bang = quyDoi[muc] || {};
  var k = khongDau_(s);
  if (Object.prototype.hasOwnProperty.call(bang, k)) return ok_(bang[k].moi);
  return batBuoc ? hong_(s, 'Chưa có quy đổi mục ' + muc + ' cho «' + s + '»') : ok_(s);
}

/**
 * Phường cũ → mới trong địa chỉ: CHỈ đổi khi phường cũ nhập trọn vào một phường mới (nhap_tron = Có).
 * Phường cũ bị chia (nhap_tron khác Có) thì giữ nguyên địa chỉ và báo để người xem chọn.
 */
function phuong_(quyDoi, diaChi) {
  var s = chu_(diaChi);
  if (!s) return ok_('');
  var bang = quyDoi.PHUONG || {};
  var lower = khongDau_(s);
  for (var k in bang) {
    if (!Object.prototype.hasOwnProperty.call(bang, k) || !k) continue;
    var idx = lower.indexOf(k);
    if (idx < 0) continue;
    if (!bang[k].nhapTron)
      return hong_(s, 'Phường cũ «' + bang[k].cu + '» không nhập trọn: chọn phường mới bằng tay');
    // Bỏ dấu không đổi độ dài chữ đã NFC (mỗi ký tự có dấu ra đúng một ký tự), nên vị trí khớp dùng được trên chữ gốc.
    return ok_(s.slice(0, idx) + bang[k].moi + s.slice(idx + k.length));
  }
  return ok_(s);
}

/** Mã cũ học sinh: giữ «M-Tên-1234»; mã thiếu số đuôi hoặc trống → «SĐT|tên không dấu|ngày sinh». */
function maHocSinh_(maCu, sdt, ten, ngaySinh) {
  var m = chu_(maCu);
  if (/^M-.+-\d+$/.test(m)) return m;
  return [sdt, khongDau_(ten), ngaySinh].join('|');
}
