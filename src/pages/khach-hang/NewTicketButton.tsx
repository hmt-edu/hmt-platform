// Nút «Tạo ticket» ở khối «Ghi chú & hoạt động» của hồ sơ phụ huynh, học sinh (khung a8d7; anh chốt 30/11, D-30-09). Mở màn tạo ticket điền sẵn phụ huynh.
// Không có quyền tạo ticket thì không hiện; máy chủ vẫn kiểm quyền.
import { useNavigate } from 'react-router';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { newTicketForParentPath } from './custFilters';

export function NewTicketButton({ parent }: { parent: { id: string; code: string } }) {
  const access = useAccess();
  const navigate = useNavigate();
  if (!access.can('TICKET', 'TAO')) return null;
  return (
    <Button
      icon="file"
      onClick={() => void navigate(newTicketForParentPath(parent.id, parent.code))}
    >
      Tạo ticket
    </Button>
  );
}
