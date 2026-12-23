import { createContext } from 'react';

/** Mở ngăn menu của điện thoại (nơi có ô «Cơ sở đang xem»); khung CRM cung cấp. */
export const OpenMenuContext = createContext<() => void>(() => {});
