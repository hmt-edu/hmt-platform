// QT-08 Cơ sở và phòng học: kiểu dữ liệu và luật kiểm biểu mẫu (luật chặn thật ở hàm DB: migration 225; canvas dc47 QT08_*).
export type Branch = {
  id: string;
  code: string;
  name: string;
  address: string | null;
  is_active: boolean;
};
export type Room = {
  id: string;
  branch_id: string;
  code: string;
  name: string;
  capacity: number | null;
  is_active: boolean;
};

/** Địa chỉ một dòng, tối đa 200 ký tự (canvas QT08_sua_co_so). */
export const ADDRESS_MAX = 200; // allow-number: giới hạn độ dài địa chỉ theo canvas, DB kiểm lại
export const ROOM_CODE_PATTERN = /^[A-Z0-9][A-Z0-9_]*$/;

export type RoomDraft = { code: string; name: string; capacity: string };
export const EMPTY_ROOM_DRAFT: RoomDraft = { code: '', name: '', capacity: '' };
/** Sức chứa gửi DB: ô trống là chưa điền (null). */
export const capacityOf = (d: RoomDraft): number | null =>
  d.capacity.trim() === '' ? null : Number(d.capacity);
/** Chữ hiện ở cột Sức chứa: chưa điền thì «Chưa điền» (Chat chốt 10:53 24/12). */
export const capacityText = (c: number | null): string => (c == null ? 'Chưa điền' : String(c));
export const roomDraftOf = (r: Room): RoomDraft => ({
  code: r.code,
  name: r.name,
  capacity: r.capacity === null ? '' : String(r.capacity),
});

/** Chuẩn hoá để so tên trùng: bỏ dấu, chữ thường, gộp khoảng trắng (DB so lại bằng fold_text). */
export const foldName = (s: string) =>
  s
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();

export type RoomErrors = Partial<Record<'code' | 'name' | 'capacity', string>>;

export function validateRoom(
  draft: RoomDraft,
  rooms: Room[],
  editingId: string | null,
  /** Tên cơ sở hiện trong câu báo trùng, ví dụ «CS5 Mỹ Đình» (khung QT08_loi_phong). */
  branchLabel = 'cơ sở',
): RoomErrors {
  const errors: RoomErrors = {};
  if (editingId === null) {
    if (!ROOM_CODE_PATTERN.test(draft.code.trim()))
      errors.code = 'Mã phòng chỉ gồm chữ viết hoa, số và dấu gạch dưới (ví dụ P101).';
    else if (rooms.some((r) => r.code === draft.code.trim()))
      errors.code = `Mã ${draft.code.trim()} đã có trong ${branchLabel}.`;
  }
  if (draft.name.trim() === '') errors.name = 'Nhập tên phòng.';
  else if (rooms.some((r) => r.id !== editingId && foldName(r.name) === foldName(draft.name)))
    errors.name = `Tên phòng này đã có trong ${branchLabel}.`;
  // Q-174 (mig 1078): sức chứa để trống được, nhân sự điền sau; có chữ thì phải là số nguyên lớn hơn 0.
  const cap = Number(draft.capacity);
  if (draft.capacity.trim() === '') return errors;
  if (!Number.isInteger(cap)) errors.capacity = 'Sức chứa là số lớn hơn 0, hoặc để trống.';
  else if (cap <= 0) errors.capacity = 'Sức chứa phải lớn hơn 0.';
  return errors;
}

export function validateBranch(
  name: string,
  address: string,
): Partial<Record<'name' | 'address', string>> {
  const errors: Partial<Record<'name' | 'address', string>> = {};
  if (name.trim() === '') errors.name = 'Nhập tên hiển thị.';
  if (address.trim().length > ADDRESS_MAX) errors.address = `Địa chỉ tối đa ${ADDRESS_MAX} ký tự.`;
  return errors;
}

export const roomSummary = (rooms: Room[]) =>
  `${rooms.length} phòng (${rooms.filter((r) => r.is_active).length} đang dùng)`;
