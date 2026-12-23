import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { TestPeopleSections } from './TestPeopleSections';
import type { TestRecord } from './testTypes';

// Dữ liệu giả. Chỉ gồm các trường hai khối «Học sinh», «Phụ huynh» đọc.
const record = {
  opportunity_id: 'o1',
  opportunity_code: 'CO000001',
  student_id: 's1',
  student_name: 'Em Giả A',
  student_birth_year: 2012,
  parent_name: 'Phụ huynh Giả',
  grade_code: '6',
} as unknown as TestRecord;
const catalogs = { name: () => '' } as unknown as LeadCatalogs;
const oppData = (over: { grade: number | null; email: string | null }) =>
  ({
    isError: false,
    isPending: false,
    error: null,
    data: {
      parent_phone: '0900000000',
      parent_email: over.email,
      stage_code: 'L5',
      substage_code: null,
      students: [
        {
          id: 'e1',
          position: 1,
          student_id: 's1',
          student_code: 'HS000001',
          full_name: 'Em Giả A',
          birth_date: null,
          birth_year: 2012,
          school: null,
          self_rating: null,
          goal: null,
          grade: over.grade,
        },
      ],
    },
  }) as unknown as Parameters<typeof TestPeopleSections>[0]['opp'];

const draw = (opp: Parameters<typeof TestPeopleSections>[0]['opp']) =>
  render(
    <MemoryRouter>
      <TestPeopleSections record={record} opp={opp} canViewOpp catalogs={catalogs} />
    </MemoryRouter>,
  );
const valueOf = (label: string) =>
  screen.getByText(label, { selector: 'dt' }).nextElementSibling?.textContent?.trim();

describe('Phiếu Test: «Khối đang học» và «Email» đọc từ cơ hội (mig 777)', () => {
  it('hiện khối ở hồ sơ học sinh (không phải «Khối test») và email phụ huynh', () => {
    draw(oppData({ grade: 9, email: 'ph@example.invalid' }));
    expect(valueOf('Khối đang học')).toBe('9');
    expect(valueOf('Email')).toBe('ph@example.invalid');
  });

  it('đọc được cơ hội mà ô trống thì ghi «Chưa có»; Tự đánh giá, Mục tiêu trống thì ẩn', () => {
    draw(oppData({ grade: null, email: null }));
    expect(valueOf('Khối đang học')).toBe('Chưa có');
    expect(valueOf('Email')).toBe('Chưa có');
    expect(screen.queryByText('Tự đánh giá', { selector: 'dt' })).toBeNull();
    expect(screen.queryByText('Mục tiêu', { selector: 'dt' })).toBeNull();
  });

  it('chưa đọc được cơ hội thì để trống, không ghi «Chưa có»', () => {
    draw({ isError: false, isPending: true, error: null, data: undefined } as unknown as Parameters<
      typeof TestPeopleSections
    >[0]['opp']);
    expect(valueOf('Email')).toBe('');
  });
});
