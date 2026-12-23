/**
 * Gom dữ liệu nguồn của các cơ sở thành các tab đúng khuôn nạp, làm sạch tự động, ghi chỗ cần người xem.
 * Hàm gomTatCa_ không đụng bảng tính (dễ kiểm thử): nhận dòng nguồn đã đọc, trả các tab và danh sách cần xem.
 * Luật áp dụng: docs/nghiep-vu/nap-du-lieu.md (sau mig 811–817), QUYET-DINH 08/12 16:43 và 23:49.
 */

/** Một dòng cần người xem: Sửa (hệ thống sẽ báo Lỗi/Hoãn nếu để nguyên) hoặc Lưu ý (vẫn nạp được). */
function ghiXem_(kq, coSo, tab, nguon, cot, giaTri, muc, vanDe) {
  kq.xem.push([
    coSo,
    tab,
    nguon ? nguon._tab + ' dòng ' + nguon._dong : '',
    cot,
    giaTri === undefined ? '' : String(giaTri),
    muc,
    vanDe,
  ]);
}

/** Lấy giá trị sạch; có lỗi thì ghi vào tab cần xem. */
function sach_(kq, coSo, tab, nguon, cot, r, muc) {
  if (r.loi) ghiXem_(kq, coSo, tab, nguon, cot, r.v, muc || 'Sửa', r.loi);
  return r.v;
}

var nguonCot_ = function (src) {
  return { nguon_tab: src._tab, nguon_dong: src._dong };
};

/** Người dùng: file người dùng thường dùng chung cho mọi cơ sở, nên gộp theo tên đăng nhập. */
function gomNguoiDung_(kq, cs, rows, ctx) {
  var T = '00_NGUOIDUNG';
  rows.forEach(function (s) {
    var username = chu_(s.username).toLowerCase();
    if (!username) return;
    if (ctx.daCoUser[username]) return;
    ctx.daCoUser[username] = true;
    var vaiTro = chu_(s.vai_tro);
    vaiTro = /^[A-Z_]+$/.test(vaiTro)
      ? vaiTro
      : sach_(kq, cs.ma, T, s, 'vai_tro', quyDoi_(ctx.quyDoi, 'VAI_TRO', vaiTro, true));
    // Không nạp Admin từ file (anh chốt 08/12 16:43 câu 8): Admin đầu tiên tạo bằng Bootstrap.
    if (vaiTro === 'ADMIN') {
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'vai_tro',
        'ADMIN',
        'Lưu ý',
        'Không nạp Admin từ file: dòng này bỏ khỏi tab xuất',
      );
      return;
    }
    var truyCap = chu_(s.co_so_truy_cap)
      .split(/[,;]/)
      .map(chu_)
      .filter(function (x) {
        return x;
      })
      .map(function (x) {
        return x.toUpperCase() === 'ALL'
          ? 'ALL'
          : sach_(kq, cs.ma, T, s, 'co_so_truy_cap', coSo_(x, ctx.coSo));
      });
    if (truyCap.length > 1)
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'co_so_truy_cap',
        truyCap.join(','),
        'Lưu ý',
        'Nhiều cơ sở: cơ sở đầu là chính, còn lại Admin gán tay',
      );
    kq.tab[T].push({
      username: username,
      ho_ten: chu_(s.ho_ten),
      ma_nv: maTruocGach_(s.ma_nv),
      vai_tro: vaiTro,
      co_so_truy_cap: truyCap.join(','),
      trang_thai: chu_(s.trang_thai),
      email: chu_(s.email).toLowerCase(),
      quan_ly: chu_(s.quan_ly).toLowerCase(),
    });
  });
}

/** Lớp: lớp hai buổi mỗi tuần (ô Lớp gộp hai dòng) nối hai lịch bằng «; ». */
function gomLop_(kq, cs, rows, ctx) {
  var T = '03_LOP';
  var gop = [];
  rows.forEach(function (s) {
    var ma = chu_(s.lop);
    if (!ma && chu_(s.lich_hoc) && gop.length) {
      gop[gop.length - 1].lich.push(chu_(s.lich_hoc));
      return;
    }
    if (!ma) return;
    gop.push({ s: s, ma: ma, lich: [chu_(s.lich_hoc)] });
  });
  gop.forEach(function (x) {
    var s = x.s;
    if (ctx.lopTheoMa[x.ma]) {
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'ma_lop_cu',
        x.ma,
        'Sửa',
        ctx.lopTheoMa[x.ma].co_so === cs.ma
          ? 'Mã lớp cũ trùng trong cơ sở'
          : 'Mã lớp cũ trùng với lớp của ' +
              ctx.lopTheoMa[x.ma].co_so +
              ' (mã cũ phải khác nhau giữa các cơ sở)',
      );
      return;
    }
    var rieng = khongDau_(s.nhom_lop).indexOf('rieng') >= 0;
    var phanLoai = khongDau_(s.phan_loai);
    phanLoai =
      phanLoai === 'co ban'
        ? 'CB'
        : phanLoai === 'nang cao'
          ? 'NC'
          : chu_(s.phan_loai).toUpperCase();
    var tinhTrang = sach_(
      kq,
      cs.ma,
      T,
      s,
      'tinh_trang',
      quyDoi_(ctx.quyDoi, 'LOP_TINH_TRANG', s.tinh_trang, false),
    );
    if (!tinhTrang) ghiXem_(kq, cs.ma, T, s, 'tinh_trang', '', 'Sửa', 'Thiếu tình trạng lớp');
    var row = {
      ma_lop_cu: x.ma,
      loai_lop: rieng ? 'Lớp riêng' : 'Lớp chung',
      phan_loai: phanLoai,
      trinh_do: chu_(s.trinh_do).toUpperCase(),
      nam_hoc: chu_(s.nam_hoc),
      mon: sach_(kq, cs.ma, T, s, 'mon', quyDoi_(ctx.quyDoi, 'MON', s.mon, false)),
      khoi: sach_(kq, cs.ma, T, s, 'khoi', khoiTuMaLop_(x.ma)),
      lich_hoc: sach_(kq, cs.ma, T, s, 'lich_hoc', lich_(x.lich.join('; '))),
      thoi_luong_buoi: sach_(kq, cs.ma, T, s, 'thoi_luong_buoi', so_(s.thoi_luong)),
      so_buoi: sach_(kq, cs.ma, T, s, 'so_buoi', so_(s.so_buoi)),
      so_buoi_da_hoc: sach_(kq, cs.ma, T, s, 'so_buoi_da_hoc', so_(s.so_buoi_da_hoc)),
      tong_so_buoi: sach_(kq, cs.ma, T, s, 'tong_so_buoi', so_(s.tong_so_buoi)),
      ma_gv: maTruocGach_(s.giao_vien),
      ngay_khai_giang: sach_(kq, cs.ma, T, s, 'ngay_khai_giang', ngay_(s.ngay_kg)),
      si_so_toi_da: sach_(kq, cs.ma, T, s, 'si_so_toi_da', so_(s.si_so)),
      tinh_trang: tinhTrang,
      hinh_thuc: sach_(
        kq,
        cs.ma,
        T,
        s,
        'hinh_thuc',
        quyDoi_(ctx.quyDoi, 'HINH_THUC', s.hinh_thuc, false),
      ),
      co_so: cs.ma,
    };
    // Q-127 (anh 15:44 22/12): «Đóng» trên Sheet là ngừng tuyển, lớp vẫn chạy (quy đổi sang «Đang chạy»). Chỉ «Đã đóng», «Kết thúc», «Huỷ»
    // (lớp hết thật) là lớp không nạp, như hàm nạp mig 927 đọc.
    var ttGap = khongDau_(tinhTrang);
    // Mig 966 (Chat 22/12): LỚP RIÊNG «Kết thúc», «Đã kết thúc», «Đã đóng» nay nạp ở Đã đóng (không lịch; so_buoi trống thì 0).
    // dong = lớp KHÔNG nạp (lớp chung đã kết thúc, mọi lớp Huỷ).
    var ketThucRieng =
      rieng && (ttGap === 'da dong' || ttGap === 'ket thuc' || ttGap === 'da ket thuc');
    var dong =
      !ketThucRieng &&
      (ttGap === 'da dong' || ttGap.indexOf('ket thuc') >= 0 || ttGap.indexOf('huy') >= 0);
    if (ketThucRieng) {
      if (row.so_buoi === '') row.so_buoi = 0;
      row.lich_hoc = '';
    }
    if (!dong) {
      ['nam_hoc', 'so_buoi'].forEach(function (c) {
        if (row[c] === '') ghiXem_(kq, cs.ma, T, s, c, '', 'Sửa', 'Thiếu ' + c);
      });
      if (!rieng && !/^(CB|NC)$/.test(row.phan_loai))
        ghiXem_(
          kq,
          cs.ma,
          T,
          s,
          'phan_loai',
          row.phan_loai,
          'Sửa',
          'Lớp chung cần phân loại CB hoặc NC',
        );
      if (!rieng && !/^[SABC]$/.test(row.trinh_do))
        ghiXem_(
          kq,
          cs.ma,
          T,
          s,
          'trinh_do',
          row.trinh_do,
          'Sửa',
          'Lớp chung cần trình độ S, A, B hoặc C',
        );
      if (
        row.tong_so_buoi !== '' &&
        row.tong_so_buoi !== Number(row.so_buoi || 0) + Number(row.so_buoi_da_hoc || 0)
      ) {
        ghiXem_(
          kq,
          cs.ma,
          T,
          s,
          'tong_so_buoi',
          row.tong_so_buoi,
          'Sửa',
          'Tổng số buổi phải bằng đã học + còn lại',
        );
      }
    }
    row.nguon_tab = s._tab;
    row.nguon_dong = s._dong;
    ctx.lopTheoMa[x.ma] = { co_so: cs.ma, dong: dong };
    kq.tab[T].push(row);
  });
}

/** Phụ huynh, học sinh, ghi danh từ tab thông tin học sinh (mỗi dòng nguồn là một ghi danh). */
function gomHocSinh_(kq, cs, rows, ctx) {
  rows.forEach(function (s) {
    var ten = chu_(s.ten_hs);
    if (!ten) return;
    var sdts = nhieuSdt_(s.sdt1).concat(nhieuSdt_(s.sdt2));
    var hop = sdts
      .filter(function (x) {
        return !x.loi && x.v;
      })
      .map(function (x) {
        return x.v;
      });
    sdts
      .filter(function (x) {
        return x.loi;
      })
      .forEach(function (x) {
        ghiXem_(kq, cs.ma, '01_PHUHUYNH', s, 'sdt', x.v, 'Sửa', x.loi);
      });
    var sdt = hop[0] || '';
    var sdt2 =
      hop.filter(function (x) {
        return x !== sdt;
      })[0] || '';
    if (!sdt)
      ghiXem_(
        kq,
        cs.ma,
        '02_HOCSINH',
        s,
        'sdt_ph',
        '',
        'Sửa',
        'Học sinh không có SĐT phụ huynh hợp lệ',
      );

    // Phụ huynh: khoá gộp là SĐT (nhiều em cùng SĐT → một phụ huynh).
    if (sdt && !ctx.phTheoSdt[sdt]) {
      ctx.phTheoSdt[sdt] = true;
      kq.tab['01_PHUHUYNH'].push({
        ma_cu: sdt,
        ho_ten: chu_(s.ph1) || 'PH của ' + ten,
        sdt: sdt,
        sdt_2: sdt2,
        ho_ten_2: chu_(s.ph2),
        dia_chi: sach_(kq, cs.ma, '01_PHUHUYNH', s, 'dia_chi', phuong_(ctx.quyDoi, s.dia_chi)),
        email: chu_(s.email_ph).toLowerCase(),
        co_so: cs.ma,
        nguon_tab: s._tab,
        nguon_dong: s._dong,
      });
    }

    // Học sinh: cùng SĐT + tên không dấu + ngày sinh là một em học nhiều lớp.
    var ns = sach_(
      kq,
      cs.ma,
      '02_HOCSINH',
      s,
      'ngay_sinh',
      ngaySinh_(s.ngay_sinh),
      /^\d{4}$/.test(chu_(s.ngay_sinh)) ? 'Lưu ý' : 'Sửa',
    );
    var khoa = sdt + '|' + khongDau_(ten) + '|' + ns;
    var hs = ctx.hsTheoKhoa[khoa];
    if (!hs) {
      var ma = maHocSinh_(s.ma_hs, sdt, ten, ns);
      if (ctx.hsTheoMa[ma])
        ghiXem_(
          kq,
          cs.ma,
          '02_HOCSINH',
          s,
          'ma_cu',
          ma,
          'Sửa',
          'Cùng mã học sinh cũ nhưng khác người',
        );
      var khoi = so_(s.khoi);
      if (khoi.loi || khoi.v === '' || khoi.v < 1 || khoi.v > 12)
        ghiXem_(kq, cs.ma, '02_HOCSINH', s, 'khoi', s.khoi, 'Sửa', 'Khối phải là số 1–12');
      hs = { ma: ma, sdt: sdt, ten: ten, coSo: cs.ma, ghiDanh: [] };
      ctx.hsTheoKhoa[khoa] = hs;
      ctx.hsTheoMa[ma] = hs;
      kq.tab['02_HOCSINH'].push({
        ma_cu: ma,
        ho_ten: ten,
        ngay_sinh: ns,
        gioi_tinh: sach_(kq, cs.ma, '02_HOCSINH', s, 'gioi_tinh', gioiTinh_(s.gioi_tinh)),
        sdt_ph: sdt,
        truong: chu_(s.truong),
        loai_truong: chu_(s.loai_truong),
        khoi: khoi.loi ? chu_(s.khoi) : String(khoi.v),
        ghi_chu: chu_(s.muc_tieu),
        co_so: cs.ma,
        nguon_tab: s._tab,
        nguon_dong: s._dong,
      });
    }
    gomGhiDanh_(kq, cs, s, hs, ctx);
  });
}

function gomGhiDanh_(kq, cs, s, hs, ctx) {
  var T = '04_GHIDANH';
  var maLop = chu_(s.ma_lop);
  var tinhTrang = sach_(
    kq,
    cs.ma,
    T,
    s,
    'tinh_trang_moi',
    quyDoi_(ctx.quyDoi, 'HOC_SINH', s.tinh_trang, true),
  );
  var duKien = sach_(kq, cs.ma, T, s, 'gio_du_kien', so_(s.du_kien, true));
  var daHoc = sach_(kq, cs.ma, T, s, 'gio_da_hoc', so_(s.da_hoc, true));
  var conLai = sach_(kq, cs.ma, T, s, 'gio_con_lai', so_(s.con_lai, true));
  if (typeof conLai === 'number' && conLai < 0)
    ghiXem_(kq, cs.ma, T, s, 'gio_con_lai', conLai, 'Sửa', 'Giờ còn lại âm');
  if (
    typeof conLai === 'number' &&
    typeof duKien === 'number' &&
    typeof daHoc === 'number' &&
    Math.abs(conLai - (duKien - daHoc)) > 0.01
  ) {
    ghiXem_(
      kq,
      cs.ma,
      T,
      s,
      'gio_con_lai',
      conLai,
      'Sửa',
      'Giờ còn lại khác dự kiến − đã học (' + (duKien - daHoc) + ')',
    );
  }
  var vaoLop = ngay_(s.ngay_vao_lop);
  if (vaoLop.loi) vaoLop = { v: '', loi: '' }; // cột «Chi tiết» có thể là chữ: chỉ lấy khi là ngày
  if ((tinhTrang === 'Đang học' || tinhTrang === 'Bảo lưu') && !vaoLop.v)
    ghiXem_(
      kq,
      cs.ma,
      T,
      s,
      'ngay_vao_lop',
      s.ngay_vao_lop,
      'Sửa',
      tinhTrang + ' cần ngày vào lớp',
    );
  var baoLuuDen = sach_(kq, cs.ma, T, s, 'bao_luu_den', ngay_(s.bao_luu_den));
  if (tinhTrang === 'Bảo lưu' && !baoLuuDen)
    ghiXem_(
      kq,
      cs.ma,
      T,
      s,
      'bao_luu_den',
      '',
      'Lưu ý',
      'Bảo lưu không có hạn: hệ thống chỉ cảnh báo, lập phiếu bảo lưu tay',
    );
  var maGd = chu_(s.ma_ghi_danh);
  var khoaGd = maGd || hs.ma + '|' + maLop;
  if (ctx.gdTheoKhoa[khoaGd]) {
    ghiXem_(
      kq,
      cs.ma,
      T,
      s,
      'ma_ghi_danh_cu',
      maGd,
      'Sửa',
      'Hai ghi danh cùng em cùng lớp: thêm cột mã ghi danh cũ, không thì dòng sau mất giờ (hệ thống báo Trùng)',
    );
  }
  var row = {
    ma_ghi_danh_cu: maGd,
    hoc_sinh_ma_cu: hs.ma,
    sdt_ph: hs.sdt,
    ho_ten_hs: hs.ten,
    ma_lop_cu: maLop,
    mon: quyDoi_(ctx.quyDoi, 'MON', s.mon, false).v,
    tinh_trang_moi: tinhTrang,
    ngay_vao_lop: vaoLop.v,
    thoi_luong_buoi: sach_(kq, cs.ma, T, s, 'thoi_luong_buoi', so_(s.thoi_luong)),
    gio_da_hoc_cu: so_(s.da_hoc_cu, true).v,
    gio_du_kien: duKien,
    gio_da_hoc: daHoc,
    gio_con_lai: conLai,
    hoc_phi_con_du_dong: '',
    bao_luu_tu: sach_(kq, cs.ma, T, s, 'bao_luu_tu', ngay_(s.bao_luu_tu)),
    bao_luu_den: baoLuuDen,
    ngay_dung: '',
    ly_do_dung: '',
    ngay_chot: '',
    nguon_tab: s._tab,
    nguon_dong: s._dong,
    _src: s,
    _cs: cs.ma,
  };
  ctx.gdTheoKhoa[khoaGd] = row;
  // Khoá ghép tab «Bảo lưu», «Dừng học» (16.4-B): Mã HS nguồn + Mã lớp, theo cơ sở.
  if (chu_(s.ma_hs) && maLop) ctx.gdTheoNguon[cs.ma + '|' + chu_(s.ma_hs) + '|' + maLop] = row;
  hs.ghiDanh.push(row);
  kq.tab[T].push(row);
}

/** Mọi ngày (yyyy-mm-dd) đọc được trong một ô: ô kiểu ngày, hoặc chữ có «dd/mm/yyyy» (cột «Chi tiết» là chữ tự do). */
function ngayTrongChu_(x) {
  if (Object.prototype.toString.call(x) === '[object Date]') {
    var d = ngay_(x);
    return d.loi || !d.v ? [] : [d.v];
  }
  var out = [];
  var re = /(\d{1,2})[/.-](\d{1,2})[/.-](\d{4})/g;
  var m;
  while ((m = re.exec(chu_(x)))) {
    var v = ngay_(m[1] + '/' + m[2] + '/' + m[3]);
    if (!v.loi && v.v) out.push(v.v);
  }
  return out;
}

/**
 * 16.4-B: tab «Bảo lưu», «Dừng học» của file CÁC LỚP (cùng khuôn tab 1). Ghép vào dòng Ghi danh theo Mã HS + Mã lớp; ngày lấy từ
 * «Chi tiết» nếu đọc được, không thì để trống và ghi tab Cần người xem (mig 922: Dừng cần ngay_dung).
 * Bảo lưu: hai ngày trở lên → từ ngày đầu đến ngày cuối; một ngày → không đoán là ngày bắt đầu hay hạn, để người xem.
 * Dừng học: ngày cuối cùng trong «Chi tiết» là ngày dừng. Lý do dừng để trống (hệ thống ghi «Lý do khác» kèm cảnh báo).
 */
function gomTabPhu_(kq, cs, baoLuu, dungHoc, ctx) {
  var T = '04_GHIDANH';
  function ghep(r, tab) {
    var row = ctx.gdTheoNguon[cs.ma + '|' + chu_(r.ma_hs) + '|' + chu_(r.ma_lop)];
    if (!row)
      ghiXem_(
        kq,
        cs.ma,
        T,
        r,
        'ma_lop_cu',
        chu_(r.ma_lop),
        'Sửa',
        'Dòng tab ' + tab + ' không thấy ở tab 1. Thông tin HS (Mã HS + Mã lớp)',
      );
    return row;
  }
  baoLuu.forEach(function (r) {
    if (!chu_(r.ma_hs)) return;
    var row = ghep(r, 'Bảo lưu');
    if (!row) return;
    var ds = ngayTrongChu_(r.chi_tiet);
    if (ds.length >= 2) {
      if (!row.bao_luu_tu) row.bao_luu_tu = ds[0];
      if (!row.bao_luu_den) row.bao_luu_den = ds[ds.length - 1];
    } else if (!row.bao_luu_den)
      ghiXem_(
        kq,
        cs.ma,
        T,
        r,
        'bao_luu_den',
        chu_(r.chi_tiet),
        'Lưu ý',
        'Tab Bảo lưu: «Chi tiết» không đủ hai ngày (từ, đến), điền tay bao_luu_tu, bao_luu_den',
      );
  });
  dungHoc.forEach(function (r) {
    if (!chu_(r.ma_hs)) return;
    var row = ghep(r, 'Dừng học');
    if (!row) return;
    var ds = ngayTrongChu_(r.chi_tiet);
    if (!row.ngay_dung && ds.length) row.ngay_dung = ds[ds.length - 1];
  });
  kq.tab[T].forEach(function (row) {
    if (row.tinh_trang_moi === 'Dừng' && !row.ngay_dung && row._cs === cs.ma)
      ghiXem_(
        kq,
        cs.ma,
        T,
        row._src,
        'ngay_dung',
        '',
        'Sửa',
        'Dừng học cần ngày dừng (hệ thống báo lỗi nếu trống): ghi ngày vào «Chi tiết» ở tab Dừng học hoặc điền cột ngay_dung',
      );
  });
}

/**
 * Học phí: công nợ và tiền thu thừa vào tab Số dư (nghìn đồng → đồng); «Học Phí còn dư» là tiền còn lại của ghi danh
 * (anh chốt 08/12 23:49: KHÔNG gộp vào thu thừa). Em có một ghi danh còn giờ thì gán thẳng; nhiều ghi danh còn giờ thì để
 * trống và ghi Sửa (không tự chia).
 */
function gomHocPhi_(kq, cs, rows, ctx) {
  var T = '09_SODU';
  rows.forEach(function (s) {
    var ten = chu_(s.ten_hs);
    var sdt = (
      nhieuSdt_(s.sdt).filter(function (x) {
        return !x.loi && x.v;
      })[0] || { v: '' }
    ).v;
    if (!ten && !sdt) return;
    var ung = [];
    for (var k in ctx.hsTheoMa) {
      var h = ctx.hsTheoMa[k];
      if (h.coSo === cs.ma && h.sdt === sdt && khongDau_(h.ten) === khongDau_(ten)) ung.push(h);
    }
    if (ung.length !== 1) {
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'hoc_sinh_ma_cu',
        '',
        'Sửa',
        ung.length
          ? 'Nhiều học sinh cùng SĐT và tên: chọn tay'
          : 'Không thấy học sinh cùng SĐT và tên ở tab thông tin học sinh',
      );
      return;
    }
    var hs = ung[0];
    hs.coHocPhi = true;
    var conPhai = sach_(kq, cs.ma, T, s, 'cong_no_phai_thu_dong', tien_(s.con_phai_tt, cs.donVi));
    var conDu = sach_(
      kq,
      cs.ma,
      '04_GHIDANH',
      s,
      'hoc_phi_con_du_dong',
      tien_(s.hoc_phi_con_du, cs.donVi),
    );
    if (typeof conPhai === 'number' && conPhai !== 0) {
      kq.tab[T].push({
        hoc_sinh_ma_cu: hs.ma,
        ho_ten_hs: hs.ten,
        cong_no_phai_thu_dong: conPhai > 0 ? conPhai : 0,
        tien_thu_thua_dong: conPhai < 0 ? -conPhai : 0,
        ngay_chot: '',
        nguon_tab: s._tab,
        nguon_dong: s._dong,
      });
    }
    var conGio = hs.ghiDanh.filter(function (g) {
      return typeof g.gio_con_lai === 'number' && g.gio_con_lai > 0;
    });
    hs.ghiDanh.forEach(function (g) {
      g.hoc_phi_con_du_dong = 0;
    });
    if (typeof conDu !== 'number' || conDu <= 0) return;
    if (conGio.length === 1) conGio[0].hoc_phi_con_du_dong = conDu;
    else {
      hs.ghiDanh.forEach(function (g) {
        g.hoc_phi_con_du_dong = '';
      });
      ghiXem_(
        kq,
        cs.ma,
        '04_GHIDANH',
        s,
        'hoc_phi_con_du_dong',
        conDu,
        'Sửa',
        conGio.length
          ? 'Em có ' +
              conGio.length +
              ' ghi danh còn giờ: chia học phí còn dư cho từng ghi danh bằng tay'
          : 'Còn học phí nhưng không ghi danh nào còn giờ',
      );
    }
  });
  // Ghi danh của em không có ở file học phí: chưa biết tiền còn lại (cột bắt buộc) → để trống, ghi Sửa.
  kq.tab['04_GHIDANH'].forEach(function (g) {
    var hs = ctx.hsTheoMa[g.hoc_sinh_ma_cu];
    if (
      hs &&
      hs.coSo === cs.ma &&
      !hs.coHocPhi &&
      g.hoc_phi_con_du_dong === '' &&
      !g._baoThieuTien
    ) {
      g._baoThieuTien = true;
      ghiXem_(
        kq,
        cs.ma,
        '04_GHIDANH',
        g._src,
        'hoc_phi_con_du_dong',
        '',
        'Sửa',
        'Không thấy em ở file học phí: điền học phí còn dư (không còn thì 0)',
      );
    }
  });
}

/** Năm từ tên tab: «Lead MKT T9-2026» → 2026, «… T9-12.26» → 2026. */
function namTuTab_(ten) {
  var m =
    /T\d{1,2}-(\d{4})/i.exec(ten) ||
    /\.(\d{4})\s*$/.exec(ten) ||
    /^\s*(\d{4})\b/.exec(ten) ||
    /\.(\d{2})\s*$/.exec(ten);
  if (!m) return 0;
  return m[1].length === 2 ? 2000 + Number(m[1]) : Number(m[1]);
}

/** Cơ hội: một SĐT một cơ hội; cùng SĐT ở nhiều tháng giữ tình trạng của dòng mới nhất, gộp danh sách em (tối đa 5). */
function gomCoHoi_(kq, cs, rows, ctx) {
  var T = '05_COHOI';
  rows.forEach(function (s) {
    var sdts = nhieuSdt_(s.sdt_ph)
      .concat(nhieuSdt_(s.sdt_hs))
      .filter(function (x) {
        return !x.loi && x.v;
      })
      .map(function (x) {
        return x.v;
      });
    if (!sdts.length) {
      if (chu_(s.ho_ten_ph) || chu_(s.ten_hs))
        ghiXem_(kq, cs.ma, T, s, 'sdt_ph', s.sdt_ph, 'Sửa', 'Không có SĐT hợp lệ');
      return;
    }
    var sdt = sdts[0];
    var m = /T(\d{1,2})-(\d{4})/i.exec(s._tab);
    var ngayTao;
    if (typeof s.ngay === 'number' || /^\d{1,2}$/.test(chu_(s.ngay))) {
      ngayTao = m
        ? ngay_(Number(s.ngay) + '/' + m[1] + '/' + m[2])
        : hong_('', 'Ngày chỉ có số ngày mà tên tab không có tháng-năm');
    } else ngayTao = ngay_(s.ngay, m ? Number(m[2]) : 0);
    var ngayTaoV = sach_(kq, cs.ma, T, s, 'ngay_tao', ngayTao);
    var nguon = sach_(kq, cs.ma, T, s, 'nguon', quyDoi_(ctx.quyDoi, 'NGUON', s.nguon, true)).split(
      '|',
    );
    var gd = sach_(
      kq,
      cs.ma,
      T,
      s,
      'giai_doan',
      quyDoi_(ctx.quyDoi, 'CO_HOI', s.tinh_trang, true),
    ).split('|');
    var em = chu_(s.ten_hs);
    var cu = ctx.chTheoSdt[sdt];
    if (cu) {
      if (em && cu.em.indexOf(em) < 0) cu.em.push(em);
      if (ngayTaoV < cu.row.ngay_tao) {
        cu.row.danh_sach_em = cu.em.slice(0, 5).join('; ');
        return;
      }
    }
    var row = {
      ma_cu: sdt,
      ngay_tao: ngayTaoV,
      ho_ten_ph: chu_(s.ho_ten_ph) || 'PH của ' + (em || sdt),
      sdt_ph: sdt,
      sdt_2:
        sdts.filter(function (x) {
          return x !== sdt;
        })[0] || '',
      danh_sach_em: '',
      nam_sinh: '',
      khoi: (/^(\d{1,2})/.exec(chu_(s.lop)) || [])[1] || '',
      truong: chu_(s.truong),
      dia_chi: '',
      nhu_cau: chu_(s.nhu_cau),
      nguon_goc: nguon[0] || '',
      nguon: nguon[1] || '',
      medium: nguon[2] || '',
      co_so: chu_(s.co_so) ? sach_(kq, cs.ma, T, s, 'co_so', coSo_(s.co_so, ctx.coSo)) : cs.ma,
      nguoi_phu_trach: sach_(
        kq,
        cs.ma,
        T,
        s,
        'nguoi_phu_trach',
        quyDoi_(ctx.quyDoi, 'NHAN_VIEN', s.nguoi_phu_trach, true),
      ),
      nguoi_phu_trach_goc: chu_(s.nguoi_phu_trach),
      tinh_trang_cu: chu_(s.tinh_trang),
      giai_doan: gd[0] || '',
      nhom_con: gd[1] || '',
      ghi_chu: chu_(s.ghi_chu),
      nguon_tab: s._tab,
      nguon_dong: s._dong,
    };
    var ds = cu ? cu.em : em ? [em] : [];
    if (ds.length > 5)
      ghiXem_(kq, cs.ma, T, s, 'danh_sach_em', ds.length, 'Lưu ý', 'Quá 5 em: chỉ lấy 5 em đầu');
    row.danh_sach_em = ds.slice(0, 5).join('; ');
    if (cu) {
      var i = kq.tab[T].indexOf(cu.row);
      kq.tab[T][i] = row;
      cu.row = row;
    } else {
      ctx.chTheoSdt[sdt] = { row: row, em: ds };
      kq.tab[T].push(row);
    }
  });
}

/** Phiếu test: mã cũ = SĐT|ngày|tên con; ô ngày, giờ trống (nhiều em cùng ca) đã điền tiếp từ dòng trên. */
function gomPhieuTest_(kq, cs, rows, ctx) {
  var T = '06_PHIEUTEST';
  var p1 = cs.phase === 1;
  var vet = function (s, khoa, ketQua, lyDo, dich, ky) {
    if (p1)
      kq.truyVet.push(
        [cs.ma, 'HEN_TEST', s._tab, s._dong, khoa, ketQua, lyDo, dich].concat(ky || kyVong_(null)),
      );
  };
  rows.forEach(function (s) {
    // Phase 1: dòng đã bị loại ở bước cơ hội (đã là học sinh, trước tu_ngay, SĐT/ngày hỏng) thì không xuất phiếu.
    if (p1 && ctx.boQua['HEN_TEST|' + s._tab + '|' + s._dong]) return;
    var ten = chu_(s.ten_con);
    var sdts = nhieuSdt_(s.sdt)
      .filter(function (x) {
        return !x.loi && x.v;
      })
      .map(function (x) {
        return x.v;
      });
    if (!ten && !sdts.length) return;
    var sdt = sdts[0] || '';
    // Phase 1: dòng Hẹn test thiếu tên con thì tra dòng MKT cùng SĐT (lấy dòng mới nhất; nhiều tên khác nhau thì báo Lưu ý);
    // cả hai file đều không có tên thì không xuất phiếu (BO_QUA; nếu là dòng đại diện của cơ hội thì ghi GOP_VAO để cơ hội vẫn có dòng mang kỳ vọng).
    if (p1 && !ten && sdt) {
      var tenMkt = (ctx.tenMktTheoSdt || {})[sdt] || [];
      if (tenMkt.length) {
        ten = tenMkt[tenMkt.length - 1];
        var khac = tenMkt.filter(function (t, i) {
          return tenMkt.indexOf(t) === i;
        });
        if (khac.length > 1)
          ghiXem_(
            kq,
            cs.ma,
            T,
            s,
            'ho_ten_hs',
            ten,
            'Lưu ý',
            'Hẹn test thiếu tên con: lấy tên ở dòng MKT mới nhất cùng SĐT; MKT có ' +
              khac.length +
              ' tên khác nhau',
          );
      } else {
        var dd = kyVongCoHoi_(ctx, sdt, s);
        vet(
          s,
          sdt,
          dd ? 'GOP_VAO' : 'BO_QUA',
          'thiếu tên con ở Hẹn test và MKT' + (dd ? ' (không xuất phiếu; cơ hội vẫn xuất)' : ''),
          dd ? sdt : '',
          dd,
        );
        return;
      }
    }
    var ngay = sach_(kq, cs.ma, T, s, 'ngay_test', ngay_(s.ngay, namTuTab_(s._tab)));
    if (!sdt) ghiXem_(kq, cs.ma, T, s, 'sdt_ph', s.sdt, 'Sửa', 'Không có SĐT hợp lệ');
    var ma = [sdt, ngay, khongDau_(ten)].join('|');
    if (ctx.ptTheoMa[ma]) {
      vet(s, sdt, 'GOP_VAO', 'cùng em cùng ngày', ma, kyVongCoHoi_(ctx, sdt, s));
      return; // cùng em cùng ngày: gộp
    }
    ctx.ptTheoMa[ma] = true;
    var diem = sach_(kq, cs.ma, T, s, 'diem', diem_(s.diem));
    var tt = sach_(
      kq,
      cs.ma,
      T,
      s,
      'trang_thai_phieu',
      quyDoi_(ctx.quyDoi, 'TEST', s.tinh_trang, true),
    ).split('|');
    var trangThai = tt[0] || '';
    if (khongDau_(trangThai).indexOf('hoan thanh') === 0 && diem === '') trangThai = 'Chờ GV chấm';
    // Trạng thái gốc TRỐNG (Chat chốt 14/12, R6): có điểm → «Hoàn thành», không điểm → «Nháp»; luôn báo người xem
    // (mức Sửa), vì không báo thì lúc nạp lỗi HMT_NAP_TINH_TRANG_SAI mà không ai biết.
    if (trangThai === '') {
      trangThai = diem !== '' ? 'Hoàn thành' : 'Nháp';
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'trang_thai_phieu',
        chu_(s.tinh_trang),
        'Sửa',
        'Tình trạng phiếu test trống: tạm đặt «' +
          trangThai +
          (diem !== '' ? '» vì có điểm' : '» vì chưa có điểm') +
          ', cần người xem xác nhận',
      );
    }
    if (!ctx.chTheoSdt[sdt] && !p1)
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'sdt_ph',
        sdt,
        'Lưu ý',
        'Không có cơ hội cùng SĐT: hệ thống sẽ Hoãn phiếu này',
      );
    var coHs = false;
    for (var k in ctx.hsTheoMa)
      if (ctx.hsTheoMa[k].sdt === sdt && khongDau_(ctx.hsTheoMa[k].ten) === khongDau_(ten))
        coHs = true;
    if (!coHs && !p1)
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'ho_ten_hs',
        ten,
        'Lưu ý',
        'Chưa có hồ sơ học sinh cùng phụ huynh và tên: hệ thống sẽ Hoãn phiếu này',
      );
    // Phiếu thiếu khối (hoặc khối ngoài 1–12): lúc nạp sẽ lỗi HMT_NAP_KHOI_SAI, nên báo người xem từ bước gom.
    var khoiPhieu = (/^(\d{1,2})/.exec(chu_(s.lop)) || [])[1] || '';
    if (khoiPhieu === '' || Number(khoiPhieu) < 1 || Number(khoiPhieu) > 12)
      ghiXem_(
        kq,
        cs.ma,
        T,
        s,
        'khoi',
        chu_(s.lop),
        'Sửa',
        'Phiếu test thiếu khối (hoặc khối ngoài 1–12): nạp sẽ lỗi HMT_NAP_KHOI_SAI',
      );
    var phieu = {
      ma_cu: ma,
      sdt_ph: sdt,
      sdt_2: sdts[1] || '',
      ngay_test: ngay,
      gio_test: sach_(kq, cs.ma, T, s, 'gio_test', gioTest_(s.gio)),
      ho_ten_hs: ten,
      khoi: khoiPhieu,
      mon: quyDoi_(ctx.quyDoi, 'MON', s.mon, false).v,
      diem: diem,
      trang_thai_phieu: trangThai,
      ly_do_huy: tt[1] || '',
      hinh_thuc_test: quyDoi_(ctx.quyDoi, 'HINH_THUC', s.hinh_thuc, false).v,
      cap_de: chu_(s.cap_de),
      gv_cham: quyDoi_(ctx.quyDoi, 'NHAN_VIEN', s.gv_cham, false).v,
      ghi_chu: chu_(s.ghi_chu),
      nguon_tab: s._tab,
      nguon_dong: s._dong,
    };
    kq.tab[T].push(phieu);
    vet(s, sdt, 'XUAT_PHIEU_TEST', '', ma, kyVong_(kyVongCoHoi_(ctx, sdt, s, true), phieu));
  });
}

/**
 * Cột KỲ VỌNG của TRUY_VET (Code B so từng trường ở lớp đối soát 3): giá trị đúng như dòng xuất ở 05_COHOI / 06_PHIEUTEST.
 * Thứ tự cột = KY_VONG_TRUY_VET (Khuon.gs). Dòng không xuất (BO_QUA, GOP_VAO) để trống.
 */
function kyVong_(coHoi, phieu) {
  return [
    coHoi ? coHoi.giai_doan : '',
    coHoi ? coHoi.nhom_con : '',
    coHoi ? coHoi.nguoi_phu_trach : '',
    coHoi ? coHoi.nguon_goc : '',
    coHoi ? coHoi.nguon : '',
    coHoi ? coHoi.medium : '',
    coHoi ? coHoi.hinh_thuc : '',
    coHoi ? coHoi.ngay_chot_don_sheet : '',
    phieu ? phieu.ngay_test : '',
    phieu ? phieu.trang_thai_phieu : '',
    phieu ? phieu.diem : '',
  ];
}

/**
 * Cơ hội mà dòng Hẹn test này là dòng đại diện (dòng mới nhất của SĐT) thì dòng truy vết của nó mang luôn giá trị kỳ vọng của cơ hội
 * (dòng MKT cũ hơn thành GOP_VAO, nên nếu không thì cơ hội không có dòng nào mang kỳ vọng). Không phải đại diện thì null.
 * Với phiếu (coHoi = true) trả đối tượng cơ hội hoặc null; với dòng gộp trả mảng kỳ vọng.
 */
function kyVongCoHoi_(ctx, sdt, s, trongPhieu) {
  var ch = ctx.chTheoSdt[sdt];
  var laDaiDien = !!ch && ch.row.nguon_tab === s._tab && ch.row.nguon_dong === s._dong;
  if (trongPhieu) return laDaiDien ? ch.row : null;
  return laDaiDien ? kyVong_(ch.row) : null;
}

/**
 * Phase 1 (CS4): cơ hội gộp từ lead MKT (file MKT dùng chung) và file Hẹn test, chỉ tuyển sinh tới báo giá.
 * Luật: một SĐT một cơ hội; tình trạng lấy từ dòng MỚI NHẤT có quy đổi; người phụ trách lấy từ dòng mới nhất có tên;
 * SĐT đã là học sinh (tab «1. Thông tin HS», «3. Đang học») không xuất cơ hội; dòng trước tu_ngay bỏ; MKT có cột Cơ sở
 * không khớp cơ sở nào (ONLINE, trống, lạ) không tự gán. «Chốt» mà không là học sinh → L8, nhóm con L8D, ngày chốt = ngày dòng.
 * Mỗi dòng nguồn ghi một dòng vào kq.truyVet (XUAT_CO_HOI, GOP_VAO, XUAT_PHIEU_TEST, BO_QUA).
 */
function gomCoHoiPhase1_(kq, cs, mkt, hen, ctx) {
  var T = '05_COHOI';
  var ung = {};
  var thuTu = [];
  var vet = function (s, file, khoa, ketQua, lyDo, dich, ky) {
    if (ketQua === 'BO_QUA') ctx.boQua[file + '|' + s._tab + '|' + s._dong] = true;
    kq.truyVet.push(
      [cs.ma, file, s._tab, s._dong, khoa, ketQua, lyDo || '', dich || ''].concat(
        ky || kyVong_(null),
      ),
    );
  };
  var xuLy = function (s, file, laTest) {
    var sdts = nhieuSdt_(laTest ? s.sdt : s.sdt_ph)
      .concat(laTest ? [] : nhieuSdt_(s.sdt_hs))
      .filter(function (x) {
        return !x.loi && x.v;
      })
      .map(function (x) {
        return x.v;
      });
    if (!sdts.length) {
      ghiXem_(kq, cs.ma, T, s, 'sdt_ph', laTest ? s.sdt : s.sdt_ph, 'Sửa', 'Không có SĐT hợp lệ');
      vet(s, file, '', 'BO_QUA', 'không có SĐT hợp lệ');
      return null;
    }
    var m = /T(\d{1,2})-(\d{4})/i.exec(s._tab);
    var ngay;
    if (!laTest && (typeof s.ngay === 'number' || /^\d{1,2}$/.test(chu_(s.ngay)))) {
      ngay = m
        ? ngay_(Number(s.ngay) + '/' + m[1] + '/' + m[2])
        : hong_('', 'Ngày chỉ có số ngày mà tên tab không có tháng-năm');
    } else ngay = ngay_(s.ngay, namTuTab_(s._tab));
    if (ngay.loi || !ngay.v) {
      ghiXem_(kq, cs.ma, T, s, 'ngay_tao', ngay.v, 'Sửa', ngay.loi || 'Thiếu ngày');
      vet(s, file, sdts[0], 'BO_QUA', 'ngày không đọc được');
      return null;
    }
    if (cs.tuNgay && ngay.v < cs.tuNgay) {
      vet(s, file, sdts[0], 'BO_QUA', 'trước tu_ngay ' + cs.tuNgay);
      return null;
    }
    var hs = sdts.filter(function (x) {
      return ctx.sdtHocSinh[x];
    })[0];
    if (hs) {
      vet(s, file, hs, 'BO_QUA', 'đã là học sinh');
      return null;
    }
    return { s: s, file: file, sdts: sdts, sdt: sdts[0], ngay: ngay.v, stt: thuTu.length };
  };
  var nhan = function (u) {
    thuTu.push(u);
    var c = ung[u.sdt] || (ung[u.sdt] = []);
    c.push(u);
  };
  // Lead MKT: chỉ dòng của cơ sở này; dòng không khớp cơ sở nào ghi một lần (cơ sở Phase 1 đầu tiên dùng cùng file).
  mkt.forEach(function (s) {
    var r = chu_(s.co_so) ? coSo_(s.co_so, ctx.coSo) : { loi: 'trống' };
    var sdt0 = (nhieuSdt_(s.sdt_ph)[0] || {}).v || '';
    if (r.loi) {
      if (!ctx.mktDaGhi[cs.file.MKT + '|' + s._tab + '|' + s._dong]) {
        ctx.mktDaGhi[cs.file.MKT + '|' + s._tab + '|' + s._dong] = true;
        kq.truyVet.push([
          '',
          'MKT',
          s._tab,
          s._dong,
          sdt0,
          'BO_QUA',
          chu_(s.co_so)
            ? 'cơ sở «' + chu_(s.co_so) + '» không gán tự động (ONLINE/lạ)'
            : 'không có cơ sở',
          '',
        ]);
      }
      return;
    }
    if (r.v !== cs.ma) return;
    // Cột Valid = FALSE (hoặc 0, không, no): không tạo cơ hội, ghi TRUY_VET lý do VALID_FALSE (anh chốt 14/12).
    if (['false', '0', 'khong', 'no'].indexOf(khongDau_(s.valid)) >= 0) {
      kq.truyVet.push(
        [cs.ma, 'MKT', s._tab, s._dong, sdt0, 'BO_QUA', 'VALID_FALSE', ''].concat(kyVong_(null)),
      );
      return;
    }
    var u = xuLy(s, 'MKT', false);
    if (u) nhan(u);
  });
  hen.forEach(function (s) {
    var u = xuLy(s, 'HEN_TEST', true);
    if (u) nhan(u);
  });
  // Chỉ mục tên con ở MKT theo SĐT (dòng cũ → mới) để bước phiếu test cứu dòng Hẹn test thiếu tên (A-1314 việc 5).
  ctx.tenMktTheoSdt = {};
  Object.keys(ung).forEach(function (sdt) {
    var ds = ung[sdt]
      .filter(function (d) {
        return d.file === 'MKT' && chu_(d.s.ten_hs);
      })
      .sort(function (a, b) {
        return a.ngay < b.ngay ? -1 : a.ngay > b.ngay ? 1 : a.stt - b.stt;
      });
    if (ds.length)
      ctx.tenMktTheoSdt[sdt] = ds.map(function (d) {
        return chu_(d.s.ten_hs);
      });
  });
  // Mỗi SĐT một cơ hội.
  Object.keys(ung).forEach(function (sdt) {
    var ds = ung[sdt].slice().sort(function (a, b) {
      return a.ngay < b.ngay ? -1 : a.ngay > b.ngay ? 1 : a.stt - b.stt;
    });
    var moi = ds[ds.length - 1];
    // Tình trạng: dòng mới nhất mà tình trạng có quy đổi CO_HOI (dòng Hẹn test chỉ có tình trạng test thì không tính).
    var gdDong = null;
    for (var i = ds.length - 1; i >= 0 && !gdDong; i--) {
      var k = khongDau_(chu_(ds[i].s.tinh_trang));
      if (k && ctx.quyDoi.CO_HOI && ctx.quyDoi.CO_HOI[k]) gdDong = ds[i];
    }
    var dGd = gdDong || moi;
    // Nạp bổ sung (11.5): chỉ giữ khách đã chốt (L8) hoặc khách thiếu nguồn; các dòng khác đã nạp từ lần trước, ghi TRUY_VET, không ghi CAN_NGUOI_XEM.
    if (cs.boSung) {
      var gdTho = quyDoi_(ctx.quyDoi, 'CO_HOI', dGd.s.tinh_trang, true);
      var laChot = !gdTho.loi && gdTho.v.split('|')[0] === 'L8';
      var thieuNguon = !ds.some(function (d) {
        return chu_(d.s.nguon);
      });
      if (!laChot && !thieuNguon) {
        ds.forEach(function (d) {
          vet(
            d.s,
            d.file,
            sdt,
            'BO_QUA',
            'ngoài nạp bổ sung (không phải khách chốt, không thiếu nguồn)',
          );
        });
        return;
      }
    }
    // Không có quy đổi CO_HOI (ví dụ chỉ có dòng Hẹn test «Đã test»): để trống giai đoạn và ghi CAN_NGUOI_XEM, không đoán, không chép chữ thô.
    var rGd = quyDoi_(ctx.quyDoi, 'CO_HOI', dGd.s.tinh_trang, true);
    if (rGd.loi) ghiXem_(kq, cs.ma, T, dGd.s, 'giai_doan', rGd.v, 'Sửa', rGd.loi);
    var gd = (rGd.loi ? '' : rGd.v).split('|');
    var giaiDoan = gd[0] || '';
    var nhomCon = gd[1] || '';
    // Giai đoạn trống mà không có lỗi quy đổi (tình trạng gốc trống, hoặc QUY_DOI để trống cố ý): vẫn báo CAN_NGUOI_XEM, không để hỏng âm thầm (Agent Migrate 14/12).
    if (!rGd.loi && !giaiDoan)
      ghiXem_(
        kq,
        cs.ma,
        T,
        dGd.s,
        'giai_doan',
        chu_(dGd.s.tinh_trang),
        'Sửa',
        chu_(dGd.s.tinh_trang)
          ? 'Tình trạng «' + chu_(dGd.s.tinh_trang) + '» quy đổi để trống: cơ hội chưa có giai đoạn'
          : 'Tình trạng gốc trống: cơ hội chưa có giai đoạn',
      );
    var ngayChot = '';
    if (giaiDoan === 'L8' && !nhomCon) {
      nhomCon = 'L8D';
      ngayChot = dGd.ngay;
    }
    // Người phụ trách: dòng mới nhất có tên; «*» trong QUY_DOI = quản lý cơ sở.
    var ten = '';
    var tenGoc = '';
    for (var j = ds.length - 1; j >= 0 && !ten; j--) {
      var nm = chu_(ds[j].s.nguoi_phu_trach) || chu_(ds[j].s.nguoi_tu_van);
      if (!nm) continue;
      var rq = quyDoi_(ctx.quyDoi, 'NHAN_VIEN', nm, false);
      var bang = ctx.quyDoi.NHAN_VIEN || {};
      var kn = khongDau_(nm);
      var gt = Object.prototype.hasOwnProperty.call(bang, kn)
        ? bang[kn].moi
        : bang['*']
          ? bang['*'].moi
          : '';
      if (gt === '*') {
        if (!cs.quanLy) {
          ghiXem_(
            kq,
            cs.ma,
            T,
            ds[j].s,
            'nguoi_phu_trach',
            nm,
            'Sửa',
            'Nhân viên đã nghỉ (*): thiếu quan_ly ở CAU_HINH_CO_SO',
          );
          continue;
        }
        ten = cs.quanLy;
      } else if (gt) ten = gt;
      else {
        ghiXem_(
          kq,
          cs.ma,
          T,
          ds[j].s,
          'nguoi_phu_trach',
          nm,
          'Sửa',
          rq.loi || 'Chưa có quy đổi NHAN_VIEN',
        );
        continue;
      }
      tenGoc = nm;
    }
    if (!ten) {
      ten = cs.quanLy;
      if (!ten)
        ghiXem_(
          kq,
          cs.ma,
          T,
          moi.s,
          'nguoi_phu_trach',
          '',
          'Sửa',
          'Không có người phụ trách và thiếu quan_ly',
        );
    }
    var nguonRow = null;
    for (var q = ds.length - 1; q >= 0 && !nguonRow; q--) if (chu_(ds[q].s.nguon)) nguonRow = ds[q];
    // Nguồn chưa có quy đổi (ví dụ «Chuyển ngang»): để trống, ghi CAN_NGUOI_XEM mức Lưu ý (anh chốt 14/12), không chép chữ thô.
    var ng = [];
    // Nguồn trống: QUY_DOI mục NGUON khoá «*» là nguồn mặc định (11.5: Telemarketing cho 5 khách thiếu nguồn, Q-17). Không có «*» thì giữ như cũ (nạp báo thiếu nguồn).
    var nguonMacDinh = (ctx.quyDoi.NGUON || {})['*'];
    if (!nguonRow && nguonMacDinh) ng = nguonMacDinh.moi.split('|');
    if (nguonRow) {
      var rNg = quyDoi_(ctx.quyDoi, 'NGUON', nguonRow.s.nguon, true);
      if (rNg.loi) ghiXem_(kq, cs.ma, T, nguonRow.s, 'nguon', rNg.v, 'Lưu ý', rNg.loi);
      else ng = rNg.v.split('|');
    }
    var ems = [];
    ds.forEach(function (d) {
      var e = chu_(d.s.ten_hs || d.s.ten_con);
      if (e && ems.indexOf(e) < 0) ems.push(e);
    });
    // Tên em lấy từ mọi dòng cùng SĐT ở cả MKT và Hẹn test; cả hai đều không có thì báo, không bỏ cơ hội.
    if (!ems.length)
      ghiXem_(
        kq,
        cs.ma,
        T,
        moi.s,
        'danh_sach_em',
        '',
        'Lưu ý',
        'Không có tên học sinh ở MKT và Hẹn test cùng SĐT',
      );
    if (ems.length > 5)
      ghiXem_(
        kq,
        cs.ma,
        T,
        moi.s,
        'danh_sach_em',
        ems.length,
        'Lưu ý',
        'Quá 5 em: chỉ lấy 5 em đầu',
      );
    var dau = ds[0];
    var tuMkt = ds.filter(function (d) {
      return d.file === 'MKT';
    });
    var goc = tuMkt.length ? tuMkt[tuMkt.length - 1] : moi;
    var sdt2 = '';
    ds.forEach(function (d) {
      d.sdts.forEach(function (x) {
        if (x !== sdt && !sdt2) sdt2 = x;
      });
    });
    var row = {
      ma_cu: sdt,
      ngay_tao: dau.ngay,
      ho_ten_ph: chu_(goc.s.ho_ten_ph || goc.s.phu_huynh) || 'PH của ' + (ems[0] || sdt),
      sdt_ph: sdt,
      sdt_2: sdt2,
      danh_sach_em: ems.slice(0, 5).join('; '),
      nam_sinh: '',
      khoi: (/^(\d{1,2})/.exec(chu_(moi.s.lop)) || [])[1] || '',
      truong: chu_(goc.s.truong),
      dia_chi: '',
      nhu_cau: chu_(goc.s.nhu_cau),
      nguon_goc: ng[0] || '',
      nguon: ng[1] || '',
      medium: ng[2] || '',
      co_so: cs.ma,
      nguoi_phu_trach: ten,
      nguoi_phu_trach_goc: tenGoc,
      tinh_trang_cu: chu_(dGd.s.tinh_trang),
      giai_doan: giaiDoan,
      nhom_con: nhomCon,
      ngay_chot_don_sheet: ngayChot,
      hinh_thuc: '',
      ghi_chu: chu_(moi.s.ghi_chu),
      nguon_tab: moi.s._tab,
      nguon_dong: moi.s._dong,
    };
    kq.tab[T].push(row);
    ctx.chTheoSdt[sdt] = { row: row, em: ems };
    ds.forEach(function (d) {
      var laMoi = d === moi;
      if (d.file === 'HEN_TEST' && cs.boSung) {
        vet(d.s, d.file, sdt, 'BO_QUA', 'nạp bổ sung không nạp phiếu test');
        return;
      }
      if (d.file === 'HEN_TEST') return; // dòng Hẹn test ghi ở bước phiếu test (XUAT_PHIEU_TEST)
      vet(
        d.s,
        d.file,
        sdt,
        laMoi || ds.length === 1 ? 'XUAT_CO_HOI' : 'GOP_VAO',
        ds.length > 1 ? 'gộp ' + ds.length + ' dòng cùng SĐT' : '',
        sdt,
        laMoi || ds.length === 1 ? kyVong_(row) : null,
      );
    });
    // Dòng Hẹn test: ghi vết ở gomPhieuTest_; nếu cơ hội chỉ có dòng Hẹn test thì dòng mới nhất đại diện cơ hội.
  });
}

/**
 * Gom mọi cơ sở. nguon[maCoSo][nhom] = dòng nguồn đã đọc. Trả { tab: {tên tab: [dòng]}, xem: [...] }.
 * Thứ tự gom: người dùng, lớp, học sinh (kèm phụ huynh, ghi danh), học phí, cơ hội, phiếu test.
 */
function gomTatCa_(coSoList, nguon, quyDoi) {
  var kq = { tab: {}, xem: [], truyVet: [] };
  KHUON_NAP.forEach(function (k) {
    kq.tab[k.tab] = [];
  });
  var ctx = {
    coSo: coSoList,
    quyDoi: quyDoi,
    daCoUser: {},
    lopTheoMa: {},
    phTheoSdt: {},
    hsTheoKhoa: {},
    hsTheoMa: {},
    gdTheoKhoa: {},
    gdTheoNguon: {},
    chTheoSdt: {},
    ptTheoMa: {},
    sdtHocSinh: {},
    boQua: {},
    mktDaGhi: {},
  };
  coSoList.forEach(function (cs) {
    var n = nguon[cs.ma] || {};
    gomNguoiDung_(kq, cs, n.NGUOI_DUNG || [], ctx);
    if (cs.phase === 1) {
      // Phase 1: không lớp, học sinh, ghi danh, số dư; SĐT học sinh chỉ để loại khỏi cơ hội.
      (n.SDT_HOC_SINH || []).concat(n.SDT_HOC_SINH_DANG_HOC || []).forEach(function (r) {
        nhieuSdt_(r.sdt1)
          .concat(nhieuSdt_(r.sdt2))
          .forEach(function (x) {
            if (!x.loi && x.v) ctx.sdtHocSinh[x.v] = true;
          });
      });
      gomCoHoiPhase1_(kq, cs, n.CO_HOI_MKT || [], n.PHIEU_TEST || [], ctx);
      if (!cs.boSung) gomPhieuTest_(kq, cs, n.PHIEU_TEST || [], ctx);
      return;
    }
    gomLop_(kq, cs, n.LOP || [], ctx);
    gomHocSinh_(kq, cs, n.HOC_SINH || [], ctx);
    gomTabPhu_(kq, cs, n.BAO_LUU || [], n.DUNG_HOC || [], ctx);
    gomHocPhi_(kq, cs, n.HOC_PHI || [], ctx);
    gomCoHoi_(kq, cs, n.CO_HOI || [], ctx);
    gomPhieuTest_(kq, cs, n.PHIEU_TEST || [], ctx);
  });
  kq.lopDong = {};
  for (var ma in ctx.lopTheoMa) if (ctx.lopTheoMa[ma].dong) kq.lopDong[ma] = true;
  return kq;
}

/**
 * Tab DOI_SOAT theo khuôn hệ thống (mig 816): mỗi dòng một chỉ số của một cơ sở. Số tính như hệ thống đếm sau khi nạp:
 * lớp đã kết thúc (Đã đóng, Kết thúc, Huỷ) không nạp; ghi danh của lớp đó vào Chờ xếp lớp (không tính Đang học).
 * Mig 966: lớp RIÊNG đã kết thúc thì nạp (Đã đóng), nên tính vào so_lop.
 * «Đóng» trên Sheet (ngừng tuyển, Q-127) quy đổi «Đang chạy» nên vẫn tính.
 */
function doiSoat_(kq) {
  var out = [];
  var coSoCua = function (r) {
    return r.co_so;
  };
  var dsCoSo = {};
  kq.tab['01_PHUHUYNH'].concat(kq.tab['03_LOP'], kq.tab['05_COHOI']).forEach(function (r) {
    if (r.co_so) dsCoSo[r.co_so] = true;
  });
  var hsCoSo = {};
  kq.tab['02_HOCSINH'].forEach(function (h) {
    hsCoSo[h.ma_cu] = h.co_so;
    dsCoSo[h.co_so] = true;
  });
  var chCoSo = {};
  kq.tab['05_COHOI'].forEach(function (c) {
    chCoSo[c.ma_cu] = c.co_so;
  });
  Object.keys(dsCoSo)
    .sort()
    .forEach(function (cs) {
      var dem = function (tab, f) {
        return kq.tab[tab].filter(function (r) {
          return f(r);
        }).length;
      };
      var cua = function (r) {
        return coSoCua(r) === cs;
      };
      var gd = kq.tab['04_GHIDANH'].filter(function (g) {
        return hsCoSo[g.hoc_sinh_ma_cu] === cs;
      });
      var sd = kq.tab['09_SODU'].filter(function (x) {
        return hsCoSo[x.hoc_sinh_ma_cu] === cs;
      });
      var sum = function (rows, c) {
        return rows.reduce(function (a, r) {
          return a + (typeof r[c] === 'number' ? r[c] : 0);
        }, 0);
      };
      var ch = kq.tab['05_COHOI'].filter(cua);
      out.push([cs, 'so_phu_huynh', dem('01_PHUHUYNH', cua), 'ban_ghi']);
      out.push([cs, 'so_hoc_sinh', dem('02_HOCSINH', cua), 'ban_ghi']);
      out.push([
        cs,
        'so_lop',
        dem('03_LOP', function (r) {
          return cua(r) && !kq.lopDong[r.ma_lop_cu];
        }),
        'ban_ghi',
      ]);
      out.push([
        cs,
        'so_ghi_danh_dang_hoc',
        gd.filter(function (g) {
          return g.tinh_trang_moi === 'Đang học' && !kq.lopDong[g.ma_lop_cu];
        }).length,
        'ban_ghi',
      ]);
      out.push([cs, 'tong_gio_con_lai', Math.round(sum(gd, 'gio_con_lai') * 100) / 100, 'gio']);
      out.push([cs, 'tong_cong_no_dong', sum(sd, 'cong_no_phai_thu_dong'), 'dong']);
      out.push([cs, 'tong_thu_thua_dong', sum(sd, 'tien_thu_thua_dong'), 'dong']);
      out.push([cs, 'so_co_hoi', ch.length, 'ban_ghi']);
      for (var l = 1; l <= 8; l++) {
        var n = ch.filter(function (c) {
          return c.giai_doan === 'L' + l;
        }).length;
        if (n) out.push([cs, 'so_co_hoi_L' + l, n, 'ban_ghi']);
      }
      out.push([
        cs,
        'so_phieu_test',
        kq.tab['06_PHIEUTEST'].filter(function (p) {
          return chCoSo[p.sdt_ph] === cs;
        }).length,
        'ban_ghi',
      ]);
    });
  return out;
}

/**
 * Số liệu phụ của Phase 1 (tab DOI_SOAT_PHASE1, KHÔNG nạp: mig 816 chưa có các chỉ số này): cơ hội nhóm con L8D,
 * phiếu test theo trạng thái, cơ hội theo người phụ trách, số SĐT khác nhau, và tổng dòng nguồn theo kết quả TRUY_VET.
 */
function doiSoatPhase1_(kq) {
  var out = [];
  var dem = {};
  var them = function (cs, chiSo, k) {
    var key = cs + '|' + chiSo + (k === undefined ? '' : '|' + k);
    dem[key] = (dem[key] || 0) + 1;
  };
  kq.tab['05_COHOI'].forEach(function (c) {
    them(c.co_so, 'so_sdt_khac_nhau');
    if (c.nhom_con === 'L8D') them(c.co_so, 'so_co_hoi_L8D');
    them(c.co_so, 'so_co_hoi_nguoi', c.nguoi_phu_trach);
  });
  var cs = {};
  kq.tab['05_COHOI'].forEach(function (c) {
    cs[c.sdt_ph] = c.co_so;
  });
  kq.tab['06_PHIEUTEST'].forEach(function (p) {
    them(cs[p.sdt_ph] || '', 'so_phieu_test_trang_thai', p.trang_thai_phieu);
  });
  var coXuat = {};
  kq.truyVet.forEach(function (t) {
    them(t[0], 'so_dong_nguon_' + t[5]);
    if (t[6] === 'VALID_FALSE') them(t[0], 'so_dong_VALID_FALSE');
    if (t[5] === 'XUAT_CO_HOI') coXuat[t[0]] = (coXuat[t[0]] || 0) + 1;
  });
  // Cơ hội mà dòng đại diện là dòng Hẹn test (không có dòng XUAT_CO_HOI riêng; dòng XUAT_PHIEU_TEST mang kỳ vọng cơ hội):
  // số dòng 05_COHOI = số dòng XUAT_CO_HOI + chỉ số này. Dùng khi đối soát để không hiểu nhầm là mất dòng.
  var coCs = {};
  kq.tab['05_COHOI'].forEach(function (c) {
    coCs[c.co_so] = (coCs[c.co_so] || 0) + 1;
  });
  Object.keys(coCs).forEach(function (m) {
    var n = coCs[m] - (coXuat[m] || 0);
    for (var i = 0; i < n; i++) them(m, 'so_co_hoi_dai_dien_la_dong_hen_test');
  });
  Object.keys(dem)
    .sort()
    .forEach(function (k) {
      var p = k.split('|');
      out.push([p[0], p[1] + (p[2] ? ':' + p[2] : ''), dem[k]]);
    });
  return out;
}
