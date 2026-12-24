// Soi UX Cấu hình dòng 3 (QT-L4, mig 977): hộp Tạo và Sửa gói báo ngay khi gõ mã cũ đang dùng ở gói KHÁC; chỉ báo, không chặn lưu.
// Hộp Sửa loại trừ chính gói đang sửa (giữ nguyên mã cũ của mình không bị báo). Staging không có gói nào có mã cũ nên không thử được
// trên web mà không tạo dữ liệu (TIEN-DO cau-hinh-quan-tri 3).
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { packageDialogText } from './packageLogic';
import type { PackageRow } from './usePackageData';

const calls = vi.hoisted(() => ({ list: [] as { ref: string; exclude: string | null }[] }));
const TAKEN: Record<string, { id: string; code: string; name: string }> = {
  'SHEET-TOAN-9': { id: 'p-khac', code: 'TOAN-LC-9', name: 'Toán lớp chung khối 9' },
};

vi.mock('./usePackageData', async (orig) => ({
  ...(await orig<typeof import('./usePackageData')>()),
  // Như hàm máy chủ package_legacy_ref_taken: so không phân biệt hoa thường, bỏ gói p_exclude_id.
  useLegacyRefTaken: (ref: string, exclude: string | null) => {
    calls.list.push({ ref, exclude });
    const hit = TAKEN[ref.trim().toUpperCase()];
    return { data: hit && hit.id !== exclude ? hit : null };
  },
}));
vi.mock('../../lib/useDebounced', () => ({ useDebounced: <T,>(v: T) => v }));
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  useDb: () => ({}),
}));

const { CreatePackageDialog, EditPackageDialog } = await import('./PackageDialogs');

const ROW: PackageRow = {
  id: 'p-dang-sua',
  code: 'TOAN-LC-8',
  name: 'Toán lớp chung khối 8',
  package_type_code: 'LOP_CHUNG',
  subject_code: 'TOAN',
  grade_from_code: '8',
  grade_to_code: '8',
  grade_codes: ['8'],
  is_active: true,
  legacy_ref: 'SHEET-TOAN-8',
};

const legacyBox = () => screen.getByLabelText('Mã cũ (Sheet)');

describe('Gói bán: báo trùng mã cũ khi gõ (Cấu hình 3)', () => {
  it('hộp Sửa: gõ mã cũ của gói khác thì báo tên gói đó, nút lưu không bị khoá vì trùng', () => {
    render(<EditPackageDialog row={ROW} onOpenChange={() => undefined} onDone={() => undefined} />);
    expect(screen.getByText(packageDialogText.legacyHelp)).toBeTruthy();
    fireEvent.change(legacyBox(), { target: { value: 'sheet-toan-9' } });
    expect(screen.getByText(packageDialogText.legacyTaken('TOAN-LC-9'))).toBeTruthy();
    expect(calls.list.at(-1)).toEqual({ ref: 'sheet-toan-9', exclude: 'p-dang-sua' });
  });
  it('hộp Sửa: giữ mã cũ của chính gói thì không báo trùng', () => {
    const own = { ...ROW, id: 'p-khac', code: 'TOAN-LC-9', legacy_ref: 'SHEET-TOAN-9' };
    render(<EditPackageDialog row={own} onOpenChange={() => undefined} onDone={() => undefined} />);
    expect(screen.queryByText(packageDialogText.legacyTaken('TOAN-LC-9'))).toBeNull();
    expect(screen.getByText(packageDialogText.legacyHelp)).toBeTruthy();
  });
  it('hộp Tạo: gõ mã cũ đang dùng thì báo; mã chưa ai dùng thì giữ câu hướng dẫn', () => {
    render(
      <CreatePackageDialog
        open
        onOpenChange={() => undefined}
        onDone={() => undefined}
        types={[]}
        subjects={[]}
        grades={[]}
      />,
    );
    fireEvent.change(legacyBox(), { target: { value: 'SHEET-TOAN-9' } });
    expect(screen.getByText(packageDialogText.legacyTaken('TOAN-LC-9'))).toBeTruthy();
    expect(calls.list.at(-1)?.exclude).toBeNull();
    fireEvent.change(legacyBox(), { target: { value: 'SHEET-MOI' } });
    expect(screen.queryByText(packageDialogText.legacyTaken('TOAN-LC-9'))).toBeNull();
    expect(screen.getByText(packageDialogText.legacyCreateHelp)).toBeTruthy();
  });
});
