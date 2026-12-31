# Development bridge (`ps5dev`)

A BeamNG extension that runs Lua on the console from a file.

`prebuilt/ps5dev.zip` goes into `<user>/mods/` like any mod. With the overlay
the user folder is `/data/beamng/user`, so on the console's data partition:

```
/data/beamng/user/current/ps5dev/
  cmd.lua          command to run (checked every 0.5 s; a changed file runs)
  hello.txt        written at game start: user path, simple-menu flag, ...
  log.txt          one line per command
  out/<name>.txt   result
```

## Command format

```lua
-- name: mytest          (optional, default "result")
local r = { answer = 42 }
return jsonEncode(r)     -- written to out/mytest.txt
```

Use a new name for each command: the bridge only runs the file
again when its content changed. A command present when the game starts is
not run (write a new file after the game is up).

## Running UI JavaScript

```lua
be:executeJS("location.hash = '#/mods/repository';")
```

`window.beamng` is available in the page. To get data back, define a global
Lua function and call it from the page:

```lua
-- name: probe
ps5dev_js_cb1 = function(s)
  local f = io.open('/ps5dev/out/probe_js.txt', 'w')
  if f then f:write(tostring(s)); f:close() end
end
local js = [=[
(function(){
  var r = { title: document.querySelector('h1').textContent };
  window.beamng.sendEngineLua('ps5dev_js_cb1(' + JSON.stringify(JSON.stringify(r)) + ')');
})()
]=]
be:executeJS(js)
return 'sent'
```

The result lands in `out/probe_js.txt`. Use a file name different from the
command's own output file.

## Commands in this folder

- `hotswap-ps5repo.lua`: loads `ps5repo.lua` from the updated `/mods/ps5repo.zip`
  into the running game, so the change can be tested without a restart
- `repository-list-test.lua`: calls the repository functions and shows what
  the UI receives
- `ui-probe-detail-page.lua`: reads the mod details page

## Notes

- Anyone who can write to `ps5dev/cmd.lua` runs Lua inside the game. Remove
  `ps5dev.zip` from `mods/` when you do not need it.
- Commands run on the main thread in `onUpdate`. A long loop freezes the game.
