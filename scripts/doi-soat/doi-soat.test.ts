// Kiểm đối soát lớp 3 bằng dữ liệu GIẢ (SĐT 0900xxxxxx, tên «HD …»). Không có dữ liệu thật.
import { describe, expect, it } from 'vitest';
import { buildXlsx } from '../nap-du-lieu/xlsx-viet.ts';
import { docLuoiCsv, docLuoiXlsx, luoiThanhDong } from './doc-bang.ts';
import {
  bamRef,
  bon,
  doiSoat,
  dongKhongSo,
  gap,
  gomDong,
  khopGiaTri,
  lechRaCsv,
  nhomTrangThai,
} from './doi-soat.ts';

const SALT = 'muoi-thu';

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

describe('so từng giá trị', () => {
  it('bỏ dấu, hoa thường; «đ» về «d»', () => {
    expect(gap('  Đã  Test ')).toBe('da test');
  });
  it('trạng thái phiếu: tên ở Sheet và tên danh mục cùng nhóm', () => {
    expect(nhomTrangThai('Chờ GV chấm')).toBe(nhomTrangThai('Chờ giáo viên chấm'));
    expect(nhomTrangThai('Hoàn thành')).toBe(nhomTrangThai('Hoàn thành (dữ liệu cũ)'));
    expect(nhomTrangThai('Huỷ')).toBe(nhomTrangThai('Đã huỷ'));
    expect(nhomTrangThai('Hoàn thành')).not.toBe(nhomTrangThai('Chờ GV chấm'));
  });
  it('ngày, điểm, tên kênh', () => {
    expect(khopGiaTri('ngay', '2026-03-05', '2026-03-05T00:00:00Z')).toBe(true);
    expect(khopGiaTri('diem', '7,5', '7.50')).toBe(true);
    expect(khopGiaTri('diem', '7,5', '8')).toBe(false);
    expect(khopGiaTri('ten', 'Facebook Ads: Inbox', 'Inbox')).toBe(true);
    expect(khopGiaTri('ten', 'Hotline', 'Inbox')).toBe(false);
  });
  it('4 số cuối lấy từ SĐT, kể cả mã phiếu test «sdt|ngày|tên»', () => {
    expect(bon('0900100001')).toBe('0001');
    expect(bon('0900100002|2026-03-05|hd ten')).toBe('0002');
  });
});

// TRUY_VET GIẢ đúng định dạng thật của Apps Script Gom (#1287): tên trạng thái, nguon_source/channel/medium, ket_qua.
const tv = (o: Record<string, string>) => ({
  _dong: '2',
  tab: 'Lead MKT T3-2026',
  so_dong_nguon: '7',
  ...o,
});
const MA_PT = '0900100001|2026-03-02|hd mau';

describe('đối soát staging ↔ gốc', () => {
  const truyVet = [
    // Lead MKT rồi hẹn test: dòng MKT cũ thành GOP_VAO; dòng Hẹn test (đại diện) mang cả kỳ vọng cơ hội.
    tv({ ket_qua: 'GOP_VAO', khoa: '0900100001', legacy_ref_dich: '0900100001' }),
    tv({
      ket_qua: 'XUAT_PHIEU_TEST',
      tab: '2026 - OFF',
      khoa: '0900100001',
      legacy_ref_dich: MA_PT,
      giai_doan: 'L4',
      nhom_con: 'L4A',
      nguoi_phu_trach: 'tvhd1',
      nguon_source: 'Marketing',
      nguon_channel: 'Facebook Ads',
      nguon_medium: 'Facebook Ads: Inbox',
      ngay_test: '2026-03-02',
      trang_thai: 'Chờ GV chấm',
    }),
    tv({
      ket_qua: 'XUAT_CO_HOI',
      khoa: '0900100002',
      legacy_ref_dich: '0900100002',
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_l8d: '2026-03-05',
      nguon_source: 'Marketing',
      nguon_channel: 'Hotline',
    }),
    tv({
      ket_qua: 'XUAT_CO_HOI',
      khoa: '0900100003',
      legacy_ref_dich: '0900100003',
      giai_doan: 'L2',
    }),
    tv({ ket_qua: 'BO_QUA', ly_do: 'đã là học sinh', khoa: '0900100004' }),
  ];
  const coHoi = [
    {
      ref_hash: bamRef(SALT, '0900100001'),
      sdt_4: '0001',
      giai_doan: 'L4',
      giai_doan_ten: 'Có nhu cầu',
      nhom_con: 'L4A',
      nguoi_phu_trach: 'tv.moi',
      nguoi_phu_trach_cu: 'TVHD1',
      loai_nguon_ten: 'Marketing',
      nguon_ten: 'Facebook Ads',
      kenh_ten: 'Inbox',
    },
    {
      ref_hash: bamRef(SALT, '0900100002'),
      sdt_4: '0002',
      giai_doan: 'L8',
      nhom_con: 'L8D',
      ngay_chot_l8d: '2026-03-05',
      loai_nguon_ten: 'Marketing',
      nguon_ten: 'Hotline',
    },
    { ref_hash: bamRef(SALT, '0900100009'), sdt_4: '0009', giai_doan: 'L1' },
  ];
  const phieu = [
    {
      ref_hash: bamRef(SALT, MA_PT),
      co_hoi_ref_hash: bamRef(SALT, '0900100001'),
      sdt_4: '0001',
      ngay_test: '2026-03-02',
      trang_thai: 'TEACHER_REVIEW',
      trang_thai_ten: 'Chờ giáo viên chấm',
      gio_test: '17:30',
      gv_cham: 'gv1',
    },
  ];
  const chay = (
    o: Partial<{ coHoi: unknown[]; phieu: unknown[]; salt: string; truyVet: typeof truyVet }> = {},
  ) =>
    doiSoat({
      truyVet: o.truyVet ?? truyVet,
      coHoi: (o.coHoi ?? coHoi) as Record<string, unknown>[],
      phieuTest: (o.phieu ?? phieu) as Record<string, unknown>[],
      salt: o.salt ?? SALT,
    });

  it('khớp dù mã và tên khác chữ: tên trạng thái, tên đăng nhập cũ, tên kênh rút gọn', () => {
    const { lech } = chay();
    expect(lech.filter((x) => x.loai === 'SAI_TRUONG')).toEqual([]);
    expect(lech.map((x) => `${x.loai}:${x.ban_ghi}:${x.sdt_4}`).sort()).toEqual(
      [
        'THIEU_O_STAGING:CO_HOI:0003',
        'THUA_O_STAGING:CO_HOI:0009',
        'TONG_KIEM:CO_HOI:',
        'TONG_KIEM:CO_HOI:',
      ].sort(),
    );
  });
  it('cơ hội đại diện bằng dòng Hẹn test: không báo THỪA, so trường cơ hội, báo sai nguồn', () => {
    const sai = [{ ...coHoi[0], kenh_ten: 'Hotline', giai_doan: 'L5' }, ...coHoi.slice(1)];
    const { lech } = chay({ coHoi: sai });
    expect(lech.some((x) => x.loai === 'THUA_O_STAGING' && x.sdt_4 === '0001')).toBe(false);
    const t = lech
      .filter((x) => x.loai === 'SAI_TRUONG')
      .map((x) => x.truong)
      .sort();
    expect(t).toEqual(['giai_doan', 'nguon_medium']);
  });
  it('trạng thái phiếu lệch nhóm thì báo; phiếu gắn sai cơ hội thì báo', () => {
    const { lech } = chay({
      phieu: [
        {
          ...phieu[0],
          trang_thai_ten: 'Hoàn thành (dữ liệu cũ)',
          co_hoi_ref_hash: bamRef(SALT, '0900100777'),
        },
      ],
    });
    const t = lech
      .filter((x) => x.loai === 'SAI_TRUONG')
      .map((x) => x.truong)
      .sort();
    expect(t).toEqual(['co_hoi', 'trang_thai']);
  });
  it('ngày chốt L8D lệch, người phụ trách lệch', () => {
    const { lech } = chay({
      coHoi: [
        { ...coHoi[0], nguoi_phu_trach: 'khac', nguoi_phu_trach_cu: 'khac' },
        { ...coHoi[1], ngay_chot_l8d: '2026-03-06' },
        coHoi[2],
      ],
    });
    expect(
      lech
        .filter((x) => x.loai === 'SAI_TRUONG')
        .map((x) => x.truong)
        .sort(),
    ).toEqual(['ngay_chot_l8d', 'nguoi_phu_trach']);
  });
  it('trùng ở gốc, trùng ở staging, dòng gộp không có đích', () => {
    const { lech } = chay({
      truyVet: [
        truyVet[1] as (typeof truyVet)[number],
        truyVet[1] as (typeof truyVet)[number],
        tv({ ket_qua: 'GOP_VAO', legacy_ref_dich: '0900100777' }),
      ],
      coHoi: [coHoi[0], coHoi[0]],
    });
    expect(lech.map((x) => x.loai)).toEqual(
      expect.arrayContaining(['TRUNG_O_GOC', 'TRUNG_O_STAGING', 'GOP_VAO_KHONG_CO_DICH']),
    );
  });
  it('cơ hội đại diện là bản trùng của phiếu: kỳ vọng cơ hội nằm ở dòng GOP_VAO; GOP_VAO trỏ phiếu không báo thiếu đích', () => {
    const tvGop = [
      tv({
        ket_qua: 'XUAT_PHIEU_TEST',
        khoa: '0900100001',
        legacy_ref_dich: MA_PT,
        ngay_test: '2026-03-02',
        trang_thai: 'Chờ GV chấm',
      }),
      tv({
        ket_qua: 'GOP_VAO',
        khoa: '0900100001',
        legacy_ref_dich: MA_PT,
        giai_doan: 'L4',
        nhom_con: 'L4A',
      }),
    ];
    const { lech } = chay({ truyVet: tvGop, coHoi: [coHoi[0]] });
    expect(
      lech.some((x) => x.loai === 'GOP_VAO_KHONG_CO_DICH' || x.loai === 'THUA_O_STAGING'),
    ).toBe(false);
    expect(lech.filter((x) => x.loai === 'SAI_TRUONG')).toEqual([]);
  });
  it('muối khác thì không ghép được', () => {
    const { lech } = chay({ salt: 'muoi-khac' });
    expect(lech.filter((x) => x.loai === 'THIEU_O_STAGING')).toHaveLength(4);
    expect(lech.filter((x) => x.loai === 'THUA_O_STAGING')).toHaveLength(4);
  });
  it('biên bản nói rõ cột không so', () => {
    const { khongSo } = chay();
    expect(khongSo).toEqual(
      expect.arrayContaining(['gio_test', 'gv_cham', 'hinh_thuc_test', 'ly_do_huy']),
    );
    expect(dongKhongSo(khongSo)).toMatch(/^KHÔNG SO: các cột gio_test/);
  });
  it('báo cáo CSV không chứa SĐT đầy đủ, mã cũ, tên', () => {
    const csv = lechRaCsv(chay({ coHoi: [coHoi[0]] }).lech);
    expect(csv).not.toMatch(/0900\d{6}/);
    expect(csv).not.toMatch(/hd mau/i);
    expect(csv).not.toContain(bamRef(SALT, '0900100003'));
  });
  it('gomDong nhận mảng, {rows}, mảng các trang', () => {
    expect(gomDong([{ a: 1 }])).toEqual([{ a: 1 }]);
    expect(gomDong({ rows: [{ a: 1 }] })).toEqual([{ a: 1 }]);
    expect(gomDong([{ rows: [{ a: 1 }] }, { rows: [{ a: 2 }] }])).toEqual([{ a: 1 }, { a: 2 }]);
  });
});
