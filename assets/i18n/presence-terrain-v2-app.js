const T=window.DIGIY_PRESENCE_T;

let lang="fr";const $=id=>document.getElementById(id);function safe(x){x=String(x||"").slice(0,2).toLowerCase();return T[x]?x:"fr"}function items(id,data){$(id).innerHTML=data.map(x=>`<div class="item"><i>${x[0]}</i><div><strong>${x[1]}</strong><p>${x[2]}</p></div></div>`).join("")}
function publicUrl(path){
  const dest=new URL(path,location.href), source=new URLSearchParams(location.search);
  dest.searchParams.set('lang',lang);
  for(const key of ['country','territory']){
    if(source.has(key))dest.searchParams.set(key,source.get(key));
  }
  return dest.href;
}
const worldLabels={
fr:['Accueil','DIGIY OPEN','Menu universel','Tarifs adhérents'],
en:['Home','DIGIY OPEN','Universal menu','Membership prices'],
es:['Inicio','DIGIY OPEN','Menú universal','Tarifas de socios'],
pt:['Início','DIGIY OPEN','Menu universal','Preços de adesão'],
it:['Home','DIGIY OPEN','Menu universale','Tariffe soci'],
de:['Startseite','DIGIY OPEN','Universalmenü','Mitgliedspreise'],
nl:['Home','DIGIY OPEN','Universeel menu','Lidmaatschapsprijzen'],
wo:['Dalal ak jamm','DIGIY OPEN','Menu DIGIY','Njëg yi'],
zh:['首页','DIGIY OPEN','通用菜单','会员价格'],
ar:['الرئيسية','DIGIY OPEN','القائمة الشاملة','أسعار العضوية']
};
const dockLabels={
 fr:['Accueil','Territoires','Tout','Favoris','Retour'],
 wo:['Kër','Gox yi','Lépp','Tànn yi','Dellu'],
 zh:['首页','地区','全部','收藏','返回'],
 en:['Home','Territories','All','Favorites','Back'],
 es:['Inicio','Territorios','Todo','Favoritos','Volver'],
 pt:['Início','Territórios','Tudo','Favoritos','Voltar'],
 it:['Home','Territori','Tutto','Preferiti','Indietro'],
 de:['Start','Regionen','Alle','Favoriten','Zurück'],
 nl:['Start','Gebieden','Alles','Favorieten','Terug'],
 ar:['الرئيسية','المناطق','الكل','المفضلة','رجوع']
};
function syncDock(){
  const dock=$('digiy-global-dock');
  if(!dock)return;
  dock.querySelectorAll('small').forEach((el,i)=>{if(dockLabels[lang][i])el.textContent=dockLabels[lang][i];});
  dock.querySelectorAll('a').forEach(a=>{
    const u=new URL(a.href);
    if(u.origin===location.origin && u.pathname==='/')a.href=publicUrl('/'+u.hash);
  });
}
document.addEventListener('DOMContentLoaded',syncDock);
function syncWorld(){
  syncDock();
  $("home").href=publicUrl('/');
  document.querySelectorAll('#presenceWorld a').forEach((a,i)=>{
    a.textContent=worldLabels[lang][i];
    a.href=publicUrl(new URL(a.href).pathname);
  });
  document.querySelectorAll('[data-l]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.l===lang)));
}
function setLang(next,updateUrl=true){lang=safe(next);const t=T[lang];document.documentElement.lang=lang;document.documentElement.dir=lang==="ar"?"rtl":"ltr";document.title=t.meta;document.querySelector('meta[name="description"]').content=t.desc;$("home").textContent=t.home;syncWorld();$("eyebrow").textContent=t.eyebrow;$("title").textContent=t.title;$("hero").textContent=t.hero;$("cta1").textContent=t.cta;$("trustStrong").textContent=t.trustStrong;$("trust").textContent=t.trust;$("problemTag").textContent=t.problemTag;$("problemTitle").textContent=t.problemTitle;$("problemLead").textContent=t.problemLead;items("problems",t.problems);$("solutionTag").textContent=t.solutionTag;$("solutionTitle").textContent=t.solutionTitle;$("solutionLead").textContent=t.solutionLead;items("solutions",t.solutions);$("dealTag").textContent=t.dealTag;$("dealTitle").textContent=t.dealTitle;$("dealLead").textContent=t.dealLead;$("step1").textContent=t.steps[0];$("step2").textContent=t.steps[1];$("step3").textContent=t.steps[2];$("finalTitle").textContent=t.finalTitle;$("finalLead").textContent=t.finalLead;$("cta2").textContent=t.cta;$("footer").textContent=t.footer;const signup=publicUrl("./inscription.html?offre=presence-terrain");$("cta1").href=signup;$("cta2").href=signup;document.querySelectorAll("[data-l]").forEach(b=>b.classList.toggle("on",b.dataset.l===lang));try{localStorage.setItem("digiy_lang",lang);localStorage.setItem("digiy-lang",lang)}catch(e){}if(updateUrl){const u=new URL(location.href);u.searchParams.set("lang",lang);history.replaceState(null,"",u)}}
document.querySelectorAll("[data-l]").forEach(b=>b.addEventListener("click",()=>setLang(b.dataset.l)));const params=new URLSearchParams(location.search);let stored="";try{stored=localStorage.getItem("digiy_lang")||localStorage.getItem("digiy-lang")||""}catch(e){}setLang(params.get("lang")||stored||(navigator.language||"fr").slice(0,2),false);