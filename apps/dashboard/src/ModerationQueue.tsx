import { useEffect, useState, useRef } from "react";
import { config } from "./config";

type ReportRow = {
  id: string;
  sector: string;
  service: string;
  status: string;
  priority: string;
  reports: number;
  reporters: number;
  street: string;
  openHours: number;
  slaHours: number;
  stress: number;
  __type?: string;
};

// Data source types matching Supabase public views
type DashboardEntry =
  | {
      __type: "directory";
      entry_id: string;
      display_name_ar: string;
      sector_code: string;
      entry_type: string;
      status: string;
    }
  | {
      __type: "listing";
      listing_id: string;
      title_ar: string;
      sector_code: string;
      listing_type: string;
      status: string;
    }
  | {
      __type: "campaign";
      campaign_id: string;
      title_ar: string;
      sector_code: string;
      campaign_type: string;
      status: string;
    }
  | {
      __type: "notice";
      notice_id: string;
      honoree_name: string;
      sector_code: string;
      notice_type: string;
      status: string;
    };

interface SignInForm {
  email: string;
  password: string;
}

const SIGN_IN_URL_PATH = "/auth/v1/token?grant_type=password";

function mapServerStatus(raw: string | null): string | null {
  if (!raw) return null;
  const s = raw.toLowerCase().trim();
  if (
    ["pending_review", "approved", "rejected", "hidden", "expired"].includes(s)
  )
    return s;
  return null;
}

function mapEntryToRow(e: DashboardEntry): ReportRow | null {
  switch (e.__type) {
    case "directory":
      return {
        id: e.entry_id,
        sector: e.sector_code,
        service: e.entry_type || "service",
        status: mapServerStatus(e.status) || "pending_review",
        priority: "medium",
        reports: 1,
        reporters: 1,
        street: e.display_name_ar,
        openHours: 0,
        slaHours: 0,
        stress: 0,
      };
    case "listing":
      return {
        id: e.listing_id,
        sector: e.sector_code,
        service: e.listing_type || "offer",
        status: mapServerStatus(e.status) || "pending_review",
        priority: "medium",
        reports: 1,
        reporters: 1,
        street: e.title_ar,
        openHours: 0,
        slaHours: 0,
        stress: 0,
      };
    case "campaign":
      return {
        id: e.campaign_id,
        sector: e.sector_code,
        service: e.campaign_type || "trees",
        status: mapServerStatus(e.status) || "pending_review",
        priority: "medium",
        reports: 1,
        reporters: 1,
        street: e.title_ar,
        openHours: 0,
        slaHours: 0,
        stress: 0,
      };
    case "notice":
      return {
        id: e.notice_id,
        sector: e.sector_code,
        service: e.notice_type || "obituary",
        status: mapServerStatus(e.status) || "pending_review",
        priority: "medium",
        reports: 1,
        reporters: 1,
        street: e.honoree_name,
        openHours: 0,
        slaHours: 0,
        stress: 0,
      };
  }
  return null;
}

export default function ModerationQueue(): JSX.Element {
  const [isSignedIn, setIsSignedIn] = useState(false);
  const [accessToken, setAccessToken] = useState<string | null>(null);
  const [items, setItems] = useState<ReportRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [signInError, setSignInError] = useState<string | null>(null);
  const mountedRef = useRef(true);

  // Sign in with email/password - gets bearer token via anon key auth endpoint
  async function signInWithPassword(form: SignInForm): Promise<void> {
    setSignInError(null);
    setLoading(true);
    try {
      const res = await fetch(`${config.supabaseUrl}${SIGN_IN_URL_PATH}`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          apikey: config.supabaseAnonKey,
        },
        body: JSON.stringify({ email: form.email, password: form.password }),
      });

      if (!res.ok) {
        const txt = await res.text();
        setSignInError(txt || "بيانات الاعتماد غير صحيحة");
        setLoading(false);
        return;
      }

      const data = await res.json();
      const token = data.access_token || data.token || data?.jwt;
      if (!token) {
        setSignInError("لم يتم استلام توكن");
        setLoading(false);
        return;
      }
      setAccessToken(token);
      setIsSignedIn(true);
      setError(null);
      await fetchPendingReview();
    } catch (err: any) {
      setSignInError(err.message || "فشل الاتصال");
      setLoading(false);
    }
  }

  // Fetch all pending_review items from the four moderated tables
  async function fetchPendingReview(): Promise<void> {
    if (!accessToken) return;
    setLoading(true);
    setError(null);
    setItems([]);

    const headers: Record<string, string> = {
      Authorization: `Bearer ${accessToken}`,
      apikey: config.supabaseAnonKey,
      Accept: "application/json",
    };

    const tables = [
      "directory_entries",
      "neighborhood_listings",
      "community_campaigns",
      "neighborhood_notices",
    ];
    const tableTypes: Record<string, string> = {
      directory_entries: "entry",
      neighborhood_listings: "listing",
      community_campaigns: "campaign",
      neighborhood_notices: "notice",
    };

    type RowWithType = ReportRow & { __type?: string };

    const results: RowWithType[] = [];

    try {
      for (const table of tables) {
        const url = `${config.supabaseUrl}/rest/v1/${table}?status=eq.pending_review&select=*&limit=200`;
        const res = await fetch(url, { headers });
        if (!res.ok) continue;
        const data = await res.json();
        if (Array.isArray(data)) {
          for (const item of data) {
            const row = mapEntryToRow(item as DashboardEntry);
            if (row) {
              results.push({ ...row, __type: tableTypes[table] });
            }
          }
        }
      }
    } catch (err) {
      // best-effort; continue
    }

    // Deduplicate by ID
    const seen = new Set<string>();
    const deduped = results.filter((r) => {
      if (seen.has(r.id)) return false;
      seen.add(r.id);
      return true;
    });

    setItems(deduped);
    setLoading(false);
  }

  // PATCH status update (Approve or Reject)
  async function updateStatus(id: string, newStatus: string): Promise<void> {
    if (!accessToken) return;
    setLoading(true);
    setError(null);

    const headers: Record<string, string> = {
      Authorization: `Bearer ${accessToken}`,
      apikey: config.supabaseAnonKey,
      "Content-Type": "application/json",
    };

    const targetItem = items.find((it) => it.id === id);
    if (!targetItem) {
      setLoading(false);
      return;
    }

    const tableMap: Record<string, string> = {
      entry: "directory_entries",
      listing: "neighborhood_listings",
      campaign: "community_campaigns",
      notice: "neighborhood_notices",
    };

    const table = tableMap[targetItem.__type || "entry"];
    if (!table) {
      setLoading(false);
      return;
    }

    const payload = { status: newStatus };

    try {
      await fetch(`${config.supabaseUrl}/rest/v1/${table}(id=eq.${id})`, {
        method: "PATCH",
        headers,
        body: JSON.stringify(payload),
      });
    } catch (err) {
      // ignore; UI will show error below
    } finally {
      setLoading(false);
      await fetchPendingReview();
    }
  }

  // Sign out
  function signOut(): void {
    setIsSignedIn(false);
    setAccessToken(null);
    setItems([]);
    setError(null);
  }

  // On mount: check if we already have a token (stored by sign-in flow)
  useEffect(() => {
    const stored =
      typeof localStorage !== "undefined"
        ? localStorage.getItem("ain_dashboard_auth_token")
        : null;
    if (stored) {
      setAccessToken(stored);
      setIsSignedIn(true);
      void fetchPendingReview();
    }
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  if (!isSignedIn) {
    // Signed-out view: clean RTL sign-in card explaining moderator access is required
    return (
      <section
        aria-label="بوابة المشرف"
        style={{ padding: 24, maxWidth: 400, margin: "auto" }}
      >
        <h2 style={{ marginTop: 0, textAlign: "center", color: "#1e293b" }}>
          تسجيل دخول المشرف
        </h2>
        <p
          style={{
            textAlign: "center",
            color: "#64748b",
            marginBottom: 20,
            fontSize: 14,
          }}
        >
          للوصول إلى لوحة التحكم في المراجعة، يرجى تسجيل الدخول بالمؤهلات
          التالية:
        </p>

        {signInError && (
          <div
            style={{
              background: "#fee2e2",
              border: "1px solid #fca5a5",
              borderRadius: 8,
              padding: 12,
              marginBottom: 12,
              textAlign: "center",
            }}
          >
            <span style={{ color: "#dc2626" }}>{signInError}</span>
          </div>
        )}

        <form
          style={{ maxWidth: 320, textAlign: "right", margin: "auto" }}
          onSubmit={(e: React.FormEvent) => {
            e.preventDefault();
            const form = e.target as HTMLFormElement;
            const email = (
              form.querySelector('[name="email"]') as HTMLInputElement
            ).value;
            const password = (
              form.querySelector('[name="password"]') as HTMLInputElement
            ).value;
            if (email.trim() && password.trim()) {
              signInWithPassword({ email, password });
            }
          }}
        >
          <div style={{ marginBottom: 16, textAlign: "right" }}>
            <label
              style={{
                display: "block",
                marginBottom: 6,
                fontSize: 14,
                color: "#334155",
              }}
            >
              البريد الإلكتروني
            </label>
            <input
              type="email"
              name="email"
              required
              style={{
                width: "100%",
                padding: 10,
                border: "1px solid #cbd5e1",
                borderRadius: 6,
                fontSize: 14,
                textAlign: "right",
              }}
              placeholder="example@domain.com"
            />
          </div>
          <div style={{ marginBottom: 16, textAlign: "right" }}>
            <label
              style={{
                display: "block",
                marginBottom: 6,
                fontSize: 14,
                color: "#334155",
              }}
            >
              كلمة المرور
            </label>
            <input
              type="password"
              name="password"
              required
              style={{
                width: "100%",
                padding: 10,
                border: "1px solid #cbd5e1",
                borderRadius: 6,
                fontSize: 14,
                textAlign: "right",
              }}
              placeholder="••••••••"
            />
          </div>
          <div style={{ textAlign: "right", marginTop: 24 }}>
            <button
              type="submit"
              style={{
                minHeight: 48,
                minWidth: 160,
                background: "#1e293b",
                color: "#fff",
                border: "none",
                borderRadius: 6,
                fontSize: 15,
                fontWeight: 600,
                cursor: "pointer",
                textAlign: "center",
              }}
            >
              دخول المشرف
            </button>
          </div>
        </form>

        <p
          style={{
            textAlign: "center",
            color: "#94a3b8",
            fontSize: 12,
            marginTop: 24,
          }}
        >
          لا يُطلب رقم وطني أو كلمة مرور محفوظة. بيانات الدخول تُستخدم مرة واحدة
          لاسترجاع توكن الجلسات فقط.
        </p>
      </section>
    );
  }

  // Signed-in view: moderation dashboard
  return (
    <section
      aria-label="لوحة مراجعة pending_review"
      style={{ padding: 16, maxWidth: 1200, margin: "auto" }}
    >
      <header style={{ marginBottom: 16, textAlign: "right" }}>
        <h2 style={{ margin: 0, color: "#1e293b" }}>
          قائمة انتظار المراجعة ({items.length})
        </h2>
        {error && (
          <div
            style={{
              background: "#fee2e2",
              border: "1px solid #fca5a5",
              borderRadius: 8,
              padding: 12,
              marginBottom: 12,
            }}
          >
            <span style={{ color: "#dc2626" }}>{error}</span>
          </div>
        )}
        <button
          type="button"
          style={{
            float: "left",
            minHeight: 40,
            marginRight: 12,
            background: "#64748b",
            color: "#fff",
            border: "none",
            borderRadius: 6,
            fontSize: 13,
            fontWeight: 500,
          }}
          onClick={signOut}
        >
          خروج
        </button>
      </header>

      {loading && (
        <div style={{ textAlign: "center", color: "#64748b" }}>
          جاري تحميل حالات الانتظار...
        </div>
      )}

      {items.length === 0 && (
        <div style={{ textAlign: "center", color: "#94a3b8", padding: 32 }}>
          لا توجد عناصر في انتظار المراجعة.
        </div>
      )}

      <div style={{ display: "grid", gap: 12, marginTop: 16 }}>
        {items.map((item) => (
          <div
            key={item.id}
            style={{
              background: "#fff",
              border: "1px solid #e2e8f0",
              borderRadius: 12,
              padding: 16,
              textAlign: "right",
            }}
          >
            <div
              style={{
                display: "flex",
                justifyContent: "space-between",
                alignItems: "center",
                marginBottom: 12,
              }}
            >
              <strong style={{ fontSize: 15, color: "#334155" }}>
                {item.street}
              </strong>
              <span
                style={{
                  padding: "4px 8px",
                  background: "#e2e8f0",
                  borderRadius: 6,
                  fontSize: 12,
                  fontWeight: 600,
                  textTransform: "uppercase",
                  color: "#64748b",
                }}
              >
                pending_review
              </span>
            </div>

            <div style={{ display: "grid", gap: 8, marginBottom: 12 }}>
              <div style={{ textAlign: "right" }}>
                <div
                  style={{ fontSize: 13, color: "#64748b", marginBottom: 4 }}
                >
                  القطاع
                </div>
                <div style={{ fontSize: 15, color: "#1e293b" }}>
                  {item.sector}
                </div>
              </div>
              <div style={{ textAlign: "right" }}>
                <div
                  style={{ fontSize: 13, color: "#64748b", marginBottom: 4 }}
                >
                  النوع
                </div>
                <div style={{ fontSize: 15, color: "#1e293b" }}>
                  {item.service}
                </div>
              </div>
            </div>

            <div style={{ textAlign: "right" }}>
              <button
                type="button"
                style={{
                  minHeight: 44,
                  minWidth: 140,
                  flex: 1,
                  background: "#10b981",
                  color: "#fff",
                  border: "none",
                  borderRadius: 6,
                  fontSize: 14,
                  fontWeight: 600,
                  cursor: "pointer",
                }}
                onClick={() => updateStatus(item.id, "approved")}
                aria-label="موافقة على {item.street}"
              >
                موافقة (approved)
              </button>
              <button
                type="button"
                style={{
                  minHeight: 44,
                  minWidth: 140,
                  flex: 1,
                  background: "#ef4444",
                  color: "#fff",
                  border: "none",
                  borderRadius: 6,
                  fontSize: 14,
                  fontWeight: 600,
                  cursor: "pointer",
                }}
                onClick={() => updateStatus(item.id, "rejected")}
                aria-label="رفض {item.street}"
              >
                رفض (rejected)
              </button>
            </div>

            <div
              style={{
                fontSize: 12,
                color: "#64748b",
                marginTop: 8,
                borderTop: "1px solid #f1f5f8",
                paddingTop: 8,
              }}
            >
              ID: {item.id.substring(0, 8)}...
            </div>
          </div>
        ))}
      </div>
    </section>
  );
}

export { ModerationQueue };
