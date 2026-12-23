// Một hook cho cột phải và cảnh báo trùng giờ của biểu mẫu tạo yêu cầu buổi (Soi UX 2, mig 1056): cùng khoá truy vấn, một lần gọi.
import { toIsoDate } from '../../lib/dateText';
import { plannerMonth, plannerTime } from './plannerLogic';
import { useRequestPlanner } from './useRequestData';

export type PlannerInput = {
  classId: string;
  teacherId: string;
  date: string;
  start: string;
  end: string;
};

export function usePlanner(input: PlannerInput) {
  const time = plannerTime(input.date, input.start, input.end);
  return useRequestPlanner({
    classId: input.classId,
    month: plannerMonth(input.date, toIsoDate(new Date())),
    teacherId: input.teacherId === '' ? null : input.teacherId,
    ...time,
  });
}
