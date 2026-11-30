// Một từ trên nút điểm danh (khung GV2-01 mục d): «Có / Muộn / Phép / Vắng». Mã lạ (danh mục thêm trạng thái mới) thì tên đầy đủ.
const SHORT: Record<string, string> = {
  CO_MAT: 'Có',
  DI_MUON: 'Muộn',
  VANG_CO_PHEP: 'Phép',
  VANG_KHONG_PHEP: 'Vắng',
};

export function attendanceShortLabel(code: string, name: string): string {
  return SHORT[code] ?? name;
}
