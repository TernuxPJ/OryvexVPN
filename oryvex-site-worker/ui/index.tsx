import React from "react";
import { createRoot } from "react-dom/client";
import { OxAlertRoot } from "./OxAlertRoot";
import type { AlertOptions, InputAlertKind, OxAlertAPI, ToastOptions } from "./types";

let liveApi: OxAlertAPI | null = null;
const pendingQueue: Array<(api: OxAlertAPI) => void> = [];

function dispatchWhenReady(fn: (api: OxAlertAPI) => void) {
  if (liveApi) fn(liveApi);
  else pendingQueue.push(fn);
}

const publicApi: OxAlertAPI = {
  fire(opts?: AlertOptions) {
    return new Promise<boolean>((resolve) => {
      dispatchWhenReady((api) => {
        api.fire(opts).then(resolve);
      });
    });
  },
  confirm(opts?: AlertOptions) {
    return new Promise<boolean>((resolve) => {
      dispatchWhenReady((api) => {
        api.confirm(opts).then(resolve);
      });
    });
  },
  toast(title: string, type?: InputAlertKind, opts?: ToastOptions) {
    let closer: (() => void) | null = null;
    dispatchWhenReady((api) => {
      const handle = api.toast(title, type, opts);
      closer = handle.close;
    });
    return {
      close: () => {
        if (closer) closer();
      },
    };
  },
  close() {
    dispatchWhenReady((api) => api.close());
  },
};

window.OxAlert = publicApi;
window.__OX_REACT_TSX_READY__ = true;

function mountOxAlertReact() {
  let host = document.getElementById("ox-react-alert-root");
  if (!host) {
    host = document.createElement("div");
    host.id = "ox-react-alert-root";
    document.body.appendChild(host);
  }
  const root = createRoot(host);
  root.render(
    <React.StrictMode>
      <OxAlertRoot
        onReady={(api) => {
          liveApi = api;
          while (pendingQueue.length > 0) {
            const fn = pendingQueue.shift();
            if (fn) fn(api);
          }
        }}
      />
    </React.StrictMode>
  );
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", mountOxAlertReact, { once: true });
} else {
  mountOxAlertReact();
}
