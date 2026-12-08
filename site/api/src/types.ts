export interface Env {
  ASSETS?: { fetch(request: Request): Promise<Response> };
  DB?: D1Database;
  SNAPSHOTS?: { put(key: string, value: string, opts?: Record<string, unknown>): Promise<unknown> };
  GITHUB_TOKEN?: string;
  GITHUB_REPO?: string;
  GITHUB_BRANCH?: string;
  SITE_DOMAIN?: string;
  ADMIN_DOMAIN?: string;
  ADMIN_PASSWORD?: string;
  SESSION_SECRET?: string;
  DOWNLOAD_SIGNING_SECRET?: string;
}

export interface D1PreparedStatement {
  bind(...values: unknown[]): D1PreparedStatement;
  all<T = Record<string, unknown>>(): Promise<{ results?: T[] }>;
  first<T = Record<string, unknown>>(): Promise<T | null>;
  run(): Promise<unknown>;
}

export interface D1Database {
  prepare(query: string): D1PreparedStatement;
  batch(statements: D1PreparedStatement[]): Promise<unknown[]>;
}

export type NoticeType = 'info' | 'success' | 'warn' | 'error';

export interface NoticeItem {
  id: string;
  dbId?: number;
  type: NoticeType;
  title: string;
  body: string;
  enabled?: number;
  created_at?: number;
}

export interface FaqItem {
  id: number;
  question: string;
  answer: string;
  sort_order: number;
  enabled?: number;
}

export interface ReleaseAsset {
  id: number;
  name: string;
  size: number;
  contentType?: string;
  downloadUrl: string;
}

export interface ReleaseInfo {
  ok: boolean;
  tag: string;
  name?: string;
  publishedAt: string;
  assets: ReleaseAsset[];
}

export interface BypassService {
  id?: number;
  route?: string;
  name: string;
  description: string;
  sort_order?: number;
  enabled?: number;
}

export interface ChangelogItem {
  prefix: '+' | '*' | '-';
  text: string;
}

export interface ChangelogEntry {
  version: string;
  date: string;
  title: string;
  items: ChangelogItem[];
}

export interface OxAlertOptions {
  type?: 'success' | 'warn' | 'danger' | 'info';
  title: string;
  text?: string;
  confirmText?: string;
  cancelText?: string;
  showCancel?: boolean;
}
