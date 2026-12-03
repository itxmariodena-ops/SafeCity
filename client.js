(function(){
  const cfg=window.CIVORA_CONFIG||{};
  const ready=Boolean(cfg.SUPABASE_URL&&cfg.SUPABASE_ANON_KEY&&!cfg.SUPABASE_URL.includes('YOUR-')&&!cfg.SUPABASE_ANON_KEY.includes('YOUR_')&&window.supabase?.createClient);
  window.civora={ready,client:ready?window.supabase.createClient(cfg.SUPABASE_URL,cfg.SUPABASE_ANON_KEY,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}}):null,
    escape(value){return String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));},
    date(value){const d=new Date(value);return Number.isNaN(d.getTime())?'Date unavailable':new Intl.DateTimeFormat(undefined,{dateStyle:'medium',timeStyle:'short'}).format(d);},
    statusClass(s){return 'status-'+String(s||'received').toLowerCase().replace(/\s+/g,'-');},
    toast(message){const el=document.getElementById('toast');if(!el)return;el.textContent=message;el.classList.add('show');clearTimeout(window.__civoraToast);window.__civoraToast=setTimeout(()=>el.classList.remove('show'),3200);},
    id(){const a=new Uint8Array(24);crypto.getRandomValues(a);return [...a].map(x=>x.toString(16).padStart(2,'0')).join('');},
    async hash(value){const bytes=new TextEncoder().encode(value);const digest=await crypto.subtle.digest('SHA-256',bytes);return [...new Uint8Array(digest)].map(x=>x.toString(16).padStart(2,'0')).join('');},
    configuredMessage(){if(!cfg.SUPABASE_URL||!cfg.SUPABASE_ANON_KEY||cfg.SUPABASE_URL.includes('YOUR-')||cfg.SUPABASE_ANON_KEY.includes('YOUR_'))return 'Supabase is not configured. Add the project URL and public publishable key to config.js.';if(!window.supabase?.createClient)return 'The Supabase client library did not load. Check your connection or try again.';return 'The SafeCity database connection is not ready. Please refresh and try again.';}
  };
})();
