// Webhost (admin) screens render + access-gating check (2026-12-05). Adapted from tenant-portal-check.cjs.
// Runs the built app (VITE_SUPABASE_URL=http://127.0.0.1:54321) in Chromium. Every backend call is answered from a LOCAL scratch
// Postgres (never a real Supabase project): REST reads run as role `authenticated` with the identity's JWT sub, so row-level security
// applies; RPCs are executed in the same way. Only equality filters (col=eq.value) are applied; other filters are ignored (all RLS-visible rows are returned), so this proves
// that populated screens render, keyboard focus works and permission-denied states appear, NOT that every filter is right.
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const OUT = process.env.OUT || '/tmp/shots';
const ENV = { ...process.env, PGHOST: '/var/tmp/pgt', PGPORT: '5544', PGUSER: 'postgres' };
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const lit = v => v === null ? 'null' : typeof v === 'number' || typeof v === 'boolean' ? String(v) : "'" + (typeof v === 'string' ? v : JSON.stringify(v)).replace(/'/g, "''") + "'";
const psql = sql => execFileSync('psql', ['-d', 't11', '-At', '-c', sql], { env: ENV, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 }).trim().split('\n').filter(Boolean).pop() || 'null';
const asUser = (uid, q) => `set role authenticated; select set_config('request.jwt.claim.sub','${uid}',true); select set_config('request.jwt.claim.role','authenticated',true); ${q}`;
const IDS = { owner: '00000000-0000-0000-0000-0000000000ad', limited: '00000000-0000-0000-0000-0000000000ae', tenant: '00000000-0000-0000-0000-0000000000d1', manager: '00000000-0000-0000-0000-0000000000a1' };

function handler(uid, role, hits) {
  return async route => {
    const req = route.request(); const url = new URL(req.url());
    const send = (body, status = 200) => route.fulfill({ status, contentType: 'application/json', headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'content-range': '0-0/*' }, body: typeof body === 'string' ? body : JSON.stringify(body) });
    if (req.method() === 'OPTIONS') return route.fulfill({ status: 204, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': '*' } });
    const p = url.pathname; hits.push(p);
    try {
      if (p.includes('/auth/v1/user')) return send({ id: uid, aud: 'authenticated', role: 'authenticated', email: role + '@example.test', app_metadata: {}, user_metadata: { full_name: 'Test ' + role } });
      if (p.includes('/rest/v1/user_roles')) return send([{ role, tenant_id: role === 'tenant' ? '1b2ea536-e7e0-4365-bcbc-6347461d56d1' : null, approval_status: 'approved', user_id: uid, id: '00000000-0000-4000-8000-00000000ffff', created_at: '2026-01-01T00:00:00Z' }]);
      if (p.includes('/rpc/claim_portal_device_session_atomic') || p.includes('/rpc/heartbeat_portal')) return send({ status: 'active' });
      if (p.startsWith('/rest/v1/') && !p.includes('/rpc/')) {
        const t = p.split('/')[3];
        if (!/^[a-z_]+$/.test(t)) return send([]);
        // simple equality filters (col=eq.value) are honoured so single-row lookups such as admin_permissions?user_id=eq.<me> are right
        const where = [...url.searchParams.entries()].filter(([k, v]) => /^[a-z_]+$/.test(k) && /^eq\./.test(v)).map(([k, v]) => `${k}::text = ${lit(decodeURIComponent(v.slice(3)))}`).join(' and ');
        let out; try { out = psql(asUser(uid, `select coalesce(json_agg(t),'[]'::json) from (select * from public.${t} ${where ? 'where ' + where : ''} limit 200) t`)); } catch { out = '[]'; }
        const wantsOne = (req.headers()['accept'] || '').includes('vnd.pgrst.object');
        if (wantsOne) { const a = JSON.parse(out); return a.length ? send(a[0]) : send({ code: 'PGRST116', message: 'no rows' }, 406); }
        return send(out);
      }
      if (p.startsWith('/rest/v1/rpc/') || p.includes('/rpc/')) {
        const fn = p.split('/rpc/')[1]; if (!/^[a-z_0-9]+$/.test(fn)) return send(null);
        const body = req.postDataJSON() || {};
        const args = Object.entries(body).map(([k, v]) => `${k} => ${lit(v)}`).join(', ');
        const set = psql(`select proretset from pg_proc where proname='${fn}' and pronamespace='public'::regnamespace limit 1`);
        let out;
        try {
          out = set === 't'
            ? psql(asUser(uid, `select coalesce(jsonb_agg(to_jsonb(r)),'[]'::jsonb) from public.${fn}(${args}) r`))
            : psql(asUser(uid, `select coalesce(to_jsonb(public.${fn}(${args})),'null'::jsonb)`));
        } catch (e) { return send({ message: String(e.stderr || e).split('\n').find(l => l.startsWith('ERROR')) || 'rpc error' }, 400); }
        return send(out);
      }
    } catch (e) { return send([]); }
    return send({});
  };
}

(async () => {
  const browser = await chromium.launch(); const report = [];
  const scenarios = [
    ['owner', IDS.owner, 'webhost', ['/webhost','/webhost/applications','/webhost/deployments','/webhost/operations','/webhost/organizations','/webhost/users','/webhost/subscriptions','/webhost/audit','/webhost/security','/webhost/settings','/webhost/brand','/webhost/public-site','/webhost/unattached-tenants','/webhost/properties','/webhost/landlords','/webhost/tiers','/webhost/billing-rules','/webhost/custom-pricing','/webhost/contracts','/webhost/issues']],
    ['limited', IDS.limited, 'webhost', ['/webhost','/webhost/organizations','/webhost/users','/webhost/billing-rules','/webhost/settings','/webhost/audit']],
    ['tenant-denied', IDS.tenant, 'tenant', ['/webhost','/webhost/users']],
    ['manager-denied', IDS.manager, 'manager', ['/webhost','/webhost/users']],
  ];
  for (const [label, uid, role, routes0] of scenarios) {
    if (process.env.WHO && process.env.WHO !== label) continue;
    const routes = process.env.ROUTES ? process.env.ROUTES.split(',') : routes0;
    for (const [vp, w, h] of (process.env.VPS === 'desktop' ? [['desktop', 1440, 900]] : [['desktop', 1440, 900], ['mobile', 390, 844]])) {
      const ctx = await browser.newContext({ viewport: { width: w, height: h } });
      const token = b64({ alg: 'HS256', typ: 'JWT' }) + '.' + b64({ sub: uid, role: 'authenticated', exp: 4102444800, aud: 'authenticated' }) + '.sig';
      const session = { access_token: token, refresh_token: 'r', expires_in: 99999, expires_at: 4102444800, token_type: 'bearer', user: { id: uid, aud: 'authenticated', role: 'authenticated', email: label + '@example.test', app_metadata: {}, user_metadata: {}, created_at: '2026-01-01T00:00:00Z' } };
      await ctx.addInitScript(s => localStorage.setItem('sb-127-auth-token', JSON.stringify(s)), session);
      const hits = []; await ctx.route('http://127.0.0.1:54321/**', handler(uid, role, hits));
      const page = await ctx.newPage(); const errs = []; page.on('pageerror', e => errs.push(String(e).slice(0, 200))); page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|net::ERR/.test(m.text())) errs.push(m.text().slice(0, 300)); });
      await page.goto('http://localhost:4173/', { waitUntil: 'domcontentloaded' }); await page.waitForTimeout(4000);
      for (const r of routes) {
        errs.length = 0;
        if (process.env.FRESH) { await page.goto('http://localhost:4173/', { waitUntil: 'domcontentloaded' }); await page.waitForTimeout(3000); }
        await page.evaluate(p => { history.pushState({}, '', p); window.dispatchEvent(new PopStateEvent('popstate')); }, r);
        await page.waitForTimeout(3500);
        const m = await page.evaluate(() => ({ path: location.pathname, over: document.documentElement.scrollWidth > document.documentElement.clientWidth + 1, text: document.body.innerText.replace(/\s+/g, ' ').slice(0, 140), rows: document.querySelectorAll('tr,[role=row],li').length, buttons: document.querySelectorAll('button,a[href]').length }));
        // keyboard: Tab 6 times, record that focus moves to interactive elements and is visible
        let focusOk = true; try { await page.keyboard.press('Tab'); const seq = []; for (let i = 0; i < 6; i++) { await page.keyboard.press('Tab'); seq.push(await page.evaluate(() => { const e = document.activeElement; return e && e !== document.body ? e.tagName : 'BODY'; })); } focusOk = seq.some(x => x !== 'BODY'); } catch { focusOk = false; }
        const denied = /not authori[sz]ed|permission|access denied|don't have access|no access/i.test(m.text);
        const crashed = /Something went wrong/i.test(m.text);
        report.push({ who: label, vp, route: r, final: m.path, overflow: m.over, crashed, denied, rows: m.rows, focusOk, errs: errs.slice(0, 1), text: m.text.slice(0, 70) });
        if (true) await page.screenshot({ path: `${OUT}/${label}-${vp}-${r.replace(/\//g,'_')}.png` });
      }
      await ctx.close();
    }
  }
  await browser.close();
  for (const r of report) console.log(JSON.stringify(r));
})();
