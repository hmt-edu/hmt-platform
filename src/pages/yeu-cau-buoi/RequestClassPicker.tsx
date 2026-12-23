// Mở «Học bù» hay «Bổ trợ» từ nút «Tạo yêu cầu» (Soi UX 2, SOI2_YC01_menu_mo) thì chưa có lớp: chọn lớp trước (lớp đã duyệt, cùng cách
// tìm như biểu mẫu củng cố BUOI-08), rồi biểu mẫu của lớp đó mở như khi vào từ hồ sơ lớp (?lop=). Chọn xong không đổi lớp trong biểu mẫu.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Alert } from '../../ui/Feedback';
import { TextField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import type { ClassPage } from '../lop/classTypes';
import { RequestStage } from './RequestStage';

const CLASS_LIMIT = 100; // allow-number: trần số lớp liệt kê trong ô chọn (tối đa 100 một lần gọi, quy ước phân trang)

export function RequestClassPicker({ title, hint }: { title: string; hint: string }) {
  const supabase = useDb();
  const [params, setParams] = useSearchParams();
  const [search, setSearch] = useState('');
  const classes = useQuery({
    queryKey: ['request-classes', search],
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<ClassPage>(supabase, 'list_classes', {
        p_filters:
          search.trim() === ''
            ? { status: ['DA_DUYET'] }
            : { status: ['DA_DUYET'], search: search.trim() },
        p_sort: 'code_desc',
        p_limit: CLASS_LIMIT,
        p_offset: 0,
      }),
  });
  return (
    <div className="flex max-w-3xl flex-col gap-4">
      <RequestStage />
      <h1 className="text-h2">{title}</h1>
      <p className="text-body text-fg-muted">{hint}</p>
      {classes.isError && <Alert tone="danger">{errorOf(classes.error).message}</Alert>}
      <TextField
        label="Tìm lớp"
        value={search}
        onChange={(e) => setSearch(e.target.value)}
        help="Gõ mã lớp hoặc tên môn để thu hẹp danh sách (lớp đã duyệt, mới nhất trước)."
      />
      <OptionalSelect
        label="Lớp"
        value=""
        onChange={(v) => {
          if (!v) return;
          const next = new URLSearchParams(params);
          next.set('lop', v);
          setParams(next, { replace: true });
        }}
        options={(classes.data?.rows ?? []).map((c) => ({
          value: c.id,
          label: `${c.subject_name ?? c.subject_code} · ${c.code}`,
        }))}
        placeholder="Chọn lớp"
      />
    </div>
  );
}
