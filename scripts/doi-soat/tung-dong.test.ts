import { describe, expect, it } from 'vitest';
import {
  bam,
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

  it('ngày khai giảng trống ở file (hệ thống điền ngày chốt) thì không so', () => {
    const [r] = soTungDong('lop', [{ ...dongLop, ngay_khai_giang: '' }], [dbLop], MUOI);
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
