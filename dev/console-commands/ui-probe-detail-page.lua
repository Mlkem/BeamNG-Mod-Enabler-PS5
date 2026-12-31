-- name: detailbtn
ps5dev_js_cb32 = function(s)
  local f = io.open('/ps5dev/out/detailbtn_js.txt', 'w')
  if f then f:write(tostring(s)); f:close() end
end
local js = [=[
(function(){
  var r = {};
  var sw = document.querySelector('[ng-switch="repoDetailCtrl.modData.subscribed"]');
  r.hasSwitch = !!sw;
  r.parentHtml = sw ? sw.outerHTML.replace(/\s+/g, ' ').slice(0, 700) : null;
  r.parentDisplay = sw ? getComputedStyle(sw).display : null;
  var par = sw;
  while (par && par !== document.body) { var cs = getComputedStyle(par); if (cs.display === 'none' || par.hasAttribute('ng-if') || par.hasAttribute('ng-show') || par.hasAttribute('ng-hide')) r.hiddenAncestor = (r.hiddenAncestor || '') + par.tagName + '[' + (par.getAttribute('ng-if') || par.getAttribute('ng-show') || par.getAttribute('ng-hide')) + ']=' + cs.display + ' ; '; par = par.parentElement; }
  r.mdButtons = document.querySelectorAll('md-button').length;
  r.simplemenu = !!(window.beamng && window.beamng.simplemenu);
  window.beamng.sendEngineLua('ps5dev_js_cb32(' + JSON.stringify(JSON.stringify(r)) + ')');
})()
]=]
be:executeJS(js)
return 'sent'
