-- Rex for Windows | migrated from Herdr
-- Save as %AppData%\rex\init.lua and run: rex config reload
local bind = rex.bind
local prefix = 'ctrl+n>'

-- Unbind built-in non-prefix Ctrl shortcuts from Rex's default_config.ini so they
-- reach the terminal/Neovim (keeps ctrl+h/j/k/l, ctrl+1..9, ctrl+b, ctrl+y, ctrl+shift+p/c/v).
for _, key in ipairs({
  'ctrl+d', 'ctrl+shift+d',
  'ctrl+shift+w', 'ctrl+shift+t',
  'ctrl+f', 'ctrl+p', 'ctrl+g',
  'ctrl+shift+enter',
}) do
  rex.unbind(key)
end

-- Panes
bind(prefix .. 'v', 'pane.split', { direction = 'right' })
bind(prefix .. 'h', 'pane.split', { direction = 'down' })
bind(prefix .. 'x', 'pane.close')
bind('alt+z', 'pane.zoom')
bind(prefix .. 'l', 'client.navigate.back')
bind(prefix .. '[', 'pane.copy_mode.enter')

local function should_pass_to_neovim(dir_key)
  -- The title distinguishes an inner split from an edge even when Rex can see the Neovim process.
  local ok_m, modes = pcall(rex.block.call, 'com.superlogical.terminal', 'modes', {})
  if ok_m and type(modes) == 'table' and modes.screen == 'alternate' then
    local ok_t, info = pcall(rex.block.call, 'com.superlogical.terminal', 'title', {})
    local title = ok_t and type(info) == 'table' and info.title
    if type(title) == 'string' then
      local dirs = title:match('%- Nvim%[([hjkl]*)%]$')
      if dirs ~= nil then
        return dirs:find(dir_key, 1, true) ~= nil
      end
      if title:match('%- Nvim$') then return true end
    end
  end
  local ok, proc = pcall(rex.block.call, 'com.superlogical.terminal', 'process', {})
  local name = ok and type(proc) == 'table' and proc.foreground and proc.foreground.name
  return type(name) == 'string' and name:lower():match('^n?vim') ~= nil
end

rex.action {
  name = 'focus_pane',
  title = 'Focus pane or pass through to Neovim',
  args = { direction = 'string', key = 'string' },
  run = function(_, args)
    if should_pass_to_neovim(args.key) then
      rex.client.queue('pane.send_key', { key = 'ctrl+' .. args.key })
      return
    end
    rex.client.queue('pane.focus', { direction = args.direction })
  end,
}

local directions = { h = 'left', j = 'down', k = 'up', l = 'right' }
for key, direction in pairs(directions) do
  bind('ctrl+' .. key, 'focus_pane', { direction = direction, key = key })
  bind('alt+shift+' .. key, 'pane.resize', { direction = direction, amount = 5 })
  -- Rex moves/rearranges panes rather than guaranteeing an exact swap.
  bind(prefix .. 'shift+' .. key, 'pane.move', { direction = direction })
end

-- Tabs (Rex windows)
rex.action {
  name = 'new_tab',
  title = 'New Tab',
  run = function(ctx)
    local ok, proc = pcall(rex.block.call, 'com.superlogical.terminal', 'process', {})
    local home = ok and type(proc) == 'table' and proc.home or nil
    local block = { flavor = 'com.superlogical.terminal.shell' }
    if type(home) == 'string' and home:match('^[A-Za-z]:\\') then
      block.options = { command = { 'wsl.exe', '~' }, shell = 'none' }
    end
    local res = rex.session.new_window {
      focus = true,
      layout = rex.layout.block(block),
    }
    if res and res.window_id and ctx.session_id then
      rex.client.queue('session.select', { session_id = ctx.session_id, window_id = res.window_id })
    end
  end,
}
bind(prefix .. 'c', 'new_tab')
bind('ctrl+shift+x', 'client.tab.close')
bind('alt+h', 'client.tab.previous')
bind('alt+left', 'client.tab.previous')
bind('alt+l', 'client.tab.next')
bind('alt+right', 'client.tab.next')
bind('alt+shift+,', 'client.tab.move', { direction = 'backward' })
bind('alt+shift+.', 'client.tab.move', { direction = 'forward' })

-- Workspaces (Rex sessions)
bind(prefix .. 'n', 'session.new')
bind(prefix .. 'w', 'session.switch')
bind(prefix .. 'u', 'session.previous')
bind(prefix .. 'i', 'session.next')

-- Ctrl+1..9: sessions on the current server, in server order.
-- Alt+1..9: tabs inside the session; enable Keep Go to Tab in the current session in Settings.
rex.action {
  name = 'goto_workspace',
  title = 'Go to numbered workspace',
  args = { index = 'integer' },
  run = function(ctx, args)
    local result = rex.call('session.list')
    if not result then return end
    local sessions = result.sessions or result
    local session = sessions[args.index]
    local id = session and (session.session_id or session.id)
    if id then rex.client.queue('session.select', { session_id = id }) end
  end,
}
for i = 1, 9 do
  bind('ctrl+' .. i, 'goto_workspace', { index = i })
  bind('alt+' .. i, 'client.tab.goto', { index = i })
end

-- UI / activity
bind('ctrl+b', 'client.sidebar.toggle')
bind(prefix .. 'g', 'pane.go_to')
bind('alt+r', 'client.config.reload')
-- Use the activity picker rather than falsely mapping agents to arbitrary panes.
bind('alt+j', 'pane.view_activity')
bind('alt+k', 'pane.view_activity')

-- Popups: terminal programs run on the active session's host.
local function popup(command, bounds, cwd)
  local options = { command = command, shell = 'none' }
  if cwd then options.cwd = cwd end
  return rex.session.new_layer {
    bounds = bounds,
    focus = true,
    layout = rex.layout.block {
      flavor = 'com.superlogical.terminal.shell',
      options = options,
    },
  }
end

rex.action {
  name = 'yazi_popup',
  title = 'Open Yazi',
  run = function()
    local ok, pwd = pcall(rex.block.call, 'com.superlogical.terminal', 'pwd', {})
    local cwd = ok and type(pwd) == 'table' and (pwd.cwd or pwd.path or pwd.pwd) or nil
    if type(cwd) ~= 'string' then cwd = nil end
    return popup({ 'yazi.exe' }, { 0.15, 0.15, 0.70, 0.70 }, cwd)
  end,
}
bind('ctrl+y', 'yazi_popup')
