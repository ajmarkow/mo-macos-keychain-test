import { createMiniOxygen } from '@shopify/mini-oxygen';

const mo = await createMiniOxygen({
  workers: [
    {
      name: 'main',
      modules: true,
      script: `
        export default {
          async fetch() {
            try {
              const r = await fetch("https://admin.rechargeapps.com/", {
                method: "GET",
                redirect: "manual",
              });
              return new Response(JSON.stringify({
                ok: true,
                status: r.status,
                statusText: r.statusText,
              }, null, 2), { headers: { "content-type": "application/json" } });
            } catch (e) {
              return new Response(JSON.stringify({
                ok: false,
                errorName: e?.name,
                errorMessage: String(e?.message ?? e),
              }, null, 2), { status: 500, headers: { "content-type": "application/json" } });
            }
          }
        }
      `,
    },
  ],
});

const info = await mo.ready;
console.log('[mo] ready info:', JSON.stringify(info, null, 2));

// Resolve the base URL from whatever the API returns
const base = info?.workerUrl?.toString() ?? info?.url?.toString() ?? (info?.port ? `http://127.0.0.1:${info.port}` : null);
if (!base) {
  console.error('no url/port on ready info — dumping and exiting');
  process.exit(2);
}

console.log('[mo] hitting', base);
const res = await fetch(base);
const body = await res.text();
console.log('[test] status:', res.status);
console.log('[test] body:', body);

await mo.dispose?.();
process.exit(0);
