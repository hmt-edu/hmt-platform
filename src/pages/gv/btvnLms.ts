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
