import { describe, expect, it } from 'vitest';
import { routeSentence, type TaskRoute } from './routeNote';

const route = (steps: TaskRoute['steps']): TaskRoute => ({ task_type: 'DUNG_HOC', steps });

describe('Câu đường duyệt trong hộp thoại tạo phiếu', () => {
  it('hai cấp có tên: ghi tên, vai, cơ sở rồi «bạn bấm Thực hiện»', () => {
    expect(
      routeSentence(
        route([
          { level: 1, role: 'QUAN_LY_CO_SO', branch_name: 'Cơ sở A', approver: 'Chị Lan' },
          { level: 2, role: 'KE_TOAN', branch_name: null, approver: 'Anh Minh' },
        ]),
      ),
    ).toBe(
      'Sau khi gửi: ① Chị Lan (Trưởng cơ sở Cơ sở A) → ② Anh Minh (Kế toán (toàn công ty)) → bạn bấm Thực hiện.',
    );
  });
  it('một cấp thì không có phần ②', () => {
    const text = routeSentence(
      route([{ level: 1, role: 'QUAN_LY_CO_SO', branch_name: 'Cơ sở A', approver: 'Chị Lan' }]),
    );
    expect(text).toBe('Sau khi gửi: ① Chị Lan (Trưởng cơ sở Cơ sở A) → bạn bấm Thực hiện.');
    expect(text).not.toContain('②');
  });
  it('chưa gán người duyệt: chỉ ghi vai, không ghi tên', () => {
    expect(
      routeSentence(
        route([
          { level: 1, role: 'QUAN_LY_CO_SO', branch_name: 'Cơ sở A', approver: null },
          { level: 2, role: 'KE_TOAN', branch_name: null, approver: null },
        ]),
      ),
    ).toBe('Sau khi gửi: ① Trưởng cơ sở Cơ sở A → ② Kế toán (toàn công ty) → bạn bấm Thực hiện.');
  });
  it('Chuyển cơ sở: cấp hai là quản lý cơ sở đến, ghi đúng tên cơ sở đến', () => {
    expect(
      routeSentence(
        route([
          { level: 1, role: 'QUAN_LY_CO_SO', branch_name: 'Cơ sở A', approver: null },
          { level: 2, role: 'QUAN_LY_CO_SO_DICH', branch_name: 'Cơ sở B', approver: 'Chị Hoa' },
        ]),
      ),
    ).toBe(
      'Sau khi gửi: ① Trưởng cơ sở Cơ sở A → ② Chị Hoa (Trưởng cơ sở Cơ sở B) → bạn bấm Thực hiện.',
    );
  });
  it('không có đường duyệt (nhóm con không dùng phiếu, hoặc chưa tải xong): không hiện câu nào', () => {
    expect(routeSentence(null)).toBe('');
    expect(routeSentence(undefined)).toBe('');
    expect(routeSentence(route([]))).toBe('');
  });

  it('người tạo không có quyền Thực hiện phiếu (Chat 19:45 25/12): câu nói người có quyền ở cơ sở bấm', () => {
    const route: TaskRoute = {
      task_type: 'BAO_LUU',
      steps: [{ level: 1, role: 'QUAN_LY_CO_SO', branch_name: 'Cơ sở A', approver: null }],
    };
    expect(routeSentence(route, true)).toBe(
      'Sau khi gửi: ① Trưởng cơ sở Cơ sở A → bạn bấm Thực hiện.',
    );
    expect(routeSentence(route, false)).toBe(
      'Sau khi gửi: ① Trưởng cơ sở Cơ sở A → người có quyền Thực hiện phiếu ở cơ sở bấm Thực hiện.',
    );
  });
});
