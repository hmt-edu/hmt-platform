// Việc 6.2: bảng Group By nhiều cấp (Q-13, 17/12/2026): chọn tới số cấp tham số, bấm lại để bỏ, cấp sau dồn lên, ô mức gom ngày.
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { leadOppGroupFields } from '../pages/lead/leadGroupFields';
import { Table } from '../ui/Data';
import { ListScreen } from './ListScreen';
import { GroupPanel } from './Panels';
import {
  groupDateLevelOf,
  groupDateLevelsParam,
  removeChip,
  setGroupDateLevel,
  toggleGroupKey,
  clearFilters,
} from './state';
import type { ListConfig, ListState } from './types';

// Khung danh sách đọc bộ lọc đã lưu từ máy chủ: giả là chưa lưu bộ lọc nào.
vi.mock('./savedFilters', () => ({ useSavedFilters: () => ({ data: [] }) }));

const BLANK: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created',
  datePreset: '',
};

function configOf(maxGroupLevels: number | undefined): ListConfig<never> {
  return {
    screenCode: 'TEST',
    title: 'Thử',
    searchPlaceholder: '',
    columns: [],
    quickGroups: [],
    filterFields: [],
    groupFields: leadOppGroupFields(),
    dateFields: [],
    views: ['list'],
    maxGroupLevels,
  };
}

describe('toggleGroupKey: chọn, bỏ, dồn cấp', () => {
  it('thêm theo thứ tự bấm tới số cấp tối đa', () => {
    let g: string[] = [];
    for (const k of ['stage', 'owner', 'branch', 'need']) g = toggleGroupKey(g, k, 3);
    expect(g).toEqual(['stage', 'owner', 'branch']);
  });
  it('bấm lại để bỏ, cấp sau dồn lên', () => {
    expect(toggleGroupKey(['stage', 'owner', 'branch'], 'stage', 3)).toEqual(['owner', 'branch']);
  });
  it('màn chỉ một cấp: bấm trường khác là đổi, bấm lại là bỏ', () => {
    expect(toggleGroupKey(['stage'], 'owner', 1)).toEqual(['owner']);
    expect(toggleGroupKey(['owner'], 'owner', 1)).toEqual([]);
  });
  it('đủ cấp rồi bỏ một trường thì chọn thêm được trường khác', () => {
    const after = toggleGroupKey(['stage', 'owner', 'branch'], 'owner', 3);
    expect(toggleGroupKey(after, 'need', 3)).toEqual(['stage', 'branch', 'need']);
  });
});

describe('mức gom trường ngày', () => {
  it('thiếu thì Tháng; chọn thì nhớ theo trường', () => {
    expect(groupDateLevelOf(BLANK, 'created_at')).toBe('thang');
    const next = setGroupDateLevel(BLANK, 'created_at', 'tuan');
    expect(groupDateLevelOf(next, 'created_at')).toBe('tuan');
    expect(groupDateLevelOf(next, 'next_appointment_at')).toBe('thang');
  });
  it('chỉ gửi mức của trường ngày đang nhóm', () => {
    const config = configOf(3);
    const state = setGroupDateLevel(
      { ...BLANK, group: ['stage', 'created_at', 'next_appointment_at'] },
      'created_at',
      'ngay',
    );
    expect(groupDateLevelsParam(config, state)).toEqual({
      created_at: 'ngay',
      next_appointment_at: 'thang',
    });
    expect(groupDateLevelsParam(config, { ...BLANK, group: ['stage'] })).toEqual({});
  });
  it('bỏ nhóm thì xoá mức đã chọn', () => {
    const state = setGroupDateLevel({ ...BLANK, group: ['created_at'] }, 'created_at', 'tuan');
    expect(removeChip(state, 'group').groupDateLevels).toBeUndefined();
    expect(clearFilters(state).groupDateLevels).toBeUndefined();
  });
});

describe('danh sách trường Lead và Cơ hội', () => {
  it('đủ 14 trường nhóm thẳng + 2 trường ngày, không có tên, SĐT, học sinh', () => {
    const fields = leadOppGroupFields();
    expect(fields).toHaveLength(16);
    expect(fields.filter((f) => f.dateLevel).map((f) => f.key)).toEqual([
      'created_at',
      'next_appointment_at',
    ]);
    const keys = fields.map((f) => f.key);
    for (const banned of ['parent_name', 'parent_phone', 'student_name'])
      expect(keys).not.toContain(banned);
  });
});

describe('GroupPanel', () => {
  function setup(state: ListState, max: number | undefined) {
    const onChange = vi.fn();
    render(<GroupPanel config={configOf(max)} state={state} onChange={onChange} />);
    return onChange;
  }
  it('nhãn Cấp 1, 2, 3 theo thứ tự bấm và câu nhắc lấy số cấp từ tham số', () => {
    setup({ ...BLANK, group: ['owner', 'stage', 'branch'] }, 3);
    expect(
      within(screen.getByRole('button', { name: /Sale phụ trách/ })).getByText('Cấp 1'),
    ).toBeTruthy();
    expect(within(screen.getByRole('button', { name: /^Stage/ })).getByText('Cấp 2')).toBeTruthy();
    expect(within(screen.getByRole('button', { name: /^Cơ sở/ })).getByText('Cấp 3')).toBeTruthy();
    expect(
      screen.getByText(
        'Đã đủ 3 cấp. Bỏ một trường để chọn trường khác. Bấm lại một trường để bỏ chọn.',
      ),
    ).toBeTruthy();
    expect(screen.queryByText(/Chọn tối đa/)).toBeNull();
  });
  it('đầu bảng ghi «Thứ tự nhóm» theo thứ tự bấm; chưa chọn thì ghi «chưa chọn»', () => {
    setup({ ...BLANK, group: ['owner', 'stage'] }, 3);
    expect(screen.getByText('Thứ tự nhóm:').parentElement?.textContent).toBe(
      'Thứ tự nhóm: Sale phụ trách › Stage',
    );
    expect(screen.getByText(/Chọn tối đa 3 cấp/)).toBeTruthy();
    cleanup();
    setup(BLANK, 3);
    expect(screen.getByText('Thứ tự nhóm:').parentElement?.textContent).toBe(
      'Thứ tự nhóm: chưa chọn',
    );
  });
  it('tham số đổi thành 4 thì câu nhắc đổi theo, không viết cứng', () => {
    setup(BLANK, 4);
    expect(screen.getByText(/Chọn tối đa 4 cấp/)).toBeTruthy();
  });
  it('màn chỉ một cấp: câu nhắc riêng, không khoá trường nào, bấm trường khác là đổi', () => {
    const onChange = setup({ ...BLANK, group: ['stage'] }, 1);
    expect(screen.getByText('Chọn 1 trường để nhóm, bấm trường khác để đổi.')).toBeTruthy();
    const other = screen.getByRole('button', { name: /^Cơ sở/ });
    expect(other.getAttribute('aria-disabled')).toBeNull();
    fireEvent.click(other);
    expect(onChange).toHaveBeenCalledWith(expect.objectContaining({ group: ['branch'] }));
  });
  it('trường đã chọn có nền tô cả hàng, trường chưa chọn thì không (khuôn K1_nhom)', () => {
    setup({ ...BLANK, group: ['stage'] }, 3);
    const classes = (name: RegExp) => screen.getByRole('button', { name }).className.split(' ');
    expect(classes(/^Stage/)).toContain('bg-brand-50');
    expect(classes(/^Cơ sở/)).not.toContain('bg-brand-50');
  });
  it('đủ cấp thì bấm trường chưa chọn không thêm', () => {
    const onChange = setup({ ...BLANK, group: ['stage', 'owner', 'branch'] }, 3);
    fireEvent.click(screen.getByRole('button', { name: /Nhu cầu/ }));
    expect(onChange).toHaveBeenCalledWith(
      expect.objectContaining({ group: ['stage', 'owner', 'branch'] }),
    );
  });
  it('trường ngày được chọn thì hiện ô mức gom mặc định Tháng; chưa chọn thì không hiện', () => {
    setup({ ...BLANK, group: ['created_at'] }, 3);
    const select = screen.getByRole('combobox', { name: /Mức gom của Ngày tạo/ });
    expect(select.textContent).toContain('Tháng');
    expect(screen.queryByRole('combobox', { name: /Mức gom của Lịch hẹn kế tiếp/ })).toBeNull();
  });
});

describe('Kanban, Lịch không gom theo Group By (Ra soát 00:16 20/12)', () => {
  const screenOf = (view: 'list' | 'kanban' | 'calendar') => (
    <ListScreen<never>
      config={{ ...configOf(3), views: ['list', 'kanban', 'calendar'] }}
      state={{ ...BLANK, search: 'Lan', group: ['owner', 'stage'] }}
      onStateChange={() => undefined}
      view={view}
      onViewChange={() => undefined}
      rows={[]}
      rowKey={() => ''}
      rowLabel={() => ''}
      groupTree={[]}
      kanban={<p>Cột theo Stage</p>}
      calendar={<p>Lịch tuần</p>}
    />
  );
  const chip = () => screen.queryByRole('button', { name: /Bỏ điều kiện: Group By/ });
  const note = () => screen.queryByText('Group By chỉ áp cho danh sách');

  it.each(['kanban', 'calendar'] as const)(
    'kiểu %s ẩn chip Group By và ghi dòng nhắc, chip khác giữ; về Danh sách chip hiện lại',
    (view) => {
      const { rerender } = render(screenOf(view));
      expect(chip()).toBeNull();
      expect(note()).toBeTruthy();
      expect(screen.getByRole('button', { name: /Bỏ điều kiện: Tìm/ })).toBeTruthy();
      rerender(screenOf('list'));
      expect(chip()).toBeTruthy();
      expect(note()).toBeNull();
    },
  );
});

describe('Dòng nhóm trong bảng theo khuôn K1_nhom_bang', () => {
  it('chỉ cấp 1 nền be, chữ đậm; cấp 2 nền trắng, chữ thường; dòng nào cũng có đường kẻ', () => {
    render(
      <Table<{ id: string }>
        caption="Thử"
        columns={[{ key: 'id', header: 'Mã', cell: (r) => r.id }]}
        rows={[]}
        rowKey={(r) => r.id}
        rowLabel={(r) => r.id}
        empty={null}
        groups={[
          {
            key: 'a',
            label: 'Nhóm A',
            count: 1,
            rows: [],
            children: [{ key: 'a/b', label: 'Nhóm B', count: 1, rows: [], children: [] }],
          },
        ]}
      />,
    );
    const button = (name: RegExp) =>
      within(screen.getByRole('table')).getByRole('button', { name });
    const top = button(/Nhóm A/);
    const sub = button(/Nhóm B/);
    expect(top.className).toContain('font-semibold');
    expect(sub.className).not.toContain('font-semibold');
    expect(top.closest('tr')?.className).toContain('bg-canvas');
    expect(sub.closest('tr')?.className).not.toContain('bg-canvas');
    for (const b of [top, sub]) expect(b.closest('tr')?.className).toContain('border-b');
  });
});

// Soi UX TS dòng 12: Kanban có hai kiểu phân trang cùng lúc («1–30 / 182 ‹ ›» và «Xem thêm» từng cột).
describe('Kanban: thanh trên chỉ đếm thẻ đang hiện, không có mũi tên trang', () => {
  const screenOf = (view: 'list' | 'kanban', cards = true) => (
    <ListScreen<never>
      config={{ ...configOf(3), views: ['list', 'kanban'] }}
      state={BLANK}
      onStateChange={() => undefined}
      view={view}
      onViewChange={() => undefined}
      rows={[]}
      rowKey={() => ''}
      rowLabel={() => ''}
      kanban={<p>Cột theo Stage</p>}
      pager={cards ? { from: 1, to: 30, total: 182, cards: true } : { from: 1, to: 50, total: 182 }}
    />
  );
  it('Kanban: «Đang hiện 30 / 182 thẻ», không có nút Trang sau; Danh sách vẫn có', () => {
    const { rerender } = render(screenOf('kanban'));
    expect(screen.getByText('Đang hiện 30 / 182 thẻ')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Trang sau' })).toBeNull();
    rerender(screenOf('list'));
    expect(screen.getAllByRole('button', { name: 'Trang sau' }).length).toBeGreaterThan(0);
  });
  // Thư Chat 02:50 (#1709): Kanban Ticket, Tái tục truyền số trang danh sách; số đó sai với bảng nên không hiện.
  it('Kanban mà màn không truyền số đếm thẻ: không hiện số trang danh sách', () => {
    render(screenOf('kanban', false));
    expect(screen.queryByText(/Đang hiện/)).toBeNull();
    expect(screen.queryByText('1–50 / 182')).toBeNull();
  });
});

// Soi UX TS dòng 6 (kiểm staging 23/12): bật Group By thì màn bỏ phân trang, ô đếm mất và các nút trượt phải.
describe('Group By ở máy chủ: ô đếm giữ chỗ', () => {
  it('không truyền pager mà có cây nhóm: hiện «186 · 3 nhóm», mũi tên ẩn không bấm được', () => {
    const tree = [
      { key: 'C1', label: 'C1', count: 12, children: [], rows: [] },
      { key: 'C2', label: 'C2', count: 1, children: [], rows: [] },
      { key: 'C4', label: 'C4', count: 173, children: [], rows: [] },
    ];
    render(
      <ListScreen<never>
        config={configOf(3)}
        state={{ ...BLANK, group: ['a'] }}
        onStateChange={() => undefined}
        view="list"
        onViewChange={() => undefined}
        rows={[]}
        rowKey={() => ''}
        rowLabel={() => ''}
        groupTree={tree}
      />,
    );
    expect(screen.getByText('186 · 3 nhóm')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Trang sau' })).toBeNull();
  });
  // Chat 17:45 24/12: Gói bán, Phiếu chi vẫn truyền pager khi nhóm; ô đếm ghi «1–0 / 79».
  it('đang nhóm mà màn vẫn truyền pager: ô đếm theo nhóm, không «1–0 / 79»', () => {
    const tree = [
      { key: 'C1', label: 'C1', count: 70, children: [], rows: [] },
      { key: 'C2', label: 'C2', count: 9, children: [], rows: [] },
    ];
    render(
      <ListScreen<never>
        config={configOf(3)}
        state={{ ...BLANK, group: ['a'] }}
        onStateChange={() => undefined}
        view="list"
        onViewChange={() => undefined}
        rows={[]}
        rowKey={() => ''}
        rowLabel={() => ''}
        groupTree={tree}
        pager={{ from: 1, to: 0, total: 79, onNext: () => undefined }}
      />,
    );
    expect(screen.getByText('79 · 2 nhóm')).toBeTruthy();
    expect(screen.queryByText('1–0 / 79')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Trang sau' })).toBeNull();
  });
});
