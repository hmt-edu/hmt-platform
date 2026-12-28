/**
 * HMT · Chuyển đổi Lead MKT cũ (Q-94 anh OK 21/12/2026, việc 15.5). Gắn vào file chuyển đổi riêng; cách cài ở README.md cùng thư mục.
 * CHỈ ĐỌC các tab «Lead MKT Tx» kiểu cũ (cột lệch nhau giữa các tháng, Tình trạng gõ tay, Nguồn một tầng, tên gọi người phụ trách)
 * và ghi ra khuôn 2027 (26 cột như «MẪU Lead MKT (chuẩn)» của LeadMkt.gs) + 3 cột truy vết.
 * Không sửa tab nguồn. Kết quả ghi đè các tab KET_QUA_CHUYEN_DOI, CAN_NGUOI_XEM, TONG_KET của chính file chuyển đổi.
 *
 * Tab cấu hình (sửa được):
 *  - CAU_HINH: khoa | gia_tri. tab_nguon (mẫu tên tab, dấu * , nhiều mẫu cách «;»), file_nguon (id/đường dẫn file cũ; trống = chính file này),
 *    dong_tieu_de (dòng tiêu đề của tab cũ).
 *  - COT_NGUON: khoa | tieu_de (các tên cột có thể có, cách «;») | gop (Có: nối mọi cột khớp).
 *  - QUY_DOI: muc | gia_tri_cu | gia_tri_moi. Mục: CO_SO, NGUON («Source|Channel|Medium»), TINH_TRANG («Giai đoạn|Nhóm con», đúng chữ DANH_MUC),
 *    NHAN_VIEN (tên gọi → tên đăng nhập).
 *  - DA_CO_TREN_HE_THONG: cột A danh sách SĐT đã có cơ hội trên hệ thống (CS4). Dòng trùng SĐT được đánh dấu, không bỏ.
 *
 * Hàm làm sạch chép nguyên văn từ scripts/apps-script/chuan-bi-nap/LamSach.gs và DocNguon.gs: mỗi file Apps Script dán vào một Sheet
 * riêng nên không gọi chung được; bài kiểm thử chuyen-doi-lead-cu.test.ts bắt bản chép phải giống hệt bản gốc. Sửa ở bản gốc rồi chép lại.
 * Luật: không alert/confirm/prompt (chỉ toast). Không viết cứng danh mục: mọi quy đổi đọc từ tab.
 */

// ---------- Hàm làm sạch: chép NGUYÊN VĂN từ chuan-bi-nap/LamSach.gs, DocNguon.gs (bài kiểm thử so từng ký tự) ----------
function ok_(v) {
  return { v: v, loi: '' };
}

function hong_(v, loi) {
  return { v: v, loi: loi };
}

function chu_(x) {
  if (x === null || x === undefined) return '';
  return String(x).normalize('NFC').replace(/\s+/g, ' ').trim();
}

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

function sdt_(x) {
  var s = chu_(x);
  if (!s) return ok_('');
  var d = s.replace(/\D/g, '');
  if (d.length === 11 && d.indexOf('84') === 0) d = '0' + d.slice(2);
  if (/^[35789]\d{8}$/.test(d)) d = '0' + d;
  if (!/^0\d{9}$/.test(d)) return hong_(d, 'SĐT không đúng 10 số');
  return ok_(d);
}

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

function quyDoi_(quyDoi, muc, x, batBuoc) {
  var s = chu_(x);
  if (!s) return ok_('');
  var bang = quyDoi[muc] || {};
  var k = khongDau_(s);
  if (Object.prototype.hasOwnProperty.call(bang, k)) return ok_(bang[k].moi);
  return batBuoc ? hong_(s, 'Chưa có quy đổi mục ' + muc + ' cho «' + s + '»') : ok_(s);
}

function mauTab_(mau) {
  var k = khongDau_(mau)
    .replace(/[.+?^${}()|[\]\\]/g, '\\$&')
    .replace(/\*/g, '.*');
  return new RegExp('^' + k + '$');
}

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

// ---------- Khuôn 2027 ----------
var KHUON_2027 = [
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
];
var TRUY_VET = ['Tab cũ', 'Dòng cũ', 'Đã có trên hệ thống'];
var TAB_CD = {
  CAU_HINH: 'CAU_HINH',
  COT: 'COT_NGUON',
  QUY_DOI: 'QUY_DOI',
  DA_CO: 'DA_CO_TREN_HE_THONG',
  KET_QUA: 'KET_QUA_CHUYEN_DOI',
  XEM: 'CAN_NGUOI_XEM',
  TONG: 'TONG_KET',
};

/** Số giai đoạn từ chữ «L5 · …» (0 nếu không đọc được). */
function soGiaiDoan_(gd) {
  var m = /^L(\d)/.exec(chu_(gd));
  return m ? Number(m[1]) : 0;
}

/** Khối từ ô Lớp cũ («Lớp 6», «lớp 9», «10») → «6». Ngoài 1–12 thì trống + báo. */
function khoi_(x) {
  var s = chu_(x);
  if (!s) return ok_('');
  var m = /(\d{1,2})/.exec(s);
  var n = m ? Number(m[1]) : 0;
  return n >= 1 && n <= 12 ? ok_(String(n)) : hong_('', 'Không đọc được khối từ «' + s + '»');
}

/** Ô có chữ «false/0/không/no» (cột Valid) → true nghĩa là bỏ dòng. */
function validSai_(x) {
  return ['false', '0', 'khong', 'no'].indexOf(khongDau_(x)) >= 0;
}

/** Số dòng tối đa ở đầu tab để dò dòng tiêu đề (dòng tiêu đề file cũ không cố định, ví dụ T3–T7-2025). */
var SO_DONG_DO_TIEU_DE = 10;

/**
 * Dò dòng tiêu đề (chỉ số 0): dòng gợi ý dong_tieu_de nếu có đủ cột bắt buộc, không thì dòng đầu tiên trong SO_DONG_DO_TIEU_DE dòng
 * đầu có đủ cột bắt buộc. Không cột nào bắt buộc thì lấy dòng gợi ý. Không dò ra thì trả -1.
 */
function timDongTieuDe_(dong, cot, goiY) {
  var batBuoc = Object.keys(cot).filter(function (k) {
    return cot[k].batBuoc;
  });
  if (batBuoc.length === 0) return goiY - 1;
  var du = function (i) {
    var head = dong[i] || [];
    return batBuoc.every(function (k) {
      return timCot_(head, cot[k].tieuDe).length > 0;
    });
  };
  if (goiY >= 1 && du(goiY - 1)) return goiY - 1;
  for (var i = 0; i < Math.min(SO_DONG_DO_TIEU_DE, dong.length); i++) if (du(i)) return i;
  return -1;
}

/**
 * Ô «Ngày» của tab cũ: file cũ nhiều tháng chỉ ghi SỐ NGÀY (1, 22): ghép tháng, năm theo tên tab «Tmm-yyyy».
 * Ngày lớn hơn số ngày của tháng thì hỏng (Sửa). Dạng khác đọc như ngay_ (năm mặc định theo tên tab).
 */
function ngayTab_(x, mt) {
  var s = chu_(x);
  if (mt && /^\d{1,2}$/.test(s)) {
    var d = Number(s);
    var mo = Number(mt[1]);
    var y = Number(mt[2]);
    var cuoi = new Date(y, mo, 0).getDate();
    if (mo < 1 || mo > 12 || d < 1 || d > cuoi)
      return hong_(s, 'Ngày ' + s + ' không có trong tháng ' + mo + '/' + y + ' (theo tên tab)');
    return ok_(y + '-' + pad2_(mo) + '-' + pad2_(d));
  }
  return ngay_(x, mt ? Number(mt[2]) : null);
}

/**
 * Ô «SĐT» của tab cũ (Chat 15:41 22/12): nhiều ô ghi 2 số, chỉ ghi chữ («add zalo»), dán nhầm ghi chú, gõ thiếu/thừa chữ số.
 * Ô đọc được bằng sdt_ (một số) thì giữ như cũ. Không thì:
 *  1. Tách mọi số trong ô (dấu cách, dấu chấm trong số được; đúng 9 chữ số bắt đầu 3, 5, 7, 8, 9 thì thêm số 0 đầu, 9 chữ số đầu khác là số sai; 84 đầu đổi 0). Có số đúng:
 *     SĐT PH = số ĐẦU TIÊN không gắn nhãn «con», «zalo», «bố»; không có thì lần lượt «bố», «zalo», «con».
 *     Nhãn là chữ ngay trước số, hoặc chữ trong ngoặc ngay sau số. Cả ô vào Ghi chú «SĐT khác: …» (một số kèm chữ: «SĐT cũ: …»). Mức Lưu ý.
 *  2. Không có số nào (kể cả chỉ có nhóm chữ số ngắn): SĐT trống, cả ô vào Ghi chú «SĐT cũ: …». Mức Lưu ý.
 *  3. Có số mà không số nào đúng (thiếu/thừa chữ số): SĐT trống, cả ô vào Ghi chú, mức Sửa. Không đoán.
 * Nhóm chữ số ngắn (giờ, số buổi trong ghi chú dán nhầm) không tính là số điện thoại.
 * Trả { v: SĐT PH, phu: [số khác], ghiChu, muc: '' | 'Lưu ý' | 'Sửa', loi }.
 */
function sdtO_(x) {
  var s = chu_(x);
  var mot = sdt_(x);
  if (!s || !mot.loi) return { v: mot.v, phu: [], ghiChu: '', muc: '', loi: '' };
  var re = /\d[\d .]*\d|\d/g;
  var m;
  var cuoi = 0;
  var so = [];
  var coSoSai = false;
  while ((m = re.exec(s))) {
    var d = m[0].replace(/\D/g, '');
    var truoc = s.slice(cuoi, m.index);
    cuoi = m.index + m[0].length;
    var sau = /^\s*\(([^)]*)\)/.exec(s.slice(cuoi));
    if (sau) cuoi += sau[0].length;
    // Nhóm ngắn hơn 7 chữ số: chữ thường (giờ, số buổi), không phải số điện thoại.
    if (d.length < 7) continue; // allow-number: độ dài tối thiểu coi là một lần gõ số điện thoại
    var nhan = khongDau_(truoc + ' ' + (sau ? sau[1] : ''));
    var cacSo = [];
    if (d.length === 11 && d.indexOf('84') === 0) d = '0' + d.slice(2);
    if (/^[35789]\d{8}$/.test(d)) d = '0' + d; // như sdt_: chỉ đầu số di động 3, 5, 7, 8, 9
    // Hai số dính nhau bằng dấu cách (20 chữ số, mỗi nửa bắt đầu bằng 0): tách đôi.
    if (d.length % 10 === 0 && d.length > 10) {
      for (var i = 0; i < d.length; i += 10) cacSo.push(d.slice(i, i + 10));
    } else cacSo.push(d);
    cacSo.forEach(function (c, j) {
      if (/^0\d{9}$/.test(c)) so.push({ v: c, nhan: j === 0 ? nhan : '' });
      else coSoSai = true;
    });
  }
  if (!so.length) {
    if (!coSoSai)
      return {
        v: '',
        phu: [],
        ghiChu: 'SĐT cũ: ' + s,
        muc: 'Lưu ý',
        loi: 'Ô SĐT không có số, chép vào Ghi chú',
      };
    return {
      v: '',
      phu: [],
      ghiChu: 'SĐT cũ: ' + s,
      muc: 'Sửa',
      loi: 'SĐT không đúng 10 số, chép vào Ghi chú',
    };
  }
  var coNhan = function (o, tu) {
    return new RegExp('(^|[^a-z])' + tu + '([^a-z]|$)').test(o.nhan);
  };
  var chon = null;
  for (var k = 0; k < so.length && !chon; k++) {
    if (!coNhan(so[k], 'con') && !coNhan(so[k], 'zalo') && !coNhan(so[k], 'bo')) chon = so[k];
  }
  ['bo', 'zalo', 'con'].forEach(function (tu) {
    for (var q = 0; q < so.length && !chon; q++) if (coNhan(so[q], tu)) chon = so[q];
  });
  if (!chon) chon = so[0];
  var phu = so
    .filter(function (o) {
      return o !== chon && o.v !== chon.v;
    })
    .map(function (o) {
      return o.v;
    });
  return {
    v: chon.v,
    phu: phu,
    ghiChu: (so.length > 1 ? 'SĐT khác: ' : 'SĐT cũ: ') + s,
    muc: 'Lưu ý',
    loi:
      so.length > 1
        ? 'Ô SĐT có ' + so.length + ' số: lấy một số, ô gốc chép vào Ghi chú'
        : 'Ô SĐT có chữ kèm số: lấy số, ô gốc chép vào Ghi chú',
  };
}

/**
 * Hàm thuần: chuyển các tab cũ sang khuôn 2027.
 * tabs: [{ ten, dong: [[ô…]…] (cả bảng, gồm dòng tiêu đề) }]; cauHinh: { dong_tieu_de }; cot: { khoa: { tieuDe: [..], gop } };
 * quyDoi: như docQuyDoi_; daCo: { sdt: true }.
 * Trả { ket: [[29 ô]], can: [[mức, tab, dòng, cột, giá trị, lý do]], dem: {…} }.
 */
function chuyenDoi_(tabs, cauHinh, cot, quyDoi, daCo) {
  var hd = Number(cauHinh.dong_tieu_de) || 1;
  var ket = [];
  var can = [];
  var dem = {
    dong_nguon: 0,
    dong_trong: 0,
    bo_valid: 0,
    xuat: 0,
    da_co: 0,
    trung_sdt: 0,
    can_sua: 0,
    can_luu_y: 0,
  };
  dem.tab_khong_do = 0;
  var theoTab = [];
  var theoCoSo = {};
  var tabKhongDo = [];
  var sdtDaGap = {};
  tabs.forEach(function (tab) {
    var mt = /T(\d{1,2})-(\d{4})/.exec(tab.ten);
    var nam = mt ? Number(mt[2]) : null;
    // Dò dòng tiêu đề; dong_tieu_de chỉ là gợi ý. Không dò ra: ghi Sửa từng cột bắt buộc thiếu ở dòng gợi ý, bỏ cả tab, ghi tên ở TONG_KET.
    var iTd = timDongTieuDe_(tab.dong, cot, hd);
    var thongKe = { ten: tab.ten, dong_tieu_de: iTd >= 0 ? iTd + 1 : '', doc: 0, xuat: 0 };
    theoTab.push(thongKe);
    var head = tab.dong[iTd >= 0 ? iTd : hd - 1] || [];
    var viTri = {};
    Object.keys(cot).forEach(function (k) {
      viTri[k] = timCot_(head, cot[k].tieuDe);
      if (viTri[k].length === 0 && cot[k].batBuoc)
        can.push(['Sửa', tab.ten, hd, k, '', 'Tab thiếu cột bắt buộc «' + k + '»']);
    });
    if (iTd < 0) {
      dem.tab_khong_do++;
      tabKhongDo.push(tab.ten);
      return;
    }
    function lay(r, k) {
      var cs = viTri[k] || [];
      if (cot[k] && cot[k].gop)
        return cs
          .map(function (i) {
            return chu_(r[i]);
          })
          .filter(function (x) {
            return x;
          })
          .join(' · ');
      return cs.length ? r[cs[0]] : '';
    }
    for (var i = iTd + 1; i < tab.dong.length; i++) {
      var r = tab.dong[i];
      var soDong = i + 1;
      var coDuLieu = r.some(function (x) {
        return chu_(x) !== '';
      });
      if (!coDuLieu) continue;
      dem.dong_nguon++;
      thongKe.doc++;
      if (!chu_(lay(r, 'sdt_ph')) && !chu_(lay(r, 'ho_ten_ph'))) {
        dem.dong_trong++;
        continue;
      }
      if (validSai_(lay(r, 'valid'))) {
        dem.bo_valid++;
        can.push([
          'Lưu ý',
          tab.ten,
          soDong,
          'valid',
          chu_(lay(r, 'valid')),
          'Valid = FALSE: không chuyển',
        ]);
        continue;
      }
      var canhBao = [];
      function bao(muc, k, gt, loi) {
        can.push([muc, tab.ten, soDong, k, chu_(gt), loi]);
        canhBao.push(loi);
      }
      var ng = ngayTab_(lay(r, 'ngay'), mt);
      if (ng.loi) bao('Sửa', 'ngay', lay(r, 'ngay'), ng.loi);
      var cs = quyDoi_(quyDoi, 'CO_SO', lay(r, 'co_so'), true);
      if (cs.loi) bao('Sửa', 'co_so', lay(r, 'co_so'), cs.loi);
      var ngGoc = quyDoi_(quyDoi, 'NGUON', lay(r, 'nguon'), true);
      if (ngGoc.loi) bao('Sửa', 'nguon', lay(r, 'nguon'), ngGoc.loi);
      var ba = ngGoc.loi || !ngGoc.v ? ['', '', ''] : (ngGoc.v + '||').split('|');
      // Ô SĐT nhiều số, chỉ chữ, sai số chữ số: sdtO_ (Chat 15:41 22/12).
      var sd = sdtO_(lay(r, 'sdt_ph'));
      if (sd.muc) bao(sd.muc, 'sdt_ph', lay(r, 'sdt_ph'), sd.loi);
      var kh = khoi_(lay(r, 'lop'));
      if (kh.loi) bao('Lưu ý', 'lop', lay(r, 'lop'), kh.loi);
      var nv = quyDoi_(quyDoi, 'NHAN_VIEN', lay(r, 'nguoi_phu_trach'), true);
      if (nv.loi) bao('Sửa', 'nguoi_phu_trach', lay(r, 'nguoi_phu_trach'), nv.loi);
      var tt = quyDoi_(quyDoi, 'TINH_TRANG', lay(r, 'tinh_trang'), true);
      if (tt.loi) bao('Sửa', 'tinh_trang', lay(r, 'tinh_trang'), tt.loi);
      var gdNc = tt.loi || !tt.v ? ['', ''] : (tt.v + '|').split('|');
      var so = soGiaiDoan_(gdNc[0]);
      var tenHs = chu_(lay(r, 'ten_hs'));
      if (so >= 5 && !tenHs) bao('Lưu ý', 'ten_hs', '', 'Từ L5 cần tên học sinh');
      if (so >= 5)
        bao('Lưu ý', 'nam_sinh', '', 'Từ L5 cần năm sinh học sinh (file cũ không có cột này)');
      var chot = ngay_(lay(r, 'ngay_chot'), nam);
      if (chot.loi) bao('Sửa', 'ngay_chot', lay(r, 'ngay_chot'), chot.loi);
      // File cũ không có cột ngày chốt: L8 thiếu ngày chốt là Lưu ý, không phải Sửa (Chat 14:34 22/12).
      if (so === 8 && !chot.v)
        bao('Lưu ý', 'ngay_chot', '', 'L8 thiếu ngày chốt (file cũ không có cột này)');
      var test = ngay_(lay(r, 'ngay_test'), nam);
      if (test.loi) bao('Lưu ý', 'ngay_test', lay(r, 'ngay_test'), test.loi);
      // Trùng SĐT, đã có trên hệ thống: so cả số chính và số phụ của ô (Chat 15:41 22/12).
      var moiSo = sd.v ? [sd.v].concat(sd.phu) : [];
      var daCoHt = moiSo.some(function (x) {
        return daCo[x];
      })
        ? 'Có'
        : '';
      if (daCoHt) dem.da_co++;
      var trungVoi = '';
      var soTrung = '';
      moiSo.forEach(function (x) {
        if (!trungVoi && sdtDaGap[x]) {
          trungVoi = sdtDaGap[x];
          soTrung = x;
        }
      });
      if (trungVoi) {
        dem.trung_sdt++;
        bao('Lưu ý', 'sdt_ph', soTrung, 'Trùng SĐT với ' + trungVoi);
      }
      moiSo.forEach(function (x) {
        if (!sdtDaGap[x]) sdtDaGap[x] = tab.ten + ' dòng ' + soDong;
      });
      var ghiChu = [
        lay(r, 'ghi_chu'),
        sd.ghiChu,
        chu_(lay(r, 'sdt_hs')) ? 'SĐT HS ' + chu_(lay(r, 'sdt_hs')) : '',
      ]
        .filter(function (x) {
          return x;
        })
        .join(' · ');
      ket.push([
        'CU-' +
          (mt ? 'T' + pad2_(Number(mt[1])) + '-' + mt[2] : khongDau_(tab.ten)) +
          '-' +
          ('000' + soDong).slice(-4),
        ng.v,
        cs.loi ? '' : cs.v,
        ba[0],
        ba[1],
        ba[2],
        '',
        chu_(lay(r, 'ho_ten_ph')),
        sd.v,
        tenHs,
        kh.v,
        '',
        chu_(lay(r, 'truong')),
        '',
        chu_(lay(r, 'nhu_cau')),
        nv.loi ? '' : nv.v,
        gdNc[0],
        gdNc[1],
        chu_(lay(r, 'lh1')),
        chu_(lay(r, 'lh2')),
        chu_(lay(r, 'lh3')),
        '',
        test.v,
        chot.v,
        ghiChu,
        canhBao.join(' · '),
        tab.ten,
        soDong,
        daCoHt,
      ]);
      dem.xuat++;
      thongKe.xuat++;
      var csKey = cs.loi || !cs.v ? '(thiếu cơ sở)' : cs.v;
      theoCoSo[csKey] = (theoCoSo[csKey] || 0) + 1;
    }
  });
  can.forEach(function (c) {
    if (c[0] === 'Sửa') dem.can_sua++;
    else dem.can_luu_y++;
  });
  return {
    ket: ket,
    can: can,
    dem: dem,
    theoTab: theoTab,
    theoCoSo: theoCoSo,
    tabKhongDo: tabKhongDo,
  };
}

/**
 * Bảng TONG_KET (4 cột) để đối soát từng dòng: chỉ số chung, tab không dò ra dòng tiêu đề, rồi số dòng đọc / xuất theo từng tab
 * và số dòng xuất theo từng cơ sở. Trả { dau, dong } (mọi ô là chữ).
 */
function bangTongKet_(soTab, kq) {
  var trong = ['', '', '', ''];
  var dong = [['Số tab cũ đã đọc', String(soTab), '', '']];
  Object.keys(kq.dem).forEach(function (k) {
    dong.push([k, String(kq.dem[k]), '', '']);
  });
  dong.push(['Tab không dò ra dòng tiêu đề', kq.tabKhongDo.join(', ') || '(không có)', '', '']);
  dong.push(trong, ['Tab cũ', 'Dòng tiêu đề', 'Dòng đọc', 'Dòng xuất']);
  kq.theoTab.forEach(function (t) {
    dong.push([t.ten, String(t.dong_tieu_de || 'không dò ra'), String(t.doc), String(t.xuat)]);
  });
  dong.push(trong, ['Cơ sở', 'Dòng xuất', '', '']);
  Object.keys(kq.theoCoSo).forEach(function (c) {
    dong.push([c, String(kq.theoCoSo[c]), '', '']);
  });
  return { dau: ['Chỉ số', 'Giá trị', '', ''], dong: dong };
}

// ---------- Phần đọc / ghi bảng tính ----------
function onOpen() {
  SpreadsheetApp.getUi()
    .createMenu('HMT')
    .addItem('Chuyển đổi tab cũ sang khuôn 2027', 'chuyenDoiTabCu')
    .addItem('Lead 2026 đợt cuối: chạy thử (không ghi)', 'themLead2026ChayThu')
    .addItem('Lead 2026 đợt cuối: thêm và cập nhật', 'themLead2026')
    .addItem('Đổ vào file 2027', 'doVaoFile2027')
    .addToUi();
}

function bang_(ss, ten) {
  var sh = ss.getSheetByName(ten);
  if (!sh || sh.getLastRow() < 2) return [];
  var v = sh.getDataRange().getValues();
  var h = v[0].map(chu_);
  return v.slice(1).map(function (r) {
    var o = {};
    h.forEach(function (k, i) {
      if (k) o[k] = r[i];
    });
    return o;
  });
}

function docCauHinhCd_(ss) {
  var out = {};
  bang_(ss, TAB_CD.CAU_HINH).forEach(function (r) {
    if (chu_(r.khoa)) out[chu_(r.khoa)] = chu_(r.gia_tri);
  });
  return out;
}

function docCot_(ss) {
  var out = {};
  bang_(ss, TAB_CD.COT).forEach(function (r) {
    var k = chu_(r.khoa);
    if (!k) return;
    out[k] = {
      tieuDe: String(r.tieu_de)
        .split(';')
        .map(chu_)
        .filter(function (x) {
          return x;
        }),
      gop: khongDau_(r.gop) === 'co',
      batBuoc: khongDau_(r.bat_buoc) === 'co',
    };
  });
  return out;
}

function docQuyDoiCd_(ss) {
  var out = {};
  bang_(ss, TAB_CD.QUY_DOI).forEach(function (r) {
    var muc = chu_(r.muc).toUpperCase();
    var cu = chu_(r.gia_tri_cu);
    if (!muc || !cu) return;
    if (!out[muc]) out[muc] = {};
    out[muc][khongDau_(cu)] = { cu: cu, moi: chu_(r.gia_tri_moi) };
  });
  return out;
}

function docDaCo_(ss) {
  var out = {};
  var sh = ss.getSheetByName(TAB_CD.DA_CO);
  if (!sh || sh.getLastRow() < 2) return out;
  sh.getRange(2, 1, sh.getLastRow() - 1, 1)
    .getValues()
    .forEach(function (r) {
      var s = sdt_(r[0]);
      if (s.v && !s.loi) out[s.v] = true;
    });
  return out;
}

function ghiTab_(ss, ten, dau, dong) {
  var sh = ss.getSheetByName(ten) || ss.insertSheet(ten);
  sh.clearContents();
  sh.getRange(1, 1, 1, dau.length).setValues([dau]).setFontWeight('bold');
  if (dong.length) {
    sh.getRange(2, 1, dong.length, dau.length).setNumberFormat('@').setValues(dong);
  }
  sh.setFrozenRows(1);
  return sh;
}

/** Đọc tab cũ (chỉ đọc) theo cấu hình, trả { tabs, kq }. */
function chayChuyenDoi_(ss) {
  var ch = docCauHinhCd_(ss);
  var nguon = ch.file_nguon
    ? SpreadsheetApp.openById(
        /\/d\/([A-Za-z0-9_-]{20,})/.test(ch.file_nguon)
          ? /\/d\/([A-Za-z0-9_-]{20,})/.exec(ch.file_nguon)[1]
          : ch.file_nguon,
      )
    : ss;
  var mau = String(ch.tab_nguon || 'Lead MKT T*')
    .split(';')
    .map(chu_)
    .filter(function (x) {
      return x;
    })
    .map(mauTab_);
  var tabs = nguon
    .getSheets()
    .filter(function (sh) {
      var t = khongDau_(sh.getName());
      return mau.some(function (re) {
        return re.test(t);
      });
    })
    .map(function (sh) {
      return { ten: sh.getName(), dong: sh.getDataRange().getDisplayValues() };
    });
  return { tabs: tabs, kq: chuyenDoi_(tabs, ch, docCot_(ss), docQuyDoiCd_(ss), docDaCo_(ss)) };
}

/** Menu: đọc tab cũ (chỉ đọc), ghi đè 3 tab kết quả. */
function chuyenDoiTabCu() {
  var ss = SpreadsheetApp.getActive();
  var chay = chayChuyenDoi_(ss);
  var tabs = chay.tabs;
  var kq = chay.kq;
  ghiTab_(ss, TAB_CD.KET_QUA, KHUON_2027.concat(TRUY_VET), kq.ket);
  ghiTab_(ss, TAB_CD.XEM, ['Mức', 'Tab cũ', 'Dòng cũ', 'Cột', 'Giá trị cũ', 'Lý do'], kq.can);
  var tong = bangTongKet_(tabs.length, kq);
  ghiTab_(ss, TAB_CD.TONG, tong.dau, tong.dong);
  ss.toast(
    'Đã chuyển ' +
      kq.dem.xuat +
      ' dòng; cần xem: Sửa ' +
      kq.dem.can_sua +
      ', Lưu ý ' +
      kq.dem.can_luu_y +
      (kq.tabKhongDo.length
        ? '; không dò ra dòng tiêu đề: ' + kq.tabKhongDo.join(', ') + ' (xem TONG_KET)'
        : '') +
      '.',
    'HMT',
    10,
  );
}

// ---------- Đổ vào file 2027 (Q-115, 22/12/2026) ----------
// File «HMT · Lead MKT 2027» chia tab theo cơ sở (LeadMkt.gs). Bước này ghi dòng đã chuyển vào đúng tab cơ sở theo cột «Cơ sở»
// (ONLINE vào tab ONLINE). Cơ sở tự động (mặc định CS4, khoá co_so_tu_dong của CAU_HINH) KHÔNG đổ: tab đó lấy từ hệ thống.
// Dòng đổ vào mang «Nguồn dòng» = «chuyển đổi». Chạy lại: chỉ thay các dòng «chuyển đổi» đã đổ lần trước, đúng chỗ cũ; dòng nhân sự
// nhập mới (Nguồn dòng trống) không bị dời, không bị sửa. Cột «Cần xem» gộp các mục CAN_NGUOI_XEM của dòng cũ đó.
// File đích: khoá file_2027 của CAU_HINH (id hay đường dẫn; chỉ điền ở file thật, không đưa vào repo).
var DO_2027 = {
  DONG_DAU: 3, // trùng HMT.DONG_DAU của LeadMkt.gs
  SO_COT: 29, // 26 cột khuôn + Tháng + Cần xem + Nguồn dòng
  COT_NGUON_DONG: 29,
  // Cột «Cảnh báo» (Z) của tab đích là công thức mảng ở Z3 (Sheet tự tính): không ghi, không xoá. Nội dung cảnh báo của dòng
  // chuyển đổi đã có ở cột «Cần xem».
  COT_CANH_BAO: 26,
  // Cột ngày (Ngày giờ nhận, Ngày hẹn test, Ngày test, Ngày chốt): ghi ô ngày thật để lọc, sắp xếp được.
  COT_NGAY: [2, 22, 23, 24],
  DINH_DANG_NGAY: 'dd/mm/yyyy',
  NGUON: 'chuyển đổi',
  TU_DONG_MAC_DINH: 'CS4',
};

/** Các đoạn cột liên tiếp [cột đầu, số cột] của 1..soCot, bỏ cột boQua. Ví dụ (29, 26) → [[1, 25], [27, 3]]. */
function doanCotCd_(soCot, boQua) {
  var out = [];
  var dau = 1;
  for (var c = 1; c <= soCot + 1; c++) {
    if (c === boQua || c === soCot + 1) {
      if (c > dau) out.push([dau, c - dau]);
      dau = c + 1;
    }
  }
  return out;
}

/** Ô ngày thật từ ngày đã chuẩn hoá «yyyy-mm-dd»; chữ khác (trống, sai dạng) giữ nguyên. */
function oNgayCd_(v) {
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(chu_(v));
  return m ? new Date(+m[1], +m[2] - 1, +m[3]) : v;
}

/** Dòng 29 ô → giá trị ghi (cột ngày thành ô ngày) và định dạng từng ô (ngày: dd/mm/yyyy, còn lại chữ để giữ số 0 đầu SĐT). */
function giaTriGhiCd_(dong) {
  return {
    v: dong.map(function (r) {
      return r.map(function (x, i) {
        return DO_2027.COT_NGAY.indexOf(i + 1) >= 0 ? oNgayCd_(x) : x;
      });
    }),
    f: dong.map(function (r) {
      return r.map(function (_x, i) {
        return DO_2027.COT_NGAY.indexOf(i + 1) >= 0 ? DO_2027.DINH_DANG_NGAY : '@';
      });
    }),
  };
}

/**
 * Số dòng dữ liệu thật của tab đích (từ dòng đầu): dòng cuối có chữ ở một cột khác cột Cảnh báo. Không dùng getLastRow thẳng:
 * công thức mảng Cảnh báo ở Z3 có thể làm getLastRow tính quá dòng cuối thật, dòng mới sẽ bị nối xa phía dưới.
 */
function soDongDuLieuCd_(bang) {
  for (var i = bang.length - 1; i >= 0; i--) {
    for (var j = 0; j < bang[i].length; j++) {
      if (j !== DO_2027.COT_CANH_BAO - 1 && chu_(bang[i][j]) !== '') return i + 1;
    }
  }
  return 0;
}

/** Tab đích thiếu cột (khuôn cũ 26 cột) thì thêm cột ở cuối cho đủ DO_2027.SO_COT. */
function damBaoCotCd_(sh) {
  var co = sh.getMaxColumns();
  if (co < DO_2027.SO_COT) sh.insertColumnsAfter(co, DO_2027.SO_COT - co);
}

/**
 * Ghi một khối ô, KHÔNG bị kiểm dữ liệu chặn: tab mẫu có kiểm dữ liệu CHẶN (SĐT 10 số, ngày, danh sách chọn), ghi giá trị sai
 * sẽ ném lỗi và dừng giữa chừng. Cất luật kiểm của khối, gỡ, ghi, rồi gắn lại đúng luật cũ: ô sai hiện dấu đỏ của Sheet,
 * lý do đã có ở cột «Cần xem».
 */
function ghiVungCd_(o, v, f) {
  var kiem = o.getDataValidations();
  o.clearDataValidations();
  o.setNumberFormats(f);
  o.setValues(v);
  o.setDataValidations(kiem);
}

/** Tháng yyyy-mm của ngày đã chuẩn hoá «yyyy-mm-dd» (trống nếu không có ngày). */
function thangDo_(ngay) {
  var m = /^(\d{4})-(\d{2})/.exec(chu_(ngay));
  return m ? m[1] + '-' + m[2] : '';
}

/**
 * Nhóm dòng kết quả theo tab cơ sở đích. ket: dòng KET_QUA (26 cột + Tab cũ, Dòng cũ, Đã có); can: dòng CAN_NGUOI_XEM.
 * Trả { theoTab: {tên tab: [dòng 29 cột]}, dem: {tu_dong, thieu_co_so} }.
 */
function nhomDongDo_(ket, can, tuDong) {
  var xem = {};
  can.forEach(function (c) {
    var k = c[1] + '|' + c[2];
    (xem[k] = xem[k] || []).push(c[0] + ': ' + (c[3] ? c[3] + ' · ' : '') + c[5]);
  });
  var theoTab = {};
  var dem = { tu_dong: 0, thieu_co_so: 0 };
  ket.forEach(function (r) {
    var coSo = chu_(r[2]);
    if (!coSo) {
      dem.thieu_co_so++;
      return;
    }
    if (coSo === tuDong) {
      dem.tu_dong++;
      return;
    }
    var dong = r.slice(0, KHUON_2027.length);
    dong.push(thangDo_(r[1]), (xem[r[26] + '|' + r[27]] || []).join(' · '), DO_2027.NGUON);
    (theoTab[coSo] = theoTab[coSo] || []).push(dong);
  });
  return { theoTab: theoTab, dem: dem };
}

/**
 * Chỗ ghi trong tab đích. nguon: giá trị cột «Nguồn dòng» của các dòng dữ liệu hiện có (từ dòng đầu); soMoi: số dòng sẽ đổ.
 * Dòng «chuyển đổi» cũ được dùng lại theo thứ tự; thiếu thì nối sau dòng cuối; thừa thì xoá chữ.
 * Trả { ghi: [chỉ số dòng dữ liệu, 0 = dòng đầu], xoa: [chỉ số] }.
 */
function xepChoDo_(nguon, soMoi) {
  var cu = [];
  nguon.forEach(function (v, i) {
    if (chu_(v) === DO_2027.NGUON) cu.push(i);
  });
  var ghi = cu.slice(0, soMoi);
  for (var i = 0; ghi.length < soMoi; i++) ghi.push(nguon.length + i);
  return { ghi: ghi, xoa: cu.slice(soMoi) };
}

/** Ghi dòng vào các chỗ đã xếp: mỗi khoảng dòng liên tiếp, mỗi đoạn cột (bỏ cột Cảnh báo) một lần ghi. */
function ghiTheoCho_(sh, cho, dong) {
  var doan = doanCotCd_(DO_2027.SO_COT, DO_2027.COT_CANH_BAO);
  var i = 0;
  while (i < cho.length) {
    var j = i;
    while (j + 1 < cho.length && cho[j + 1] === cho[j] + 1) j++;
    var g = giaTriGhiCd_(dong.slice(i, j + 1));
    doan.forEach(function (d) {
      var cat = function (m) {
        return m.map(function (r) {
          return r.slice(d[0] - 1, d[0] - 1 + d[1]);
        });
      };
      ghiVungCd_(sh.getRange(DO_2027.DONG_DAU + cho[i], d[0], j - i + 1, d[1]), cat(g.v), cat(g.f));
    });
    i = j + 1;
  }
}

/** Xoá chữ một dòng dữ liệu (chỉ số từ dòng đầu), giữ cột Cảnh báo. */
function xoaDongCd_(sh, i) {
  doanCotCd_(DO_2027.SO_COT, DO_2027.COT_CANH_BAO).forEach(function (d) {
    sh.getRange(DO_2027.DONG_DAU + i, d[0], 1, d[1]).clearContent();
  });
}

/**
 * ĐÃ KHOÁ (Chat 19:55 28/12/2026): file 2027 chuyển sang khuôn gọn 18 cột (LeadMkt.gs, dữ liệu từ dòng 2), còn đường đổ này viết
 * cho khuôn 29 cột cũ (dữ liệu từ dòng 3, cột Cảnh báo Z): chạy sẽ ghi lệch cột, đè dữ liệu. Lead cũ đã vào file 2027 bằng
 * chuyenKhuonGon của LeadMkt.gs. Chỉ báo, không đụng file 2027. Phần dưới giữ lại để đối chiếu (doVaoFile2027Cu_).
 */
var DO_2027_KHOA =
  'Đã khoá «Đổ vào file 2027»: file 2027 nay là khuôn gọn 18 cột, đường đổ này viết cho khuôn 29 cột cũ nên sẽ ghi lệch cột. ' +
  'Lead cũ đã chuyển bằng «chuyenKhuonGon» trong file 2027. Không ghi gì.';

/** Menu: báo đã khoá, không đổ. Ném lỗi để thanh báo của Sheet hiện rõ (gọi từ trình soạn cũng thấy). */
function doVaoFile2027() {
  SpreadsheetApp.getActive().toast(DO_2027_KHOA, 'HMT', 15);
  throw new Error(DO_2027_KHOA);
}

/** Đường đổ cũ (khuôn 29 cột): chuyển đổi lại rồi đổ vào các tab cơ sở của file 2027. Không còn menu nào gọi. */
function doVaoFile2027Cu_() {
  var ss = SpreadsheetApp.getActive();
  var ch = docCauHinhCd_(ss);
  if (!ch.file_2027) {
    ss.toast('Chưa điền file_2027 trong CAU_HINH. Chưa đổ.', 'HMT', 8);
    return;
  }
  var dich = SpreadsheetApp.openById(
    /\/d\/([A-Za-z0-9_-]{20,})/.test(ch.file_2027)
      ? /\/d\/([A-Za-z0-9_-]{20,})/.exec(ch.file_2027)[1]
      : ch.file_2027,
  );
  var kq = chayChuyenDoi_(ss).kq;
  var nhom = nhomDongDo_(kq.ket, kq.can, ch.co_so_tu_dong || DO_2027.TU_DONG_MAC_DINH);
  var daDo = 0;
  var thieuTab = [];
  Object.keys(nhom.theoTab).forEach(function (ten) {
    var sh = dich.getSheetByName(ten);
    if (!sh) {
      thieuTab.push(ten);
      return;
    }
    damBaoCotCd_(sh);
    var het = Math.max(sh.getLastRow() - DO_2027.DONG_DAU + 1, 0);
    var bang = het > 0 ? sh.getRange(DO_2027.DONG_DAU, 1, het, DO_2027.SO_COT).getValues() : [];
    var nguon = bang.slice(0, soDongDuLieuCd_(bang)).map(function (r) {
      return r[DO_2027.COT_NGUON_DONG - 1];
    });
    var cho = xepChoDo_(nguon, nhom.theoTab[ten].length);
    cho.xoa.forEach(function (i) {
      xoaDongCd_(sh, i);
    });
    ghiTheoCho_(sh, cho.ghi, nhom.theoTab[ten]);
    daDo += nhom.theoTab[ten].length;
  });
  ss.toast(
    'Đã đổ ' +
      daDo +
      ' dòng. Bỏ: ' +
      nhom.dem.tu_dong +
      ' dòng cơ sở tự động, ' +
      nhom.dem.thieu_co_so +
      ' dòng thiếu cơ sở' +
      (thieuTab.length ? '; file 2027 chưa có tab ' + thieuTab.join(', ') : '') +
      '.',
    'HMT',
    10,
  );
}

// ---------- Thêm lead 2026 mới vào file 2027 (đợt cuối 31/12/2026, Chat 21:49 28/12) ----------
// File 2027 đã lên khuôn gọn 18 cột (LeadMkt.gs v12); khách 2026 ở tab «<cơ sở> 2026». Đợt cuối: lead 2026 mới phát sinh ở file cũ
// được ghi THÊM vào cuối tab đó; dòng đã có không sửa, không xoá. Đối theo SĐT (trống thì tên PH) + ngày nhận, đếm theo số lần.
var THEM_2026 = {
  HAU_TO: ' 2026', // tab khách cũ ở file 2027: «CS1 2026» (HMT.NAM_CU của LeadMkt.gs)
  NAM_MOI: '2027', // ngày nhận từ năm này ở file cũ: không ghi, chỉ báo (nhập ở tab 2027)
  DONG_DAU: 2, // khuôn gọn: dòng 1 tiêu đề, dữ liệu từ dòng 2 (HMT.DONG_DAU)
  SO_COT: 18, // HMT.SO_COT của LeadMkt.gs v12
  DONG_DAU_CU: 3, // tab «<cơ sở> (khuôn cũ)»: khuôn 29 cột, 2 dòng tiêu đề (HMT.DONG_DAU_TU_DONG)
  SO_COT_CU: 29, // HMT.SO_COT_CU
  CU_NOI_CAN_XEM: 28, // cột «Cần xem» của dòng 29 cột
  TAB_XEM: 'XEM_2026', // tab danh sách trong file chuyển đổi
  // Cột cập nhật khi lead đã có được sửa ở file cũ (Tháng, Năm theo Ngày nhận; Source theo Channel; không đụng ô tick, Mã lead).
  COT_SUA: [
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
    'GHI_CHU',
    'CHOT',
  ],
  // Tiêu đề cột ở file 2027 (HMT.TIEU_DE), để ghi danh sách.
  TEN_COT: {
    NGAY: 'Ngày nhận',
    CHANNEL: 'Channel',
    MEDIUM: 'Medium',
    PH: 'Tên phụ huynh',
    SDT: 'SĐT',
    HS: 'Tên học sinh',
    KHOI: 'Khối',
    NHU_CAU: 'Nhu cầu',
    NGUOI: 'Phụ trách',
    GIAI_DOAN: 'Giai đoạn',
    NHOM_CON: 'Lý do',
    GHI_CHU: 'Ghi chú',
    CHOT: 'Ngày chốt',
  },
  // Cột khuôn gọn (HMT.COT của LeadMkt.gs v12; v12 thêm Source trước Channel).
  COT: {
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
  // Cột khuôn 29 cột (KHUON_2027 + Tháng, Cần xem, Nguồn dòng) lấy sang (HMT.CU của LeadMkt.gs).
  CU_SOURCE: 4, // Source ở khuôn 29 cột; chỉ dùng khi DANH_MUC file 2027 không có Channel đó
  CU: {
    MA: 1,
    NGAY: 2,
    CHANNEL: 5,
    MEDIUM: 6,
    PH: 8,
    SDT: 9,
    HS: 10,
    KHOI: 11,
    NHU_CAU: 15,
    NGUOI: 16,
    GIAI_DOAN: 17,
    NHOM_CON: 18,
    CHOT: 24,
    GHI_CHU: 25,
  },
  // Cột bị bỏ khi gọn: nối vào Ghi chú «Tên: giá trị» (HMT.CU_NOI của LeadMkt.gs v12), thêm «Cần xem».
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
    ['Cần xem', 28],
  ],
};

/**
 * «yyyy-mm-dd» → [ô ngày 0 giờ theo múi giờ tz của file 2027, tháng (số), năm (số)]; sai dạng → [giữ nguyên, '', ''].
 * Tháng, Năm là SỐ như thangNam_ của LeadMkt.gs v12.
 */
function ngayGon_(v, tz) {
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(chu_(v));
  return m ? [Utilities.parseDate(m[0], tz, 'yyyy-MM-dd'), +m[2], +m[1]] : [v, '', ''];
}

/** Ô ngày (ô ngày thật hay chữ) → «yyyy-mm-dd» theo múi giờ tz; không đọc được thì giữ chữ. */
function ngayChu_(v, tz) {
  if (Object.prototype.toString.call(v) === '[object Date]')
    return Utilities.formatDate(v, tz, 'yyyy-MM-dd');
  var d = ngay_(v);
  return d.v && !d.loi ? d.v : chu_(v);
}

/** Giá trị cột bị bỏ khi nối vào Ghi chú: ngày (ô ngày hay «yyyy-mm-dd») ghi «dd/mm/yyyy» như dongGon_ của LeadMkt.gs. */
function ngayGhiChu_(v, tz) {
  if (Object.prototype.toString.call(v) === '[object Date]')
    return Utilities.formatDate(v, tz, 'dd/MM/yyyy');
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(chu_(v));
  return m ? m[3] + '/' + m[2] + '/' + m[1] : chu_(v);
}

/**
 * Một dòng 29 cột (nhomDongDo_) → 18 cột khuôn gọn, như dongGon_ + ghiThangNam_ + ghiSource_ của LeadMkt.gs v12: thiếu ngày nhận thì
 * Tháng, Năm lấy theo mã lead chuyển đổi «CU-T12-2026-…».
 */
function dongGonCd_(r, tz, src) {
  var U = THEM_2026.CU;
  var C = THEM_2026.COT;
  var o = [];
  for (var i = 0; i < THEM_2026.SO_COT; i++) o.push('');
  Object.keys(U).forEach(function (k) {
    o[C[k] - 1] = r[U[k] - 1] === null || r[U[k] - 1] === undefined ? '' : r[U[k] - 1];
  });
  var n = ngayGon_(ngayChu_(o[C.NGAY - 1], tz), tz);
  var ma = /^CU-T(\d{1,2})-(\d{4})-/.exec(chu_(o[C.MA - 1]));
  o[C.NGAY - 1] = n[0];
  o[C.THANG - 1] = n[1] || (ma ? +ma[1] : '');
  o[C.NAM - 1] = n[2] || (ma ? +ma[2] : '');
  o[C.CHOT - 1] = ngayGon_(ngayChu_(o[C.CHOT - 1], tz), tz)[0];
  o[C.SOURCE - 1] = (src || {})[chu_(o[C.CHANNEL - 1])] || chu_(r[THEM_2026.CU_SOURCE - 1]);
  var sdt = sdt_(o[C.SDT - 1]);
  if (!sdt.loi) o[C.SDT - 1] = sdt.v;
  var g = chu_(o[C.GHI_CHU - 1]);
  THEM_2026.CU_NOI.forEach(function (x) {
    var v = ngayGhiChu_(r[x[1] - 1], tz);
    if (!v || (x[0] === 'Trường' && g.toLowerCase().indexOf(v.toLowerCase()) >= 0)) return;
    g += (g ? ' · ' : '') + x[0] + ': ' + v;
  });
  o[C.GHI_CHU - 1] = g;
  return o;
}

/**
 * DANH_MUC của file 2027 (cột A loại, B tên, C cha, E đang dùng «Có»), như docDm_ của LeadMkt.gs v12.
 * Trả { src: Channel → Source, con: { MEDIUM: { Channel: [Medium] }, NHOM_CON: { Giai đoạn: [Lý do] } } }.
 */
function dmDich_(dich) {
  var dm = dich.getSheetByName('DANH_MUC');
  var out = { src: {}, con: { MEDIUM: {}, NHOM_CON: {} } };
  if (!dm || dm.getLastRow() < 2) return out;
  dm.getRange(2, 1, dm.getLastRow() - 1, 5)
    .getValues()
    .forEach(function (r) {
      var loai = chu_(r[0]);
      var ten = chu_(r[1]);
      var cha = chu_(r[2]);
      if (!ten) return;
      if (loai === 'CHANNEL') out.src[ten] = cha;
      if (out.con[loai] && chu_(r[4]) === 'Có')
        (out.con[loai][cha] = out.con[loai][cha] || []).push(ten);
    });
  return out;
}

/** Khoá đối: SĐT 10 số (trống hoặc sai thì «PH:<tên PH bỏ dấu>») + «|» + ngày nhận yyyy-mm-dd. ngay: chữ yyyy-mm-dd. */
function khoaThem_(sdt, ph, ngay) {
  var s = sdt_(sdt);
  return (s.v && !s.loi ? s.v : 'PH:' + khongDau_(chu_(ph))) + '|' + chu_(ngay);
}

/**
 * Chọn dòng cần thêm. moi: dòng 29 cột của một cơ sở (file cũ, theo thứ tự); khoaCo: khoá các dòng đã có ở tab đích.
 * Đếm theo số lần: khoá có k lần ở đích thì k dòng đầu cùng khoá ở file cũ coi là đã có. Ngày từ năm NAM_MOI: bỏ, đếm riêng.
 * tz: múi giờ file 2027; src: Channel → Source (dmDich_). Trả { them: [dòng 18 cột], daCo, nam2027 }.
 */
function chonDongThem_(moi, khoaCo, tz, src) {
  var con = {};
  khoaCo.forEach(function (k) {
    con[k] = (con[k] || 0) + 1;
  });
  var out = { them: [], daCo: 0, nam2027: 0 };
  moi.forEach(function (r) {
    var ngay = chu_(r[1]);
    if (ngay.slice(0, 4) >= THEM_2026.NAM_MOI) {
      out.nam2027++;
      return;
    }
    var k = khoaThem_(r[8], r[7], ngay);
    if (con[k] > 0) {
      con[k]--;
      out.daCo++;
      return;
    }
    out.them.push(dongGonCd_(r, tz, src));
  });
  return out;
}

/** Tab đích khuôn gọn: các dòng (từ dòng 2) tới dòng cuối có SĐT, tên PH hay Mã lead. */
function docTabGon_(sh) {
  var C = THEM_2026.COT;
  var n = Math.max(sh.getLastRow() - THEM_2026.DONG_DAU + 1, 0);
  var v = n ? sh.getRange(THEM_2026.DONG_DAU, 1, n, THEM_2026.SO_COT).getValues() : [];
  var cuoi = 0;
  v.forEach(function (r, i) {
    if (chu_(r[C.SDT - 1]) || chu_(r[C.PH - 1]) || chu_(r[C.MA - 1])) cuoi = i + 1;
  });
  return { dong: v.slice(0, cuoi), soDong: cuoi };
}

/** Khoá đối của một dòng khuôn gọn. */
function khoaGon_(r, tz) {
  var C = THEM_2026.COT;
  return khoaThem_(r[C.SDT - 1], r[C.PH - 1], ngayChu_(r[C.NGAY - 1], tz));
}

/** Khoá đối của một dòng 29 cột (bản lúc chuyển, hay file cũ qua bộ quy đổi). */
function khoaCu_(r, tz) {
  var U = THEM_2026.CU;
  return khoaThem_(r[U.SDT - 1], r[U.PH - 1], ngayChu_(r[U.NGAY - 1], tz));
}

/**
 * Bản lúc chuyển của cơ sở: tab ẩn «<cơ sở> (khuôn cũ)» của file 2027 (chuyenKhuonGon của LeadMkt.gs đặt tên).
 * Có nhiều bản («(khuôn cũ 2)»…) thì lấy số lớn nhất, là lần chuyển sau cùng. Không có thì null.
 */
function tabKhuonCu_(dich, coSo) {
  var tot = null;
  var so = 0;
  dich.getSheets().forEach(function (sh) {
    var t = sh.getName();
    var m = /^(.*) \(khuôn cũ(?: (\d+))?\)$/.exec(t);
    if (!m || m[1] !== coSo) return;
    var n = m[2] ? +m[2] : 1;
    if (n > so) {
      tot = sh;
      so = n;
    }
  });
  return tot;
}

/** Dòng dữ liệu 29 cột (từ dòng 3) của tab khuôn cũ; dòng trống bỏ, như chuyenKhuonGon. */
function docKhuonCu_(sh) {
  var U = THEM_2026.CU;
  var n = Math.max(sh.getLastRow() - THEM_2026.DONG_DAU_CU + 1, 0);
  var v = n ? sh.getRange(THEM_2026.DONG_DAU_CU, 1, n, THEM_2026.SO_COT_CU).getValues() : [];
  return v.filter(function (r) {
    return [U.MA, U.PH, U.SDT, U.HS, U.GHI_CHU].some(function (c) {
      return chu_(r[c - 1]) !== '';
    });
  });
}

/**
 * Ghép bản lúc chuyển (mot) với file cũ bây giờ (hai), cùng một cơ sở, mỗi dòng ghép tối đa một lần. Ba lượt:
 *  1. cùng Mã lead (tab nguồn + số dòng: CU-Tmm-2026-nnnn) và cùng khoá SĐT + ngày;
 *  2. cùng khoá, theo thứ tự trùng (số dòng lệch vì có dòng chèn ở trên);
 *  3. cùng Mã lead, khoá đổi đúng một nửa (SĐT hay ngày nhận đã sửa ở file cũ) và cùng tên PH (bỏ dấu), để số dòng lệch không ghép nhầm người.
 * Trả { cap: [[i mot, i hai]], motLe: [i mot không ghép được], haiLe: [i hai không ghép được] }.
 */
function ghepBaBen_(mot, hai, tz) {
  var U = THEM_2026.CU;
  var dung = {};
  var cap = [];
  var khoaMot = mot.map(function (r) {
    return khoaCu_(r, tz);
  });
  var khoaHai = hai.map(function (r) {
    return khoaCu_(r, tz);
  });
  var theoMa = {};
  hai.forEach(function (r, j) {
    var m = chu_(r[U.MA - 1]);
    if (m) (theoMa[m] = theoMa[m] || []).push(j);
  });
  var lay = function (i, dk) {
    var j = (theoMa[chu_(mot[i][U.MA - 1])] || []).filter(function (x) {
      return !dung[x] && dk(x);
    })[0];
    if (j === undefined) return false;
    dung[j] = 1;
    cap.push([i, j]);
    return true;
  };
  // Lượt 1: cùng mã, cùng khoá.
  var con = mot
    .map(function (_r, i) {
      return i;
    })
    .filter(function (i) {
      return !lay(i, function (j) {
        return khoaHai[j] === khoaMot[i];
      });
    });
  // Lượt 2: cùng khoá, theo thứ tự.
  var theoKhoa = {};
  hai.forEach(function (_r, j) {
    if (!dung[j]) (theoKhoa[khoaHai[j]] = theoKhoa[khoaHai[j]] || []).push(j);
  });
  con = con.filter(function (i) {
    var ds = theoKhoa[khoaMot[i]];
    while (ds && ds.length && dung[ds[0]]) ds.shift();
    if (!ds || !ds.length) return true;
    var j = ds.shift();
    dung[j] = 1;
    cap.push([i, j]);
    return false;
  });
  // Lượt 3: cùng mã, khoá đổi ĐÚNG MỘT nửa (giữ SĐT đổi ngày, hay giữ ngày đổi SĐT) và cùng tên PH (bỏ dấu).
  // Mã theo vị trí dòng: dòng dời thì cùng mã là người khác, nên đổi cả hai nửa hay khác tên PH thì không ghép (ra soát 23:14).
  var motLe = con.filter(function (i) {
    return !lay(i, function (j) {
      var a = khoaMot[i].split('|');
      var b = khoaHai[j].split('|');
      var ph = khongDau_(mot[i][U.PH - 1]);
      return (a[0] === b[0]) !== (a[1] === b[1]) && ph !== '' && ph === khongDau_(hai[j][U.PH - 1]);
    });
  });
  var haiLe = [];
  hai.forEach(function (_r, j) {
    if (!dung[j]) haiLe.push(j);
  });
  return { cap: cap, motLe: motLe, haiLe: haiLe };
}

/** Dòng 29 cột → 18 cột để so (bỏ «Cần xem»: bản lúc chuyển không ghi nó vào tab 2026). */
function gonSo_(r, tz, src) {
  var x = r.slice();
  x[THEM_2026.CU_NOI_CAN_XEM - 1] = '';
  return dongGonCd_(x, tz, src);
}

/** Giá trị để so: ngày → yyyy-mm-dd, SĐT → 10 số, còn lại chữ gọn. k: khoá cột trong THEM_2026.COT. */
function giaTriSo_(k, v, tz) {
  if (k === 'NGAY' || k === 'CHOT') return ngayChu_(v, tz);
  if (k === 'SDT') {
    var s = sdt_(v);
    return s.v && !s.loi ? s.v : chu_(v);
  }
  return chu_(v);
}

/**
 * So ba bên một dòng: g1 bản lúc chuyển, g2 file cũ bây giờ (đều 18 cột, gonSo_), r3 dòng tab «<cơ sở> 2026» bây giờ.
 * Cột g2 khác g1: r3 còn bằng g1 thì sửa theo g2; r3 đã bằng g2 thì thôi; r3 khác cả hai thì vướng (không ghi).
 * Trả { sua: [[khoá cột, giá trị mới]], vuong: [[khoá cột, g1, g2, r3]] }.
 */
function soBaBen_(g1, g2, r3, tz) {
  var C = THEM_2026.COT;
  var out = { sua: [], vuong: [] };
  THEM_2026.COT_SUA.forEach(function (k) {
    var c = C[k] - 1;
    var a = giaTriSo_(k, g1[c], tz);
    var b = giaTriSo_(k, g2[c], tz);
    var t = giaTriSo_(k, r3[c], tz);
    if (a === b || t === b) return;
    if (t === a) out.sua.push([k, g2[c]]);
    else out.vuong.push([k, a, b, t]);
  });
  return out;
}

/** Luật danh sách chọn như luatDs_ của LeadMkt.gs; danh sách rỗng thì null (không luật). */
function luatCd_(ds) {
  return ds && ds.length
    ? SpreadsheetApp.newDataValidation().requireValueInList(ds, true).setAllowInvalid(false).build()
    : null;
}

/** Gắn lại danh sách Medium theo Channel, Lý do theo Giai đoạn cho n dòng từ dòng r (như ganDsVung_ của LeadMkt.gs). */
function ganDsConCd_(sh, r, n, dm) {
  var C = THEM_2026.COT;
  [
    ['MEDIUM', C.CHANNEL, C.MEDIUM],
    ['NHOM_CON', C.GIAI_DOAN, C.NHOM_CON],
  ].forEach(function (x) {
    sh.getRange(r, x[2], n, 1).setDataValidations(
      sh
        .getRange(r, x[1], n, 1)
        .getValues()
        .map(function (v) {
          return [luatCd_(dm.con[x[0]][chu_(v[0])])];
        }),
    );
  });
}

/** Ghi các ô cần sửa của một dòng tab đích. Ngày nhận kéo theo Tháng, Năm; Channel kéo theo Source; rồi gắn lại danh sách con. */
function ghiSua_(sh, dong, sua, dm, tz) {
  var C = THEM_2026.COT;
  sua.forEach(function (s) {
    var k = s[0];
    var o = sh.getRange(dong, C[k]);
    if (k === 'NGAY' || k === 'CHOT') {
      var n = ngayGon_(ngayChu_(s[1], tz), tz);
      o.setNumberFormat(DO_2027.DINH_DANG_NGAY).setValue(n[0]);
      if (k === 'NGAY' && n[1]) sh.getRange(dong, C.THANG, 1, 2).setValues([[n[1], n[2]]]);
      return;
    }
    if (k === 'SDT') o.setNumberFormat('@');
    o.setValue(s[1]);
    if (k === 'CHANNEL') sh.getRange(dong, C.SOURCE).setValue(dm.src[chu_(s[1])] || '');
  });
  ganDsConCd_(sh, dong, 1, dm);
}

/** Ghi dòng mới sau dòng cuối có dữ liệu của tab đích. */
function ghiThem_(sh, soDong, them, dm) {
  if (!them.length) return;
  var C = THEM_2026.COT;
  var dau = THEM_2026.DONG_DAU + soDong;
  var can = dau + them.length - 1;
  if (sh.getMaxRows() < can) sh.insertRowsAfter(sh.getMaxRows(), can - sh.getMaxRows());
  var f = them.map(function (r) {
    return r.map(function (_x, i) {
      if (i + 1 === C.NGAY || i + 1 === C.CHOT) return DO_2027.DINH_DANG_NGAY;
      return i + 1 === C.THANG || i + 1 === C.NAM ? '0' : '@';
    });
  });
  ghiVungCd_(sh.getRange(dau, 1, them.length, THEM_2026.SO_COT), them, f);
  ganDsConCd_(sh, dau, them.length, dm);
}

/**
 * Mã lead cho dòng thêm. Mã CU-Tmm-2026-nnnn theo SỐ DÒNG của tab tháng ở file cũ, nên chèn hay xoá dòng thì trùng mã người khác
 * (bộ nạp dùng mã làm legacy_ref). Mã đã có (maCo: mã ở tab 2026, ở bản lúc chuyển, mã vừa cấp) thì thêm hậu tố «-2», «-3»…; ghi vào maCo.
 */
function maKhongTrung_(ma, maCo) {
  var m = ma;
  var so = 2;
  while (!m || maCo[m]) m = (ma || 'CU-2026') + '-' + so++;
  maCo[m] = 1;
  return m;
}

/**
 * Một cơ sở: so ba bên (bản lúc chuyển, file cũ bây giờ, tab 2026 bây giờ), rồi chọn dòng thêm.
 * Không có tab khuôn cũ thì chỉ thêm dòng (đối theo cả tab đích). Trả { sua: [{dong, sua}], them, daCo, nam2027, xem: [dòng danh sách] }.
 */
function soCoSo_(coSo, hai, tab3, sh1, tz, dm) {
  var C = THEM_2026.COT;
  var U = THEM_2026.CU;
  var xem = [];
  var sua = [];
  var moi = hai;
  var maMot = {};
  var khoa3 = tab3.dong.map(function (r) {
    return khoaGon_(r, tz);
  });
  if (sh1) {
    var mot = docKhuonCu_(sh1);
    var gh = ghepBaBen_(mot, hai, tz);
    var viTri = {};
    tab3.dong.forEach(function (r, i) {
      var m = chu_(r[C.MA - 1]);
      if (m && !(m in viTri)) viTri[m] = i;
    });
    mot.forEach(function (r) {
      maMot[chu_(r[U.MA - 1])] = 1;
    });
    // Chỉ bỏ đúng các dòng tab 2026 đã ghép (theo vị trí), không bỏ theo mã: dòng thêm ở lần trước giữ trong khoá đối (ra soát 23:14).
    var daGhep = {};
    gh.cap.forEach(function (p) {
      var k = viTri[chu_(mot[p[0]][U.MA - 1])];
      if (k !== undefined) daGhep[k] = 1;
    });
    khoa3 = tab3.dong
      .filter(function (_r, i) {
        return !daGhep[i];
      })
      .map(function (r) {
        return khoaGon_(r, tz);
      });
    moi = gh.haiLe.map(function (j) {
      return hai[j];
    });
    gh.motLe.forEach(function (i) {
      xem.push(['Không còn ở file cũ (không xoá)', coSo, chu_(mot[i][U.MA - 1]), '', '', '', '']);
    });
    gh.cap.forEach(function (p) {
      var ma = chu_(mot[p[0]][U.MA - 1]);
      var k3 = viTri[ma];
      if (k3 === undefined) {
        xem.push(['Không thấy ở tab 2026', coSo, ma, '', '', '', '']);
        return;
      }
      var g1 = gonSo_(mot[p[0]], tz, dm.src);
      var g2 = gonSo_(hai[p[1]], tz, dm.src);
      var s = soBaBen_(g1, g2, tab3.dong[k3], tz);
      s.vuong.forEach(function (v) {
        xem.push([
          'Vướng: tab 2026 cũng đã sửa (không ghi)',
          coSo,
          ma,
          THEM_2026.TEN_COT[v[0]],
          v[1],
          v[2],
          v[3],
        ]);
      });
      s.sua.forEach(function (x) {
        xem.push([
          'Cập nhật',
          coSo,
          ma,
          THEM_2026.TEN_COT[x[0]],
          giaTriSo_(x[0], g1[C[x[0]] - 1], tz),
          giaTriSo_(x[0], x[1], tz),
          '',
        ]);
      });
      if (s.sua.length) sua.push({ dong: THEM_2026.DONG_DAU + k3, sua: s.sua });
    });
  }
  var chon = chonDongThem_(moi, khoa3, tz, dm.src);
  var maCo = {};
  tab3.dong.forEach(function (r) {
    maCo[chu_(r[C.MA - 1])] = 1;
  });
  Object.keys(maMot).forEach(function (m) {
    maCo[m] = 1;
  });
  chon.them.forEach(function (r) {
    var cu = chu_(r[C.MA - 1]);
    r[C.MA - 1] = maKhongTrung_(cu, maCo);
    xem.push([
      maMot[cu]
        ? 'Thêm dòng · Cần xem: mã cũ ' + cu + ' (theo vị trí dòng) là người khác ở bản lúc chuyển'
        : 'Thêm dòng',
      coSo,
      r[C.MA - 1],
      '',
      '',
      chu_(r[C.PH - 1]) + ' · ' + chu_(r[C.SDT - 1]),
      '',
    ]);
  });
  return { sua: sua, them: chon.them, daCo: chon.daCo, nam2027: chon.nam2027, xem: xem };
}

/**
 * Đợt cuối 31/12: thêm lead 2026 mới, cập nhật lead đã có (so ba bên) ở tab «<cơ sở> 2026» của file 2027.
 * chayThu: chỉ đếm và ghi danh sách vào tab XEM_2026 của file chuyển đổi, không ghi gì vào file 2027.
 * Không xoá dòng, không xoá tab «(khuôn cũ)». Chạy lại: không thêm trùng, ô đã cập nhật không cập nhật lại.
 */
function dongBo2026_(chayThu) {
  var ss = SpreadsheetApp.getActive();
  var ch = docCauHinhCd_(ss);
  if (!ch.file_2027) {
    ss.toast('Chưa điền file_2027 trong CAU_HINH. Chưa chạy.', 'HMT', 8);
    return;
  }
  var dich = SpreadsheetApp.openById(
    /\/d\/([A-Za-z0-9_-]{20,})/.test(ch.file_2027)
      ? /\/d\/([A-Za-z0-9_-]{20,})/.exec(ch.file_2027)[1]
      : ch.file_2027,
  );
  var tz = dich.getSpreadsheetTimeZone();
  var dm = dmDich_(dich);
  var kq = chayChuyenDoi_(ss).kq;
  var nhom = nhomDongDo_(kq.ket, kq.can, ch.co_so_tu_dong || DO_2027.TU_DONG_MAC_DINH);
  var xem = [];
  var bao = [];
  var thieuTab = [];
  var khongCu = [];
  var tong = { them: 0, daCo: 0, nam2027: 0, dongSua: 0, o: 0, vuong: 0 };
  Object.keys(nhom.theoTab).forEach(function (coSo) {
    var ten = coSo + THEM_2026.HAU_TO;
    var sh = dich.getSheetByName(ten);
    if (!sh) {
      thieuTab.push(ten);
      return;
    }
    var tab3 = docTabGon_(sh);
    var sh1 = tabKhuonCu_(dich, coSo);
    if (!sh1) khongCu.push(coSo);
    var r = soCoSo_(coSo, nhom.theoTab[coSo], tab3, sh1, tz, dm);
    if (!chayThu) {
      r.sua.forEach(function (x) {
        ghiSua_(sh, x.dong, x.sua, dm, tz);
      });
      ghiThem_(sh, tab3.soDong, r.them, dm);
    }
    var o = r.sua.reduce(function (a, x) {
      return a + x.sua.length;
    }, 0);
    var vuong = r.xem.filter(function (x) {
      return x[0].indexOf('Vướng') === 0;
    }).length;
    tong.them += r.them.length;
    tong.daCo += r.daCo;
    tong.nam2027 += r.nam2027;
    tong.dongSua += r.sua.length;
    tong.o += o;
    tong.vuong += vuong;
    xem = xem.concat(r.xem);
    bao.push(
      ten +
        ': thêm ' +
        r.them.length +
        ', sửa ' +
        r.sua.length +
        ' dòng (' +
        o +
        ' ô), vướng ' +
        vuong,
    );
  });
  ghiTab_(
    ss,
    THEM_2026.TAB_XEM,
    ['Việc', 'Cơ sở', 'Mã lead', 'Cột', 'Bản lúc chuyển', 'File cũ nay', 'Tab 2026 nay'],
    xem,
  );
  console.log((chayThu ? 'CHẠY THỬ ' : '') + 'Lead 2026: ' + bao.join('; '));
  ss.toast(
    (chayThu ? 'CHẠY THỬ, chưa ghi gì vào file 2027. Sẽ ' : 'Đã ') +
      'thêm ' +
      tong.them +
      ' dòng (đã có ' +
      tong.daCo +
      '), cập nhật ' +
      tong.dongSua +
      ' dòng (' +
      tong.o +
      ' ô); vướng ' +
      tong.vuong +
      ' ô. Danh sách ở tab ' +
      THEM_2026.TAB_XEM +
      '.' +
      (tong.nam2027 ? ' Bỏ ' + tong.nam2027 + ' dòng ngày nhận từ 2027 (nhập ở tab 2027).' : '') +
      (thieuTab.length ? ' File 2027 chưa có tab ' + thieuTab.join(', ') + '.' : '') +
      (khongCu.length
        ? ' Không có tab khuôn cũ của ' + khongCu.join(', ') + ': chỉ thêm dòng.'
        : '') +
      ' Bỏ: ' +
      nhom.dem.tu_dong +
      ' dòng cơ sở tự động, ' +
      nhom.dem.thieu_co_so +
      ' dòng thiếu cơ sở.',
    'HMT',
    20,
  );
}

/** Menu: chạy thử (không ghi file 2027). */
function themLead2026ChayThu() {
  dongBo2026_(true);
}

/** Menu: thêm và cập nhật lead 2026 ở file 2027. */
function themLead2026() {
  dongBo2026_(false);
}
