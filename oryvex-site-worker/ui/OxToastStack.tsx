import React, { useCallback, useEffect, useRef, useState } from "react";
import { CloseIcon, StatusIcon } from "./Icons";
import type { ToastRecord } from "./types";

interface ToastItemProps {
  toast: ToastRecord;
  onRemove: (id: number) => void;
  registerClose: (id: number, fn: () => void) => void;
}

type Phase = "enter" | "in" | "out";

const ToastItem: React.FC<ToastItemProps> = ({ toast, onRemove, registerClose }) => {
  const [phase, setPhase] = useState<Phase>("enter");
  const closedRef = useRef(false);
  const remainingRef = useRef(toast.duration);
  const startedAtRef = useRef(0);
  const timerRef = useRef<number | null>(null);
  const exitTimerRef = useRef<number | null>(null);
  const progRef = useRef<HTMLDivElement | null>(null);

  const dismiss = useCallback(() => {
    if (closedRef.current) return;
    closedRef.current = true;
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    setPhase("out");
    exitTimerRef.current = window.setTimeout(() => {
      onRemove(toast.id);
    }, 220);
  }, [onRemove, toast.id]);

  useEffect(() => {
    registerClose(toast.id, dismiss);
  }, [dismiss, registerClose, toast.id]);

  const startCountdown = useCallback(() => {
    if (closedRef.current) return;
    startedAtRef.current = Date.now();
    timerRef.current = window.setTimeout(dismiss, remainingRef.current);
    const bar = progRef.current;
    if (bar) {
      bar.style.transition = `transform ${remainingRef.current}ms linear`;
      bar.style.transform = "scaleX(0)";
    }
  }, [dismiss]);

  const pauseCountdown = useCallback(() => {
    if (closedRef.current || timerRef.current === null) return;
    window.clearTimeout(timerRef.current);
    timerRef.current = null;
    const elapsed = Date.now() - startedAtRef.current;
    remainingRef.current = Math.max(250, remainingRef.current - elapsed);
    const bar = progRef.current;
    if (bar) {
      const ratio = Math.max(0, Math.min(1, remainingRef.current / toast.duration));
      bar.style.transition = "none";
      bar.style.transform = `scaleX(${ratio})`;
    }
  }, [toast.duration]);

  // Reset countdown when duplicate toast is refreshed
  useEffect(() => {
    if (!toast.rev || closedRef.current) return;
    if (timerRef.current !== null) {
      window.clearTimeout(timerRef.current);
      timerRef.current = null;
    }
    remainingRef.current = toast.duration;
    const bar = progRef.current;
    if (bar) {
      bar.style.transition = "none";
      bar.style.transform = "scaleX(1)";
      void bar.offsetWidth;
    }
    startCountdown();
  }, [toast.rev, toast.duration, startCountdown]);

  // Smooth IN animation on double-rAF
  useEffect(() => {
    let raf1 = 0;
    let raf2 = 0;
    raf1 = window.requestAnimationFrame(() => {
      raf2 = window.requestAnimationFrame(() => {
        if (!closedRef.current) {
          setPhase("in");
          startCountdown();
        }
      });
    });
    return () => {
      window.cancelAnimationFrame(raf1);
      window.cancelAnimationFrame(raf2);
      if (timerRef.current !== null) window.clearTimeout(timerRef.current);
      if (exitTimerRef.current !== null) window.clearTimeout(exitTimerRef.current);
    };
  }, [startCountdown]);

  return (
    <div className="ox-toast-wrap" data-phase={phase}>
      <div className="ox-toast-clip">
        <div
          className={`ox-toast-item ox-toast-${toast.type}`}
          data-phase={phase}
          role="status"
          onMouseEnter={pauseCountdown}
          onMouseLeave={startCountdown}
        >
          <span className={`ox-toast-icon ox-toast-icon-${toast.type}`}>
            <StatusIcon kind={toast.type} size={15} drawn={phase === "in"} />
          </span>
          <span className="ox-toast-msg">{toast.title}</span>
          <button
            type="button"
            className="ox-toast-x"
            aria-label="Dismiss"
            onClick={dismiss}
          >
            <CloseIcon size={14} />
          </button>
          <div className="ox-toast-prog-track">
            <div
              ref={progRef}
              className={`ox-toast-prog-fill ox-toast-prog-${toast.type}`}
            />
          </div>
        </div>
      </div>
    </div>
  );
};

interface OxToastStackProps {
  toasts: ToastRecord[];
  onRemove: (id: number) => void;
  registerClose: (id: number, fn: () => void) => void;
}

export const OxToastStack: React.FC<OxToastStackProps> = ({
  toasts,
  onRemove,
  registerClose,
}) => {
  return (
    <div
      id="ox-toast-root"
      className="ox-toast-stack"
      aria-live="polite"
      aria-atomic="false"
    >
      {toasts.map((t) => (
        <ToastItem
          key={t.id}
          toast={t}
          onRemove={onRemove}
          registerClose={registerClose}
        />
      ))}
    </div>
  );
};
