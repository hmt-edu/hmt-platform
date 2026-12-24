// Ngữ cảnh khung Báo cáo Kinh doanh cho các màn bên trong (Tổng quan công ty, Chi tiết cơ sở).
import { useOutletContext } from 'react-router';
import type { Compare, MonthKey, ReportFilters, ScreenKey, SectionKey, Tier } from './reportNav';

/** Một cơ sở trong báo cáo: mã, tên, ô màu (1..8) theo thứ tự cố định của hệ thống. */
export type ReportBranch = { id: string; code: string; name: string; slot: number };

/**
 * Nhãn cơ sở trên Báo cáo Kinh doanh: MÃ cơ sở (CS1, CS2…) ở mọi chỗ, kể cả tiêu đề kể chuyện, nhãn hàng biểu đồ, bảng,
 * chú giải, bộ lọc (anh Trường chốt 00:49 22/12). Một hàm dùng chung để đổi cách hiện ở một chỗ.
 */
export function branchLabel(b: { code: string }): string {
  return b.code;
}

export type ReportContext = {
  /** Tầng của màn: màn bổ sung (screen khác null) xem một cơ sở nên là 't2'. */
  tier: Tier;
  /** Màn bổ sung đang mở (Doanh số, Tái tục, Nhân viên, Thu nợ); null ở Tổng quan công ty, Chi tiết cơ sở. */
  screen: ScreenKey | null;
  filters: ReportFilters;
  /** Ngày hôm nay (giờ VN) và khoảng ngày của kỳ đang chọn. */
  today: string;
  period: {
    from: string;
    to: string;
    partial: boolean;
    days: number;
    elapsed: number;
    pace: number;
  };
  /** Kỳ so sánh, đúng giá trị p_cmp của app.report_business. */
  cmp: Compare;
  month: MonthKey;
  /** Cơ sở người dùng chọn được ở Tầng 2; mọi cơ sở dạy học (để tô màu) ở Tầng 1. */
  branches: ReportBranch[];
  /** Cơ sở đang chọn ở Tầng 2 (null ở Tầng 1 hoặc chưa có cơ sở nào). */
  branch: ReportBranch | null;
  /** Ô màu của một cơ sở theo mã; không biết thì 1. */
  slotOf: (code: string) => number;
  /** Tăng mỗi lần bấm Làm mới: màn tải lại số. */
  refreshKey: number;
  /** Màn báo đang tải (thanh chạy mảnh + làm mờ lưới), như bản mẫu. */
  setBusy: (busy: boolean) => void;
  /** Mở một loại báo cáo (và cơ sở, phần) giữ nguyên Kỳ, So với. */
  goTo: (tier: Tier, opts?: { section?: SectionKey; branch?: string }) => void;
};

export const useReport = (): ReportContext => useOutletContext<ReportContext>();
