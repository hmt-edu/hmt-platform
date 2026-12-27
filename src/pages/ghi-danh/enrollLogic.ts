// Hàm thuần cho các hộp chọn lớp (BH-08, GD-03): nhãn thứ, nhãn buổi sắp tới, ngày vào lớp mặc định, lý do mờ. Luật (đúng thứ, đúng buổi, trùng giờ)
// do máy chủ quyết (app.assert_enrol_start_date, app.assert_no_time_clash); giao diện chỉ gợi ý và hiện lý do báo trước.
import { formatDate, formatNumber } from '../../lib/format';
import type { MatchingClass } from './enrollTypes';
import { legacyHoldLabel } from './useLegacyHoldFrom';

export function weekdayLabel(isodow: number): string {
  return isodow === 7 ? 'Chủ nhật' : `Thứ ${isodow + 1}`;
}

/** "03/11 · Thứ 3, buổi 8" cho một buổi sắp tới (date dạng yyyy-mm-dd). */
export function upcomingLabel(date: string, sessionNo: number | null): string {
  const [y, m, d] = date.split('-').map(Number);
  const isodow = y && m && d ? ((new Date(Date.UTC(y, m - 1, d, 12)).getUTCDay() + 6) % 7) + 1 : 1;
  const dm = `${date.slice(8, 10)}/${date.slice(5, 7)}`;
  return `${dm} · ${weekdayLabel(isodow)}${sessionNo ? `, buổi ${sessionNo}` : ''}`;
}

/** Ngày vào lớp gợi ý: buổi sắp tới đầu tiên; lớp chưa có buổi thì trống (người dùng chọn đúng thứ có lịch). */
export function defaultStart(cls: MatchingClass): string {
  return cls.upcoming[0]?.date ?? '';
}

/** Lý do báo trước vì sao lớp mờ (không chọn được), hoặc null. R-GD-15: lớp luân phiên không báo trùng (máy chủ đã tính). */
export function disabledReason(cls: MatchingClass): string | null {
  if (cls.clash_sessions > 0) {
    const f = cls.clash_first;
    // Canvas GD03_trung_gio: nêu buổi trùng đầu tiên (ngày, giờ, lớp) khi máy chủ trả; chưa có thì chỉ nêu số buổi.
    if (f) {
      return `Trùng buổi ${formatDate(f.date)}, ${f.start_time.slice(0, 5)}–${f.end_time.slice(0, 5)} với lớp ${f.class_code} mà học sinh đang học (xét theo từng buổi thật)`;
    }
    return `Trùng ${cls.clash_sessions} buổi với lớp mà học sinh đang học`;
  }
  return null;
}

/** Tên hình thức học để hiện trong câu cảnh báo. */
export const MODE_NAME: Record<string, string> = { OFF: 'Offline', ONL: 'Online', OMO: 'OMO' };

/**
 * Cảnh báo lệch hình thức khi xếp lớp (anh Trường chốt 20/11): CHỈ cảnh báo, không chặn.
 * Lớp OMO nhận cả Offline và Online; lớp Offline hoặc Online lệch hình thức của ghi danh thì nhắc. Thiếu dữ liệu một bên thì không nhắc.
 */
export function deliveryMismatchWarning(
  classMode: string | undefined,
  enrollMode: string | null | undefined,
): string | null {
  if (!classMode || !enrollMode || classMode === 'OMO' || classMode === enrollMode) return null;
  const c = MODE_NAME[classMode] ?? classMode;
  const e = MODE_NAME[enrollMode] ?? enrollMode;
  return `Lớp học ${c}, ghi danh ${e}: lệch hình thức học. Chỉ cảnh báo, vẫn xếp được.`;
}

/** "Còn 4 chỗ" / "Không giới hạn sĩ số". */
export function seatsText(cls: MatchingClass): string {
  return cls.seats_left === null ? 'Không giới hạn sĩ số' : `Còn ${cls.seats_left} chỗ`;
}

/** Gợi ý chọn ngày cho lớp chưa có buổi: "Ngày đúng Thứ 3, Thứ 5, không trước 06/10/2026". */
export function startHint(cls: MatchingClass): string {
  const days = [...cls.weekdays]
    .sort((a, b) => a - b)
    .map(weekdayLabel)
    .join(', ');
  const [y, m, d] = cls.class_start_date.split('-');
  return `Lớp chưa có buổi: chọn ngày đúng ${days || 'thứ có lịch'}, không trước ${d}/${m}/${y}.`;
}

/** Chuyển Date (giờ máy) sang yyyy-mm-dd. */
export function dateKey(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; // allow-number: hai chữ số
}
export function keyToDate(key: string): Date | null {
  const [y, m, d] = key.split('-').map(Number);
  return y && m && d ? new Date(y, m - 1, d) : null;
}

/** Đọc số giờ gõ vào (chấp nhận dấu phẩy thập phân); trả null nếu không phải số hoặc bằng 0. */
export function parseHours(text: string): number | null {
  const n = Number(text.trim().replace(',', '.'));
  return Number.isFinite(n) && n !== 0 ? n : null;
}

export type EnrollmentNotice = { tone: 'info' | 'warning'; title: string; text: string };

/**
 * Dòng giải thích theo tình trạng và quỹ giờ ở GD-02 (canvas 9933: GD02_cho_xep, _het_gio, _hoc_truoc, _bao_luu, _hoan_phi).
 * Chỉ chọn câu từ số liệu máy chủ đã trả, không tính giờ. Hạn mức âm của «học trước», ngày bảo lưu, mã phiếu chi hoàn phí do máy chủ trả (migration 591); thiếu thì câu bỏ phần đó.
 */
export function enrollmentNotice(
  status: string,
  hours: {
    granted: number;
    gifted: number;
    remaining: number;
    negative_limit_sessions?: number | null | undefined;
    negative_limit_hours?: number | null | undefined;
  },
  extra: {
    holdStart?: string | null | undefined;
    holdEnd?: string | null | undefined;
    /** Mig 990: ghi danh Bảo lưu theo dữ liệu cũ: ngày bắt đầu cũ, null khi không có ngày; undefined khi không phải trường hợp này. */
    legacyHoldFrom?: string | null | undefined;
    refundVoucher?: string | null | undefined;
  } = {},
): EnrollmentNotice | null {
  if (status === 'HOAN_PHI') {
    return {
      tone: 'info',
      title: 'Ghi danh đã hoàn phí.',
      text: extra.refundVoucher
        ? `Ghi danh đã hoàn phí theo phiếu chi ${extra.refundVoucher}. Không sửa được nữa.`
        : 'Không sửa được nữa.',
    };
  }
  if (status === 'BAO_LUU') {
    const range =
      extra.holdStart && extra.holdEnd
        ? ` ${formatDate(extra.holdStart)} đến ${formatDate(extra.holdEnd)}`
        : '';
    if (!range && extra.legacyHoldFrom !== undefined) {
      return {
        tone: 'info',
        title: `${legacyHoldLabel(extra.legacyHoldFrom, formatDate)}. Lập phiếu bảo lưu để bổ sung.`,
        // Mig 990 (Chat 00:23): chữ đúng thao tác làm được (phiếu Bảo lưu mới chọn được ghi danh này).
        text: 'Tạo phiếu Bảo lưu, hình thức Bảo lưu mới, chọn ghi danh này, nhập ngày bắt đầu (có ngày cũ thì đã điền sẵn) và ngày học lại. Sau đó Gia hạn, Tiếp tục học như thường.',
      };
    }
    return {
      tone: 'info',
      title: range ? `Đang bảo lưu${range}.` : 'Đang bảo lưu.',
      text: 'Giờ còn lại giữ nguyên, học sinh ra khỏi danh sách các buổi trong thời gian này.',
    };
  }
  if (status === 'CHO_XEP_LOP') {
    return {
      tone: 'info',
      title: 'Chưa có lớp.',
      text: 'Bấm Xếp lớp để chọn lớp và ngày vào lớp.',
    };
  }
  if (hours.remaining < 0) {
    return {
      tone: 'warning',
      title: 'Đang học trước, chưa đóng tiền.',
      text: `Quỹ giờ được âm tối đa ${
        hours.negative_limit_sessions != null && hours.negative_limit_hours != null
          ? `${hours.negative_limit_sessions} buổi (${hours.negative_limit_hours} giờ)`
          : 'theo hạn mức «Cho học trước tối đa»'
      }, hiện −${Math.abs(hours.remaining)} giờ. Quá hạn mức thì học sinh bị loại khỏi danh sách các buổi sau, kèm cảnh báo cho vận hành và sale.`,
    };
  }
  if (hours.remaining === 0 && hours.granted + hours.gifted > 0 && status === 'DANG_HOC') {
    return {
      tone: 'warning',
      title: 'Quỹ giờ bằng 0.',
      text: 'Hết phí ở lớp này: học sinh không được điểm danh trừ giờ, hệ thống chặn, không cho âm. Muốn học tiếp: lập phiếu tái tục, hoặc chuyển giờ từ ghi danh khác qua ticket “Chuyển phí”.',
    };
  }
  return null;
}

/** Bộ lọc trong hộp xếp lớp (anh Trường 28/11): người dùng tự lọc trong các lớp máy chủ cho phép xếp. Chuỗi rỗng là «Tất cả». */
export type ClassFilter = { subject: string; grade: string; level: string; mode: string };

/** Lớp thiếu hình thức học và lớp OMO nhận mọi hình thức. */
const fitsMode = (classMode: string | undefined, mode: string) =>
  mode === '' || !classMode || classMode === 'OMO' || classMode === mode;

export function filterClasses(classes: MatchingClass[], f: ClassFilter): MatchingClass[] {
  return classes.filter(
    (c) =>
      (f.subject === '' || c.subject_name === f.subject) &&
      (f.grade === '' || c.grade_code === f.grade) &&
      (f.level === '' || c.level_name === f.level) &&
      fitsMode(c.delivery_mode_code, f.mode),
  );
}

/**
 * Điền sẵn hình thức học của ghi danh và khối của học sinh (ghi danh nạp không gói, migration 931), mỗi ô chỉ khi còn lớp hợp
 * (không mở hộp ra danh sách trống). Người xếp đổi ô Khối về «Tất cả» được.
 */
export function initialClassFilter(
  classes: MatchingClass[],
  enrollMode: string | null | undefined,
  studentGrade?: string | null,
): ClassFilter {
  let f: ClassFilter = { subject: '', grade: '', level: '', mode: '' };
  for (const [key, v] of [
    ['mode', enrollMode],
    ['grade', studentGrade],
  ] as const) {
    if (!v) continue;
    const next = { ...f, [key]: v };
    if (filterClasses(classes, next).length > 0) f = next;
  }
  return f;
}

/** Lý do lệch lịch (schedule_off_reason, mig 781) bằng chữ vận hành đọc được. */
const SCHEDULE_OFF_REASON_TEXT: Record<string, string> = {
  HUY_BUOI: 'buổi đúng ngày vào lớp đã bị huỷ',
  DOI_BUOI: 'buổi đúng ngày vào lớp đã được dời sang ngày khác',
  SINH_LAI_LICH: 'thời khoá biểu được sinh lại và ngày vào lớp không còn buổi',
  LOP_DUNG: 'lớp không còn ở trạng thái Đã duyệt',
};

export function scheduleOffReasonText(reason: string | null): string {
  return (reason && SCHEDULE_OFF_REASON_TEXT[reason]) ?? 'lịch lớp đã đổi';
}

/**
 * Lớp đích mang từ «Xếp thêm» (Soi UX LOP-03): chọn sẵn khi lớp có trong danh sách lớp hợp với ghi danh và không bị khoá (trùng buổi);
 * không thì trả câu báo để người xếp chọn lớp khác. Không có lớp đích thì không chọn, không báo.
 */
export function targetClassChoice(
  classes: MatchingClass[],
  targetId: string | null | undefined,
): { target: MatchingClass | null; note: string | null } {
  if (!targetId) return { target: null, note: null };
  const found = classes.find((c) => c.id === targetId);
  if (!found) {
    return {
      target: null,
      note: 'Lớp đang mở không hợp với ghi danh này (khác gói, môn, khối hoặc lớp đã đủ chỗ). Chọn lớp khác.',
    };
  }
  const blocked = disabledReason(found);
  if (blocked) {
    return { target: null, note: `Không xếp được vào lớp đang mở: ${blocked}. Chọn lớp khác.` };
  }
  return { target: found, note: null };
}

/**
 * Lỗi tại ô «Số giờ» của hộp Điều chỉnh giờ (Soi UX GD-02 dòng 31, 32): vượt trần mỗi lần, hoặc trừ quá quỹ còn (R-GD-18).
 * null khi hợp lệ. Máy chủ vẫn kiểm (app.adjust_enrollment_hours).
 */
export function adjustHoursError(
  amount: number | null,
  subtract: boolean,
  remaining: number,
  maxPerCall: number | null,
): string | null {
  if (amount === null || amount <= 0) return null;
  if (maxPerCall !== null && amount > maxPerCall)
    return `Tối đa ${formatNumber(maxPerCall)} giờ mỗi lần. Cần nhiều hơn thì chia nhiều lần hoặc nhờ Admin.`;
  if (subtract && remaining - amount < 0)
    return `Chỉ trừ được tối đa ${formatNumber(Math.max(remaining, 0))} giờ: quỹ giờ không được âm.`;
  return null;
}

/** Mig 1029 (Chat 11:27 23/12): chữ tra cứu ở cột Lớp khi ghi danh Hoàn thành, Dừng không còn ở lớp nào. Chỉ để tra, không phải lớp đang xếp. */
export function pastClassLabel(classCode: string): string {
  return `Lớp đã học: ${classCode}`;
}

/** Mig 1071 (Soi UX Đào tạo 163): ghi danh nạp từ hệ cũ chỉ nạp giờ còn lại (luật 08/12), nên «Đã học» ở web không gồm giờ đã học trước khi nạp.
 * Chú thích dưới Quỹ giờ để nhân viên không hiểu nhầm. Không phải ghi danh nạp, hoặc file ghi 0 giờ, thì không có chú thích. */
export function legacyStudiedNote(hours: number | null | undefined): string | null {
  if (hours === null || hours === undefined || hours <= 0) return null;
  return `Nạp từ hệ cũ: đã học trước đó ${formatNumber(hours)} giờ`;
}

/** Mig 1098 (Q-192): dòng số giờ của file cũ ở khối kiểm giờ. Âm ghi «âm N giờ»; file trống thì «file không ghi giờ» (Chat 21:00). */
export function fileHoursText(hours: number | null | undefined): string {
  if (hours === null || hours === undefined) return 'File cũ: file không ghi giờ';
  if (hours < 0) return `File cũ: âm ${formatNumber(-hours)} giờ`;
  return `File cũ: còn ${formatNumber(hours)} giờ`;
}

/** Mig 1125 (Chat 16:03 27/12): ghi danh nạp Dừng, Hoàn thành mà file cũ còn giờ: cùng dòng «File cũ: còn N giờ» của khối kiểm giờ,
 * chỉ đọc. Đã có khối kiểm giờ (dòng đó đã hiện) hoặc máy chủ không trả số thì không có dòng. */
export function closedFileHoursText(
  hours: number | null | undefined,
  hasHoursCheck: boolean,
): string | null {
  if (hours === null || hours === undefined || hasHoursCheck) return null;
  return fileHoursText(hours);
}

/**
 * Mig 1087: chữ phụ cạnh «Lớp đã học» ở hồ sơ ghi danh. Ghi danh nạp cũ không có dòng xếp lớp nhưng file có ngày vào (lưu ở ngày bắt đầu
 * của ghi danh) thì hiện ngày đó; không có thì giữ chữ cũ. Không có ngày rời (không đoán).
 */
export function pastClassDateNote(startDate: string | null | undefined): string {
  return startDate
    ? `(dữ liệu cũ, vào lớp ${formatDate(startDate)}, không có ngày rời)`
    : '(dữ liệu cũ, không có ngày)';
}
