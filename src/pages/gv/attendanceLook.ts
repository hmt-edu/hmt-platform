// Cách vẽ một trạng thái điểm danh (khung GV2-01, GHI_CHU_CHO_CODE mục d): chữ ngắn, biểu tượng, màu khi được chọn.
import type { IconName } from '../../ui/icons';
import type { AttendanceStatus } from './attendanceLogic';

export type AttendanceLook = {
  word: string;
  icon: IconName | null;
  /** Biểu tượng trong vòng tròn (artifact S05: nút trạng thái và ô đếm: ✓ tròn, ⊗ tròn); cột Vận hành dùng `icon` trơn. */
  ring: IconName | null;
  on: string;
  /** Khi chưa chọn (laptop, artifact S05): nền nhạt, biểu tượng đúng màu trạng thái. */
  off: string;
};

const LOOKS: Record<string, AttendanceLook> = {
  CO_MAT: {
    word: 'Có',
    icon: 'checkMark',
    ring: 'check',
    on: 'bg-success-solid text-neutral-0',
    off: 'lg:bg-surface lg:text-success lg:opacity-70',
  },
  DI_MUON: {
    word: 'Muộn',
    icon: 'clock',
    ring: 'clock',
    on: 'bg-warning-solid text-fg',
    off: 'lg:bg-surface lg:text-warning lg:opacity-70',
  },
  VANG_CO_PHEP: {
    word: 'Phép',
    icon: 'file',
    ring: 'file',
    on: 'bg-info-solid text-neutral-0',
    off: 'lg:bg-surface lg:text-info lg:opacity-70',
  },
  VANG_KHONG_PHEP: {
    word: 'Vắng',
    icon: 'close',
    ring: 'cancelled',
    on: 'bg-danger-solid text-neutral-0',
    off: 'lg:bg-surface lg:text-danger lg:opacity-70',
  },
};

/** Mã lạ (danh mục thêm sau): hiện tên đầy đủ, không đoán biểu tượng. */
export function attendanceLook(status: AttendanceStatus): AttendanceLook {
  return (
    LOOKS[status.code] ?? {
      word: status.name,
      icon: null,
      ring: null,
      on: 'bg-selected text-on-selected',
      off: 'bg-surface text-fg-muted',
    }
  );
}
