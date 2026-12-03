import React, { useCallback, useEffect, useRef, useState } from "react";
import { CloseIcon, StatusIcon } from "./Icons";
import type { ActiveModalState } from "./types";

interface OxAlertModalProps {
  modal: ActiveModalState;
  onExited: (id: number, confirmed: boolean) => void;
  registerDismiss: (fn: (confirmed: boolean) => void) => void;
}

type Phase = "enter" | "in" | "out";

export const OxAlertModal: React.FC<OxAlertModalProps> = ({
  modal,
  onExited,
  registerDismiss,
}) => {
  const [phase, setPhase] = useState<Phase>("enter");
  const confirmBtnRef = useRef<HTMLButtonElement | null>(null);
  const closingRef = useRef(false);
  const exitTimerRef = useRef<number | null>(null);

  const dismiss = useCallback(
    (confirmed: boolean) => {
      if (closingRef.current) return;
      closingRef.current = true;
      setPhase("out");
      exitTimerRef.current = window.setTimeout(() => {
        onExited(modal.id, confirmed);
      }, 210);
    },
    [modal.id, onExited]
  );

  useEffect(() => {
    registerDismiss(dismiss);
  }, [dismiss, registerDismiss]);

  // Double-rAF for guaranteed smooth IN transition
  useEffect(() => {
    let raf1 = 0;
    let raf2 = 0;
    raf1 = window.requestAnimationFrame(() => {
      raf2 = window.requestAnimationFrame(() => {
        if (!closingRef.current) {
          setPhase("in");
          if (confirmBtnRef.current) {
            try {
              confirmBtnRef.current.focus({ preventScroll: true });
            } catch {
              // ignore
            }
          }
        }
      });
    });
    return () => {
      window.cancelAnimationFrame(raf1);
      window.cancelAnimationFrame(raf2);
    };
  }, [modal.id]);

  // Optional auto-close timer
  useEffect(() => {
    if (!modal.timer || modal.timer <= 0) return;
    const t = window.setTimeout(() => dismiss(true), modal.timer);
    return () => window.clearTimeout(t);
  }, [modal.timer, dismiss]);

  // Cleanup exit timeout on unmount
  useEffect(() => {
    return () => {
      if (exitTimerRef.current !== null) {
        window.clearTimeout(exitTimerRef.current);
      }
    };
  }, []);

  // Keyboard shortcuts (Escape cancels, Enter confirms)
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        dismiss(false);
      } else if (e.key === "Enter") {
        const tag = (document.activeElement?.tagName || "").toUpperCase();
        if (tag !== "BUTTON") {
          e.preventDefault();
          dismiss(true);
        }
      }
    };
    document.addEventListener("keydown", onKeyDown, true);
    return () => document.removeEventListener("keydown", onKeyDown, true);
  }, [dismiss]);

  const isDanger = modal.type === "danger";

  return (
    <div
      className="ox-swal-backdrop"
      data-phase={phase}
      data-type={modal.type}
      role="dialog"
      aria-modal="true"
      aria-labelledby="ox-swal-title-id"
      onClick={(e) => {
        if (e.target === e.currentTarget && modal.allowOutsideClick) {
          dismiss(false);
        }
      }}
    >
      <div className="ox-swal-box" data-type={modal.type}>
        <div className={`ox-swal-bar ox-swal-bar-${modal.type}`} />
        <button
          type="button"
          className="ox-swal-close"
          aria-label="Close"
          onClick={() => dismiss(false)}
        >
          <CloseIcon size={15} />
        </button>

        <div className="ox-swal-head">
          <div className={`ox-swal-ring ox-swal-ring-${modal.type}`}>
            <StatusIcon kind={modal.type} size={23} drawn={phase === "in"} />
          </div>
          <div className="ox-swal-copy">
            <h3 id="ox-swal-title-id" className="ox-swal-title">
              {modal.title}
            </h3>
            {modal.text ? <p className="ox-swal-text">{modal.text}</p> : null}
          </div>
        </div>

        <div className="ox-swal-actions">
          {modal.showCancel ? (
            <button
              type="button"
              className="ox-swal-btn ox-swal-btn-cancel"
              onClick={() => dismiss(false)}
            >
              {modal.cancelText}
            </button>
          ) : null}
          <button
            ref={confirmBtnRef}
            type="button"
            className={`ox-swal-btn ox-swal-btn-confirm ox-swal-btn-${modal.type}`}
            onClick={() => dismiss(true)}
          >
            {modal.confirmText}
          </button>
        </div>
      </div>
    </div>
  );
};
