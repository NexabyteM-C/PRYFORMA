// Supabase Edge Function: join-box
//
// Powers the box-invitation QR / link flow. `organization_invitations` has RLS
// that only lets admins/coaches of the box read it, so a brand-new athlete
// scanning the QR (no session, or authenticated but not yet a member) cannot
// read the invitation nor insert their own membership from the client. This
// function runs server-side with the service_role key to bypass RLS safely.
//
// Two actions (POST, JSON body):
//
//   { "action": "info", "token": "<token>" }
//     Public (no login needed). Returns whether the invitation is usable plus
//     the box name and role, so the join screen can show it before the athlete
//     registers.
//     → 200 { ok:true, valid:true,  boxName, role, organizationId }
//     → 200 { ok:true, valid:false, reason:"not_found"|"used"|"expired" }
//
//   { "action": "accept", "token": "<token>" }
//     Requires the caller's Supabase JWT (Authorization: Bearer <jwt>). Verifies
//     the invitation is pending + not expired, associates the caller with the
//     box (role taken from the invitation) and marks the invitation accepted.
//     → 200 { ok:true,  organizationId, boxName }
//     → 200 { ok:false, reason:"not_found"|"used"|"expired", error }
//     → 401 if no/invalid JWT.
//
// Deploy (the function does its own auth, and "info" must work for anonymous
// visitors, so disable the platform JWT gate):
//   supabase functions deploy join-box --no-verify-jwt
// (SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are injected automatically.)

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.7";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ ok: false, error: "Método no permitido" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) {
    return json({ ok: false, error: "Función mal configurada" }, 500);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ ok: false, error: "JSON inválido" }, 400);
  }

  const action = String(body.action ?? "");
  const token = String(body.token ?? "").trim();
  if (!token) {
    return json({ ok: false, error: "Falta el token de invitación" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  // Look up the invitation (+ box name) bypassing RLS.
  const { data: inv, error: invErr } = await admin
    .from("organization_invitations")
    .select(
      "id, role, status, expires_at, organization_id, organization:organizations(id, name)",
    )
    .eq("token", token)
    .maybeSingle();

  if (invErr) {
    return json({ ok: false, error: "No se pudo verificar la invitación" }, 500);
  }

  const reasonFor = (): string | null => {
    if (!inv) return "not_found";
    if (inv.status !== "pending") return "used";
    const exp = inv.expires_at ? new Date(inv.expires_at as string) : null;
    if (exp && exp.getTime() < Date.now()) return "expired";
    return null;
  };

  const org = (inv?.organization ?? null) as { id?: string; name?: string } | null;
  const boxName = org?.name ?? null;
  const role = (inv?.role as string) ?? "athlete";
  const organizationId = (inv?.organization_id as string) ?? null;

  // ───────────────────────────── action: info ─────────────────────────────
  if (action === "info") {
    const reason = reasonFor();
    if (reason) return json({ ok: true, valid: false, reason });
    return json({ ok: true, valid: true, boxName, role, organizationId });
  }

  // ──────────────────────────── action: accept ────────────────────────────
  if (action === "accept") {
    // Identify the caller from their JWT.
    const authHeader = req.headers.get("Authorization") ?? "";
    const jwt = authHeader.replace(/^Bearer\s+/i, "").trim();
    if (!jwt) return json({ ok: false, error: "No autenticado" }, 401);

    const { data: caller, error: callerErr } = await admin.auth.getUser(jwt);
    if (callerErr || !caller?.user) {
      return json({ ok: false, error: "Sesión inválida" }, 401);
    }
    const userId = caller.user.id;

    const reason = reasonFor();
    if (reason) {
      return json({
        ok: false,
        reason,
        error: reason === "expired"
          ? "La invitación expiró"
          : reason === "used"
          ? "La invitación ya fue utilizada"
          : "La invitación no existe",
      });
    }

    // Associate the caller with the box (idempotent).
    const { error: memErr } = await admin
      .from("organization_members")
      .upsert(
        {
          organization_id: organizationId,
          user_id: userId,
          role,
          status: "active",
        },
        { onConflict: "organization_id,user_id" },
      );
    if (memErr) {
      return json({ ok: false, error: "No se pudo asociar al box" }, 500);
    }

    // Mark the invitation as accepted (single-use).
    await admin
      .from("organization_invitations")
      .update({
        status: "accepted",
        accepted_at: new Date().toISOString(),
      })
      .eq("id", inv!.id as string);

    return json({ ok: true, organizationId, boxName });
  }

  return json({ ok: false, error: "Acción no soportada" }, 400);
});
