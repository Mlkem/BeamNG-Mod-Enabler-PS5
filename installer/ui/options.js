(function () {
  'use strict'
  const el = id => document.getElementById(id)
  const fields = [
    ['Graphics','Profile','Original|Performance|Balanced|Pro Enhanced|Pro Performance|Ultra · experimental|Unlocked · experimental'],
    ['Performance','Frame limit','Profile|30 FPS|40 FPS|60 FPS|120 FPS|Uncapped'],
    ['Performance','VSync','Profile|On|Off'],
    ['Graphics','Display request','Profile|1920 × 1080|2240 × 1260|2880 × 1620'],
    ['Graphics','Render scale','Profile|50%|67%|75%'],
    ['Graphics','Textures','Profile|Lowest|Low|Normal'],
    ['Graphics','Shadows','Profile|Low|Normal|High'],
    ['Graphics','Reflections','Profile|Off|Low|Normal'],
    ['Performance','Traffic target','Game default|0|2|4|6'],
    ['Graphics','Texture filtering','Profile|2×|4×|8×|16×'],
    ['Graphics','Upscaling','Profile|Custom FSR|PSSR · Pro only'],
    ['Performance','Frame meter','Off|FPS|FPS + frame times'],
    ['Compatibility','Terrain fallback','Standard (1.0.6)|Off|Extended · experimental'],
    ['Compatibility','Safe mode','Off|Pause repository mods'],
    ['Diagnostics','Local session record','Off|On'],
    ['Compatibility','Map test labels','Off|Show earlier results']
  ]
  const descriptions = [
    'Keep your original settings. Individual choices below override the profile.',
    'Lighter grass and shadows, 60% render scale and a 60 FPS target.',
    '16× filtering and better mirrors. Keeps the original render scale.',
    'PS5 Pro only. High mesh detail and shadows, low reflections and PSSR.',
    'PS5 Pro only. 50% render scale and lighter shadows with PSSR.',
    'PS5 Pro only. Requests 4K with 75% scale and reflections. May reduce stability.',
    'Removes the game cap and disables VSync. Tearing is possible. Does not enable 120 Hz.'
  ]
  const controls = fields.map(([group,title,values],i) => {
    const label=document.createElement('label')
    label.textContent=title
    const select=document.createElement('select')
    select.id='choice'+i
    values.split('|').forEach((v,n)=>select.add(new Option(v,n)))
    label.appendChild(select)
    el(group).querySelector('.fields').appendChild(label)
    return select
  })
  const defaults='0'.repeat(fields.length)
  const encode=()=>controls.map(c=>c.value).join('')
  let saved, backup, paused
  function show(group) {
    document.querySelectorAll('.page').forEach(n=>n.hidden=n.id!==group)
    document.querySelectorAll('[data-page]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.page===group)))
    el('savebar').hidden=group==='Home'||group==='Earth'
  }
  document.querySelectorAll('[data-page]').forEach(b=>b.onclick=()=>show(b.dataset.page))
  function update() {
    el('explain').textContent=descriptions[Number(controls[0].value)]
    el('chosen').textContent=controls[0].selectedOptions[0].textContent
    el('pending').textContent=saved===undefined?'Reading settings…':encode()!==saved?'Unsaved changes':'Saved choices'
  }
  function populate(s) {
    controls.forEach((c,i)=>c.value=s[i])
    update()
  }
  controls.forEach(c=>c.onchange=update)
  async function request(path,post) {
    const response=await fetch('/api/'+path,{method:post?'POST':'GET',cache:'no-store'})
    const data=await response.json()
    if(!data.ok)throw Error('Settings could not be saved.')
    return data
  }
  function accept(data) {
    saved=data.value; backup=data.backup; paused=data.paused
    el('restoreState').textContent=(backup?'Original graphics saved. ':'')+(paused?'Repository mods paused. ':'')
    populate(saved)
  }
  function error(e) { el('notice').textContent=e.message }
  async function save(value) {
    if(saved===undefined)return
    try {
      const data=await request('options/'+value,true)
      if(data.value!==value)throw Error('Readback did not match. Check storage and retry.')
      accept(data)
      el('notice').textContent='Saved. Start BeamNG with the updated mod installed to apply.'
    } catch(e) { error(e) }
  }
  el('apply').onclick=()=>save(encode())
  el('reset').onclick=()=>save(defaults)
  el('discard').onclick=()=>{if(saved!==undefined)populate(saved)}
  el('restoreGraphics').onclick=()=>{
    const v=encode()
    save(defaults.slice(0,11)+v.slice(11))
  }
  function report() {
    el('qr').textContent=''
    return fetch('/api/report',{cache:'no-store'}).then(r=>r.text()).then(t=>{
      el('summary').textContent=t||'No local session recorded. Enable recording, save, then play a map.'
      el('draft').hidden=!t
    }).catch(error)
  }
  el('clear').onclick=()=>request('clear-report',true).then(report).catch(error)
  el('draft').onclick=()=>{
    const body=el('summary').textContent+'\nFirmware: '+el('firmware').value+
      '\nMount: '+el('mount').value+'\nEnvironment: '+el('environment').value+
      '\nInstall: '+el('method').value+'\nExact versions and what happened: '
    const url='https://github.com/Mlkem/BeamNG-Mod-Enabler-PS5/issues/new?title='+encodeURIComponent('PS5 Freeroam report')+'&body='+encodeURIComponent(body)
    const qr=qrcode(0,'M')
    qr.addData(url);qr.make()
    el('qr').innerHTML=qr.createSvgTag(4,16)
    el('qr').scrollIntoView({block:'nearest'})
  }
  show('Home')
  request('options').then(accept).catch(error)
  report()
})()
