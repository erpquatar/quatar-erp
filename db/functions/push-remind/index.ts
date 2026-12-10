// ERP QUATAR – Edge Function push-remind: gửi thông báo đẩy (Web Push) ra điện thoại kể cả khi app đóng.
// action = 'public_key' : trả khóa công khai VAPID để app đăng ký (tự tạo cặp khóa ở lần đầu, lưu bảng app_secrets)
// action = 'test'       : người đang đăng nhập nhận một thông báo thử trên các thiết bị của mình
// action = 'run'        : lịch (pg_cron) gọi 5 phút/lần, kèm header x-cron-secret
//   - việc MỚI phát sinh → gửi ngay (6:00–21:00)
//   - còn việc QUÁ 24 GIỜ → nhắc lại 3 giờ/lần (7:00–19:00)
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-cron-secret", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const APP_URL = "https://erpquatar.github.io/quatar-erp/";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
    const { data: rows } = await db.from("app_secrets").select("k,v");
    const S: Record<string, string> = Object.fromEntries((rows ?? []).map((r: any) => [r.k, r.v]));
    if (!S.vapid_public || !S.vapid_private) {
      const k = webpush.generateVAPIDKeys();
      await db.from("app_secrets").upsert([{ k: "vapid_public", v: k.publicKey }, { k: "vapid_private", v: k.privateKey }]);
      S.vapid_public = k.publicKey; S.vapid_private = k.privateKey;
    }
    webpush.setVapidDetails("mailto:erp.quatar@gmail.com", S.vapid_public, S.vapid_private);
    const body = await req.json().catch(() => ({}));
    const action = body.action ?? "run";

    if (action === "public_key") return json({ key: S.vapid_public });

    const send = async (sub: any, payload: unknown) => {
      try {
        await webpush.sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, JSON.stringify(payload), { TTL: 6 * 3600, urgency: "high" });
        await db.from("push_subscriptions").update({ last_ok: new Date().toISOString() }).eq("endpoint", sub.endpoint);
        return true;
      } catch (e: any) {
        if (e?.statusCode === 404 || e?.statusCode === 410) await db.from("push_subscriptions").delete().eq("endpoint", sub.endpoint);
        console.error("push fail", e?.statusCode, e?.body);
        return false;
      }
    };

    if (action === "test") {
      const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
      const { data: who } = await db.auth.getUser(token);
      if (!who?.user) return json({ error: "Chưa đăng nhập" }, 401);
      const { data: subs } = await db.from("push_subscriptions").select("*").eq("user_id", who.user.id);
      if (!subs?.length) return json({ error: "Thiết bị này chưa bật thông báo" }, 400);
      let ok = 0; for (const s of subs) if (await send(s, { title: "ERP Quatar", body: "Thông báo thử: điện thoại đã nhận được nhắc việc từ ERP ✅", url: APP_URL, tag: "quatar-test" })) ok++;
      return json({ sent: ok, devices: subs.length });
    }

    // action = run (lịch)
    if (req.headers.get("x-cron-secret") !== S.cron_secret) return json({ error: "forbidden" }, 403);
    const h = (new Date().getUTCHours() + 7) % 24 + new Date().getUTCMinutes() / 60;
    if (h < 6 || h >= 21) return json({ skipped: "ngoài giờ" });
    const { data: subs } = await db.from("push_subscriptions").select("*");
    const byUser: Record<string, any[]> = {};
    (subs ?? []).forEach((s: any) => (byUser[s.user_id] ||= []).push(s));
    const { data: states } = await db.from("push_state").select("*").in("user_id", Object.keys(byUser).length ? Object.keys(byUser) : ["00000000-0000-0000-0000-000000000000"]);
    const ST: Record<string, any> = Object.fromEntries((states ?? []).map((s: any) => [s.user_id, s]));
    let sent = 0;
    for (const [uid, list] of Object.entries(byUser)) {
      const { data: tasks } = await db.rpc("pending_tasks", { p_user: uid });
      const T: any[] = tasks ?? [], st = ST[uid] ?? { last_keys: [], last_remind: null };
      const fresh = T.filter((t) => !st.last_keys.includes(t.k)), old = T.filter((t) => t.old);
      const remindDue = old.length && h >= 7 && h < 19 && (!st.last_remind || Date.now() - new Date(st.last_remind).getTime() > 3 * 3600e3);
      let payload: any = null;
      if (fresh.length) payload = { title: `ERP Quatar · ${fresh.length} việc mới cần xử lý`, body: fresh.slice(0, 3).map((t) => "• " + t.t).join("\n") + (fresh.length > 3 ? `\n… và ${fresh.length - 3} việc khác` : ""), url: APP_URL, tag: "quatar-new" };
      else if (remindDue) payload = { title: `⏰ Nhắc việc: ${old.length} việc quá hạn`, body: old.slice(0, 3).map((t) => "• " + t.t).join("\n") + (old.length > 3 ? `\n… và ${old.length - 3} việc khác` : ""), url: APP_URL, tag: "quatar-remind" };
      if (payload) for (const s of list) if (await send(s, payload)) sent++;
      await db.from("push_state").upsert({ user_id: uid, last_keys: T.map((t) => t.k), last_remind: payload ? new Date().toISOString() : st.last_remind });
    }
    return json({ users: Object.keys(byUser).length, sent });
  } catch (e) {
    console.error(e);
    return json({ error: String((e as any)?.message ?? e) }, 500);
  }
});
