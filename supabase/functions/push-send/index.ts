import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import webpush from 'https://esm.sh/web-push@3.6.7';

Deno.serve(async (req) => {
  try {
    const payload = await req.json();
    const record = payload?.record;
    if (!record?.pair_id) return new Response('no pair_id', { status: 400 });

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    );

    const { data: subs, error } = await admin
      .from('push_subscriptions')
      .select('id, endpoint, p256dh, auth, role')
      .eq('pair_id', record.pair_id)
      .neq('role', record.actor_role);
    if (error) return new Response(error.message, { status: 500 });

    const delta = Number(record.delta);
    let body: string;
    if (delta === 0) {
      body = record.reason || '🖤';
    } else if (delta > 0) {
      body = `+${delta} — ${record.reason || 'for being cute'}`;
    } else {
      body = `${delta} — ${record.reason || 'minus point'}`;
    }
    const msg = JSON.stringify({ title: 'Good Bunny Points', body });

    const vapid = {
      publicKey: Deno.env.get('VAPID_PUBLIC_KEY')!,
      privateKey: Deno.env.get('VAPID_PRIVATE_KEY')!,
      subject: 'mailto:bunny@example.com'
    };

    for (const s of subs ?? []) {
      try {
        await webpush.sendNotification(
          { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          msg,
          vapid
        );
      } catch (err) {
        const status = err?.statusCode ?? 0;
        if (status === 404 || status === 410) {
          await admin.from('push_subscriptions').delete().eq('id', s.id);
        }
      }
    }
    return new Response('ok');
  } catch (err) {
    return new Response(String(err), { status: 500 });
  }
});
