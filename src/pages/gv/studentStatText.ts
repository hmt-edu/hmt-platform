// Kiểu số liệu một em từ app.teacher_class_student_stats (mig 745) và cách đặt chữ cho hồ sơ học sinh.

export type StudentStat = {
  student_id: string;
  attendance: { present: number; total: number; rate: number | null };
  homework: { required: number; done: number; rate: number | null; avg_score: number | null };
  review_avg: number | null;
  trend: 'TANG' | 'GIAM' | 'NGANG' | null;
  attention: { code: string; text: string }[];
};

const ONE_DECIMAL = 1; // allow-number: số chữ số thập phân khi hiển thị điểm

/** Tỷ lệ máy chủ đã tính, hiện số nguyên; chưa có dữ liệu thì «—», khác với 0%. */
export function percentText(rate: number | null): string {
  return rate === null ? '—' : `${Math.round(rate)}%`;
}

/** "3,5"; chưa có điểm thì «—» (ô trống không phải 0, R-GV-02). */
export function pointText(score: number | null): string {
  return score === null
    ? '—'
    : new Intl.NumberFormat('vi-VN', {
        minimumFractionDigits: ONE_DECIMAL,
        maximumFractionDigits: ONE_DECIMAL,
      }).format(score);
}
