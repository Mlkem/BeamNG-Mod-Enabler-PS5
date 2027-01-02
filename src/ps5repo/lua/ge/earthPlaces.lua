-- Pure location functions. A map pack's places.json uses [latitude,longitude,zoom,name,...].
local M={}
function M.valid(a,b)
  return type(a)=='number' and type(b)=='number' and math.abs(a)<=85.05 and math.abs(b)<=180
end
function M.coords(q)
  local a,b=q:match('^%s*([+-]?[%d%.]+)[,%s]+([+-]?[%d%.]+)%s*$')
  a,b=tonumber(a),tonumber(b)
  if M.valid(a,b) then return {lat=a,lon=b,name=string.format('%.5f, %.5f',a,b)} end
end
function M.search(rows,q)
  local c=M.coords(q)
  if c then return {c} end
  local result,first,rest={},{},{}
  q=q:lower():match('^%s*(.-)%s*$')
  for _,r in ipairs(rows) do
    local name=r[4]
    if type(name)=='string' and M.valid(r[1],r[2]) then
      local k=name:lower()
      local pos=k:find(q,1,true)
      if pos or (type(r[9])=='string' and r[9]:lower():find(q,1,true)) then
        local t=k==q and result or pos==1 and first or rest
        if #t<100 then t[#t+1]={lat=r[1],lon=r[2],name=name} end
      end
    end
  end
  for _,t in ipairs({first,rest}) do for _,v in ipairs(t) do if #result<100 then result[#result+1]=v end end end
  return result
end
function M.remember(t,p,limit,toggle)
  for i,v in ipairs(t) do
    if math.abs(v.lat-p.lat)<0.00001 and math.abs(v.lon-p.lon)<0.00001 then
      table.remove(t,i)
      if toggle then return false end
      break
    end
  end
  table.insert(t,1,{lat=p.lat,lon=p.lon,name=p.name,pack=p.pack})
  if #t>limit then table.remove(t) end
  return true
end
function M.move(p,x,y,zoom)
  local scale=360/(256*2^zoom)
  p.lon=(p.lon+x*scale+180)%360-180
  p.lat=math.max(-85,math.min(85,p.lat-y*scale*math.cos(math.rad(p.lat))))
end
return M
