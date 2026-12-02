import React from "react";
import type { AlertKind } from "./types";

interface StatusIconProps {
  kind: AlertKind;
  size?: number;
  drawn: boolean;
}

export const StatusIcon: React.FC<StatusIconProps> = ({ kind, size = 22, drawn }) => {
  const strokeClass = drawn ? "ox-icon-draw ox-icon-drawn" : "ox-icon-draw";

  if (kind === "success") {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={2.5}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        className="ox-status-svg"
      >
        <path d="M5 13l4 4L19 7" className={strokeClass} />
      </svg>
    );
  }

  if (kind === "danger") {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={2.5}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        className="ox-status-svg"
      >
        <path d="M7 7l10 10" className={strokeClass} />
        <path d="M17 7L7 17" className={`${strokeClass} ox-icon-draw-delay`} />
      </svg>
    );
  }

  if (kind === "warn") {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={2.5}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        className="ox-status-svg"
      >
        <path d="M12 7v6.5" className={strokeClass} />
        <circle cx="12" cy="17.2" r="1.25" fill="currentColor" stroke="none" />
      </svg>
    );
  }

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={2.5}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      className="ox-status-svg"
    >
      <circle cx="12" cy="7.2" r="1.25" fill="currentColor" stroke="none" />
      <path d="M12 11v6.5" className={strokeClass} />
    </svg>
  );
};

export const CloseIcon: React.FC<{ size?: number }> = ({ size = 15 }) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    strokeWidth={2.25}
    strokeLinecap="round"
    strokeLinejoin="round"
    aria-hidden="true"
  >
    <path d="M18 6L6 18M6 6l12 12" />
  </svg>
);
