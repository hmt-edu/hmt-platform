// Dừng chăm sóc / Chăm sóc lại / Tái khai thác cơ hội (TS-08; mig 895, 896; anh chốt Q-46, Q-47, Q-48 ngày 18/12/2026).
// Mọi luật kiểm ở cơ sở dữ liệu; phần này chỉ dựng chữ hiển thị từ dữ liệu app.opportunity_care_info và kết quả các hàm ghi.

import { skippedText } from '../../features/assign/assignStage';
export type CareStatus = 'active' | 'lost';

/** Kết quả app.opportunity_care_info (mig 895). */
export type OppCareInfo = {
  care_status: CareStatus;
  stop: {
    group_code: string;
    group_name: string | null;
    reason_code: string;
    reason_name: string | null;
    note: string | null;
    stopped_at: string;
    stopped_by_name: string | null;
  } | null;
  suggestion: { group_code: string; reason_code: string } | null;
  will_cancel: { appointments: number; tests: number; quotations: number; orders: number };
  blocker: { code: string; message: string } | null;
  sheet_order_warning: boolean;
  duplicate_code: string | null;
};

/** Kết quả app.renew_opportunities (mig 896). */
export type RenewResult = {
  created: { from_code: string; id: string; code: string }[];
  skipped: { id: string; code: string | null; error_code: string; reason: string }[];
};

/** Cơ sở chọn người phụ trách chung khi tái khai thác hàng loạt: chỉ cơ sở của các cơ hội đã chọn. */
export function renewBranchOptions(
  branches: { id: string; code: string; name: string }[],
  selectedCodes: string[],
): { value: string; label: string }[] {
  return branches
    .filter((b) => selectedCodes.includes(b.code))
    .map((b) => ({ value: b.id, label: `${b.code} ${b.name}` }));
}

/** Những gì sẽ huỷ kèm khi dừng, mỗi loại một dòng; không có gì thì mảng rỗng. */
export function willCancelLines(w: OppCareInfo['will_cancel']): string[] {
  const parts: [number, string][] = [
    [w.appointments, 'lịch hẹn chưa làm'],
    [w.tests, 'phiếu test nháp'],
    [w.quotations, 'báo giá đang mở'],
    [w.orders, 'đơn hàng chưa duyệt'],
  ];
  return parts.filter(([n]) => n > 0).map(([n, label]) => `${n} ${label}`);
}

/** Dòng báo trên trang cơ hội đang dừng: «Đã dừng chăm sóc · Nhóm › Lý do · <ngày> · <người>». */
export function stoppedLine(stop: NonNullable<OppCareInfo['stop']>, when: string): string {
  const reason = [stop.group_name, stop.reason_name].filter(Boolean).join(' › ');
  return ['Đã dừng chăm sóc', reason, when, stop.stopped_by_name].filter(Boolean).join(' · ');
}

/** Câu báo sau khi Tái khai thác: «n đã tái khai thác, m bỏ qua: CO1: <lý do>» (việc 5, giống câu báo của Giao việc hàng loạt). */
export function renewToast(r: RenewResult): { title: string; tone: 'success' | 'warning' } {
  const done = r.created.length;
  if (r.skipped.length === 0) {
    return {
      tone: 'success',
      title:
        done === 1
          ? `Đã tái khai thác thành cơ hội ${r.created[0]?.code ?? ''}.`
          : `Đã tái khai thác ${done} cơ hội.`,
    };
  }
  return {
    tone: 'warning',
    title: `${done} đã tái khai thác, ${r.skipped.length} bỏ qua: ${skippedText('cơ hội', r.skipped)}.`,
  };
}

/** Hai lối ra khi cơ hội đang Dừng chăm sóc (Soi UX Tuyển sinh dòng 38): chữ dùng cho dải vàng và title của hai nút. */
export const CARE_CHOICE = {
  resume: '«Chăm sóc lại»: mở lại chính cơ hội này ở giai đoạn đang dừng.',
  renew: '«Tái khai thác»: tạo cơ hội mới từ L1, cơ hội này giữ nguyên Dừng chăm sóc.',
} as const;

/** Dòng giải thích dưới dải «Đã dừng chăm sóc»: không có quyền tạo cơ hội thì chỉ nói lối Chăm sóc lại. */
export function careChoiceLine(canRenew: boolean): string {
  return canRenew ? `${CARE_CHOICE.resume} ${CARE_CHOICE.renew}` : CARE_CHOICE.resume;
}
