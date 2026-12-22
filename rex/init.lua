-- Rex config, migrated from tmux (~/.config/tmux/tmux.conf + tmux.reset.conf, prefix ^a).
-- Ghostty and WezTerm configs bind no keys that Rex can take over.

-- Prefix pass-through: ^a ^a sends ctrl+a to the program.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Close the focused pane; on a tab's last pane close the tab, as tmux does (Rex's pane.close leaves the last pane alone)
rex.action{
  name = "pane_close_or_tab",
  title = "Close Pane or Tab",
  run = function(ctx)
    local view = rex.session.view{}
    for _, w in ipairs(view and view.windows or {}) do
      local n, here = 0, false
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          n = n + 1
          if b.block_id == ctx.block_id then here = true end
        end
      end
      if here and n == 1 then
        rex.client.queue("client.tab.close", {})
        return
      end
    end
    rex.client.queue("pane.close", {})
  end,
}

-- tmux.reset.conf
rex.bind("ctrl+a>ctrl+c", "client.tab.new") -- :5 bind ^C new-window -c "$HOME" (opens in the current pane's folder)
rex.bind("ctrl+a>shift+h", "client.tab.previous") -- :21
rex.bind("ctrl+a>shift+l", "client.tab.next") -- :22
rex.bind("ctrl+a>r", "client.tab.rename") -- :24
rex.bind("ctrl+a>z", "pane.zoom") -- :35
rex.bind("ctrl+a>shift+\\", "pane.split", { direction = "down" }) -- :38
rex.bind("ctrl+a>s", "pane.split", { direction = "down" }) -- :39
rex.bind("ctrl+a>v", "pane.split", { direction = "right" }) -- :40
rex.bind("ctrl+a>shift+'", "session.switch") -- :41
rex.bind("ctrl+a>,", "pane.resize", { amount = 20, direction = "left" }) -- :46
rex.bind("ctrl+a>.", "pane.resize", { amount = 20, direction = "right" }) -- :47
rex.bind("ctrl+a>-", "pane.resize", { amount = 7, direction = "down" }) -- :48
rex.bind("ctrl+a>=", "pane.resize", { amount = 7, direction = "up" }) -- :49
rex.bind("ctrl+a>c", "pane_close_or_tab") -- :53 bind c kill-pane (last pane closes the tab, as in tmux)
rex.bind("ctrl+a>x", "pane.move", { direction = "down" }) -- :54
rex.bind("ctrl+a>o", "session.switch") -- :55 bind S choose-session (moved to o, as tmux-sessionx's @sessionx-bind)
rex.bind("ctrl+a>shift+r", "client.config.reload") -- :58
rex.bind("ctrl+a>[", "pane.copy_mode.enter") -- :8 bind -T prefix [ copy-mode (same as shift+cmd+c)

-- Repeat mode for tmux `bind -r` (enter with ^a ctrl+r, leave with enter or escape)
rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>ctrl+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")
rex.bind("repeat/,", "pane.resize", { amount = 20, direction = "left" }) -- :46
rex.bind("repeat/.", "pane.resize", { amount = 20, direction = "right" }) -- :47
rex.bind("repeat/-", "pane.resize", { amount = 7, direction = "down" }) -- :48
rex.bind("repeat/=", "pane.resize", { amount = 7, direction = "up" }) -- :49

-- Pane focus, as vim-tmux-navigator did (no prefix). Rex can't tell when vim is running: these keys never reach vim or the shell.
rex.bind("ctrl+h", "pane.focus", { direction = "left" })
rex.bind("ctrl+j", "pane.focus", { direction = "down" })
rex.bind("ctrl+k", "pane.focus", { direction = "up" })
rex.bind("ctrl+l", "pane.focus", { direction = "right" })

-- Floating panes, tmux style (ctrl+a t as tmux-floax's @floax-bind 't')
rex.bind("ctrl+a>t", "pane.new_floating")
rex.bind("ctrl+a>f", "pane_float_toggle")
rex.bind("ctrl+a>m", "pane.minimize_floating")
rex.bind("ctrl+a>shift+m", "pane.minimize_all_floating")
rex.bind("ctrl+a>shift+f", "floating_pick")

-- Find the window and layer that hold a block.
local function find_block(view, block_id)
  for _, w in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w, layer end
      end
    end
  end
end

-- Float the pane, or put a floating pane back into the layout (beside the first tiled pane).
rex.action{
  name = "pane_float_toggle",
  title = "Float or Dock Pane",
  run = function(ctx)
    local w, layer = find_block(rex.session.view{}, ctx.block_id)
    if not layer or layer.kind ~= "floating" then
      rex.client.queue("pane.float", {})
      return
    end
    for _, l in ipairs(w.layers) do
      if l.kind == "tiled" and l.blocks and l.blocks[1] then
        local _, err = rex.session.move_block{
          block_id = ctx.block_id,
          anchor_block_id = l.blocks[1].block_id,
          direction = "horizontal",
        }
        if err then error(err, 0) end
        rex.session.focus_block{ block_id = ctx.block_id }
        return
      end
    end
    error("No tiled pane in this tab to dock beside", 0)
  end,
}

-- Pick one of this tab's floating windows (minimized or not) and show it.
rex.action{
  name = "floating_pick",
  title = "Show Floating Window…",
  run = function(ctx)
    local view = rex.session.view{}
    local w = find_block(view, ctx.block_id)
    if not w then
      for _, x in ipairs(view and view.windows or {}) do
        if x.window_id == view.active_window_id then w = x end
      end
    end
    local items, home = {}, os.getenv("HOME")
    for _, l in ipairs(w and w.layers or {}) do
      if l.kind == "floating" and l.blocks and l.blocks[1] then
        local name, dir = l.blocks[1].label or "pane", ""
        local ok, p = pcall(rex.block.call, "com.superlogical.terminal", "process", { block_id = l.blocks[1].block_id })
        if ok and type(p) == "table" and p.foreground then
          name = p.foreground.name or name
          dir = (p.foreground.cwd or ""):gsub("^" .. home:gsub("%p", "%%%0"), "~")
        end
        items[#items + 1] = {
          id = l.layer_id,
          title = #items + 1 .. ". " .. name,
          subtitle = dir .. (l.state == "minimized" and "  (minimized)" or ""),
        }
      end
    end
    if #items == 0 then error("No floating windows in this tab", 0) end
    local id = rex.ui.pick{ title = "Floating windows", placeholder = "Filter", items = items }
    if id == nil then return end
    -- Shows the window. The app may keep keyboard focus on the old pane (it ignores focus set from Lua,
    -- and client calls fail after rex.ui.pick), so click the window to type in it.
    local _, err = rex.session.set_layer_state{ layer_id = id, state = "normal", focus = true }
    if err then error(err, 0) end
  end,
}

-- Float mode: move and resize the focused floating window (ctrl+a g, then h/j/k/l, shift+h/j/k/l, c; enter or esc leaves)
local function floating_layer(ctx)
  local _, layer = find_block(rex.session.view{}, ctx.block_id)
  if not layer or layer.kind ~= "floating" then error("Focus a floating window first", 0) end
  return layer
end

local function set_bounds(layer, x, y, w, h)
  w = math.max(0.1, math.min(w, 1))
  h = math.max(0.1, math.min(h, 1))
  x = math.max(0, math.min(x, 1 - w))
  y = math.max(0, math.min(y, 1 - h))
  local _, err = rex.session.resize_layer{ layer_id = layer.layer_id, bounds = { x, y, w, h } }
  if err then error(err, 0) end
end

rex.action{
  name = "float_move",
  title = "Move Floating Window",
  args = { dx = "number?", dy = "number?" },
  run = function(ctx, args)
    local l = floating_layer(ctx)
    local b = l.bounds
    set_bounds(l, b[1] + (args.dx or 0), b[2] + (args.dy or 0), b[3], b[4])
  end,
}

rex.action{
  name = "float_resize",
  title = "Resize Floating Window",
  args = { dw = "number?", dh = "number?" },
  run = function(ctx, args)
    local l = floating_layer(ctx)
    local b = l.bounds
    set_bounds(l, b[1], b[2], b[3] + (args.dw or 0), b[4] + (args.dh or 0))
  end,
}

rex.action{
  name = "float_center",
  title = "Center Floating Window",
  run = function(ctx)
    local l = floating_layer(ctx)
    local b = l.bounds
    set_bounds(l, (1 - b[3]) / 2, (1 - b[4]) / 2, b[3], b[4])
  end,
}

rex.mode("float", { exclusive = true })
rex.bind("ctrl+a>g", "client.mode.enter", { name = "float" })
rex.bind("float/enter", "client.mode.exit")
rex.bind("float/escape", "client.mode.exit")
rex.bind("float/h", "float_move", { dx = -0.05 })
rex.bind("float/l", "float_move", { dx = 0.05 })
rex.bind("float/k", "float_move", { dy = -0.05 })
rex.bind("float/j", "float_move", { dy = 0.05 })
rex.bind("float/shift+h", "float_resize", { dw = -0.05 })
rex.bind("float/shift+l", "float_resize", { dw = 0.05 })
rex.bind("float/shift+k", "float_resize", { dh = -0.05 })
rex.bind("float/shift+j", "float_resize", { dh = 0.05 })
rex.bind("float/c", "float_center")

-- Help: ctrl+a ? lists every key above (reference only; update this list when a binding changes)
local help = {
  { "Panes",      "ctrl+a v",             "Split right" },
  { "Panes",      "ctrl+a s",             "Split down" },
  { "Panes",      "ctrl+a |",             "Split down" },
  { "Panes",      "ctrl+h / j / k / l",   "Focus pane left / down / up / right" },
  { "Panes",      "ctrl+a z",             "Zoom pane" },
  { "Panes",      "ctrl+a x",             "Move pane down" },
  { "Panes",      "ctrl+a c",             "Close pane (last pane closes the tab)" },
  { "Panes",      "ctrl+a , / .",         "Resize left / right by 20" },
  { "Panes",      "ctrl+a - / =",         "Resize down / up by 7" },
  { "Repeat mode", "ctrl+a ctrl+r",       "Enter repeat mode: , . - = resize again and again" },
  { "Repeat mode", "enter / esc",         "Leave repeat mode" },
  { "Tabs",       "ctrl+a ctrl+c",        "New tab" },
  { "Tabs",       "ctrl+a H / L",         "Previous / next tab" },
  { "Tabs",       "ctrl+a r",             "Rename tab" },
  { "Sessions",   "ctrl+a o",             "Change session" },
  { "Sessions",   "ctrl+a \"",            "Change session" },
  { "Floating",   "ctrl+a t",             "New floating pane" },
  { "Floating",   "ctrl+a f",             "Float pane, or put a floating pane back" },
  { "Floating",   "ctrl+a m",             "Minimize or show the floating window" },
  { "Floating",   "ctrl+a M",             "Minimize or show all floating windows" },
  { "Floating",   "ctrl+a F",             "Pick a floating window to show (click it to focus)" },
  { "Float mode", "ctrl+a g",             "Enter float mode (floating window must have focus)" },
  { "Float mode", "h / j / k / l",        "Move floating window by 5%" },
  { "Float mode", "H / L",                "Narrower / wider" },
  { "Float mode", "K / J",                "Shorter / taller" },
  { "Float mode", "c",                    "Center floating window" },
  { "Float mode", "enter / esc",          "Leave float mode" },
  { "Scroll",     "ctrl+a [",             "Copy mode: scroll and select with the keyboard (same as shift+cmd+c)" },
  { "Other",      "ctrl+a ctrl+a",        "Send ctrl+a to the program" },
  { "Other",      "ctrl+a R",             "Reload Rex config" },
  { "Other",      "ctrl+a ?",             "This list" },
}

rex.action{
  name = "keys_help",
  title = "Rex Keys (tmux style)…",
  run = function(ctx)
    local items = {}
    for i, h in ipairs(help) do
      items[i] = { id = tostring(i), title = h[2] .. "    " .. h[3], subtitle = h[1] }
    end
    rex.ui.pick{ title = "Rex keys (tmux style)", placeholder = "Filter keys", items = items }
  end,
}
rex.bind("ctrl+a>shift+/", "keys_help")
