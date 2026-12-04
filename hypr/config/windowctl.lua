-- Window controls (design brief 3.1 + the user's spec): marking, multi-close, anchor/float,
-- maximize and layout reset. Exposed as the global `rice_win` (binds, and `hyprctl eval` for
-- scripts and checks).
--
--   Super+middle-click   mark / unmark the window under the cursor (accent edge, windowrules.lua)
--   Super+Q              close every marked window, or the active one if nothing is marked
--   Super+Shift+Space    un-anchor (float) / re-anchor (tile) the active window
--   Super+Shift+R        re-anchor every window you floated by hand on this workspace
--   Super+Shift+Q        clear all marks
--
-- Windows floated by a rule (dialogs, video, pickers) are never touched by the reset: only windows
-- carrying the "unanchored" tag, which toggle_anchor sets, are re-tiled.

local dsp = hl.dsp.window

local function sel(w) return "address:" .. w.address end

local function has_tag(w, tag)
    local t = w.tags
    if type(t) == "table" then
        for _, v in ipairs(t) do if v == tag then return true end end
        return false
    end
    return type(t) == "string" and (" " .. t .. " "):find(" " .. tag .. " ", 1, true) ~= nil
end

local function resolve(selector)
    if selector == nil then return hl.get_active_window() end
    return hl.get_window(selector)
end

-- Topmost visible window under the cursor: fullscreen/maximized first, then the most recently
-- focused floating window, then the tiled one.
local function window_at_cursor()
    local p = hl.get_cursor_pos()
    if not p then return nil end
    local best, best_rank, best_hist
    for _, w in ipairs(hl.get_windows({ mapped = true })) do
        if w.visible and not w.hidden then
            local x, y, sw, sh = w.at.x, w.at.y, w.size.x, w.size.y
            if p.x >= x and p.x < x + sw and p.y >= y and p.y < y + sh then
                local rank = ((w.fullscreen or 0) > 0 and 3) or (w.floating and 2) or 1
                local hist = w.focus_history_id or 1e9
                if not best or rank > best_rank or (rank == best_rank and hist < best_hist) then
                    best, best_rank, best_hist = w, rank, hist
                end
            end
        end
    end
    return best
end

-- Marks only count on workspaces you can see, so Super+Q never closes something off-screen.
local function visible_marked()
    local out = {}
    for _, w in ipairs(hl.get_windows({ tag = "marked" })) do
        if w.visible and not w.hidden then out[#out + 1] = w end
    end
    return out
end

rice_win = {}

function rice_win.toggle_mark(selector)
    local w = selector and resolve(selector) or window_at_cursor()
    if w then hl.dispatch(dsp.tag({ tag = "marked", window = sel(w) })) end
end

function rice_win.clear_marks()
    for _, w in ipairs(hl.get_windows({ tag = "marked" })) do
        hl.dispatch(dsp.tag({ tag = "-marked", window = sel(w) }))
    end
end

function rice_win.close(selector)
    if selector then
        local w = resolve(selector)
        if w then hl.dispatch(dsp.close({ window = sel(w) })) end
        return
    end
    local marked = visible_marked()
    if #marked > 0 then
        for _, w in ipairs(marked) do hl.dispatch(dsp.close({ window = sel(w) })) end
    else
        hl.dispatch(dsp.close())
    end
end

function rice_win.toggle_anchor(selector)
    local w = resolve(selector)
    if not w then return end
    if w.floating then
        hl.dispatch(dsp.tag({ tag = "-unanchored", window = sel(w) }))
        hl.dispatch(dsp.float({ action = "disable", window = sel(w) }))
    else
        hl.dispatch(dsp.tag({ tag = "+unanchored", window = sel(w) }))
        hl.dispatch(dsp.float({ action = "enable", window = sel(w) }))
        hl.dispatch(dsp.center({ window = sel(w) }))
    end
end

function rice_win.toggle_maximize(selector)
    local w = resolve(selector)
    if w then hl.dispatch(dsp.fullscreen({ mode = 1, window = sel(w) })) end
end

function rice_win.reset_layout()
    local ws = hl.get_active_workspace()
    for _, w in ipairs(hl.get_windows({ mapped = true, floating = true })) do
        if w.visible and has_tag(w, "unanchored") and (not ws or not w.workspace or w.workspace.name == ws.name) then
            hl.dispatch(dsp.tag({ tag = "-unanchored", window = sel(w) }))
            hl.dispatch(dsp.float({ action = "disable", window = sel(w) }))
        end
    end
end
