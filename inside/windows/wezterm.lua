-- WezTerm configuration, copied by SETUP.ps1 to
-- %USERPROFILE%\.wezterm.lua when there is none.
--
-- Lean on purpose: every shell in the distro lands in tmux, which owns tabs,
-- panes, scrollback and copy mode. This file opens the distro (and, on a key,
-- twentyx, PowerShell or cmd), picks the look, and keeps rendering cheap on
-- work PCs with integrated graphics.

local wezterm = require("wezterm")
local config = wezterm.config_builder()

-- WSL straight into the twentyy distro (fish -> tmux).
config.default_domain = "WSL:twentyy"

-- Built into WezTerm. SETUP.ps1 installs the Nerd Font for everything else.
config.font = wezterm.font("JetBrains Mono")
config.font_size = 14
-- Slightly narrower cells: fixes Nerd Font symbol overlap and box-drawing
-- alignment (git diff separators).
config.cell_width = 0.9
config.color_scheme = "Tokyo Night" -- matches btop/opencode

-- Integrated GPU only: OpenGL, at the panel's 60 Hz.
config.front_end = "OpenGL"
config.max_fps = 60

config.audible_bell = "Disabled"
config.window_decorations = "RESIZE"
config.window_padding = { left = 4, right = 4, top = 4, bottom = 0 }
config.hide_tab_bar_if_only_one_tab = true

local act = wezterm.action

-- Somewhere else than twentyy: every WSL distro (twentyx too), PowerShell, cmd.
local function places()
  local t = {}
  for _, d in ipairs(wezterm.default_wsl_domains()) do
    if not d.distribution:match("^docker%-desktop") then
      table.insert(t, { label = d.distribution, domain = { DomainName = d.name } })
    end
  end
  table.insert(t, { label = "PowerShell", domain = { DomainName = "local" }, args = { "powershell.exe", "-NoLogo" } })
  table.insert(t, { label = "cmd", domain = { DomainName = "local" }, args = { "cmd.exe" } })
  return t
end
config.launch_menu = places() -- right-click the + in the tab bar

-- Pick a place, then open it as a tab, a window, or a pane split "Right"/"Down".
local function open_in(how)
  return wezterm.action_callback(function(window, pane)
    local list, choices = places(), {}
    for i, p in ipairs(list) do choices[i] = { id = tostring(i), label = p.label } end
    window:perform_action(act.InputSelector({
      title = "Open in",
      choices = choices,
      fuzzy = true,
      action = wezterm.action_callback(function(w, p, id)
        if not id then return end
        local c = list[tonumber(id)]
        local cmd = { domain = c.domain, args = c.args }
        if how == "tab" then
          w:perform_action(act.SpawnCommandInNewTab(cmd), p)
        elseif how == "window" then
          w:perform_action(act.SpawnCommandInNewWindow(cmd), p)
        else
          w:perform_action(act.SplitPane({ direction = how, command = cmd }), p)
        end
      end),
    }), pane)
  end)
end

-- Shift+Enter as CSI u, which tmux and opencode read as a newline.
-- Alt+Enter is WezTerm's default fullscreen toggle; free it for the apps
-- (opencode and nvim bind it). tmux asks
-- for modifyOtherKeys (`extkeys` in tmux.conf) and forwards them as CSI u.
-- Ctrl+Shift+O/Y/D/E are free in WezTerm's defaults; Ctrl+Shift+T/N stay twentyy.
config.keys = {
  { key = "Enter", mods = "SHIFT", action = act.SendString("\x1b[13;2u") },
  { key = "Enter", mods = "ALT", action = act.DisableDefaultAssignment },
  { key = "O", mods = "CTRL|SHIFT", action = open_in("tab") },
  { key = "Y", mods = "CTRL|SHIFT", action = open_in("window") },
  { key = "D", mods = "CTRL|SHIFT", action = open_in("Right") },
  { key = "E", mods = "CTRL|SHIFT", action = open_in("Down") },
}

return config
