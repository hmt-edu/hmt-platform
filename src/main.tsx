import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { QueryClientProvider } from '@tanstack/react-query';
import { RouterProvider } from 'react-router/dom';
import { router } from './app/router';
import { AuthProvider } from './lib/auth/AuthProvider';
import { queryClient } from './lib/query';
import { ToastProvider } from './ui/Toast';
import './index.css';

// Đổi đường dẫn (rời màn) thì tắt toast có nút Hoàn tác (ToastProvider).
function subscribeNavigation(onChange: () => void): () => void {
  let last = router.state.location.pathname;
  return router.subscribe((state) => {
    if (state.location.pathname === last) return;
    last = state.location.pathname;
    onChange();
  });
}

const rootElement = document.getElementById('root');
if (!rootElement) {
  throw new Error('Không tìm thấy phần tử #root');
}

createRoot(rootElement).render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <ToastProvider subscribeNavigation={subscribeNavigation}>
          <RouterProvider router={router} />
        </ToastProvider>
      </AuthProvider>
    </QueryClientProvider>
  </StrictMode>,
);
