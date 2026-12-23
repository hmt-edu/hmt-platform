// Soi UX TS dòng 37 (kiểm staging 23/12): biểu tượng (i) dưới thanh trạng thái bấm không ra gì, chỉ có chữ rê chuột.
import { fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { DetailSection, InfoTip } from './Detail';

describe('biểu tượng (i)', () => {
  it('bấm thì mở ô chú thích đọc được, không chỉ rê chuột', () => {
    render(<InfoTip text="Stage chỉ đọc, đổi bằng nút bên dưới." />);
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Stage chỉ đọc, đổi bằng nút bên dưới.' }));
    expect(screen.getByRole('dialog').textContent).toBe('Stage chỉ đọc, đổi bằng nút bên dưới.');
  });

  it('có nhãn thì nút ghi chữ cạnh (i) (khung SOI2_GD02, Soi UX Đào tạo dòng 35), bấm vẫn mở lời giải thích', () => {
    render(<InfoTip text="Tình trạng chỉ đọc." label="Giải thích tình trạng" />);
    fireEvent.click(screen.getByRole('button', { name: 'Giải thích tình trạng' }));
    expect(screen.getByRole('dialog').textContent).toBe('Tình trạng chỉ đọc.');
  });

  it('mục có chữ hướng dẫn thì đưa vào (i) cạnh tiêu đề, không chèn đoạn chữ (Soi UX LOP-02 dòng 24)', () => {
    render(
      <DetailSection title="Time Table" hint="Lớp đã duyệt: bấm Sửa để đổi Time Table.">
        <div />
      </DetailSection>,
    );
    expect(screen.queryByText('Lớp đã duyệt: bấm Sửa để đổi Time Table.')).toBeNull();
    fireEvent.click(
      screen.getByRole('button', { name: 'Lớp đã duyệt: bấm Sửa để đổi Time Table.' }),
    );
    expect(screen.getByRole('dialog').textContent).toBe('Lớp đã duyệt: bấm Sửa để đổi Time Table.');
  });
});
