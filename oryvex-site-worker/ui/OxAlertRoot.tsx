import React, { useCallback, useEffect, useRef, useState } from "react";
import { OxAlertModal } from "./OxAlertModal";
import { OxToastStack } from "./OxToastStack";
import {
  ActiveModalState,
  AlertOptions,
  InputAlertKind,
  OxAlertAPI,
  ToastOptions,
  ToastRecord,
  normalizeAlertKind,
} from "./types";

interface ControllerBridge {
  fire: (opts?: AlertOptions) => Promise<boolean>;
  toast: (title: string, type?: InputAlertKind, opts?: ToastOptions) => { close: () => void };
  close: () => void;
}

let nextId = 1;

export const OxAlertRoot: React.FC<{ onReady: (api: OxAlertAPI) => void }> = ({ onReady }) => {
  const [modal, setModal] = useState<ActiveModalState | null>(null);
  const [toasts, setToasts] = useState<ToastRecord[]>([]);

  const activeModalRef = useRef<ActiveModalState | null>(null);
  const dismissModalRef = useRef<((confirmed: boolean) => void) | null>(null);
  const toastClosersRef = useRef<Map<number, () => void>>(new Map());

  const handleModalExited = useCallback((id: number, confirmed: boolean) => {
    setModal((prev) => {
      if (prev && prev.id === id) {
        prev.resolve(confirmed);
        activeModalRef.current = null;
        return null;
      }
      return prev;
    });
  }, []);

  const handleToastRemove = useCallback((id: number) => {
    toastClosersRef.current.delete(id);
    setToasts((prev) => prev.filter((item) => item.id !== id));
  }, []);

  const registerToastClose = useCallback((id: number, fn: () => void) => {
    toastClosersRef.current.set(id, fn);
  }, []);

  const registerModalDismiss = useCallback((fn: (confirmed: boolean) => void) => {
    dismissModalRef.current = fn;
  }, []);

  useEffect(() => {
    const bridge: ControllerBridge = {
      fire(opts?: AlertOptions): Promise<boolean> {
        if (typeof (window as unknown as { __OX_CANCEL_NAV__?: () => void }).__OX_CANCEL_NAV__ === "function") {
          (window as unknown as { __OX_CANCEL_NAV__: () => void }).__OX_CANCEL_NAV__();
        }
        document.body.classList.remove("ox-page-leaving");
        const o = opts || {};
        if (activeModalRef.current) {
          activeModalRef.current.resolve(false);
          activeModalRef.current = null;
        }
        return new Promise<boolean>((resolve) => {
          const record: ActiveModalState = {
            id: nextId++,
            type: normalizeAlertKind(o.type),
            title: o.title || "Notice",
            text: o.text || "",
            confirmText: o.confirmText || "OK",
            cancelText: o.cancelText || "Cancel",
            showCancel: Boolean(o.showCancel),
            allowOutsideClick: o.allowOutsideClick !== false,
            timer: o.timer,
            resolve,
          };
          activeModalRef.current = record;
          setModal(record);
        });
      },
      toast(title: string, type?: InputAlertKind, opts?: ToastOptions) {
        const id = nextId++;
        const kind = normalizeAlertKind(type || "info");
        const msg = String(title || "");
        const duration = opts?.duration && opts.duration > 0 ? opts.duration : 3400;
        let targetId = id;
        setToasts((prev) => {
          const idx = prev.findIndex((item) => item.type === kind && item.title === msg);
          if (idx >= 0) {
            targetId = prev[idx].id;
            const copy = prev.slice();
            copy[idx] = { ...copy[idx], duration, rev: (copy[idx].rev || 0) + 1 };
            return copy;
          }
          const rec: ToastRecord = { id, type: kind, title: msg, duration, rev: 0 };
          const next = [...prev, rec];
          return next.length > 3 ? next.slice(-3) : next;
        });
        return {
          close: () => {
            const closer = toastClosersRef.current.get(targetId);
            if (closer) closer();
            else handleToastRemove(targetId);
          },
        };
      },
      close() {
        if (dismissModalRef.current) {
          dismissModalRef.current(false);
        }
      },
    };

    const api: OxAlertAPI = {
      fire: bridge.fire,
      confirm: (opts?: AlertOptions) => bridge.fire({ showCancel: true, ...(opts || {}) }),
      toast: bridge.toast,
      close: bridge.close,
    };

    onReady(api);
  }, [handleToastRemove, onReady]);

  return (
    <>
      {modal ? (
        <OxAlertModal
          key={modal.id}
          modal={modal}
          onExited={handleModalExited}
          registerDismiss={registerModalDismiss}
        />
      ) : null}
      <OxToastStack
        toasts={toasts}
        onRemove={handleToastRemove}
        registerClose={registerToastClose}
      />
    </>
  );
};
