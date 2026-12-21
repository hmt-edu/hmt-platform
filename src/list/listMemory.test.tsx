import { act, fireEvent, render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it } from 'vitest';
import { Link, MemoryRouter, Route, Routes } from 'react-router';
import { clearUserViewMemory } from '../lib/auth/userViewMemory';
import {
  RESTORE_LIST_STATE,
  isRestoreNavigation,
  listMemoryKey,
  useListMemory,
  useListRestored,
} from './listMemory';

const isNumber = (v: unknown) => typeof v === 'number';

function List() {
  const [page, setPage] = useListMemory('page', 0, isNumber);
  const restored = useListRestored('page');
  return (
    <div>
      <span data-testid="page">{page}</span>
      <span data-testid="restored">{String(restored)}</span>
      <button onClick={() => setPage((p) => p + 1)}>Trang sau</button>
      <Link to="/chi-tiet">Mở</Link>
    </div>
  );
}

function Detail() {
  return (
    <div>
      <Link to="/ds" state={RESTORE_LIST_STATE}>
        Đường dẫn
      </Link>
      <Link to="/ds">Menu</Link>
    </div>
  );
}

function mount(entry: Parameters<typeof MemoryRouter>[0]['initialEntries'] = ['/chi-tiet']) {
  return render(
    <MemoryRouter initialEntries={entry}>
      <Routes>
        <Route path="/ds" element={<List />} />
        <Route path="/chi-tiet" element={<Detail />} />
      </Routes>
    </MemoryRouter>,
  );
}

const pageText = () => screen.getByTestId('page').textContent;

describe('Nhớ trạng thái danh sách khi quay lại (15.2)', () => {
  beforeEach(() => window.sessionStorage.clear());

  it('quay về bằng đường dẫn thì danh sách giữ trang đã chọn', () => {
    mount();
    fireEvent.click(screen.getByText('Menu'));
    fireEvent.click(screen.getByText('Trang sau'));
    fireEvent.click(screen.getByText('Trang sau'));
    expect(pageText()).toBe('2');
    fireEvent.click(screen.getByText('Mở'));
    fireEvent.click(screen.getByText('Đường dẫn'));
    expect(pageText()).toBe('2');
    expect(screen.getByTestId('restored').textContent).toBe('true');
  });

  it('bấm menu thì danh sách về mặc định và quên bản cũ', () => {
    mount();
    fireEvent.click(screen.getByText('Menu'));
    fireEvent.click(screen.getByText('Trang sau'));
    fireEvent.click(screen.getByText('Mở'));
    fireEvent.click(screen.getByText('Menu'));
    expect(pageText()).toBe('0');
    expect(screen.getByTestId('restored').textContent).toBe('false');
    fireEvent.click(screen.getByText('Mở'));
    fireEvent.click(screen.getByText('Đường dẫn'));
    expect(pageText()).toBe('0');
  });

  it('nút Back của trình duyệt (POP) khôi phục; bản nhớ sai dạng thì bỏ', () => {
    window.sessionStorage.setItem(listMemoryKey('/ds', 'page'), '3');
    const first = mount(['/ds']);
    expect(pageText()).toBe('3');
    first.unmount();
    window.sessionStorage.setItem(listMemoryKey('/ds', 'page'), '"ba"');
    mount(['/ds']);
    expect(pageText()).toBe('0');
  });

  it('đăng xuất thì xoá bản nhớ danh sách', () => {
    mount(['/ds']);
    act(() => {
      fireEvent.click(screen.getByText('Trang sau'));
    });
    expect(window.sessionStorage.getItem(listMemoryKey('/ds', 'page'))).toBe('1');
    clearUserViewMemory();
    expect(window.sessionStorage.getItem(listMemoryKey('/ds', 'page'))).toBeNull();
  });

  it('chỉ khôi phục khi Back/Forward hoặc liên kết có cờ quay lại', () => {
    expect(isRestoreNavigation('POP', null)).toBe(true);
    expect(isRestoreNavigation('PUSH', RESTORE_LIST_STATE)).toBe(true);
    expect(isRestoreNavigation('PUSH', { from: [] })).toBe(false);
    expect(isRestoreNavigation('REPLACE', null)).toBe(false);
  });
});
