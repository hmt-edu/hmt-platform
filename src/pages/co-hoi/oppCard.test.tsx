import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import { OppCard } from './OpportunityListPage';
import type { OppBoardCard } from './oppTypes';

const NAMES: Record<string, string> = {
  L4: 'Tiềm năng',
  L4A: 'Tiềm năng, cần gửi thêm thông tin',
};
const catalogs = { name: (_cat: string, code: string | null | undefined) => NAMES[code ?? ''] };

const card = {
  id: 'o1',
  code: 'CO000001',
  parent_name: 'Chị Thử (giả)',
  parent_phone: '0996000814',
  student_name: 'Em Toán 9',
  source_type_code: null,
  source_code: null,
  channel_code: null,
  study_mode_code: null,
  substage_code: 'L4A',
  owner_id: null,
  owner_name: null,
  branch_code: 'CS9',
  next_appointment_at: null,
  created_at: '2026-12-23T00:00:00Z',
  care_status: 'active',
} as unknown as OppBoardCard;

function show(c: OppBoardCard) {
  render(
    <MemoryRouter>
      <OppCard card={c} catalogs={catalogs as never} stageCode="L4" />
    </MemoryRouter>,
  );
}

// Rà dữ liệu thật 23/12 (Soi UX TS dòng 65).
describe('thẻ Kanban cơ hội', () => {
  it('chip Sub-stage bỏ phần lặp tên Stage, rê chuột thấy đủ tên', () => {
    show(card);
    const chip = screen.getByText('L4A · cần gửi thêm thông tin');
    expect(chip.closest('[title]')?.getAttribute('title')).toBe(
      'L4A Tiềm năng, cần gửi thêm thông tin',
    );
  });
  it('chưa có lịch hẹn thì không gắn chip «Chưa có lịch»', () => {
    show(card);
    expect(screen.queryByText('Chưa có lịch')).toBeNull();
  });
  it('có lịch quá hạn thì vẫn hiện chip', () => {
    show({ ...card, next_appointment_at: '2026-01-02T03:00:00Z' });
    expect(screen.getByText(/Quá hạn/)).toBeTruthy();
  });
});
