// Chú thích ở GV-06 về việc BTVN của buổi thành bài trên Cổng học tập (A-1205-05; chữ là chú thích thường, Design duyệt sau).
// Trạng thái do app.session_btvn_lms_state trả; «TAT» (cơ sở chưa bật Học tập) thì không hiện gì.
export type BtvnLmsState =
  'TAT' | 'SAN_SANG' | 'DA_TAO' | 'DA_CO_EM_NOP' | 'GIAO_TAY' | 'KHONG_CO_BUOI_SAU';

export interface BtvnLmsNote {
  /** warning: cần chú ý (không đổi được bài); info: giải thích bình thường. */
  tone: 'info' | 'warning';
  text: string;
}

export function btvnLmsNote(
  state: BtvnLmsState | undefined,
  hasHomework: boolean,
): BtvnLmsNote | null {
  switch (state) {
    case 'SAN_SANG':
      return hasHomework
        ? {
            tone: 'info',
            text: 'Lớp có Học tập: BTVN này sẽ thành bài trên Cổng học tập khi bạn bấm Lưu. Học sinh thấy bài từ giờ vào buổi.',
          }
        : null;
    case 'DA_TAO':
      return {
        tone: 'info',
        text: 'BTVN này đã thành bài trên Cổng học tập. Sửa rồi Lưu thì bài cập nhật theo; để trống rồi Lưu thì bài được gỡ.',
      };
    case 'DA_CO_EM_NOP':
      return {
        tone: 'warning',
        text: 'Bài đã có em nộp: nội dung trên Cổng học tập không đổi dù bạn sửa BTVN ở đây.',
      };
    case 'GIAO_TAY':
      return {
        tone: 'info',
        text: 'Buổi này đã có bài giao riêng ở mục Giao bài, nên BTVN ở đây không tạo thêm bài.',
      };
    case 'KHONG_CO_BUOI_SAU':
      return hasHomework
        ? {
            tone: 'info',
            text: 'Chưa có buổi sau nên chưa tự tạo bài trên Cổng học tập được. Vào mục Giao bài, chọn hạn nộp.',
          }
        : null;
    default:
      return null;
  }
}

export interface BtvnLmsLink {
  to: string;
  label: string;
}

/**
 * Lối vào mục Giao bài (LMS) ngay từ GV-06: chỉ điều hướng.
 * Buổi đã có bài (tự tạo từ BTVN, đã có em nộp, giao tay): mở bài đó nếu biết mã, không thì danh sách «Bài đã giao» của lớp.
 * Buổi chưa có bài mà cần giao tay (chưa có buổi sau): mở form Giao bài đã chọn sẵn buổi này.
 */
export function btvnLmsLink(
  state: BtvnLmsState | undefined,
  classId: string | null | undefined,
  sessionId: string,
  assignmentId: string | null,
): BtvnLmsLink | null {
  if (!classId) return null;
  const base = `/gv/lop/${classId}/bai-giao`;
  switch (state) {
    case 'DA_TAO':
    case 'DA_CO_EM_NOP':
    case 'GIAO_TAY':
      return {
        to: assignmentId ? `${base}/${assignmentId}` : base,
        label: 'Xem bài đã giao của buổi này',
      };
    case 'KHONG_CO_BUOI_SAU':
      return { to: `${base}/moi?buoi=${sessionId}`, label: 'Giao bài cho buổi này' };
    default:
      return null;
  }
}
