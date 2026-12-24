// Phần thuần của màn Gói bán (CH-01): ghép mã gói và kiểm ô nhập. Luật chính thức do DB kiểm (trigger sales_package_rules, spec 02).

/** Loại gói tính theo giờ: có môn và khối, mã = Loại-Môn-Khối (hoặc Loại-Môn-KhốiđầuKhốicuối). Dịch vụ, tài liệu: mã Loại-TÊN. */
const HOUR_TYPES = ['LC', 'VIP', 'VNN', 'KR'];

/** Làm sạch chữ tìm trước khi ghép vào bộ lọc `.or()` của PostgREST: bỏ ký tự có nghĩa trong cú pháp lọc và ký tự thay thế của `ilike`. */
export const sanitizeSearchTerm = (raw: string) =>
  raw
    .replace(/[%,()"'\\*:]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

export const isHourType = (type: string) => HOUR_TYPES.includes(type);

export type PackageDraft = {
  type: string;
  subject: string;
  gradeFrom: string;
  /** Rỗng = chỉ một khối (bằng khối từ). */
  gradeTo: string;
  /** Phần tên sau tiền tố của gói dịch vụ, tài liệu (CSGK, MATOAN). */
  suffix: string;
};

/** Mã gói tự ghép (rỗng khi chưa đủ ô). Khối đến bằng khối từ thì coi như một khối. */
export function buildPackageCode(d: PackageDraft): string {
  if (d.type === '') return '';
  if (!isHourType(d.type)) {
    const suffix = d.suffix
      .trim()
      .toUpperCase()
      .replace(/[^A-Z0-9]/g, '');
    return suffix === '' ? '' : `${d.type}-${suffix}`;
  }
  if (d.subject === '' || d.gradeFrom === '') return '';
  const to = d.gradeTo !== '' && d.gradeTo !== d.gradeFrom ? d.gradeTo : '';
  return `${d.type}-${d.subject}-${d.gradeFrom}${to}`;
}

/** Chữ hộp thoại Gói bán theo canvas dc47 (CH01_sua_ten, CH01_ngung); giữ một chỗ để bài kiểm khoá chữ. */
export const packageDialogText = {
  editTitle: (code: string) => `Sửa gói ${code}`,
  codeHelp: 'Mã không đổi được.',
  legacyCreateHelp: 'Không bắt buộc. Mã cũ trên Sheet, dùng để tìm kiếm.',
  legacyHelp: 'Mã cũ trên Sheet, dùng để tìm kiếm. Sửa được; mã gói vẫn khoá.',
  nameHelp: 'Đổi tên không đổi mã.',
  legacyTaken: (code: string) =>
    `Mã cũ này đang dùng ở gói ${code}. Vẫn lưu được, nhưng tìm theo mã cũ sẽ ra cả hai gói.`,
  stopTitle: (code: string) => `Ngừng bán gói ${code}?`,
  stopBody: (code: string) =>
    `Gói ${code} sẽ không hiện ở ô chọn khi tạo báo giá, đơn mới. Đơn đã tạo vẫn giữ gói này. Muốn bán lại, bấm Dùng lại.`,
};

/** Khối đến nhỏ hơn khối từ (so theo thứ tự trong danh mục): trả câu báo lỗi, ngược lại null. */
export function gradeRangeError(order: string[], from: string, to: string): string | null {
  if (from === '' || to === '' || to === from) return null;
  return order.indexOf(to) < order.indexOf(from) ? 'Khối đến không được nhỏ hơn khối từ.' : null;
}

/** Mã khối Kxx thuần (không NC, HSA…): trả số khối, ngược lại null. */
function plainGrade(code: string): number | null {
  const m = /^K(\d{2})$/.exec(code);
  return m ? Number(m[1]) : null;
}

/**
 * Chữ khối của gói theo danh sách khối sản phẩm (grade_codes, mig 674; Chat 15:48 24/12):
 * các khối Kxx liền số → «Khối 6 đến Khối 8»; một khối → «Khối 6»; rời nhau hoặc có khối đặc biệt (NC, Chuyên sâu, SAT)
 * → liệt kê theo thứ tự đã lưu «Khối 6, Khối 8, Khối 9NC, Chuyên sâu»; không khối → «—».
 * `name` là tên trong danh mục PRODUCT_GRADE («6», «9NC», «Chuyên sâu»).
 */
export function packageGradeText(
  codes: readonly string[] | null | undefined,
  name: (code: string) => string | undefined,
): string {
  const list = codes ?? [];
  if (list.length === 0) return '—';
  const label = (code: string) => {
    const n = name(code) ?? code;
    return /^K\d{2}/.test(code) ? `Khối ${n}` : n;
  };
  const nums = list.map(plainGrade);
  const allPlain = nums.every((n): n is number => n !== null);
  if (
    allPlain &&
    list.length > 1 &&
    nums.every((n, i) => i === 0 || n === (nums[i - 1] as number) + 1)
  ) {
    return `${label(list[0] as string)} đến ${label(list[list.length - 1] as string)}`;
  }
  return list.map(label).join(', ');
}
