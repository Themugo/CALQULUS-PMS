// Responsive/render smoke check used in Phase 2. Runs against a LOCAL vite preview built with VITE_SUPABASE_URL=http://127.0.0.1:54321;
// every backend call is intercepted and mocked, so no real Supabase project is contacted. Mock data is empty, so this proves layout and
// crash-resistance only, not data correctness. Screenshots go to the OUT directory below (edit before running).
const { chromium } = require('playwright');
const OUT='/tmp/claude-0/-home-claude/0239b5ab-a8ac-5b07-9c40-8cebcecf9f62/scratchpad/shots';
const b64=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
const jwt=['x',b64({sub:'00000000-0000-0000-0000-0000000000a1',role:'authenticated',exp:4102444800,aud:'authenticated'}),'y'];
const token=b64({alg:'HS256',typ:'JWT'})+'.'+jwt[1]+'.sig';
const user={id:'00000000-0000-0000-0000-0000000000a1',aud:'authenticated',role:'authenticated',email:'mgr@example.test',app_metadata:{},user_metadata:{full_name:'Test Manager'},created_at:'2026-01-01T00:00:00Z'};
const session={access_token:token,refresh_token:'r',expires_in:99999,expires_at:4102444800,token_type:'bearer',user};
const widths=[['desktop',1440,900],['laptop',1024,768],['tablet',768,1024],['mobile',390,844]];
const routes=['/','/properties','/tenants','/payouts','/approvals','/maintenance'];
(async()=>{
 const browser=await chromium.launch();
 const results=[];
 for(const [name,w,h] of widths){
  const ctx=await browser.newContext({viewport:{width:w,height:h},deviceScaleFactor:1});
  await ctx.addInitScript(s=>{localStorage.setItem('sb-127-auth-token',JSON.stringify(s));},session);
  const hits=[];
  await ctx.route('http://127.0.0.1:54321/**',async route=>{
    const u=route.request().url(); hits.push(u);
    const j=o=>route.fulfill({status:200,contentType:'application/json',headers:{'access-control-allow-origin':'*','content-range':'0-0/0'},body:JSON.stringify(o)});
    if(route.request().method()==='OPTIONS') return route.fulfill({status:204,headers:{'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'}});
    if(u.includes('/auth/v1/user')) return j(user);
    if(u.includes('/rest/v1/user_roles')) return j([{role:'manager',user_id:user.id,tenant_id:null,approval_status:'approved'}]);
    if(u.includes('/rpc/claim_portal_device_session_atomic')||u.includes('/rpc/heartbeat_portal')) return j({status:'active'});
    if(u.includes('/rpc/')) return j({});
    if(u.includes('/rest/v1/')) return j([]);
    return j({});
  });
  const page=await ctx.newPage(); const errs=[];
  page.on('pageerror',e=>errs.push(String(e).slice(0,160)));
  for(const r of routes){
   errs.length=0;
   if(!page.url().startsWith('http://localhost:4173/')||page.url()==='about:blank'){await page.goto('http://localhost:4173/',{waitUntil:'domcontentloaded'});await page.waitForTimeout(3000);}
   await page.evaluate(p=>{history.pushState({},'',p);window.dispatchEvent(new PopStateEvent('popstate'));},r);
   await page.waitForTimeout(2500);
   const m=await page.evaluate(()=>({url:location.pathname,sw:document.documentElement.scrollWidth,cw:document.documentElement.clientWidth,text:document.body.innerText.slice(0,80).replace(/\n/g,' | ')}));
   results.push({vp:name,route:r,final:m.url,overflowX:m.sw>m.cw,sw:m.sw,cw:m.cw,errs:errs.slice(0,2),text:m.text});
   if(r==='/'||r==='/payouts'||r==='/approvals') await page.screenshot({path:`${OUT}/${name}-${r==='/'?'dashboard':r.slice(1)}.png`});
  }
  await ctx.close();
 }
 await browser.close();
 for(const r of results) console.log(JSON.stringify(r));
})();
