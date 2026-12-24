// Gọi hàm cơ sở dữ liệu (schema app) và Edge Function; lỗi nghiệp vụ có mã HMT_* và câu tiếng Việt hiện thẳng.
import type { SupabaseClient } from '@supabase/supabase-js';
import { useQuery } from '@tanstack/react-query';
import { useAuth } from './auth/authContext';
import { readBoolSetting, readIntSetting } from './auth/api';
import { getSupabaseConfig } from './supabase';

export class HmtError extends Error {
  readonly code: string;
  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

export const FORBIDDEN_CODE = 'HMT_KHONG_CO_QUYEN';
/** Máy chủ dừng câu lệnh vì quá hạn chờ (57014): cả giao dịch đã hoàn tác, chưa ghi gì; gọi lại được. */
export const TIMEOUT_CODE = 'HMT_HET_GIO';
const GENERIC = 'Có lỗi xảy ra, thử lại sau. Nếu vẫn lỗi, báo quản trị viên.';

type DbError = { message: string; hint?: string | null; code?: string };

/** Đổi lỗi Supabase thành HmtError: lỗi nghiệp vụ giữ câu tiếng Việt, lỗi khác dùng câu chung. */
export function toHmtError(error: DbError): HmtError {
  if (error.hint?.startsWith('HMT_')) return new HmtError(error.hint, error.message);
  // 42501: cơ sở dữ liệu từ chối vì thiếu quyền.
  if (error.code === '42501')
    return new HmtError(FORBIDDEN_CODE, 'Bạn không có quyền làm việc này.');
  // 57014: máy chủ huỷ câu lệnh vì quá hạn chờ (statement_timeout); giao dịch hoàn tác.
  if (error.code === '57014')
    return new HmtError(
      TIMEOUT_CODE,
      'Máy chủ xử lý quá lâu nên đã dừng, chưa ghi gì. Thử lại sau ít phút.',
    );
  return new HmtError('HMT_LOI', GENERIC);
}

/**
 * Lỗi bất kỳ (bắt trong catch) thành HmtError để hiện câu tiếng Việt: HmtError do `rpc` ném ra giữ nguyên mã và câu của hàm
 * cơ sở dữ liệu; lỗi thô của Supabase đổi qua toHmtError; còn lại dùng câu chung. KHÔNG gọi toHmtError cho lỗi đã qua `rpc`
 * (HmtError không có `hint` nên sẽ bị đổi thành câu chung, mất mã và câu nghiệp vụ).
 */
export function errorOf(error: unknown): HmtError {
  if (error instanceof HmtError) return error;
  if (typeof error === 'object' && error !== null && 'message' in error) {
    return toHmtError(error as DbError);
  }
  return new HmtError('HMT_LOI', GENERIC);
}

export async function rpc<T>(
  supabase: SupabaseClient,
  fn: string,
  args: Record<string, unknown> = {},
): Promise<T> {
  const { data, error } = (await supabase.schema('app').rpc(fn, args)) as {
    data: unknown;
    error: DbError | null;
  };
  if (error) throw toHmtError(error);
  return data as T;
}

/**
 * Câu cho mã HTTP khi Edge Function trả lỗi mà KHÔNG có câu của chính hàm (Phiếu Test 24/12: trước đây mọi ca ra câu chung):
 * cổng Supabase chặn trước khi tới hàm (hàm chưa triển khai, gói quá lớn, hết giờ hoặc hết bộ nhớ). Luôn kèm mã HTTP để báo quản trị.
 */
const HTTP_UNAUTHORIZED = 401; // allow-number: mã HTTP chuẩn
const HTTP_NOT_FOUND = 404; // allow-number: mã HTTP chuẩn
const HTTP_TOO_LARGE = 413; // allow-number: mã HTTP chuẩn
const HTTP_GATEWAY_TIMEOUT = 504; // allow-number: mã HTTP chuẩn
const HTTP_WORKER_LIMIT = 546; // allow-number: mã của Supabase khi hàm hết bộ nhớ hoặc quá giờ

export function httpFailure(status: number): HmtError {
  if (status === HTTP_UNAUTHORIZED)
    return new HmtError(
      'HMT_HET_PHIEN',
      'Phiên đăng nhập đã hết (mã 401). Tải lại trang rồi thử lại.',
    );
  if (status === HTTP_NOT_FOUND)
    return new HmtError(
      'HMT_CHUC_NANG_CHUA_BAT',
      'Máy chủ chưa bật chức năng này (mã 404). Báo quản trị viên.',
    );
  if (status === HTTP_TOO_LARGE)
    return new HmtError(
      'HMT_TEP_QUA_LON',
      'Dữ liệu gửi lên quá lớn (mã 413). Gửi ít ảnh hơn mỗi lần rồi thử lại.',
    );
  if (status === HTTP_GATEWAY_TIMEOUT || status === HTTP_WORKER_LIMIT)
    return new HmtError(
      'HMT_MAY_CHU_QUA_TAI',
      `Máy chủ xử lý quá lâu hoặc hết bộ nhớ (mã ${status}). Gửi ít ảnh hơn mỗi lần rồi thử lại.`,
    );
  return new HmtError('HMT_LOI', `${GENERIC} (mã ${status})`);
}

/** Gọi Edge Function bằng phiên của người đang đăng nhập. */
export async function callFunction<T>(
  supabase: SupabaseClient,
  name: string,
  body: Record<string, unknown>,
): Promise<T> {
  const config = getSupabaseConfig();
  const { data } = await supabase.auth.getSession();
  if (config.status !== 'ok') throw new HmtError('HMT_LOI', GENERIC);
  // Không còn phiên (hết hạn, đăng xuất ở thẻ khác): nói rõ để người dùng tải lại trang (Ra soát 15:40, A2).
  if (!data.session) throw httpFailure(HTTP_UNAUTHORIZED);
  let response: Response;
  try {
    response = await fetch(`${config.config.url}/functions/v1/${name}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: config.config.publishableKey,
        Authorization: `Bearer ${data.session.access_token}`,
      },
      body: JSON.stringify(body),
    });
  } catch {
    throw new HmtError('HMT_MANG', 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');
  }
  const payload = (await response.json().catch(() => ({}))) as {
    error?: { code?: string; message?: string };
  };
  if (!response.ok) {
    if (payload.error?.message)
      throw new HmtError(payload.error.code ?? 'HMT_LOI', payload.error.message);
    throw httpFailure(response.status);
  }
  return payload as T;
}

/** Client đã đăng nhập; ném lỗi nếu gọi ngoài khung (không xảy ra trong các cổng). */
export function useDb(): SupabaseClient {
  const { supabase } = useAuth();
  if (!supabase) throw new Error('Chưa cấu hình kết nối.');
  return supabase;
}

/** Tham số số nguyên trong Cài đặt (vd list_page_size). Chưa tải xong thì trả null. */
export function useIntSetting(key: string, branchId?: string): number | null {
  const supabase = useDb();
  const query = useQuery(intSettingQuery(supabase, key, branchId));
  return query.data ?? null;
}

/** Tham số đúng/sai trong Cài đặt (vd money_reversal_enabled). Chưa tải xong hoặc không đọc được thì trả null (giao diện coi như tắt; máy chủ vẫn kiểm lại). */
export function useBoolSetting(key: string): boolean | null {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['setting-bool', key],
    queryFn: () => readBoolSetting(supabase, key),
    staleTime: Infinity,
  });
  return query.data ?? null;
}

/** Cấu hình truy vấn tham số số nguyên: dùng chung cho useIntSetting và tải sẵn (cùng khoá nên màn không gọi lại). */
export function intSettingQuery(supabase: SupabaseClient, key: string, branchId?: string) {
  return {
    queryKey: branchId ? ['setting-int', key, branchId] : ['setting-int', key],
    queryFn: () => readIntSetting(supabase, key, branchId),
    staleTime: Infinity,
  } as const;
}

type QueryResult = { data: unknown; error: DbError | null; count?: number | null };

/** Chạy một truy vấn đọc bảng; trả các dòng (đã ép kiểu) và tổng số dòng nếu truy vấn có đếm. */
export async function fetchRows<T>(
  query: PromiseLike<QueryResult>,
): Promise<{ rows: T[]; total: number }> {
  const { data, error, count } = await query;
  if (error) throw toHmtError(error);
  const rows = (Array.isArray(data) ? data : data === null ? [] : [data]) as T[];
  return { rows, total: count ?? rows.length };
}
