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
  it('cột Mã ở danh sách ticket là liên kết không bẻ dòng', () => {
    const catalogs = { filterOptions: () => [], name: () => null } as unknown as LeadCatalogs;
    const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
    const col = buildTicketConfig(catalogs, access).columns.find((c) => c.key === 'code');
    render(<MemoryRouter>{col?.render(ticket)}</MemoryRouter>);
    const link = screen.getByRole('link', { name: 'DN-CS9-2612-0001' });
    expect(link.getAttribute('href')).toBe('/crm/ticket/t1');
    expect(link.className).toContain('whitespace-nowrap');
  });
});
