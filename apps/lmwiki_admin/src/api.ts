const base = import.meta.env.VITE_API_BASE ?? '';
const TOKEN_KEY = 'lmwiki_admin_token';

export function getToken(): string {
  return sessionStorage.getItem(TOKEN_KEY) ?? '';
}

export function setToken(value: string): void {
  sessionStorage.setItem(TOKEN_KEY, value);
}

export function clearToken(): void {
  sessionStorage.removeItem(TOKEN_KEY);
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const headers = new Headers(init.headers);
  headers.set('Content-Type', 'application/json');
  const token = getToken();
  if (token) headers.set('Authorization', `Bearer ${token}`);
  const response = await fetch(`${base}${path}`, { ...init, headers });
  if (!response.ok) {
    const text = await response.text();
    throw new Error(`${response.status} ${text}`);
  }
  return (await response.json()) as T;
}

export type BannerTarget = 'article' | 'forum' | 'notice' | 'external';
export type AnnouncementKind = 'notice' | 'maintenance' | 'urgent' | 'update';
export type AnnouncementFrequency = 'once' | 'daily' | 'launch' | 'always';

export interface Banner {
  id: number;
  title: string;
  image_url: string;
  target_type: BannerTarget;
  target?: string | null;
  sort: number;
  enabled: boolean;
  starts_at?: string | null;
  ends_at?: string | null;
}

export interface Announcement {
  id: number;
  title: string;
  body: string;
  kind: AnnouncementKind;
  enabled: boolean;
  starts_at?: string | null;
  ends_at?: string | null;
  frequency: AnnouncementFrequency;
  min_version?: string | null;
  max_version?: string | null;
}

export interface Stats {
  dau: number;
  wau: number;
  mau: number;
  total_installations: number;
  new_installs: number;
  versions: { version: string; count: number }[];
  requests: { day: string; count: number }[];
  daily: { day: string; devices: number; opens: number; logins: number }[];
  logins: {
    username: string;
    events: number;
    days: number;
    first_seen: string;
    last_seen: string;
  }[];
  articles: {
    slug: string;
    opens: number;
    devices: number;
    last_open: string;
  }[];
  totals: { devices: number; opens: number; logins: number };
}

export const api = {
  stats: () => request<Stats>('/api/v1/admin/stats?days=30'),
  banners: {
    list: () => request<Banner[]>('/api/v1/admin/banners'),
    create: (body: Omit<Banner, 'id'>) =>
      request<Banner>('/api/v1/admin/banners', {
        method: 'POST',
        body: JSON.stringify(body),
      }),
    update: (id: number, body: Omit<Banner, 'id'>) =>
      request<Banner>(`/api/v1/admin/banners/${id}`, {
        method: 'PATCH',
        body: JSON.stringify(body),
      }),
    remove: (id: number) =>
      request<{ status: string }>(`/api/v1/admin/banners/${id}`, {
        method: 'DELETE',
      }),
  },
  announcements: {
    list: () => request<Announcement[]>('/api/v1/admin/announcements'),
    create: (body: Omit<Announcement, 'id'>) =>
      request<Announcement>('/api/v1/admin/announcements', {
        method: 'POST',
        body: JSON.stringify(body),
      }),
    update: (id: number, body: Omit<Announcement, 'id'>) =>
      request<Announcement>(`/api/v1/admin/announcements/${id}`, {
        method: 'PATCH',
        body: JSON.stringify(body),
      }),
    remove: (id: number) =>
      request<{ status: string }>(`/api/v1/admin/announcements/${id}`, {
        method: 'DELETE',
      }),
  },
  remoteConfig: {
    get: () => request<Record<string, unknown>>('/api/v1/admin/config'),
    save: (values: Record<string, unknown>) =>
      request<Record<string, unknown>>('/api/v1/admin/config', {
        method: 'PUT',
        body: JSON.stringify({ values }),
      }),
  },
};
