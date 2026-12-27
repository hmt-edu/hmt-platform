// Nhãn tiếng Việt dùng chung cho màn Lớp.
export const WEEKDAY_LABEL: Record<number, string> = {
  1: 'Thứ 2',
  2: 'Thứ 3',
  3: 'Thứ 4',
  4: 'Thứ 5',
  5: 'Thứ 6',
  6: 'Thứ 7',
  7: 'Chủ nhật',
};

/**
 * Mig 1080: ô Giáo viên của lớp. Có giáo viên ở khung giờ thì hiện như cũ; lớp chưa có khung giờ mà có giáo viên phụ trách (nạp từ file cũ)
 * thì hiện «<tên> (chưa có lịch)»; không có gì thì trả fallback.
 */
export function classTeacherText(
  teacherNames: string | null | undefined,
  plannedTeacherName: string | null | undefined,
  fallback: string,
): string {
  if (teacherNames && teacherNames.trim() !== '') return teacherNames;
  if (plannedTeacherName && plannedTeacherName.trim() !== '')
    return `${plannedTeacherName} (chưa có lịch)`;
  return fallback;
}

export const SESSION_STATUS_LABEL: Record<string, string> = {
  NHAP: 'Nháp',
  DA_CHOT: 'Chốt lịch',
  DONE: 'Hoàn thành',
  HUY_CO_PHI: 'Huỷ · Không tạo lại',
  HUY_KHONG_PHI: 'Huỷ · Được tạo lại',
};

export const timeText = (value: string) => value.slice(0, 5);

/**
 * Tên hiển thị của lớp, dùng chung cho danh sách, Kanban và trang Học sinh của lớp (Soi UX LOP-01 dòng 16, khung SOI2_LOP01_*):
 * «Môn Khối Phân loại Trình độ», ví dụ «Toán 9 Cơ bản A». Trước đây ba nơi ba cách gọi («Toán 8 · A», «Toán 8 · cơ bản A», chỉ mã).
 * Lớp riêng thêm Cơ bản/Nâng cao của lớp riêng (mig 775). Thiếu tên môn thì dùng mã môn; bỏ phần trống. Mã lớp vẫn hiện riêng.
 */
export function classDisplayName(c: {
  subject_name: string | null;
  subject_code: string;
  grade_code: string;
  class_type_name: string | null;
  private_type_name?: string | null | undefined;
  level_name: string | null;
}): string {
  const grade = c.grade_code.replace(/^K0?/, '');
  return [
    `${c.subject_name ?? c.subject_code} ${grade}`.trim(),
    c.class_type_name,
    c.private_type_name,
    c.level_name,
  ]
    .filter((x) => x && x.trim())
    .join(' ');
}

export type ClassNotes = {
  /** Dòng trên đầu bản ghi (canvas LOP05_*, LOP06_*). */
  top?: { tone: 'info' | 'warning'; text: string };
  /** Dòng dưới mục Time Table. */
  bottom?: string;
};

/**
 * Câu giải thích theo tình trạng duyệt của lớp (canvas 9933: LOP05_thieu_tkb, LOP05_xacnhan, LOP05_venhap, LOP06_dong_chan).
 * Chỉ chọn câu theo tình trạng và việc đã có khung giờ hay chưa; luật thật do máy chủ kiểm (R-LOP-02, R-LOP-03, R-LOP-11).
 */
export function classNotes(status: string, slotCount: number): ClassNotes {
  if (status === 'NHAP' || status === 'TU_CHOI') {
    return slotCount === 0
      ? {
          top: {
            tone: 'warning',
            text: 'Chưa có thời khoá biểu, nên chưa trình được. Thêm khung giờ ở mục Time Table bên dưới rồi bấm Trình.',
          },
          bottom:
            'Thêm, sửa khung giờ ở màn Sửa lớp, mục Time Table. Trình lớp bắt buộc có Time Table.',
        }
      : status === 'NHAP'
        ? { top: { tone: 'info', text: 'Lớp ở Nháp: sửa được thông tin.' } }
        : {
            // Canvas LOP02_tu_choi: lớp bị từ chối vẫn sửa được; lý do từ chối nằm ở dòng thời gian.
            top: {
              tone: 'warning',
              text: 'Lớp bị từ chối, lý do ở dòng thời gian. Sửa được; bấm “Đưa về Nháp” hoặc sửa rồi trình lại.',
            },
          };
  }
  if (status === 'DA_TRINH') {
    return {
      top: {
        tone: 'info',
        text: 'Lớp đã trình, đang chờ quản lý cơ sở xác nhận. Chỉ sửa được Time Table; thông tin khác bị khoá.',
      },
      bottom:
        'Lớp đã trình: chỉ sửa được Time Table (giáo viên, lịch học tự cập nhật theo); thông tin khác của lớp vẫn khoá. Sửa xong quản lý cơ sở thấy bản mới khi xác nhận, duyệt.',
    };
  }
  if (status === 'DA_XAC_NHAN') {
    return {
      top: {
        tone: 'info',
        text: 'Lớp đã xác nhận, đang chờ quản lý cơ sở duyệt. Chỉ sửa được Time Table; thông tin khác bị khoá.',
      },
      bottom:
        'Lớp đã xác nhận: chỉ sửa được Time Table (giáo viên, lịch học tự cập nhật theo); thông tin khác bị khoá. Sửa Time Table thì lớp quay về Đã trình để quản lý duyệt lại.',
    };
  }
  if (status === 'HUY' || status === 'DA_DONG') {
    return {
      top: {
        tone: 'info',
        text: status === 'HUY' ? 'Lớp đã huỷ, chỉ còn xem.' : 'Lớp đã đóng, chỉ còn xem.',
      },
    };
  }
  if (status === 'DA_DUYET') {
    return {
      // Soi UX Đào tạo vòng 2 dòng 140: lớp đã duyệt (thường là lớp riêng nạp) chưa có Time Table thì chưa có buổi để điểm danh, trừ giờ.
      ...(slotCount === 0 && {
        top: {
          tone: 'warning' as const,
          text: 'Lớp đã duyệt nhưng chưa có Time Table nên chưa sinh buổi: chưa điểm danh, chưa trừ giờ được. Bấm Sửa để thêm khung giờ.',
        },
      }),
      bottom:
        'Lớp đã duyệt: bấm Sửa để đổi Time Table (giáo viên, lịch học), CSKH phụ trách, sĩ số tối đa, mã lớp cũ, khung chương trình, bài bắt đầu, hình thức học, nhóm lớp. Thay đổi Time Table áp dụng từ ngày chọn, buổi đã diễn ra giữ nguyên.',
    };
  }
  return {};
}

/** Bảng Time Table chỉ đọc của lớp chưa có khung giờ nào (Soi UX Đào tạo vòng 2 dòng 141). */
export const NO_TIME_TABLE_TEXT = 'Lớp chưa có Time Table.';

/** Ô Nhóm lớp ở màn xem: chỉ tên nhóm hoặc câu này; hướng dẫn gắn nhóm chỉ ở màn tạo, sửa (A-30-24). */
export const NO_GROUP_TEXT = 'Chưa thuộc nhóm nào';

/** Câu ngắn đầu màn sửa lớp Đã duyệt (Soi UX Đào tạo dòng 118); chi tiết trong (i) là APPROVED_EDIT_TEXT. */
export const APPROVED_EDIT_SHORT =
  'Lớp đã duyệt: sửa được Time Table và vài thông tin vận hành; thông tin tạo nên mã lớp vẫn khoá.';

/** Dòng báo đầu màn sửa lớp Đã duyệt: trường mở và lý do các trường còn lại khoá (R-LOP-02). */
export const APPROVED_EDIT_TEXT =
  'Lớp đã duyệt: sửa được Time Table (đổi lịch thì chọn ngày áp dụng; buổi đã diễn ra và buổi chỉnh lẻ tay giữ nguyên), CSKH phụ trách, sĩ số tối đa, mã lớp cũ, khung chương trình, bài bắt đầu, hình thức học và nhóm lớp. Vẫn khoá: cơ sở, năm học, môn, khối, phân loại, trình độ vì tạo nên mã lớp (nhầm thì huỷ lớp và tạo lớp mới); tổng số buổi và ngày khai giảng vì lịch buổi đã sinh theo hai giá trị này.';

/**
 * Bốn ô tự sinh từ Time Table ở bản ghi lớp (canvas LOP05_venhap: Lịch học, Phòng học, Giáo viên, Trợ giảng). Chỉ gom chữ từ khung giờ máy chủ đã trả.
 */
export function recordSlotSummary(
  slots: {
    weekday: number;
    start_time: string;
    end_time: string;
    teacher_name?: string | null;
    assistant_name?: string | null;
    room_name?: string | null;
  }[],
): { schedule: string; rooms: string; teachers: string; assistants: string } {
  const sorted = [...slots].sort(
    (a, b) => a.weekday - b.weekday || a.start_time.localeCompare(b.start_time),
  );
  const uniq = (xs: (string | null | undefined)[]) => [
    ...new Set(xs.filter((x): x is string => !!x && x.trim() !== '')),
  ];
  const join = (xs: string[], empty: string) => (xs.length > 0 ? xs.join(', ') : empty);
  return {
    schedule:
      sorted.length > 0
        ? sorted
            .map(
              (x) =>
                `${WEEKDAY_LABEL[x.weekday] ?? ''} ${timeText(x.start_time)}–${timeText(x.end_time)}`,
            )
            .join(' · ')
        : 'Chưa có lịch học (chưa có Time Table)',
    // Soi UX Đào tạo vòng 2 dòng 137: trống để trắng (anh chốt 26/11).
    rooms: join(uniq(sorted.map((x) => x.room_name)), ''),
    teachers: join(uniq(sorted.map((x) => x.teacher_name)), 'Chưa phân công'),
    assistants: join(uniq(sorted.map((x) => x.assistant_name)), 'Không có'),
  };
}

/**
 * Soi UX Đào tạo dòng 113: bước của thanh tình trạng lớp. Lớp đã Huỷ thêm bước «Huỷ» ở cuối để thanh có bước sáng
 * (trước đây không bước nào sáng). Từ chối hiện ở bước Nháp như cũ.
 */
export function classStageCodes(status: string): string[] {
  const base = ['NHAP', 'DA_TRINH', 'DA_XAC_NHAN', 'DA_DUYET', 'DA_DONG'];
  return status === 'HUY' ? [...base, 'HUY'] : base;
}

/**
 * Dòng 113: ô đếm «Buổi học» của hồ sơ lớp. Số lớn là mọi buổi (để nút vẫn mở danh sách); có buổi huỷ thì ghi tách
 * «10 + 1 huỷ» cho khớp với ô Tổng số buổi (chỉ buổi còn hiệu lực).
 */
export function sessionCountText(counts: Record<string, number>): {
  total: number;
  text: string | undefined;
} {
  let active = 0;
  let cancelled = 0;
  for (const [code, n] of Object.entries(counts)) {
    if (code.startsWith('HUY')) cancelled += n;
    else active += n;
  }
  return {
    total: active + cancelled,
    text: cancelled > 0 ? `${active} + ${cancelled} huỷ` : undefined,
  };
}

/** Ô «Tổng số buổi» ở hồ sơ lớp: lớp nạp đã kết thúc mà file cũ không ghi số buổi đã học (mig 1069) thì nói rõ, không hiện số 0 như số thật. */
export function totalSessionsText(r: {
  total_sessions: number;
  legacy_sessions_unknown?: boolean;
}): string | number {
  return r.legacy_sessions_unknown ? 'Chưa rõ số buổi đã học' : r.total_sessions;
}

/**
 * Sĩ số lớp (Q-205, mig 1123): không tính em Bảo lưu; có em bảo lưu thì ghi riêng («6, bảo lưu 1», «6/20, bảo lưu 1»).
 * max > 0 thì kèm sĩ số tối đa; unit thêm sau số khi không có sĩ số tối đa («6 học sinh»).
 */
export function classSizeText(
  active: number,
  onHold: number | null | undefined,
  max = 0,
  unit = '',
): string {
  const base = max > 0 ? `${active}/${max}` : unit ? `${active} ${unit}` : `${active}`;
  return onHold && onHold > 0 ? `${base}, bảo lưu ${onHold}` : base;
}

/** Tách sĩ số từ danh sách học sinh của hồ sơ lớp (app.get_class_record), cùng phép với app.list_classes: em Bảo lưu đếm riêng. */
export function classSizeFromStudents(students: { enrollment_status: string }[]): {
  active: number;
  onHold: number;
} {
  const active = students.filter((s) => ACTIVE_IN_CLASS.has(s.enrollment_status)).length;
  const onHold = students.filter((s) => s.enrollment_status === 'BAO_LUU').length;
  return { active, onHold };
}

/** Ghi danh tính vào sĩ số (luật lõi, mig 1123): đã xếp lớp, đang học. */
const ACTIVE_IN_CLASS = new Set(['DA_XEP_LOP', 'DANG_HOC']);

/** Chữ sĩ số hiện tại từ danh sách học sinh của hồ sơ lớp («6», «6, bảo lưu 1»). */
export function recordSizeText(students: { enrollment_status: string }[]): string {
  const { active, onHold } = classSizeFromStudents(students);
  return classSizeText(active, onHold);
}
