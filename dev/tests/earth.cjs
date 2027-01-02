// Run with the official releases/latest and index.json responses as arguments.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const [release,catalogue]=process.argv.slice(2).map(p=>JSON.parse(fs.readFileSync(p,'utf8').replace(/^\uFEFF/,'')))
const controls={}, get=id=>controls[id]??={options:[],value:'',add(x){this.options.push(x)}}
let bytes,requests=[],fail=false
async function fetch(url,opts){
  assert.equal(opts.method,'POST')
  assert.equal(opts.headers['X-EarthNG'],'1')
  const path=url.slice('/api/earth/'.length)
  requests.push(path)
  const reply=data=>({ok:true,json:async()=>data})
  if(path==='latest')return reply(release)
  if(path==='catalogue')return reply(catalogue)
  if(path==='cancel')return reply({})
  if(path==='next')return reply(fail?{ok:false,message:'Verification failed'}:{bytes,total:bytes})
  bytes=Number(path.split('/')[3])
  assert(bytes>0)
  return reply({bytes:0,total:bytes})
}
vm.runInNewContext(fs.readFileSync('installer/ui/earth.js','utf8'),{
  document:{getElementById:get,querySelectorAll:()=>[]},fetch,setTimeout:fn=>fn(),Option:function(text,value){this.text=text;this.value=value}
})
async function test(){
  assert.equal(requests.length,0)
  get('polygon').checked=get('flora').checked=true
  await get('earthLoad').onclick()
  const count=get('earthPacks').options.length
  assert(count>0,get('earthState').textContent)
  await get('earthInstall').onclick()
  assert.equal(requests.filter(r=>r.startsWith('release/')).length,3)
  await get('earthPolygonOnly').onclick()
  assert(requests.at(-2).startsWith('release/polygon/'))
  assert.equal(requests.filter(r=>r.startsWith('release/')).length,4)
  assert.match(get('earthState').textContent,/Verified/)
  get('earthFilter').value='nova scotia'
  get('earthFilter').oninput()
  const list=get('earthPacks')
  assert.equal(list.options.length,1)
  list.value=list.options[0].value
  fail=true
  await get('earthPack').onclick()
  assert(requests.some(r=>r.startsWith('pack/nova-scotia/0/')))
  assert.equal(requests.at(-1),'next')
  assert.equal(get('earthState').textContent,'Verification failed')
  release.assets.find(a=>a.name==='earthng_planet.zip').digest=''
  await get('earthLoad').onclick()
  assert.equal(get('earthChoices').hidden,true)
  console.log('Installer UI passed',release.tag_name,count,'packs, simulated transfers')
}
test().catch(e=>{console.error(e);process.exitCode=1})
