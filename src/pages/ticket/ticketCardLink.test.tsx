// Soi UX CSKH 22/12 dòng 5, 21, 40: thẻ Kanban ticket, tái tục và mã ticket ở danh sách là liên kết (bấm, Tab + Enter mở bản ghi).
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import type { AccessView } from '../../nav/access';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { UpsaleCard } from '../tai-tuc/UpsaleCard';
import type { UpsaleRow } from '../tai-tuc/upsaleTypes';
import { TicketCard } from './TicketCard';
import { buildTicketConfig } from './ticketConfig';
import type { TicketRow } from './ticketTypes';

const ticket = {
  id: 't1',
  code: 'DN-CS9-2612-0001',
  ticket_type: 'DN',
  priority_code: 'THUONG',
} as unknown as TicketRow;

describe('Liên kết mở bản ghi', () => {
  it('thẻ Kanban ticket mở ticket', () => {
    render(
      <MemoryRouter>
        <TicketCard row={ticket} priorityName={(c) => c} />
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: 'DN-CS9-2612-0001' }).getAttribute('href')).toBe(
      '/crm/ticket/t1',
    );
  });
  it('xem lại 24/12: bấm thân thẻ ticket cũng mở (liên kết mã phủ cả thẻ)', () => {
    render(
      <MemoryRouter>
        <TicketCard row={ticket} priorityName={(c) => c} />
      </MemoryRouter>,
    );
    const link = screen.getAllByRole('link', { name: 'DN-CS9-2612-0001' })[0];
    expect(link?.className).toContain('after:absolute');
    expect(link?.className).toContain('after:inset-0');
  });
  it('thẻ Kanban tái tục mở phiếu', () => {
    const row = { id: 'u1', code: 'TT000008', student_name: 'Em giả' } as unknown as UpsaleRow;
    render(
      <MemoryRouter>
        <UpsaleCard row={row} />
      </MemoryRouter>,
    );
    expect(screen.getByRole('link', { name: 'TT000008' }).getAttribute('href')).toBe(
      '/crm/tai-tuc/u1',
    );
  });
  it('thẻ Kanban tái tục ghi tên sub-stage kèm mã (Soi UX CSKH dòng 21)', () => {
    const row = {
      id: 'u1',
      code: 'TT000008',
      student_name: 'Em giả',
      substage_code: 'L1B',
    } as unknown as UpsaleRow;
    render(
      <MemoryRouter>
        <UpsaleCard row={row} substageName={(c) => (c === 'L1B' ? 'Tạo thủ công' : undefined)} />
      </MemoryRouter>,
    );
    expect(screen.getByText(/L1B Tạo thủ công/)).toBeTruthy();
  });
  it('Tiêu đề, Nhóm · Nhóm con một dòng, rê chuột hiện đủ (Soi UX CSKH dòng 6)', () => {
    const catalogs = { filterOptions: () => [], name: () => null } as unknown as LeadCatalogs;
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const cols = buildTicketConfig(catalogs, access).columns;
    const row = {
      ...ticket,
      title: 'Tiêu đề giả',
      group_name: 'Nhóm A',
      category_name: 'Con B',
      student_name: 'Em Trần Kịch Bản Bình (giả)',
      assignee_name: 'CSKH 1 CS9 (giả)',
    };
    for (const [key, text] of [
      ['title', 'Tiêu đề giả'],
      ['group', 'Nhóm A · Con B'],
      // Kiểm staging 23/12: Học sinh, Người xử lý cũng một dòng.
      ['student', 'Em Trần Kịch Bản Bình (giả)'],
      ['assignee', 'CSKH 1 CS9 (giả)'],
    ] as const) {
      const { unmount } = render(
        <MemoryRouter>{cols.find((c) => c.key === key)?.render(row)}</MemoryRouter>,
      );
      const cell = screen.getByText(text);
      expect(cell.className).toContain('truncate');
      expect(cell.getAttribute('title')).toBe(text);
      unmount();
    }
  });
  it('cột Mã ở danh sách ticket là liên kết không bẻ dòng', () => {
    const catalogs = { filterOptions: () => [], name: () => null } as unknown as LeadCatalogs;
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const col = buildTicketConfig(catalogs, access).columns.find((c) => c.key === 'code');
    render(<MemoryRouter>{col?.render(ticket)}</MemoryRouter>);
    const link = screen.getByRole('link', { name: 'DN-CS9-2612-0001' });
    expect(link.getAttribute('href')).toBe('/crm/ticket/t1');
    expect(link.className).toContain('whitespace-nowrap');
  });
  it('Soi UX CSKH vòng hai dòng 4: mã ở danh sách Tái tục, Phiếu nghiệp vụ là liên kết không gãy dòng', async () => {
    const { buildUpsaleConfig } = await import('../tai-tuc/upsaleConfig');
    const { buildTaskConfig } = await import('../phieu/phieuConfig');
    const catalogs = { filterOptions: () => [], name: () => null } as unknown as LeadCatalogs;
    const access = {
      seesAllBranches: false,
      teachingBranches: [],
      can: () => false,
    } as unknown as AccessView;
    const up = buildUpsaleConfig(catalogs, access, () => undefined).columns.find(
      (c) => c.key === 'code',
    );
    const task = buildTaskConfig(access).columns.find((c) => c.key === 'code');
    render(
      <MemoryRouter>
        {up?.render({ id: 'u1', code: 'TT000008' } as unknown as UpsaleRow)}
        {task?.render({ id: 'k1', code: 'PNV-CS9-2612-0004' } as never)}
      </MemoryRouter>,
    );
    for (const [name, href] of [
      ['TT000008', '/crm/tai-tuc/u1'],
      ['PNV-CS9-2612-0004', '/crm/phieu-nghiep-vu/k1'],
    ] as const) {
      const link = screen.getByRole('link', { name });
      expect(link.getAttribute('href')).toBe(href);
      expect(link.className).toContain('whitespace-nowrap');
    }
  });
});

describe('Ô Người gửi (soi UX CSKH dòng 12, mig 989)', () => {
  it('dòng phụ có mã, cơ sở và tên con để phân biệt phụ huynh trùng tên', async () => {
    const { toSenderOption } = await import('./ticketPeople');
    const o = toSenderOption({
      id: 'p1',
      code: 'PH000001',
      full_name: 'Phụ huynh giả',
      branch_code: 'CS9',
      children: ['Em An', 'Em Bình'],
    });
    expect(o.label).toBe('Phụ huynh giả');
    expect(o.hint).toBe('PH000001 · CS9 · con: Em An, Em Bình');
  });
});
