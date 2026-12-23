// Mở «Học bù» hay «Bổ trợ» từ nút «Tạo yêu cầu» (Soi UX 2, SOI2_YC01_menu_mo) thì chưa có lớp: chọn lớp trước (lớp đã duyệt, cùng ô chọn
// có tìm như biểu mẫu củng cố BUOI-08, Soi UX dòng 83, 125), rồi biểu mẫu của lớp đó mở như khi vào từ hồ sơ lớp (?lop=). Chọn xong không đổi lớp.
import { useSearchParams } from 'react-router';
import { ClassCombobox } from './RequestFields';
import { RequestStage } from './RequestStage';

export function RequestClassPicker({ title, hint }: { title: string; hint: string }) {
  const [params, setParams] = useSearchParams();
  return (
    <div className="flex max-w-3xl flex-col gap-4">
      <RequestStage />
      <h1 className="text-h2">{title}</h1>
      <p className="text-body text-fg-muted">{hint}</p>
      <ClassCombobox
        value=""
        onChange={(id) => {
          if (!id) return;
          const next = new URLSearchParams(params);
          next.set('lop', id);
          setParams(next, { replace: true });
        }}
      />
    </div>
  );
}
