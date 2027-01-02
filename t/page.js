// Pilote la vraie page dans Edge : node page.js <adresse> <ajouter|copier> <societe> <format>
const {chromium}=require('playwright-core');(async()=>{let [,,url,action,soc,k]=process.argv;
const b=await chromium.launch({channel:'msedge',headless:!process.env.VISIBLE});const p=await b.newPage({viewport:{width:1500,height:900}});const err=[];p.on('pageerror',e=>err.push(e.message));
await p.goto(url);
console.log('SOCIETE '+await p.$eval('#societe',s=>s.selectedOptions[0].text)+' BOUTONS '+await p.locator('.ajouter:visible').count());
console.log('PREREMPLI '+JSON.stringify(await p.evaluate(()=>['prenom','nom','poste','mail','tel','port','rue','ville'].map(i=>document.getElementById(i).value))));
if(soc!=='-')await p.selectOption('#societe',{label:soc});
for(const [a,v] of Object.entries({prenom:'Zoé',nom:'Exemple',poste:'Achats & Compta',tel:'0300000000',port:'0600000000',mail:'zoe@exemple.fr'}))await p.fill('#'+a,v);
console.log('MODELES '+await p.locator('.copier:visible').count()+' SOBRE '+await p.isChecked('#sobreNom')+' AVIS '+await p.textContent('#avisConfig'));
if(action==='forcer'){await p.check('#classique');action='ajouter';console.log('FORCE '+await p.locator('.ajouter:visible').count())}
await p.locator('.'+action+':visible').nth(+k).click();await p.waitForTimeout(action==='copier'?1500:4000);
console.log('MESSAGE '+await p.textContent('#etat'));console.log('ERREURS '+JSON.stringify(err));await p.screenshot({path:'page.png'});await b.close()})().catch(e=>{console.log('ERREURS '+e.message);process.exit(1)});
