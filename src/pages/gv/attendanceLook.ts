// Cách vẽ một trạng thái điểm danh (khung GV2-01, GHI_CHU_CHO_CODE mục d): chữ ngắn, biểu tượng, màu khi được chọn.
import type { IconName } from '../../ui/icons';
import type { AttendanceStatus } from './attendanceLogic';

export type AttendanceLook = {
  word: string;
  icon: IconName | null;
  on: string;
  /** Khi chưa chọn (laptop, artifact S05): nền nhạt, biểu tượng đúng màu trạng thái. */
  off: string;
};

const LOOKS: Record<string, AttendanceLook> = {
  CO_MAT: {
    word: 'Có',
    icon: 'checkMark',
    on: 'bg-success-solid text-neutral-0',
    off: 'bg-success-subtle text-on-success-subtle',
  },
  DI_MUON: {
    word: 'Muộn',
    icon: 'clock',
    on: 'bg-warning-solid text-fg',
    off: 'bg-warning-subtle text-on-warning-subtle',
  },
  VANG_CO_PHEP: {
    word: 'Phép',
    icon: 'file',
    on: 'bg-info-solid text-neutral-0',
    off: 'bg-info-subtle text-on-info-subtle',
  },
  VANG_KHONG_PHEP: {
    word: 'Vắng',
    icon: 'close',
    on: 'bg-danger-solid text-neutral-0',
    off: 'bg-danger-subtle text-on-danger-subtle',
  },
};

/** Mã lạ (danh mục thêm sau): hiện tên đầy đủ, không đoán biểu tượng. */
export function attendanceLook(status: AttendanceStatus): AttendanceLook {
  return (
    LOOKS[status.code] ?? {
      word: status.name,
      icon: null,
      on: 'bg-selected text-on-selected',
      off: 'bg-surface text-fg-muted',
    }
  );
}
