// Hộp chọn sản phẩm (anh 22:42 01/12, thay ô thả «HMT Ô tìm sản phẩm»): dựng dòng, lọc gõ không dấu theo Loại lớp, Môn, Khối, Hình thức. Logic thuần, không tính tiền:
// đơn giá là số máy chủ trả từ bảng giá đang hiệu lực.
import { foldText, formatNumber } from '../../lib/format';
import { modesOfPrices } from './quoteEdit';
import { UNIT_LABEL } from './quoteRecord';
import type { SellablePackage, SellablePackages } from './useQuoteData';

export type ProductRow = {
  pkg: SellablePackage;
  type: string;
  subject: string;
  grade: string;
  price: string;
  grades: string[];
  /** Tên các hình thức có giá (Offline, Online), để lọc «Hình thức». */
  modes: string[];
  haystack: string;
};

export type ProductFilters = { type: string; subject: string; grade: string; mode: string };
export const NO_FILTERS: ProductFilters = { type: '', subject: '', grade: '', mode: '' };
/** Môn dùng nhiều nhất (anh 09:51 02/12): hộp mở ra đã lọc Toán, «Tất cả» bỏ lọc được. */
export const DEFAULT_SUBJECT = 'Toán';

/** Bộ lọc lúc mở hộp: Môn = Toán nếu có sản phẩm Toán, không thì không lọc (tránh hộp rỗng). */
export function initialFilters(rows: ProductRow[]): ProductFilters {
  return rows.some((r) => r.subject === DEFAULT_SUBJECT)
    ? { ...NO_FILTERS, subject: DEFAULT_SUBJECT }
    : NO_FILTERS;
}

/** Khối tăng dần (Khối 1, 2, 3…; số trong tên), rồi theo tên. Sản phẩm không có khối xuống cuối. */
export function sortByGrade(rows: ProductRow[]): ProductRow[] {
  const cmp = (a: string, b: string) => a.localeCompare(b, 'vi', { numeric: true });
  return [...rows].sort((a, b) => {
    if ((a.grade === '') !== (b.grade === '')) return a.grade === '' ? 1 : -1;
    return cmp(a.grade, b.grade) || cmp(a.pkg.name, b.pkg.name);
  });
}

type Names = (catalog: string, code: string) => string | undefined;

export function productRows(data: SellablePackages, name: Names): ProductRow[] {
  const typeName = new Map(data.types.map((t) => [t.code, t.name]));
  return data.packages.map((pkg) => {
    const gradeCodes = pkg.grade_codes?.length
      ? pkg.grade_codes
      : [...new Set([pkg.grade_from_code, pkg.grade_to_code].filter((c): c is string => !!c))];
    // Sản phẩm dùng danh mục khối riêng (có Chuyên sâu, SAT, 5NC…); không thấy mới tra khối của học sinh.
    const gradeNames = gradeCodes.map((c) => name('PRODUCT_GRADE', c) ?? name('GRADE', c) ?? c);
    const grade = pkg.grade_label ?? gradeNames.join(', ');
    const type = typeName.get(pkg.package_type_code) ?? pkg.package_type_code;
    const subject = pkg.subject_code ? (name('SUBJECT', pkg.subject_code) ?? pkg.subject_code) : '';
    const modeCodes = modesOfPrices(pkg.prices);
    const modes = modeCodes.map((m) => name('STUDY_MODE', m) ?? m);
    const price = modeCodes
      .map((m, i) => `${modes[i] ?? m} ${formatNumber(pkg.prices[m] ?? 0)}`)
      .join(' · ');
    return {
      pkg,
      type,
      subject,
      grade,
      price: `${price} đ/${UNIT_LABEL[pkg.unit_code]}`,
      grades: gradeNames,
      modes,
      haystack: foldText([pkg.code, pkg.name, type, subject, grade, ...gradeNames].join(' ')),
    };
  });
}

/** Mọi từ gõ vào đều phải có trong dòng (không phân biệt dấu, thứ tự), cộng các bộ lọc đang chọn. */
export function filterProducts(
  rows: ProductRow[],
  query: string,
  filters: ProductFilters,
): ProductRow[] {
  const tokens = foldText(query).split(' ').filter(Boolean);
  return rows.filter(
    (r) =>
      (filters.type === '' || r.type === filters.type) &&
      (filters.subject === '' || r.subject === filters.subject) &&
      (filters.grade === '' || r.grades.includes(filters.grade)) &&
      (filters.mode === '' || r.modes.includes(filters.mode)) &&
      tokens.every((t) => r.haystack.includes(t)),
  );
}

export type ProductGroup = { title: string | null; rows: ProductRow[] };

/**
 * Chưa gõ, chưa lọc: «Hay dùng», «Gợi ý theo cơ hội» rồi «Sản phẩm khác» (đủ mọi sản phẩm, mỗi sản phẩm một lần).
 * Có gõ hoặc lọc: một nhóm kết quả.
 */
export function productGroups(
  rows: ProductRow[],
  data: Pick<SellablePackages, 'popular' | 'suggested'>,
  query: string,
  filters: ProductFilters,
): ProductGroup[] {
  // Môn mặc định (Toán) không tính là «đang lọc»: vẫn hiện «Hay dùng», «Gợi ý», nhưng chỉ trong môn đó.
  const onlyDefault = { ...filters, subject: '' };
  const searching = query.trim() !== '' || Object.values(onlyDefault).some((v) => v !== '');
  if (!searching) {
    const inSubject = filterProducts(rows, '', filters);
    const byCode = new Map(inSubject.map((r) => [r.pkg.code, r]));
    const pick = (codes: string[]) =>
      codes.map((c) => byCode.get(c)).filter((r): r is ProductRow => r !== undefined);
    const popular = pick(data.popular);
    const suggested = pick(data.suggested.filter((c) => !data.popular.includes(c)));
    const shown = new Set([...popular, ...suggested]);
    const rest = sortByGrade(inSubject.filter((r) => !shown.has(r)));
    const groups = [
      { title: 'Hay dùng', rows: popular },
      { title: 'Gợi ý theo cơ hội', rows: suggested },
    ].filter((g) => g.rows.length > 0);
    if (groups.length > 0) {
      return rest.length > 0 ? [...groups, { title: 'Sản phẩm khác', rows: rest }] : groups;
    }
  }
  const found = sortByGrade(filterProducts(rows, query, filters));
  return found.length > 0 ? [{ title: null, rows: found }] : [];
}

/** Danh sách giá trị của một chip lọc, lấy từ chính các sản phẩm đang bán. */
export function filterValues(rows: ProductRow[], key: keyof ProductFilters): string[] {
  const values = rows.flatMap((r) =>
    key === 'grade' ? r.grades : key === 'mode' ? r.modes : [r[key]],
  );
  return [...new Set(values.filter((v) => v !== ''))].sort((a, b) =>
    a.localeCompare(b, 'vi', { numeric: true }),
  );
}
