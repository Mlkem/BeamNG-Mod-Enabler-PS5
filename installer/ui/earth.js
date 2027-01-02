;(function(){
  'use strict'
  const el=id=>document.getElementById(id)
  const state=el('earthState'),list=el('earthPacks'),bar=el('earthProgress')
  const size=n=>n>=1073741824?(n/1073741824).toFixed(2)+' GiB':(n/1048576).toFixed(1)+' MiB'
  let assets={},packs=[],cancel=false,busy=false
  const tell=t=>state.textContent=t
  async function api(path){
    const r=await fetch('/api/earth/'+path,{method:'POST',headers:{'X-EarthNG':'1'},cache:'no-store'})
    if(!r.ok)throw Error('Installer unavailable.')
    const data=await r.json()
    if(data.ok===false)throw Error(data.message)
    return data
  }
  function entry(type,id,tag,bytes,digest,title){
    if(!/^[a-z0-9-]{1,80}$/.test(id)||!Number.isSafeInteger(bytes)||bytes<22||
       bytes>8589934592||!/^[a-f0-9]{64}$/.test(digest))return null
    return {path:[type,id,tag,bytes,digest].join('/'),bytes,title}
  }
  function render(){
    const text=el('earthFilter').value.trim().toLowerCase()
    list.options.length=0
    packs.forEach((p,i)=>{
      if(p.title.toLowerCase().includes(text))list.add(new Option(p.title+' · '+size(p.bytes),i))
    })
    el('earthPack').disabled=busy||!list.options.length
  }
  function defaults(){
    return ['planet','polygon','flora','gallery'].filter(k=>k==='planet'||el(k).checked).map(k=>assets[k])
  }
  function total(){
    el('earthInstall').textContent='Install Planet · '+size(defaults().reduce((s,a)=>s+a.bytes,0))
  }
  function lock(value){
    busy=value
    el('earthCredits').hidden=value
    document.querySelectorAll('#Earth button,#Earth select,#Earth input,nav button').forEach(n=>n.disabled=value)
    el('earthCancel').disabled=false
    el('earthCancel').hidden=!value||bar.hidden
    if(!value)render()
  }
  el('earthLoad').onclick=async()=>{
    if(busy)return
    lock(true);tell('Checking GitHub…');el('earthChoices').hidden=true
    try{
      const r=await api('latest'),v=r.tag_name
      if(!/^v\d+\.\d+\.\d+$/.test(v)||r.draft||r.prerelease)throw Error('No stable EarthNG release found.')
      for(const k of ['planet','polygon','flora','gallery']){
        const name='earthng_'+k+'.zip'
        const a=r.assets.find(x=>x.name===name)
        const url='https://github.com/Alezx311/earthng/releases/download/'+v+'/'+name
        assets[k]=a&&a.browser_download_url===url&&entry('release',k,v,a.size,(a.digest||'').replace(/^sha256:/,''),name)
        if(!assets[k])throw Error('The release is missing a verified asset: '+name)
      }
      el('earthVersion').textContent='EarthNG '+v+' · '+(v==='v1.5.0'?'PS5 controller preview':'New upstream build. PS5 compatibility untested.')
      total();el('earthChoices').hidden=false
      packs=[];tell('Reading the official EarthNG catalogue…')
      const catalog=await api('catalogue')
      if(catalog.schema!=='earthng-index-v1')throw Error('Unknown catalogue format.')
      for(const c of catalog.countries){
        const a=c.whole
        if(!a||!a.sha256||a.key!=='packs/'+c.id+'/'+a.sha256.slice(0,16)+'/earthng_'+c.id+'.zip')continue
        const p=entry('pack',c.id,'0',a.size,a.sha256,c.title||c.id)
        if(p)packs.push(p)
      }
      packs.sort((a,b)=>a.title.localeCompare(b.title))
      tell(packs.length+' packs up to 8 GiB. Install Planet before downloading regions.')
    }catch(e){tell(e.message)}finally{lock(false)}
  }
  async function download(items){
    if(busy||items.some(x=>!x))return
    cancel=false;bar.hidden=false;bar.value=0;lock(true)
    const goal=items.reduce((sum,x)=>sum+x.bytes,0),start=Date.now()
    let done=0
    try{
      for(const item of items){
        if(cancel)throw Error('Cancelled. Previously verified files are still installed.')
        tell('Connecting for '+item.title+'…')
        let r=await api(item.path)
        while(r.active||r.bytes<item.bytes){
          if(cancel)throw Error('Cancelled. Previously verified files are still installed.')
          if(r.checking)tell('Checking installed '+item.title+'…')
          await new Promise(resolve=>setTimeout(resolve,1200))
          for(let retry=0;;retry++){
            try{r=await api('next');break}
            catch(e){
              if(e.name!=='TypeError'||retry>=3||cancel)throw e
              tell('Reconnecting to installer…')
              await new Promise(resolve=>setTimeout(resolve,1500))
            }
          }
          if(r.active===false&&r.bytes!==item.bytes)throw Error('Transfer stopped before verification.')
          const got=done+r.bytes
          bar.value=got/goal*100
          const left=got?Math.ceil((Date.now()-start)/1000*(goal-got)/got):0
          tell((r.checking?'Checking ':'')+item.title+' · '+size(got)+' / '+size(goal)+' · '+Math.floor(bar.value)+'%'+(r.checking?'':' · about '+left+'s left'))
        }
        if(r.bytes!==item.bytes||r.total!==item.bytes)throw Error('Incomplete download.')
        done+=item.bytes
      }
      tell('Verified and installed. Restart BeamNG after the mount cache finishes rebuilding.')
    }catch(e){
      if(cancel)await api('cancel').catch(()=>{})
      tell(e.name==='TypeError'?'Lost contact with the installer. The current file may still finish.':e.message)
    }
    finally{bar.hidden=true;lock(false)}
  }
  el('earthFilter').oninput=render
  for(const k of ['polygon','flora','gallery'])el(k).onchange=total
  el('earthInstall').onclick=()=>download(defaults())
  el('earthPolygonOnly').onclick=()=>download([assets.polygon])
  el('earthPack').onclick=()=>download([packs[Number(list.value)]])
  el('earthCancel').onclick=()=>{cancel=true;tell('Cancelling after this block…')}
})()
