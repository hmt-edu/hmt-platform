import { render, screen, within } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ClassStudentCards } from './ClassStudentCards';
import { studentRows } from './classStudentsLogic';

const rows = studentRows(
  [
    {
      student_id: 'a',
      attendance: { present: 1, total: 1, rate: 100 },
      homework: { required: 4, done: 2, rate: 50, avg_score: null },
      review_avg: null,
      trend: null,
      trend_diff: null,
      attention: [],
    },
  ],
  [{ student_id: 'a', full_name: 'Em Một' }],
);

describe('GV2-05 thẻ học sinh trên điện thoại', () => {
  it('mỗi em một thẻ có số thứ tự, tên và số liệu theo nhãn', () => {
    render(
      <ClassStudentCards
        label="BTVN theo học sinh"
        rows={rows}
        loading={false}
        fields={() => [['Làm BTVN', '50%']]}
      />,
    );
    const card = within(screen.getByRole('list', { name: 'BTVN theo học sinh' })).getByRole(
      'listitem',
    );
    expect(card.textContent).toContain('1Em Một');
    expect(card.textContent).toContain('Làm BTVN50%');
  });
});
