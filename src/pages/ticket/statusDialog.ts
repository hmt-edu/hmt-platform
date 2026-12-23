// Hộp thoại đổi trạng thái ticket theo canvas CSN-04: Huỷ (lý do bắt buộc), Đóng làm tay (ghi chú bắt buộc khi nhóm con có nghiệp vụ), Mở lại (lý do bắt buộc), Đóng khiếu nại (mức hài lòng).
import { formatDayMonth } from '../../lib/format';

const DAY_MS = 86_400_000; // allow-number: số mili giây trong một ngày (đơn vị, không phải tham số)

// Kiểm sớm cho giao diện; luật chặn thật ở app.change_ticket_status (AS-02, AS-03, AS-04).
export type StatusDialogInput = {
  from: string;
  to: string;
  ticketType: 'DN' | 'KN' | 'GV';
  businessType: string | null;
  /** Khách huỷ (CSN04_khach_huy): chỉ ticket Đề nghị; cùng đích Huỷ nhưng ghi nhận là khách yêu cầu (R-CS-05). */
  customerCancel?: boolean;
  /** Mở lại (CSN04_mo_lai): lúc đóng và số ngày cho phép mở lại (tham số complaint_reopen_max_days). */
  closedAt?: string | null | undefined;
  reopenDays?: number | null | undefined;
  /** Huỷ ticket: mã các phiếu nghiệp vụ chưa thực hiện sẽ huỷ theo (mig 953; Soi UX CSKH 38 nêu mã). */
  openTasks?: readonly string[] | undefined;
  /** Câu «Tính năng … chưa bật ở cơ sở này» khi nghiệp vụ đang tắt ở cơ sở ticket; null khi đang bật (soi UX CSKH 22/12, dòng 9). */
  featureOff?: string | null | undefined;
};

/** Phiếu nghiệp vụ chưa thực hiện (khớp app.cancel_ticket_open_tasks, mig 953). */
export const OPEN_TASK_STATUSES = ['NHAP', 'CHO_DUYET', 'DA_DUYET'];

/** Câu nêu hậu quả khi huỷ ticket còn phiếu nghiệp vụ chưa thực hiện (mig 953), kèm mã phiếu (Soi UX CSKH 38); không còn phiếu mở thì rỗng. */
export function cancelTasksNote(openTasks: readonly string[] | undefined): string {
  if (!openTasks || openTasks.length === 0) return '';
  return ` ${openTasks.length} phiếu nghiệp vụ chưa thực hiện của ticket sẽ huỷ theo: ${openTasks.join(', ')}.`;
}

/** Câu giải thích mở lại theo canvas: «Ticket đóng dd/mm, còn mở lại được đến hết dd/mm (N ngày).» */
export function reopenIntro(closedAt: string | null | undefined, days: number | null | undefined) {
  const tail = 'Ticket quay về Đang xử lý.';
  if (!closedAt || days == null) return tail;
  const closed = new Date(closedAt);
  if (Number.isNaN(closed.getTime())) return tail;
  const until = new Date(closed.getTime() + days * DAY_MS);
  return `Ticket đóng ${formatDayMonth(closed)}, còn mở lại được đến hết ${formatDayMonth(until)} (${days} ngày). ${tail}`;
}
export type StatusDialogSpec = {
  title: string | null; // null: dùng tiêu đề chung «Chuyển sang …»
  confirmLabel: string;
  noteLabel: string;
  noteRequired: boolean;
  hint: string | null;
  /** Câu giới thiệu dưới tiêu đề (CSN04_khach_huy); null: không có. */
  intro?: string | null;
};

export function statusDialogSpec(i: StatusDialogInput): StatusDialogSpec {
  if (i.to === 'DA_HUY' && i.customerCancel === true)
    return {
      title: 'Khách huỷ ticket',
      confirmLabel: 'Xác nhận khách huỷ',
      noteLabel: 'Lý do khách huỷ',
      noteRequired: true,
      hint: 'Bắt buộc. Ghi vào nhật ký ticket.',
      intro:
        'Dùng khi khách (phụ huynh hoặc học sinh) rút lại đề nghị. Ticket chuyển sang Huỷ, không mở lại được.' +
        cancelTasksNote(i.openTasks),
    };
  if (i.to === 'DA_HUY')
    return {
      title: 'Huỷ ticket',
      confirmLabel: 'Huỷ ticket',
      noteLabel: 'Lý do huỷ',
      noteRequired: true,
      hint: 'Bắt buộc. Ghi vào nhật ký ticket.',
      intro:
        'Ticket không xoá được, chỉ chuyển sang Huỷ. Không mở lại được sau khi Huỷ.' +
        cancelTasksNote(i.openTasks),
    };
  if (i.from === 'DA_DONG' && i.to === 'DANG_XU_LY')
    return {
      title: 'Mở lại ticket',
      confirmLabel: 'Mở lại',
      noteLabel: 'Lý do mở lại',
      noteRequired: true,
      hint: null,
      intro: reopenIntro(i.closedAt, i.reopenDays),
    };
  if (i.to === 'DA_DONG' && i.businessType !== null)
    return {
      title: 'Đóng ticket làm tay',
      confirmLabel: 'Đóng ticket',
      noteLabel: 'Ghi chú làm tay',
      noteRequired: true,
      hint: 'Bắt buộc. Ghi vào nhật ký ticket.',
      // Soi UX CSKH 22/12 dòng 9: nghiệp vụ tắt ở cơ sở thì nói đúng nguyên nhân.
      // Kiểm staging 23/12: nghiệp vụ đang bật mà vẫn ghi «Phiếu nghiệp vụ chưa làm trong hệ thống» là sai; nói ticket chưa có
      // phiếu và chỉ đường Tạo phiếu (đóng làm tay thì không sinh dòng tiền, giờ).
      intro: i.featureOff
        ? `${i.featureOff} Ticket sẽ đóng với ghi chú làm tay, không sinh dòng tiền hay giờ.`
        : 'Ticket này chưa có phiếu nghiệp vụ. Muốn hệ thống ghi giờ, tiền thì bấm Quay lại rồi «Tạo phiếu». Đóng làm tay thì không sinh dòng tiền hay giờ.',
    };
  if (i.to === 'DA_DONG' && i.ticketType === 'KN')
    return {
      title: 'Đóng khiếu nại',
      confirmLabel: 'Đóng khiếu nại',
      noteLabel: 'Ghi chú đóng',
      noteRequired: false,
      hint: null,
    };
  return {
    title: null,
    confirmLabel: 'Chuyển',
    noteLabel: 'Ghi chú',
    noteRequired: false,
    hint: null,
  };
}

/** Dải câu trạng thái đầu hồ sơ (canvas CSN03_cho_dong, CSN03_da_dong); null: không hiện. */
export function statusBanner(
  t: { status_code: string; sla_state: string; closed_at: string | null },
  closeWaitDays: number | null,
  reopenDays: number | null,
): string | null {
  if (t.status_code === 'DA_XU_LY' && t.sla_state === 'CHO_DONG')
    return `${closeWaitDays !== null ? `Đã xử lý hơn ${closeWaitDays} ngày, đang chờ đóng.` : 'Đang chờ đóng.'} Ticket không tự đóng, người xử lý kiểm lại rồi bấm Đóng ticket.`;
  if (t.status_code === 'DA_DONG' && t.closed_at) {
    const closed = new Date(t.closed_at);
    const head = `Ticket đã đóng ${formatDayMonth(closed)}.`;
    if (reopenDays === null) return `${head} Không xoá, chỉ Huỷ.`;
    const until = new Date(closed.getTime() + reopenDays * DAY_MS);
    return `${head} Mở lại được trong ${reopenDays} ngày, đến hết ${formatDayMonth(until)}. Không xoá, chỉ Huỷ.`;
  }
  return null;
}
