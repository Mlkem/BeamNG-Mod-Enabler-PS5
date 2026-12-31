# Development bridge (`ps5dev`)

A small BeamNG extension that executes Lua on the console from a file, so the
game can be inspected and changed while it runs — no debugger, no remote
console needed.

`prebuilt/ps5dev.zip` goes into `<user folder>/mods/` like any mod. With the
overlay from this repository the user folder is `/data/beamng/user`, so on the
console's data partition the bridge lives at:

```
/data/beamng/user/current/ps5dev/
  cmd.lua      command to run (polled every 0.5 s; a changed file is executed)
  hello.txt    written when the game starts: user path, simple-menu flag, ...
  log.txt      one line per command
  out/<name>.txt   result of the command
```

## Command format

```lua
-- name: mytest          (optional; default "result")
local r = { answer = 42 }
return jsonEncode(r)     -- returned values are written to out/mytest.txt
```

The first line `-- name: <id>` sets the output file. Return values are dumped
with `dumps`; errors end up as `ERROR: ...` in the same file. `jsonEncode` is
the game's own encoder and gives readable output.

Tip: use a different name for every command. The bridge only re-runs the file
when its content changed, and the PS5 file system can take a while to report
new files.

## Running UI JavaScript

```lua
be:executeJS("location.hash = '#/mods/repository';")
```

`window.beamng` is available inside the UI. To get data back, define a global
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

The result lands in `out/probe_js.txt` (use a name different from the command's
own output file).

## Hot-swapping `ps5repo`

`console-commands/hotswap-ps5repo.lua` loads the Lua file from the updated
`/mods/ps5repo.zip` into the running game and re-applies the function patches,
so the bridge can be re-tested without restarting the game:

```powershell
.\tools\build-mods.ps1
# copy prebuilt\ps5repo.zip to <user>/mods/ps5repo.zip
# copy dev\console-commands\hotswap-ps5repo.lua to <user>/ps5dev\cmd.lua
```

`repository-list-test.lua` calls the repository functions and shows what the
UI would receive. `ui-probe-detail-page.lua` reads the mod details page.

## Notes

- Anyone who can write to `ps5dev/cmd.lua` runs arbitrary Lua inside the game.
  Remove `ps5dev.zip` from `mods/` when you do not need it.
- The bridge needs the writable user folder (overlay `startup.ini`).
- Commands run on the main thread inside `onUpdate`; a long busy loop freezes
  the game.
