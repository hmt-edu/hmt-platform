// Kiểm đối soát lớp 3 bằng dữ liệu GIẢ (SĐT 0900xxxxxx, tên «HD …»). Không có dữ liệu thật.
import { describe, expect, it } from 'vitest';
import { buildXlsx } from '../nap-du-lieu/xlsx-viet.ts';
import { docLuoiCsv, docLuoiXlsx, luoiThanhDong } from './doc-bang.ts';
import { bamRef, bon, chuanSo, doiSoat, gomDong, lechRaCsv } from './doi-soat.ts';

const SALT = 'muoi-thu';
const h = (s: string): string => bamRef(SALT, s);
const tv = (o: Record<string, string>) => ({
  _dong: '2',
  tab: 'Lead MKT T3-2026',
  so_dong_nguon: '7',
  ...o,
});

describe('đọc bảng', () => {
  it('xlsx do bộ ghi tối giản tạo: đọc lại đúng, giữ số 0 đầu và dấu tiếng Việt', () => {
    const buf = buildXlsx([
      { name: 'KHAC', rows: [['x']] },
      {
        name: 'TRUY_VET',
        rows: [
          ['khoa', 'ket_qua', 'ghi_chu'],
          ['0900100001', 'XUAT_CO_HOI', 'Hẹn <test> & "gọi"'],
          [null, 'BO_QUA', 5],
        ],
      },
    ]);
    const dong = luoiThanhDong(docLuoiXlsx(buf, 'TRUY_VET'));
    expect(dong).toHaveLength(2);
    expect(dong[0]).toMatchObject({
      khoa: '0900100001',
      ket_qua: 'XUAT_CO_HOI',
      ghi_chu: 'Hẹn <test> & "gọi"',
      _dong: '2',
    });
    expect(dong[1]).toMatchObject({ khoa: '', ghi_chu: '5' });
    expect(() => docLuoiXlsx(buf, 'KHONG_CO')).toThrow();
  });
  it('csv: ngoặc kép, dấu phẩy trong ô, BOM, CRLF', () => {
    const l = docLuoiCsv('﻿a,b\r\n"x,y","z ""q"""\r\n');
    expect(l).toEqual([
      ['a', 'b'],
      ['x,y', 'z "q"'],
    ]);
  });
});

describe('chuẩn so', () => {
  it('hoa thường, khoảng trắng, ngày, điểm', () => {
    expect(chuanSo('nguon', '  Facebook   Ads ')).toBe('FACEBOOK ADS');
    expect(chuanSo('ngay_test', '2026-03-05T00:00:00Z')).toBe('2026-03-05');
    expect(chuanSo('diem', '7,50')).toBe('7.5');
    expect(chuanSo('diem', 7.5)).toBe('7.5');
    expect(chuanSo('x', null)).toBe('');
  });
  it('4 số cuối lấy từ SĐT, kể cả mã phiếu test «sdt|ngày|tên»', () => {
    expect(bon('0900100001')).toBe('0001');
    expect(bon('0900100002|2026-03-05|hd ten')).toBe('0002');
  });
});

describe('đối soát staging ↔ gốc', () => {
  const kyVong = [
    tv({
      ket_qua: 'XUAT_CO_HOI',
      legacy_ref_dich: '0900100001',
      giai_doan: 'L4',
      nhom_con: 'L4A',
      nguoi_phu_trach: 'tvhd1',
      hinh_thuc_hoc: 'OFF',
    }),
    tv({
      ket_qua: 'XUAT_CO_HOI',
      legacy_ref_dich: '0900100002',
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_l8d: '2026-03-05',
    }),
    tv({ ket_qua: 'XUAT_CO_HOI', legacy_ref_dich: '0900100003', giai_doan: 'L2' }),
    tv({ ket_qua: 'GOP_VAO 0900100001', legacy_ref_dich: '0900100001', _dong: '9' }),
    tv({
      ket_qua: 'XUAT_PHIEU_TEST',
      legacy_ref_dich: '0900100001|2026-03-02|hd mau',
      ngay_test: '2026-03-02',
      trang_thai: 'COMPLETED_LEGACY',
      diem: '7,5',
    }),
    tv({ ket_qua: 'BO_QUA', ly_do: 'trước mốc', legacy_ref_dich: '' }),
  ];
  const stagingCoHoi = [
    {
      ref_hash: h('0900100001'),
      sdt_4: '0001',
      giai_doan: 'L4',
      nhom_con: 'L4A',
      nguoi_phu_trach: 'TVHD1',
      hinh_thuc_hoc: 'ONL',
    },
    {
      ref_hash: h('0900100002'),
      sdt_4: '0002',
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_l8d: '2026-03-05',
    },
    { ref_hash: h('0900100009'), sdt_4: '0009', giai_doan: 'L1' },
  ];
  const stagingPT = [
    {
      ref_hash: h('0900100001|2026-03-02|hd mau'),
      sdt_4: '0001',
      ngay_test: '2026-03-02',
      trang_thai: 'COMPLETED_LEGACY',
      diem: 7.5,
    },
  ];

  it('ra đúng THIẾU, THỪA, SAI trường; khớp thì im lặng', () => {
    const l = doiSoat({ truyVet: kyVong, coHoi: stagingCoHoi, phieuTest: stagingPT, salt: SALT });
    const loai = l.map((x) => `${x.loai}:${x.sdt_4}:${x.truong}`);
    expect(loai).toContain('THIEU_O_STAGING:0003:');
    expect(loai).toContain('THUA_O_STAGING:0009:');
    expect(l.find((x) => x.loai === 'SAI_TRUONG')).toMatchObject({
      sdt_4: '0001',
      truong: 'hinh_thuc_hoc',
      gia_tri_goc: 'OFF',
      gia_tri_staging: 'ONL',
      nguon_dong: '7',
    });
    expect(l.filter((x) => x.loai === 'SAI_TRUONG')).toHaveLength(1);
    expect(l.some((x) => x.ban_ghi === 'PHIEU_TEST' && x.loai !== 'TONG_KIEM')).toBe(false);
  });
  it('tổng kiểm báo nhóm lệch số lượng giai đoạn', () => {
    const l = doiSoat({ truyVet: kyVong, coHoi: stagingCoHoi, phieuTest: stagingPT, salt: SALT });
    const t = l
      .filter((x) => x.loai === 'TONG_KIEM')
      .map((x) => `${x.truong}:${x.gia_tri_goc}/${x.gia_tri_staging}`);
    expect(t).toContain('giai_doan=L2:1/0');
    expect(t).toContain('giai_doan=L1:0/1');
    expect(t.some((x) => x.startsWith('giai_doan=L8'))).toBe(false);
  });
  it('trùng ở gốc, trùng ở staging, dòng gộp không có đích', () => {
    const l = doiSoat({
      truyVet: [
        ...kyVong.slice(0, 1),
        kyVong[0] as Record<string, string>,
        tv({ ket_qua: 'GOP_VAO 0900100777', legacy_ref_dich: '0900100777' }),
      ],
      coHoi: [
        stagingCoHoi[0] as Record<string, unknown>,
        stagingCoHoi[0] as Record<string, unknown>,
      ],
      phieuTest: [],
      salt: SALT,
    });
    expect(l.map((x) => x.loai)).toEqual(
      expect.arrayContaining(['TRUNG_O_GOC', 'TRUNG_O_STAGING', 'GOP_VAO_KHONG_CO_DICH']),
    );
  });
  it('salt khác thì không ghép được: toàn bộ ra thiếu và thừa', () => {
    const l = doiSoat({
      truyVet: kyVong,
      coHoi: stagingCoHoi,
      phieuTest: stagingPT,
      salt: 'muoi-khac',
    });
    expect(l.filter((x) => x.loai === 'THIEU_O_STAGING')).toHaveLength(4);
    expect(l.filter((x) => x.loai === 'THUA_O_STAGING')).toHaveLength(4);
  });
  it('báo cáo CSV không chứa SĐT đầy đủ, mã cũ, tên', () => {
    const l = doiSoat({ truyVet: kyVong, coHoi: stagingCoHoi, phieuTest: stagingPT, salt: SALT });
    const csv = lechRaCsv(l);
    expect(csv).not.toMatch(/0900\d{6}/);
    expect(csv).not.toMatch(/hd mau/i);
    expect(csv).not.toContain(h('0900100003'));
  });
  it('gomDong nhận mảng, {rows}, mảng các trang', () => {
    expect(gomDong([{ a: 1 }])).toEqual([{ a: 1 }]);
    expect(gomDong({ rows: [{ a: 1 }] })).toEqual([{ a: 1 }]);
    expect(gomDong([{ rows: [{ a: 1 }] }, { rows: [{ a: 2 }] }])).toEqual([{ a: 1 }, { a: 2 }]);
  });
});
