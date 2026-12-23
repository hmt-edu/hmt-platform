// Xuất lead cho Sheet «HMT · Lead MKT 2027» (việc 15.4, Q-92): phần thuần của Function sheet-export, kiểm thử bằng Vitest.
// Function chỉ đọc đầu vào, gọi đúng MỘT hàm DB app.export_marketing_leads và trả lại kết quả của hàm đó.
// Cơ sở nào được xuất, nhật ký mỗi lần gọi, bộ cột: đều do hàm DB quyết định (tham số sheet_export_branches), Function không tự lọc.

export const SHEET_TOKEN_HEADER = 'x-sheet-export-token';

export interface ExportInput {
  branchCode: string;
  month: string; // ngày đầu tháng 'YYYY-MM-01'
}

export type ParseResult = { ok: true; input: ExportInput } | { ok: false; message: string };

const BRANCH_CODE = /^[A-Z0-9_]{1,20}$/;
const MONTH = /^(\d{4})-(0[1-9]|1[0-2])$/;

/** Đầu vào: { co_so: 'CS4', thang: '2027-01' }. Sai dạng thì trả câu tiếng Việt, chưa chạm DB. */
export function parseExportBody(body: unknown): ParseResult {
  if (typeof body !== 'object' || body === null) return { ok: false, message: 'Thiếu cơ sở và tháng.' };
  const { co_so: coSo, thang } = body as Record<string, unknown>;
  if (typeof coSo !== 'string' || !BRANCH_CODE.test(coSo.trim().toUpperCase())) {
    return { ok: false, message: 'Mã cơ sở không đúng dạng.' };
  }
  if (typeof thang !== 'string' || !MONTH.test(thang.trim())) {
    return { ok: false, message: 'Tháng phải có dạng YYYY-MM.' };
  }
  return { ok: true, input: { branchCode: coSo.trim().toUpperCase(), month: `${thang.trim()}-01` } };
}

/** Lỗi nghiệp vụ của DB (app.raise_error): mã HMT_* ở hint, câu tiếng Việt ở message. Không có mã thì là lỗi máy chủ, không trả câu gốc. */
export function dbErrorCode(error: { hint?: string | null } | null): string | null {
  return error?.hint?.startsWith('HMT_') ? error.hint : null;
}
