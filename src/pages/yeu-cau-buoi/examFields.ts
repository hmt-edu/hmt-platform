// A25: ô «Buổi kiểm tra» ở form yêu cầu buổi (BUOI-07, 08, 09). Luật R-V2-20 (điểm tối đa; chỉ chấm điểm tổng từ 20/12, Q-58), R-V2-18 (kiểm tra trừ giờ như buổi Chính),
// R-BUOI-03 (kiểm tra bù từ học bù, bổ trợ KHÔNG trừ giờ). Máy chủ kiểm lại (app.set_request_exam); đây là kiểm nhập cơ bản để báo lỗi tại ô.
export type ExamInput = {
  /** Loại kiểm tra (một loại buổi dùng form điểm: Kiểm tra, giữa kỳ, cuối kỳ; A25). */
  typeCode: string;
  scope: string;
  maxScore: string;
};
export const EMPTY_EXAM: ExamInput = {
  typeCode: 'KIEM_TRA',
  scope: '',
  maxScore: '',
};
export type ExamError = Partial<Record<'maxScore', string>>;

const num = (t: string): number => Number(t.trim().replace(',', '.'));

/** Điểm tối đa trống là hợp lệ (máy chủ lấy tham số mặc định); nhập thì phải lớn hơn 0. */
export function validateExam(e: ExamInput): ExamError {
  if (e.maxScore.trim() !== '' && !(num(e.maxScore) > 0))
    return { maxScore: 'Điểm tối đa phải lớn hơn 0.' };
  return {};
}

/** Tham số gửi app.set_request_exam; điểm tối đa trống gửi null. Hàm còn nhận cách nhập ba nhóm: luôn gửi điểm tổng. */
export function examRpcArgs(e: ExamInput): {
  p_scope: string | null;
  p_max_score: number | null;
  p_mode: string;
  p_max_memory: number;
  p_max_understand: number;
  p_max_apply: number;
  p_type_code: string;
} {
  return {
    p_scope: e.scope.trim() === '' ? null : e.scope.trim(),
    p_max_score: e.maxScore.trim() === '' ? null : num(e.maxScore),
    p_mode: 'TONG',
    p_max_memory: 0,
    p_max_understand: 0,
    p_max_apply: 0,
    p_type_code: e.typeCode,
  };
}

/** Câu giải thích cách tính giờ theo loại yêu cầu (R-V2-18, R-BUOI-03). */
export function examChargeNote(kind: 'CUNG_CO' | 'BO_TRO' | 'HOC_BU'): string {
  return kind === 'CUNG_CO'
    ? 'Buổi kiểm tra từ yêu cầu củng cố trừ giờ như buổi Chính.'
    : 'Kiểm tra bù (thi bù) không trừ giờ của học sinh, đi theo luật học bù, bổ trợ.';
}
