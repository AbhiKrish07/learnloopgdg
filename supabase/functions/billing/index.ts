// UNTESTED and NOT DEPLOYED. Needs secrets STRIPE_SECRET_KEY, STRIPE_PRICE_ID, STRIPE_WEBHOOK_SECRET, APP_URL, and the
// subscriptions table from supabase/pending. Start in Stripe TEST mode. Two jobs:
//   POST {action:"checkout"} (signed in) -> {url} of a Stripe Checkout page for the subscription.
//   POST from Stripe (header stripe-signature) -> keeps the subscriptions table up to date.
// Deploy the webhook with verify_jwt = false (Stripe has no Supabase token); the signature check replaces it.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verifyStripe } from "./stripe.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, stripe-signature",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "POST only" });
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const sk = Deno.env.get("STRIPE_SECRET_KEY");
  if (!sk) return reply(500, { error: "Billing is not set up yet." });
  const raw = await req.text();

  const sig = req.headers.get("stripe-signature");
  if (sig) {
    const secret = Deno.env.get("STRIPE_WEBHOOK_SECRET");
    if (!secret || !(await verifyStripe(raw, sig, secret))) return reply(400, { error: "Bad signature." });
    const ev = JSON.parse(raw);
    const o = ev.data?.object ?? {};
    if (ev.type === "checkout.session.completed" && o.client_reference_id) {
      await admin.from("subscriptions").upsert({ user_id: o.client_reference_id, stripe_customer: o.customer, stripe_subscription: o.subscription, status: "active", updated_at: new Date().toISOString() });
    } else if (ev.type === "customer.subscription.updated" || ev.type === "customer.subscription.deleted") {
      await admin.from("subscriptions").update({
        status: ev.type === "customer.subscription.deleted" ? "canceled" : o.status,
        current_period_end: o.current_period_end ? new Date(o.current_period_end * 1000).toISOString() : null,
        updated_at: new Date().toISOString(),
      }).eq("stripe_customer", o.customer);
    }
    return reply(200, { received: true });
  }

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: { user } } = await admin.auth.getUser(token);
  if (!user) return reply(401, { error: "Sign in first." });
  let b: any;
  try { b = JSON.parse(raw); } catch { return reply(400, { error: "Invalid request." }); }
  if (b.action !== "checkout") return reply(400, { error: "Unknown action." });
  const price = Deno.env.get("STRIPE_PRICE_ID"), app = Deno.env.get("APP_URL");
  if (!price || !app) return reply(500, { error: "Billing is not set up yet." });
  const form = new URLSearchParams({
    mode: "subscription", "line_items[0][price]": price, "line_items[0][quantity]": "1",
    client_reference_id: user.id, customer_email: user.email ?? "",
    success_url: `${app}?billing=success`, cancel_url: `${app}?billing=cancel`,
  });
  const r = await fetch("https://api.stripe.com/v1/checkout/sessions", { method: "POST", headers: { Authorization: `Bearer ${sk}`, "Content-Type": "application/x-www-form-urlencoded" }, body: form });
  const j = await r.json();
  if (!r.ok || !j.url) return reply(502, { error: "Could not start checkout." });
  return reply(200, { url: j.url });
});
