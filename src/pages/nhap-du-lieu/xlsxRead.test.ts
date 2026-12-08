import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { excelSerialText, readXlsx } from './xlsxRead';

const sample = (): ArrayBuffer => {
  const b = readFileSync('docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx');
  return new Uint8Array(b).buffer;
};

describe('Đọc file xlsx của Nạp cả bộ (không thư viện ngoài)', () => {
  it('đọc đủ tab theo thứ tự trong file, dòng đầu là tên cột, số dòng đúng như file', async () => {
    const sheets = await readXlsx(sample());
    expect(sheets.map((s) => s.name)).toEqual([
      '0_DOC_TRUOC',
      '00_NGUOIDUNG',
      '03_LOP',
      '01_PHUHUYNH',
      '02_HOCSINH',
      '04_GHIDANH',
      '09_SODU',
      '05_COHOI',
      '06_PHIEUTEST',
      '07_BUOIHOC',
      '08_DIEMDANH',
      'MO_TA_COT',
      'DOI_SOAT',
    ]);
    const hs = sheets.find((s) => s.name === '02_HOCSINH')?.table;
    expect(hs?.header.slice(0, 3)).toEqual(['ma_cu', 'ho_ten', 'ngay_sinh']);
    expect(hs?.rows).toHaveLength(4);
    expect(hs?.lineNumbers[0]).toBe(2);
    expect(hs?.rows[0]?.[2]).toBe('2016-05-10');
    const soDu = sheets.find((s) => s.name === '09_SODU')?.table;
    expect(soDu?.rows[0]?.[soDu.header.indexOf('gio_con_lai_tong')]).toBe('22.5');
    const doiSoat = sheets.find((s) => s.name === 'DOI_SOAT')?.table;
    expect(doiSoat?.header).toEqual(['co_so', 'chi_so', 'gia_tri', 'don_vi']);
    expect(doiSoat?.rows[0]).toEqual(['CS5', 'so_phu_huynh', '3', 'ban_ghi']);
  });

  it('file không phải xlsx bị từ chối', async () => {
    await expect(readXlsx(new TextEncoder().encode('khong phai file').buffer)).rejects.toThrow(
      'KHONG_PHAI_ZIP',
    );
  });

  it('ô ngày, giờ kiểu số của Excel đổi thành chữ', () => {
    expect(excelSerialText(45000, 'DATE')).toBe('2023-03-15');
    expect(excelSerialText(0.375, 'TIME')).toBe('09:00');
    expect(excelSerialText(45000.5, 'DATETIME')).toBe('2023-03-15 12:00');
  });
});
