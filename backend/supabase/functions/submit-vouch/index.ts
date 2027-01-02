// Supabase Edge Function: submit-vouch
// Verifies Cloudflare Turnstile + salted SHA-256 IP rate limit before calling record_community_vouch.
// Required env secrets: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, TURNSTILE_SECRET_KEY, VOUCH_IP_SALT

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function sha256Hex(input: string): Promise<string> {
  const data = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json(405, { ok: false, error: "method_not_allowed" });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const turnstileSecret = Deno.env.get("TURNSTILE_SECRET_KEY");
  const ipSalt = Deno.env.get("VOUCH_IP_SALT");

  if (!supabaseUrl || !serviceKey || !turnstileSecret || !ipSalt) {
    return json(503, { ok: false, error: "server_not_configured" });
  }

  let payload: { entry_id?: string; voucher_hash?: string; turnstile_token?: string };
  try {
    payload = await req.json();
  } catch {
    return json(400, { ok: false, error: "invalid_json" });
  }

  const entryId = (payload.entry_id ?? "").trim();
  const voucherHash = (payload.voucher_hash ?? "").trim();
  const token = (payload.turnstile_token ?? "").trim();

  if (!UUID_RE.test(entryId) || voucherHash.length < 16 || voucherHash.length > 128 || !token) {
    return json(400, { ok: false, error: "invalid_input" });
  }

  const clientIp =
    req.headers.get("cf-connecting-ip") ??
    req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    "unknown";

  // 1) Verify Cloudflare Turnstile token (fail closed).
  const form = new URLSearchParams({
    secret: turnstileSecret,
    response: token,
    remoteip: clientIp === "unknown" ? "" : clientIp,
  });

  const tsResp = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
    method: "POST",
    body: form,
  });
  const tsResult = (await tsResp.json()) as { success?: boolean };
  if (!tsResult.success) {
    return json(403, { ok: false, error: "captcha_failed" });
  }

  // 2) Hash IP with server salt (never store raw IP).
  const ipHash = await sha256Hex(`${ipSalt}:${clientIp}`);

  // 3) Call atomic rate-limited RPC with service_role.
  const rpcResp = await fetch(`${supabaseUrl}/rest/v1/rpc/record_community_vouch`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
    },
    body: JSON.stringify({
      p_entry_id: entryId,
      p_voucher_hash: voucherHash,
      p_ip_hash: ipHash,
      p_max_per_hour: 5,
      p_tenant_id: "cairo_dar_el_salam",
    }),
  });

  if (!rpcResp.ok) {
    return json(500, { ok: false, error: "rpc_failed" });
  }

  const result = (await rpcResp.json()) as { ok?: boolean; error?: string; duplicate?: boolean };
  if (!result.ok && result.error === "rate_limited") {
    return json(429, { ok: false, error: "rate_limited" });
  }
  if (!result.ok) {
    return json(400, result);
  }
  return json(200, result);
});
