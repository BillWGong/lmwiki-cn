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

export type ReleaseChannel = 'stable' | 'beta';
export type ReleaseStatus = 'draft' | 'published' | 'withdrawn';

export interface Release {
  id: number;
  version_name: string;
  version_code: number;
  channel: ReleaseChannel;
  status: ReleaseStatus;
  changelog: string;
  apk_url: string;
  apk_size: number;
  sha256: string;
  abi: string;
  min_version_code: number;
  package_name?: string | null;
  min_sdk?: number | null;
  storage_name?: string | null;
  signature?: string | null;
  signature_algorithm?: string;
  signing_key_id?: string | null;
  published_at?: string | null;
  created_at?: string | null;
  updated_at?: string | null;
}

export type ReleaseInput = Omit<
  Release,
  | 'id'
  | 'status'
  | 'signature'
  | 'signature_algorithm'
  | 'signing_key_id'
  | 'published_at'
  | 'created_at'
  | 'updated_at'
>;

export const api = {
  stats: () => request<Stats>('/api/v1/admin/stats?days=30'),
  releases: {
    list: () => request<Release[]>('/api/v1/admin/releases'),
    create: (body: ReleaseInput) =>
      request<Release>('/api/v1/admin/releases', {
        method: 'POST',
        body: JSON.stringify(body),
      }),
    update: (id: number, body: Partial<ReleaseInput>) =>
      request<Release>(`/api/v1/admin/releases/${id}`, {
        method: 'PATCH',
        body: JSON.stringify(body),
      }),
    remove: (id: number) =>
      request<{ status: string }>(`/api/v1/admin/releases/${id}`, {
        method: 'DELETE',
      }),
    publish: (id: number) =>
      request<Release>(`/api/v1/admin/releases/${id}/publish`, {
        method: 'POST',
      }),
    withdraw: (id: number) =>
      request<Release>(`/api/v1/admin/releases/${id}/withdraw`, {
        method: 'POST',
      }),
    upload: async (
      file: File,
      fields: { channel: ReleaseChannel; changelog: string; min_version_code: number },
    ) => {
      const form = new FormData();
      form.append('file', file);
      form.append('channel', fields.channel);
      form.append('changelog', fields.changelog);
      form.append('min_version_code', String(fields.min_version_code));
      const headers = new Headers();
      const token = getToken();
      if (token) headers.set('Authorization', `Bearer ${token}`);
      const response = await fetch(`${base}/api/v1/admin/releases/upload`, {
        method: 'POST',
        headers,
        body: form,
      });
      if (!response.ok) {
        const text = await response.text();
        throw new Error(`${response.status} ${text}`);
      }
      return (await response.json()) as Release;
    },
  },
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
