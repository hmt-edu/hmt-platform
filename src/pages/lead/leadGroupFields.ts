// Trường Group By chung của Lead và Cơ hội (mig 890): 14 trường nhóm thẳng + 2 trường ngày có mức gom.
// Máy chủ đếm và gom nhóm (lead_group_counts, opportunity_group_counts) nên `value` chỉ để khuôn chung biết khoá của dòng.
// Cấm nhóm theo tên phụ huynh, SĐT phụ huynh, tên học sinh (HMT_GROUP_BY_TRUONG_CAM): các trường đó không có ở đây.
import type { GroupField } from '../../list/types';

/** Phần của dòng Lead/Cơ hội mà trường nhóm đọc (hai kiểu dòng có chung các cột này). */
type GroupRow = {
  stage_code: string;
  substage_code: string | null;
  source_type_code: string;
  source_code: string;
  channel_code: string | null;
  study_mode_code: string | null;
  campaign_id: string | null;
  owner_id: string;
  supporter_id: string | null;
  branch_code: string;
  record_status: string;
  student_birth_year: number | null;
};

export function leadOppGroupFields<Row extends GroupRow>(): GroupField<Row>[] {
  return [
    { key: 'stage', label: 'Stage', value: (r) => r.stage_code },
    { key: 'substage', label: 'Sub-stage', value: (r) => r.substage_code ?? '' },
    { key: 'source_type', label: 'Source', value: (r) => r.source_type_code },
    { key: 'source', label: 'Channel', value: (r) => r.source_code },
    { key: 'channel', label: 'Medium', value: (r) => r.channel_code ?? '' },
    { key: 'study_mode', label: 'Hình thức học', value: (r) => r.study_mode_code ?? '' },
    { key: 'campaign', label: 'Campaign', value: (r) => r.campaign_id ?? '' },
    { key: 'owner', label: 'Sale phụ trách', value: (r) => r.owner_id },
    { key: 'supporter', label: 'Sale hỗ trợ', value: (r) => r.supporter_id ?? '' },
    { key: 'branch', label: 'Cơ sở', value: (r) => r.branch_code },
    { key: 'record_status', label: 'Trạng thái bản ghi', value: (r) => r.record_status },
    { key: 'school', label: 'Trường', value: () => '' },
    {
      key: 'student_birth_year',
      label: 'Năm sinh học sinh',
      value: (r) => (r.student_birth_year === null ? '' : String(r.student_birth_year)),
    },
    { key: 'need', label: 'Nhu cầu', value: () => '' },
    { key: 'created_at', label: 'Ngày tạo', dateLevel: true, value: () => '' },
    { key: 'next_appointment_at', label: 'Lịch hẹn kế tiếp', dateLevel: true, value: () => '' },
  ];
}
