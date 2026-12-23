// Soi UX 22/12 (KH-L1 dòng 2): em «Đang học» (có ghi danh Chờ xếp lớp, chưa có lớp) hiện «Đang học tại —», «Lớp —».
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { emptyPlace } from './custConfig';

describe('ô Đang học tại, Lớp khi chưa có lớp', () => {
  it('có ghi danh Chờ xếp lớp thì ghi «Chờ xếp lớp»', () => {
    render(<>{emptyPlace({ waiting_class: true })}</>);
    expect(screen.getByText('Chờ xếp lớp')).toBeTruthy();
  });
  it('không có thì vẫn «—»', () => {
    render(<>{emptyPlace({ waiting_class: false })}</>);
    expect(screen.getByText('—')).toBeTruthy();
  });
});
