// Phần thuần của chế độ sửa đơn Nháp (UI-O3, anh chốt 06/11): nháp sửa từng dòng, so với bản ghi để chỉ gửi phần đổi, tóm tắt chính sách chiết khấu.
// Giao diện KHÔNG tính tiền (R-TIEN-13): thành tiền, % tổng, trần do máy chủ tính lại ở app.edit_order.
import type { OrderLine, OrderLineDiscount, OrderRecord } from './orderTypes';

/** Một chính sách chiết khấu đang chọn trên dòng: giá trị chỉ nhập với chính sách không cố định (% hoặc giờ tặng). */
export type DraftDiscount = { policy_id: string; value: number | null };

export type LineDraft = {
  quantity: number | null;
  mode: string;
  discounts: DraftDiscount[];
  removed: boolean;
};

/** Dòng mới thêm khi sửa (Q-67, Q-69): chưa có số dòng, chưa có giá; máy chủ tính giá và chiết khấu khi Lưu (R-TIEN-13), một lần Lưu là xong. */
export type AddedLine = {
  key: string;
  studentId: string;
  packageId: string;
  packageCode: string;
  packageName: string;
  /** Loại gói: để chọn chính sách chiết khấu áp được. */
  packageTypeCode: string;
  discounts: DraftDiscount[];
  mode: string;
  /** Các hình thức gói có giá (để chọn). */
  modes: string[];
  quantity: number | null;
  /** Lớp, ngày vào lớp chọn ngay trên dòng mới (R-GD-06); không có là xếp sau. */
  lineClass?: { classId: string; classCode: string; date: string } | undefined;
};

export type OrderDraft = { termId: string; lines: Record<number, LineDraft>; added: AddedLine[] };

/** Nháp ban đầu lấy từ bản ghi: số giờ, hình thức, chính sách hiện có (chính sách cố định không giữ giá trị). */
export function draftOf(
  record: Pick<OrderRecord, 'lines'>,
  termId: string,
  fixedPolicyIds: ReadonlySet<string>,
): OrderDraft {
  const lines: Record<number, LineDraft> = {};
  for (const l of record.lines) {
    lines[l.line_no] = {
      quantity: l.quantity,
      mode: l.delivery_mode_code,
      discounts: l.discounts.map((d) => ({
        policy_id: d.policy_id,
        value: fixedPolicyIds.has(d.policy_id) ? null : d.applied_value,
      })),
      removed: false,
    };
  }
  return { termId, lines, added: [] };
}

/** Phần tử thêm dòng gửi cho app.edit_order (migration 082): {add: {...}}. */
export type AddEdit = {
  add: {
    kind: 'ENROL';
    prospect_student_id: string;
    package_id: string;
    delivery_mode_code: string;
    quantity: number;
    discounts: DraftDiscount[];
    class_id?: string;
    enrol_start_date?: string;
  };
};

export type LineEdit = {
  line_no: number;
  quantity?: number;
  delivery_mode_code?: string;
  discounts?: DraftDiscount[];
  remove?: boolean;
};

const sameDiscounts = (a: DraftDiscount[], b: OrderLineDiscount[], fixed: ReadonlySet<string>) =>
  a.length === b.length &&
  a.every((x) => {
    const old = b.find((d) => d.policy_id === x.policy_id);
    return old !== undefined && (fixed.has(x.policy_id) || x.value === old.applied_value);
  });

/** Chỉ các dòng có thay đổi so với bản ghi (số giờ, hình thức, chính sách, bỏ dòng); dòng quà tặng chỉ bỏ được. */
export function buildEdits(
  lines: OrderLine[],
  draft: OrderDraft,
  fixedPolicyIds: ReadonlySet<string>,
): (LineEdit | AddEdit)[] {
  const edits: (LineEdit | AddEdit)[] = [];
  for (const l of lines) {
    const d = draft.lines[l.line_no];
    if (!d) continue;
    if (d.removed) {
      edits.push({ line_no: l.line_no, remove: true });
      continue;
    }
    if (l.line_kind === 'GIFT') continue;
    const edit: LineEdit = { line_no: l.line_no };
    if (d.quantity !== null && d.quantity !== l.quantity) edit.quantity = d.quantity;
    if (d.mode !== l.delivery_mode_code) edit.delivery_mode_code = d.mode;
    if (!sameDiscounts(d.discounts, l.discounts, fixedPolicyIds)) edit.discounts = d.discounts;
    if (Object.keys(edit).length > 1) edits.push(edit);
  }
  // Dòng mới thêm: sau các dòng cũ; chưa chọn em hoặc số lượng thì chưa gửi (nút Lưu bị khoá bởi addedError).
  for (const a of draft.added) {
    if (a.quantity === null || a.studentId === '') continue;
    edits.push({
      add: {
        kind: 'ENROL',
        prospect_student_id: a.studentId,
        package_id: a.packageId,
        delivery_mode_code: a.mode,
        quantity: a.quantity,
        discounts: a.discounts,
        ...(a.lineClass
          ? { class_id: a.lineClass.classId, enrol_start_date: a.lineClass.date }
          : {}),
      },
    });
  }
  return edits;
}

/** Có thay đổi chưa lưu: điều khoản khác ban đầu, hoặc ít nhất một dòng bị sửa. */
export function hasChanges(
  lines: OrderLine[],
  draft: OrderDraft,
  initialTermId: string,
  fixedPolicyIds: ReadonlySet<string>,
): boolean {
  return draft.termId !== initialTermId || buildEdits(lines, draft, fixedPolicyIds).length > 0;
}

/** Lỗi nhập tại chỗ (null là hợp lệ): số giờ phải lớn hơn 0; không bỏ hết dòng. */
export function lineError(draft: LineDraft): string | null {
  if (draft.removed) return null;
  return draft.quantity === null || draft.quantity <= 0 ? 'Nhập số lượng lớn hơn 0.' : null;
}

/** Lỗi nhập của dòng mới thêm (null là hợp lệ): phải chọn em và số lượng lớn hơn 0. */
export function addedError(a: AddedLine): string | null {
  if (a.studentId === '') return 'Chọn học sinh.';
  return a.quantity === null || a.quantity <= 0 ? 'Nhập số lượng lớn hơn 0.' : null;
}

/**
 * Vượt hạn mức Ưu đãi linh hoạt (R-V2-45, Q-151): trả câu lỗi đỏ của chip, null nếu hợp lệ. Máy chủ kiểm lại khi Lưu
 * (HMT_UU_DAI_VUOT_MUC). `policies` có max_value của chính sách linh hoạt là hạn mức đọc từ Cài đặt.
 */
export function flexibleLimitError(
  discounts: DraftDiscount[],
  policies: { id: string; is_flexible?: boolean | undefined; max_value: number }[],
): string | null {
  for (const d of discounts) {
    const p = policies.find((q) => q.id === d.policy_id);
    if (p?.is_flexible === true && d.value !== null && d.value > p.max_value) {
      return `Ưu đãi linh hoạt tối đa ${String(p.max_value).replace('.', ',')}%`;
    }
  }
  return null;
}

/**
 * Hạn mức Ưu đãi linh hoạt đọc từ Cài đặt thay cho max_value của chính sách (R-V2-45). Đọc Cài đặt lỗi (null) thì giữ
 * max_value của chính sách: màn vẫn dùng được, máy chủ vẫn chặn vượt hạn mức khi Lưu (HMT_UU_DAI_VUOT_MUC).
 */
export function withFlexibleMax<T extends { is_flexible?: boolean | undefined; max_value: number }>(
  policies: T[],
  flexMax: number | null,
): T[] {
  return policies.map((p) =>
    p.is_flexible === true && flexMax !== null ? { ...p, max_value: flexMax } : p,
  );
}

export function allRemoved(draft: OrderDraft): boolean {
  // Còn dòng mới thêm thì đơn vẫn còn dòng.
  if (draft.added.length > 0) return false;
  const all = Object.values(draft.lines);
  return all.length > 0 && all.every((l) => l.removed);
}
