import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { DetailField, type DetailMode } from '../../record/Detail';
import { OverviewBlock } from './OverviewBlocks';

afterEach(cleanup);

const block = (mode: DetailMode) => (
  <OverviewBlock title="Địa chỉ" mode={mode} order="order-1">
    <DetailField mode={mode} label="Tỉnh/Thành phố" value="Hà Nội" editor={<input />} />
    <DetailField mode={mode} label="Phường/Xã" value="" editor={<input />} />
    <DetailField mode="view" label="Đang học tại" value="" />
  </OverviewBlock>
);

describe('khối Tổng quan hồ sơ', () => {
  it('chế độ xem ẩn dòng trống, liệt kê tên và cho hiện lại', () => {
    render(block('view'));
    expect(screen.getByText('Tỉnh/Thành phố')).toBeTruthy();
    expect(screen.queryByText('Phường/Xã')).toBeNull();
    expect(screen.getByText('Chưa có: Phường/Xã, Đang học tại')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Hiện dòng trống: Địa chỉ' }));
    expect(screen.getByText('Phường/Xã')).toBeTruthy();
    expect(screen.queryByText(/^Chưa có:/)).toBeNull();
    expect(screen.getByRole('button', { name: 'Ẩn dòng trống: Địa chỉ' })).toBeTruthy();
  });
  it('chế độ Sửa hiện đủ, không có dòng «Chưa có»', () => {
    render(block('edit'));
    expect(screen.getByText('Phường/Xã')).toBeTruthy();
    expect(screen.getByText('Đang học tại')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });
});
