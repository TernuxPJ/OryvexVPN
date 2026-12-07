export type AlertKind = "success" | "warn" | "danger" | "info";
export type InputAlertKind = AlertKind | "warning" | "error";

export interface AlertOptions {
  type?: InputAlertKind;
  title?: string;
  text?: string;
  confirmText?: string;
  cancelText?: string;
  showCancel?: boolean;
  allowOutsideClick?: boolean;
  timer?: number;
}

export interface ToastOptions {
  duration?: number;
}

export interface ActiveModalState {
  id: number;
  type: AlertKind;
  title: string;
  text: string;
  confirmText: string;
  cancelText: string;
  showCancel: boolean;
  allowOutsideClick: boolean;
  timer?: number;
  resolve: (confirmed: boolean) => void;
}

export interface ToastRecord {
  id: number;
  type: AlertKind;
  title: string;
  duration: number;
  rev?: number;
}

export interface OxAlertAPI {
  fire: (opts?: AlertOptions) => Promise<boolean>;
  confirm: (opts?: AlertOptions) => Promise<boolean>;
  toast: (title: string, type?: InputAlertKind, opts?: ToastOptions) => { close: () => void };
  close: () => void;
}

export function normalizeAlertKind(kind?: InputAlertKind): AlertKind {
  if (kind === "error" || kind === "danger") return "danger";
  if (kind === "warning" || kind === "warn") return "warn";
  if (kind === "success") return "success";
  return "info";
}

declare global {
  interface Window {
    OxAlert?: OxAlertAPI;
    __OX_REACT_TSX_READY__?: boolean;
  }
}
