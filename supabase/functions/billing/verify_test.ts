// Run with: deno test supabase/functions/billing/verify_test.ts
import { verifyStripe } from "./stripe.ts";
const enc = new TextEncoder();
async function sign(secret: string, t: number, body: string) {
  const k = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return [...new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(`${t}.${body}`)))].map((x) => x.toString(16).padStart(2, "0")).join("");
}
Deno.test("good signature passes; tampered body, wrong secret and old timestamp fail", async () => {
  const now = Date.now(), t = Math.floor(now / 1000), body = '{"a":1}';
  const v1 = await sign("whsec_x", t, body);
  if (!(await verifyStripe(body, `t=${t},v1=${v1}`, "whsec_x", now))) throw new Error("good one failed");
  if (await verifyStripe('{"a":2}', `t=${t},v1=${v1}`, "whsec_x", now)) throw new Error("tampered passed");
  if (await verifyStripe(body, `t=${t},v1=${v1}`, "whsec_y", now)) throw new Error("wrong secret passed");
  if (await verifyStripe(body, `t=${t},v1=${v1}`, "whsec_x", now + 10 * 60 * 1000)) throw new Error("old passed");
  if (await verifyStripe(body, "garbage", "whsec_x", now)) throw new Error("garbage passed");
});
