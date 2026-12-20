/* Navigation des offres carte. Les formulaires gardent leur moteur de langue et de tarif. */
(() => {
  const nav = document.getElementById('cardOffersNav');
  if (!nav) return;
  const labels = {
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
  const country = document.getElementById('country');
  const city = document.getElementById('city');
  const origin = new URLSearchParams(location.search);
  const territory = (origin.get('territory') || '').toLowerCase();
  const initialCountry = country?.value;
  const expectedCountry = {paris:'fr',miami:'us',saly:'sn',dakar:'sn',sarlat:'fr',bordeaux:'fr'}[territory];
  const paths = ['/','/open.html','/menu-universel-v1.html','/tarifs-adherents-1.html'];
  const links = paths.map(path => {
    const a = document.createElement('a');
    nav.appendChild(a);
    return a;
  });
  function sync(){
    const lang = document.documentElement.lang.toLowerCase().split('-')[0];
    const row = labels[lang] || labels.fr;
    const code = city ? 'ma' : country.value.toLowerCase();
    const place = city ? city.value.toLowerCase() :
      (country.value === initialCountry && (!expectedCountry || expectedCountry===code) ? territory : '');
    links.forEach((a,i)=>{
      const u = new URL(paths[i],location.origin);
      u.searchParams.set('lang',lang);
      const generalPrices = city && i===3;
      if (!generalPrices) {
        u.searchParams.set('country',code);
        if (place && /^[a-z0-9-]{1,64}$/.test(place)) u.searchParams.set('territory',place);
      }
      a.textContent = row[i] + (generalPrices ? ' · SN / FR / US' : '');
      a.href = u.href;
    });
  }
  (city || country).addEventListener('change',sync);
  new MutationObserver(sync).observe(document.documentElement,{attributes:true,attributeFilter:['lang']});
  sync();
})();
