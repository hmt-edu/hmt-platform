import { describe, expect, it } from 'vitest';
import {
  bam,
  boQuaDong,
  chuanHoa,
  docLich,
  ghepTenPhuHuynh,
  maCuCuaDong,
  soTungDong,
  thanhCsv,
  type DongDb,
} from './tung-dong.ts';

const MUOI = 'muoi-thu-0935-abcdef';

describe('Chuẩn hoá và băm giống DB (mig 935, cùng bộ ví dụ với pgTAP 935)', () => {
  it.each([
    ['chu', '  Nguyễn   Văn Đức ', 'nguyen van duc'],
    ['sdt', '+84 912 345 678', '0912345678'],
    ['sdt', '912345678', '0912345678'],
    ['ngay', '2026-09-15T00:00', '2026-09-15'],
    ['so', '1.500000', '1.5'],
    ['so', '18,00', '18'],
    ['so', '1800000', '1800000'],
    ['so', '0.1234567', '0.123457'],
    ['so', '-0.0000001', '0'],
    ['nam', '2014-01-01', '2014'],
    ['chu', 'Toán', 'toan'],
    ['so', 'abc', 'abc'],
    ['chu', '   ', null],
    ['ten', '  Nguyễn   Văn ĐỨC ', 'nguyễn văn đức'],
  ] as const)('%s «%s» → %s', (kieu, vao, ra) => {
    expect(chuanHoa(kieu, vao)).toBe(ra);
  });

  it('mã băm trùng mã băm của app.legacy_hash', () => {
    expect(bam(MUOI, 'ho_ten', 'nguyen van duc')).toBe(
      '00f9025c9dd6cf44066b6aa1e7e2e4bdfa2f28637fea9ef6d0f3128c6dd3b762',
    );
    expect(bam(MUOI, 'ref', 'HS935-1')).toBe(
      'ac7b280440482add045cc5bdd1b53a0b50eee87652cf9db88c1cf0752fccbdf8',
    );
    expect(bam(MUOI, 'ho_ten', 'nguyễn văn đức')).toBe(
      'd8893fd2655bdc9ac78b864c71fbe0c7e5329c24b78304b3b2d682b483dcc8da',
    );
    expect(bam(MUOI, 'ho_ten', null)).toBeNull();
  });

  it('họ tên sai dấu không trùng (giữ dấu)', () => {
    expect(chuanHoa('ten', 'Nguyen Van Duc')).not.toBe(chuanHoa('ten', 'Nguyễn Văn Đức'));
    // Dạng tổ hợp (NFD) và dựng sẵn (NFC) của cùng một chữ thì trùng.
    expect(chuanHoa('ten', 'Đức'.normalize('NFD'))).toBe(chuanHoa('ten', 'Đức'));
  });

  it('lịch học: dạng chuẩn thứ ISO, sắp thứ tự; sai dạng thì không đọc được', () => {
    expect(docLich('Thứ 7 (18h30-20h30); Thứ 2 (8h00-9h30)')).toBe('1 08:00-09:30;6 18:30-20:30');
    expect(docLich('Chủ nhật (9h00-10h30)')).toBe('7 09:00-10:30');
    expect(docLich('')).toBe('');
    expect(docLich('Thứ 9 sáng')).toBeNull();
    expect(docLich('Thứ 2 (25h00-26h00)')).toBeNull();
  });
});

describe('So từng dòng', () => {
  const h = (truong: string, chuan: string) => [bam(MUOI, truong, chuan) as string];
  const dongLop = {
    ma_lop_cu: 'L935-A',
    loai_lop: 'Lớp chung',
    phan_loai: 'CB',
    mon: 'Toán',
    khoi: '6',
    si_so_toi_da: '12',
    tinh_trang: 'Đang chạy',
    so_buoi_da_hoc: '4',
    ngay_khai_giang: '2026-07-18',
    co_so: 'CS5',
  };
  const dbLop: DongDb = {
    ref: bam(MUOI, 'ref', 'L935-A') as string,
    h: {
      mon: [...h('mon', 'toan'), ...h('mon', 'toan_code')],
      khoi: h('khoi', '6'),
      loai: h('loai', 'nhom'),
      phan_loai: h('phan_loai', 'cb'),
      si_so_toi_da: h('si_so_toi_da', '12'),
      trang_thai: h('trang_thai', 'mo'),
      so_buoi_da_hoc: h('so_buoi_da_hoc', '4'),
      ngay_khai_giang: h('ngay_khai_giang', '2026-07-18'),
    },
  };

  it('doanh_so (mig 941): khớp theo mã dòng cũ; số tiền khác ra LỆCH', () => {
    const dong = {
      ma_dong_cu: 'LT941-1',
      co_so: 'CS5',
      ngay: '2025-09-15',
      so_tien_dong: '4500000',
      loai: 'MOI',
    };
    const db: DongDb = {
      ref: bam(MUOI, 'ref', 'LT941-1') as string,
      h: {
        so_tien: h('so_tien', '4500000'),
        ngay: h('ngay', '2025-09-15'),
        loai: [...h('loai', 'moi')],
      },
    };
    expect(soTungDong('doanh_so', [dong], [db], MUOI, 'CS5')[0]).toMatchObject({ ket_qua: 'KHỚP' });
    expect(soTungDong('doanh_so', [{ ...dong, loai: 'Mới' }], [db], MUOI, 'CS5')[0]?.ket_qua).toBe(
      'KHỚP',
    );
    const [r] = soTungDong('doanh_so', [{ ...dong, so_tien_dong: '4000000' }], [db], MUOI, 'CS5');
    expect(r).toMatchObject({ ket_qua: 'LỆCH', truong_lech: ['so_tien'] });
  });

  it('khớp khi mã băm file nằm trong mảng chấp nhận của DB', () => {
    const [r] = soTungDong('lop', [dongLop], [dbLop], MUOI, 'CS5');
    expect(r).toMatchObject({ ket_qua: 'KHỚP', truong_lech: [] });
  });

  it('lệch: chỉ nêu tên trường, không nêu giá trị', () => {
    const [r] = soTungDong(
      'lop',
      [{ ...dongLop, si_so_toi_da: '15', tinh_trang: 'Đã đóng' }],
      [dbLop],
      MUOI,
    );
    expect(r?.ket_qua).toBe('LỆCH');
    expect(r?.truong_lech).toEqual(['si_so_toi_da', 'trang_thai']);
    const csv = thanhCsv(soTungDong('lop', [{ ...dongLop, si_so_toi_da: '15' }], [dbLop], MUOI));
    expect(csv).not.toMatch(/L935|Toán|15/);
  });

  it('lịch học sai dạng: CHƯA SO ĐƯỢC, không tính KHỚP', () => {
    const [r] = soTungDong('lop', [{ ...dongLop, lich_hoc: 'Thứ 9 sáng' }], [dbLop], MUOI);
    expect(r).toMatchObject({
      ket_qua: 'CHƯA SO ĐƯỢC',
      truong_lech: [],
      truong_chua_so: ['lich_hoc'],
    });
  });

  it('lịch học khớp khung giờ của DB', () => {
    const db = { ...dbLop, h: { ...dbLop.h, lich_hoc: h('lich_hoc', '1 18:00-19:30') } };
    const [r] = soTungDong('lop', [{ ...dongLop, lich_hoc: 'Thứ 2 (18h00-19h30)' }], [db], MUOI);
    expect(r?.ket_qua).toBe('KHỚP');
  });

  it('ghi danh: CSV ghi rõ đơn giá không so', () => {
    const csv = thanhCsv([
      { ref: 'x', loai: 'ghi_danh', ket_qua: 'KHỚP', truong_lech: [], truong_chua_so: [] },
    ]);
    expect(csv.split('\n')[1]).toBe('x,ghi_danh,KHỚP,,,don_gia');
  });

  it('thiếu trên staging và thừa trên staging', () => {
    const kq = soTungDong('lop', [{ ...dongLop, ma_lop_cu: 'L935-KHAC' }], [dbLop], MUOI);
    expect(kq.map((r) => r.ket_qua).sort()).toEqual(['THIẾU TRÊN STAGING', 'THỪA TRÊN STAGING']);
  });

  it('ngày khai giảng trống ở file mà DB có ngày (hệ thống điền ngày chốt): CHƯA SO ĐƯỢC, không tính KHỚP', () => {
    const [r] = soTungDong('lop', [{ ...dongLop, ngay_khai_giang: '' }], [dbLop], MUOI);
    expect(r).toMatchObject({ ket_qua: 'CHƯA SO ĐƯỢC', truong_chua_so: ['ngay_khai_giang'] });
  });

  it('ô trống ở file và DB cũng trống: khớp thật', () => {
    const db = { ...dbLop, h: { ...dbLop.h, ngay_khai_giang: [] } };
    const [r] = soTungDong('lop', [{ ...dongLop, ngay_khai_giang: '' }], [db], MUOI);
    expect(r?.ket_qua).toBe('KHỚP');
  });

  it('lọc theo cơ sở', () => {
    expect(soTungDong('lop', [{ ...dongLop, co_so: 'CS4' }], [], MUOI, 'CS5')).toEqual([]);
  });

  it('mã cũ ghi danh: mã ghi danh cũ, không có thì mã HS|mã lớp', () => {
    expect(
      maCuCuaDong('ghi_danh', { ma_ghi_danh_cu: 'GD1', hoc_sinh_ma_cu: 'H', ma_lop_cu: 'L' }),
    ).toBe('GD1');
    expect(
      maCuCuaDong('ghi_danh', { ma_ghi_danh_cu: '', hoc_sinh_ma_cu: 'H', ma_lop_cu: 'L' }),
    ).toBe('H|L');
  });

  it('học sinh: tên phụ huynh ghép từ tab phụ huynh theo SĐT chính hoặc thứ hai', () => {
    const [hs] = ghepTenPhuHuynh(
      [{ ma_cu: 'H1', sdt_ph: '84900935001' }],
      [{ ho_ten: 'Phụ huynh giả', sdt: '0900000000', sdt_2: '0900935001' }],
    );
    expect(hs?.ho_ten_ph).toBe('Phụ huynh giả');
  });

  it('cơ hội: danh sách em tách «;», bỏ trống, nối lại như DB', () => {
    const db: DongDb = {
      ref: bam(MUOI, 'ref', '0900935002') as string,
      h: { ten_hs: h('ten_hs', 'em ba;em bốn'), nam_sinh: h('nam_sinh', '2013;2015') },
    };
    const [r] = soTungDong(
      'co_hoi',
      [{ ma_cu: '0900935002', danh_sach_em: 'Em Ba; ; Em Bốn', nam_sinh: '2013; 2015' }],
      [db],
      MUOI,
    );
    expect(r?.truong_lech).not.toContain('ten_hs');
  });
});

describe('Mig 985: bổ sung loại và trường đối từng dòng', () => {
  const h = (truong: string, chuan: string) => [bam(MUOI, truong, chuan) as string];
  const dongGd = {
    ma_ghi_danh_cu: 'GD985-1',
    hoc_sinh_ma_cu: 'HS985-1',
    ma_lop_cu: 'L985-D',
    ma_lop_cu_2: 'L985-H',
    mon: 'Toán',
    tinh_trang_moi: 'DANG_HOC',
    ngay_vao_lop: '2026-09-01',
    gio_du_kien: '40',
    gio_da_hoc: '10',
    gio_con_lai: '30',
    gio_da_hoc_cu: '',
    hoc_phi_con_du_dong: '3000000',
  };
  // DB đã gộp hai nửa Đại/Hình về mã gốc, cộng giờ và tiền (legacy_fp_ghi_danh bản 985).
  const dbGd: DongDb = {
    ref: bam(MUOI, 'ref', 'GD985-1') as string,
    h: {
      ma_hs_cu: h('ma_hs_cu', 'hs985-1'),
      ma_lop_cu: h('ma_lop_cu', 'l985-d'),
      ma_lop_cu_2: h('ma_lop_cu_2', 'l985-h'),
      trang_thai: h('trang_thai', 'dang_hoc'),
      gio_con_lai: h('gio_con_lai', '30'),
      ngay_vao_lop: h('ngay_vao_lop', '2026-09-01'),
      trang_thai_2: h('trang_thai_2', 'dang_hoc'),
      ngay_vao_lop_2: h('ngay_vao_lop_2', '2026-09-01'),
      so_du: h('so_du', '3000000'),
      gio_du_kien: h('gio_du_kien', '40'),
      gio_da_hoc: h('gio_da_hoc', '10'),
      gio_da_hoc_cu: h('gio_da_hoc_cu', '0'),
      bao_luu_tu: [],
      bao_luu_den: [],
      ngay_dung: [],
      ly_do_dung: [],
      mon: h('mon', 'dai'),
    },
  };

  it('ghi danh cặp Đại/Hình: một dòng theo mã gốc, giờ và tiền cộng hai nửa; môn và giờ cũ trống ghi CHƯA SO', () => {
    const [r] = soTungDong('ghi_danh', [dongGd], [dbGd], MUOI);
    expect(r).toMatchObject({
      ket_qua: 'CHƯA SO ĐƯỢC',
      truong_lech: [],
      truong_chua_so: ['gio_da_hoc_cu', 'mon'],
    });
    const [du] = soTungDong(
      'ghi_danh',
      [{ ...dongGd, gio_da_hoc_cu: '0' }],
      [{ ...dbGd, h: { ...dbGd.h, mon: [] } }],
      MUOI,
    );
    expect(du).toMatchObject({ ket_qua: 'KHỚP', truong_chua_so: [] });
  });

  it('ghi danh cặp Đại/Hình: nửa Hình khác tình trạng hoặc ngày vào lớp thì LỆCH', () => {
    const db = {
      ...dbGd,
      h: {
        ...dbGd.h,
        trang_thai_2: h('trang_thai_2', 'bao_luu'),
        ngay_vao_lop_2: h('ngay_vao_lop_2', '2026-09-08'),
      },
    };
    const [r] = soTungDong('ghi_danh', [dongGd], [db], MUOI);
    expect(r).toMatchObject({ ket_qua: 'LỆCH', truong_lech: ['trang_thai_2', 'ngay_vao_lop_2'] });
  });

  it('ghi danh một lớp: DB không có nửa Hình thì không lệch trường nửa Hình', () => {
    const db = {
      ...dbGd,
      h: {
        ...dbGd.h,
        ma_lop_cu_2: [],
        trang_thai_2: [],
        ngay_vao_lop_2: [],
        mon: h('mon', 'toan'),
      },
    };
    const [r] = soTungDong(
      'ghi_danh',
      [{ ...dongGd, ma_lop_cu_2: '', gio_da_hoc_cu: '0' }],
      [db],
      MUOI,
    );
    expect(r).toMatchObject({ ket_qua: 'KHỚP', truong_lech: [], truong_chua_so: [] });
  });

  it('ghi danh: cộng hai nửa khác file thì LỆCH đúng trường giờ', () => {
    const [r] = soTungDong(
      'ghi_danh',
      [{ ...dongGd, gio_con_lai: '31', gio_du_kien: '41' }],
      [dbGd],
      MUOI,
    );
    expect(r).toMatchObject({ ket_qua: 'LỆCH', truong_lech: ['gio_con_lai', 'gio_du_kien'] });
  });

  it('ghi danh: bảo lưu đến lệch thì LỆCH; bảo lưu từ trống (hệ thống điền ngày chốt) thì CHƯA SO', () => {
    const db = { ...dbGd, h: { ...dbGd.h, bao_luu_tu: h('bao_luu_tu', '2026-11-01') } };
    expect(soTungDong('ghi_danh', [dongGd], [db], MUOI)[0]?.truong_chua_so).toContain('bao_luu_tu');
    const [r] = soTungDong('ghi_danh', [{ ...dongGd, bao_luu_den: '2027-01-31' }], [db], MUOI);
    expect(r?.truong_lech).toEqual(['bao_luu_den']);
  });

  it('ghi danh Dừng thiếu lý do: DB «Lý do khác» thì CHƯA SO (không tính KHỚP); lý do khác KHAC thì LỆCH', () => {
    const db = {
      ...dbGd,
      h: {
        ...dbGd.h,
        trang_thai: h('trang_thai', 'dung'),
        trang_thai_2: h('trang_thai_2', 'dung'),
        ly_do_dung: h('ly_do_dung', 'khac'),
        gio_con_lai_dung: h('gio_con_lai_dung', '30'),
      },
    };
    const dong = { ...dongGd, tinh_trang_moi: 'DUNG', ly_do_dung: '' };
    const [r] = soTungDong('ghi_danh', [dong], [db], MUOI);
    expect(r).toMatchObject({ ket_qua: 'CHƯA SO ĐƯỢC', truong_lech: [] });
    expect(r?.truong_chua_so).toContain('ly_do_dung');
    const dbKhac = { ...db, h: { ...db.h, ly_do_dung: h('ly_do_dung', 'chuyen_truong') } };
    expect(soTungDong('ghi_danh', [dong], [dbKhac], MUOI)[0]?.truong_lech).toEqual(['ly_do_dung']);
  });

  it('ghi danh Dừng còn giờ: sổ giờ 0 thì LỆCH gio_con_lai; giờ ở dòng đối chiếu so cột riêng gio_con_lai_dung', () => {
    const db = {
      ...dbGd,
      h: {
        ...dbGd.h,
        trang_thai: h('trang_thai', 'dung'),
        trang_thai_2: h('trang_thai_2', 'dung'),
        ly_do_dung: h('ly_do_dung', 'chuyen_truong'),
        gio_con_lai: h('gio_con_lai', '0'),
        gio_con_lai_dung: h('gio_con_lai_dung', '30'),
      },
    };
    const dong = { ...dongGd, tinh_trang_moi: 'DUNG', ly_do_dung: 'chuyen_truong' };
    expect(soTungDong('ghi_danh', [dong], [db], MUOI)[0]?.truong_lech).toEqual(['gio_con_lai']);
    const dbSai = { ...db, h: { ...db.h, gio_con_lai_dung: h('gio_con_lai_dung', '2') } };
    expect(soTungDong('ghi_danh', [dong], [dbSai], MUOI)[0]?.truong_lech).toEqual([
      'gio_con_lai',
      'gio_con_lai_dung',
    ]);
    // Không Dừng: DB không có gio_con_lai_dung thì không lệch trường này.
    expect(soTungDong('ghi_danh', [dongGd], [dbGd], MUOI)[0]?.truong_lech).toEqual([]);
  });

  it('ghi danh một lớp: môn có ghi thì so', () => {
    const db = {
      ...dbGd,
      h: {
        ...dbGd.h,
        ma_lop_cu_2: [],
        trang_thai_2: [],
        ngay_vao_lop_2: [],
        mon: h('mon', 'van'),
      },
    };
    const [r] = soTungDong('ghi_danh', [{ ...dongGd, ma_lop_cu_2: '', mon: 'Toán' }], [db], MUOI);
    expect(r?.truong_lech).toEqual(['mon']);
  });

  it('phụ huynh: so họ tên, SĐT, email; SĐT 2 trùng SĐT 1 so như ô trống', () => {
    const dong = {
      ma_cu: 'PH985-1',
      ho_ten: 'Phụ Huynh Giả',
      sdt: '0900985001',
      sdt_2: '900985001',
      co_so: 'CS5',
    };
    const db: DongDb = {
      ref: bam(MUOI, 'ref', 'PH985-1') as string,
      h: {
        ho_ten: h('ho_ten', 'phụ huynh giả'),
        sdt: h('sdt', '0900985001'),
        sdt_2: [],
        ho_ten_2: [],
        dia_chi: [],
        email: [],
        co_so: h('co_so', 'cs5'),
      },
    };
    expect(soTungDong('phu_huynh', [dong], [db], MUOI, 'CS5')[0]?.ket_qua).toBe('KHỚP');
    const [r] = soTungDong('phu_huynh', [{ ...dong, email: 'a@b.vn' }], [db], MUOI, 'CS5');
    expect(r?.truong_lech).toEqual(['email']);
  });

  it('học sinh: ngày sinh, giới tính (Nam/NAM), trường, ghi chú', () => {
    const dong = {
      ma_cu: 'HS985-1',
      ho_ten: 'Em Giả',
      ngay_sinh: '2014-03-04',
      gioi_tinh: 'Nữ',
      truong: 'Trường Mẫu',
      ghi_chu: 'Năm sinh ước theo khối, cần xác nhận',
      co_so: 'CS5',
    };
    const db: DongDb = {
      ref: bam(MUOI, 'ref', 'HS985-1') as string,
      h: {
        ho_ten: h('ho_ten', 'em giả'),
        nam_sinh: h('nam_sinh', '2014'),
        khoi: [],
        sdt_ph: [],
        ten_ph: [],
        co_so: h('co_so', 'cs5'),
        ngay_sinh: h('ngay_sinh', '2014-03-04'),
        gioi_tinh: [...h('gioi_tinh', 'nu')],
        truong: h('truong', 'trường mẫu'),
        ghi_chu: h('ghi_chu', 'năm sinh ước theo khối, cần xác nhận'),
      },
    };
    expect(soTungDong('hoc_sinh', [dong], [db], MUOI, 'CS5')[0]?.ket_qua).toBe('KHỚP');
    const [r] = soTungDong('hoc_sinh', [{ ...dong, ngay_sinh: '2014-03-05' }], [db], MUOI, 'CS5');
    expect(r?.truong_lech).toEqual(['ngay_sinh']);
  });

  it('số dư: khoá là mã HS cũ; dòng 0 và 0 bỏ qua (hàm nạp không ghi gì)', () => {
    const dong = {
      hoc_sinh_ma_cu: 'HS985-1',
      cong_no_phai_thu_dong: '500000',
      tien_thu_thua_dong: '0',
    };
    expect(maCuCuaDong('so_du', dong)).toBe('HS985-1');
    const db: DongDb = {
      ref: bam(MUOI, 'ref', 'HS985-1') as string,
      h: {
        cong_no: h('cong_no', '500000'),
        thu_thua: h('thu_thua', '0'),
        ngay_chot: h('ngay_chot', '2026-10-31'),
      },
    };
    // Ngày chốt trống ở file, DB có ngày chốt của cơ sở: CHƯA SO ĐƯỢC.
    expect(soTungDong('so_du', [dong], [db], MUOI)[0]).toMatchObject({
      ket_qua: 'CHƯA SO ĐƯỢC',
      truong_chua_so: ['ngay_chot'],
    });
    expect(
      soTungDong('so_du', [{ ...dong, ngay_chot: '2026-10-31' }], [db], MUOI)[0]?.ket_qua,
    ).toBe('KHỚP');
    const khong = { hoc_sinh_ma_cu: 'HS985-2', cong_no_phai_thu_dong: '0', tien_thu_thua_dong: '' };
    expect(boQuaDong('so_du', khong)).toBe(true);
    expect(soTungDong('so_du', [khong], [], MUOI)).toEqual([]);
  });
});
