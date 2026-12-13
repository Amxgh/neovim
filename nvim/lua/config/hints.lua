-- ============================================================
-- KEY HINTS
-- ============================================================

-- Cheat sheets in the top-right corner. They never take the cursor, so every
-- key keeps working while one is open.
--
--   Caps ?    the Caps Lock keys (core.lua). Listed by hand below: keep them
--             in step with the mappings in core.lua.
--   Space ?   the leader keys that work in the current file, read from the
--             mappings themselves, so it needs no upkeep. Give a new leader
--             mapping a desc and it shows up here.
--
-- Pressing the key of the sheet that is open hides it; the other key swaps.

local caps_sections = {
    { 'Anywhere', {
        { 'Caps Caps', 'open or close oil (Caps alone: after a pause)' },
        { 'Caps f', 'find files' },
        { 'Caps g', 'search text in files' },
        { 'Caps b', 'open buffers' },
        { 'Caps r', 'recent files' },
        { 'Caps h', 'search help' },
        { 'Caps d', 'diagnostics' },
        { 'Caps /', 'search this buffer' },
        { 'Caps W', 'find Windows files (OneDrive)' },
        { 'Caps ?', 'show or hide these hints' },
    } },
    { 'In oil', {
        { 'Enter', 'open file or folder' },
        { '-', 'up one folder' },
        { 'Caps v s t', 'open in vertical split, split, tab' },
        { 'Caps p', 'preview' },
        { 'Caps .', 'show or hide dotfiles' },
        { 'Caps R', 'refresh' },
        { 'Caps w', 'go to the working folder' },
        { 'Caps c', 'make this the working folder' },
        { 'Caps o', 'open with the Windows default app' },
        { 'Caps `', 'terminal in this folder' },
    } },
    { 'Editing in oil (:w applies it)', {
        { 'edit a name', 'rename' },
        { 'dd', 'delete' },
        { 'o name', 'new file (name/ for a folder)' },
        { 'dd, then p', 'move (paste in another folder)' },
        { 'yy, then p', 'copy (paste in another folder)' },
    } },
    { 'In Telescope', {
        { 'Ctrl-n Ctrl-p', 'next, previous result' },
        { 'Enter', 'open' },
        { 'Ctrl-v x t', 'open in vertical split, split, tab' },
        { 'Ctrl-u Ctrl-d', 'scroll the preview' },
        { 'Caps', 'close' },
    } },
}

-- The leader keys of the current buffer: its own first (languages/*.lua set
-- them for a filetype), then the global ones it doesn't override
local function leader_sections()
    local leader = vim.g.mapleader or '\\'
    local name = leader == ' ' and 'Space' or leader

    -- Normal-mode mappings that start with the leader, as sorted rows
    local function rows(maps, skip)
        local result = {}
        for _, map in ipairs(maps) do
            local rest = map.lhs:sub(#leader + 1)
            local key = name .. ' ' .. rest
            if map.lhs:sub(1, #leader) == leader and rest ~= '' and not skip[key] then
                table.insert(result, { key, map.desc or map.rhs or '' })
            end
        end
        table.sort(result, function(a, b)
            if a[1]:lower() ~= b[1]:lower() then
                return a[1]:lower() < b[1]:lower()
            end
            return a[1] < b[1]
        end)
        return result
    end

    local own = rows(vim.api.nvim_buf_get_keymap(0, 'n'), {})
    local overridden = {}
    for _, row in ipairs(own) do
        overridden[row[1]] = true
    end

    local sections = {}
    if #own > 0 then
        local ft = vim.bo.filetype
        table.insert(sections, { 'In this file' .. (ft ~= '' and ' (' .. ft .. ')' or ''), own })
    end
    table.insert(sections, { 'Anywhere', rows(vim.api.nvim_get_keymap('n'), overridden) })
    return sections
end

local sheets = {
    caps = { title = ' Caps keys ', sections = function() return caps_sections end },
    leader = { title = ' Space keys ', sections = leader_sections },
}

local ns = vim.api.nvim_create_namespace('hints')
local win, shown -- the open float, and which sheet it shows

-- A buffer with the sheet: section titles, then keys and what they do
local function build(sections)
    local keys_width = 0
    for _, section in ipairs(sections) do
        for _, row in ipairs(section[2]) do
            keys_width = math.max(keys_width, #row[1])
        end
    end

    local lines, highlights = {}, {}
    for i, section in ipairs(sections) do
        if i > 1 then
            table.insert(lines, '')
        end
        table.insert(lines, ' ' .. section[1] .. ' ')
        table.insert(highlights, { #lines - 1, 1, 1 + #section[1], 'Title' })
        for _, row in ipairs(section[2]) do
            table.insert(lines, ('   %-' .. keys_width .. 's   %s '):format(row[1], row[2]))
            table.insert(highlights, { #lines - 1, 3, 3 + #row[1], 'Special' })
        end
    end

    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    for _, hl in ipairs(highlights) do
        vim.api.nvim_buf_set_extmark(buf, ns, hl[1], hl[2],
            { end_col = hl[3], hl_group = hl[4] })
    end
    vim.bo[buf].modifiable = false
    vim.bo[buf].bufhidden = 'wipe' -- gone once its window closes
    return buf, lines
end

local function open(sheet)
    local buf, lines = build(sheets[sheet].sections())
    local width = 0
    for _, line in ipairs(lines) do
        width = math.max(width, vim.fn.strdisplaywidth(line))
    end

    win = vim.api.nvim_open_win(buf, false, {
        relative = 'editor',
        anchor = 'NE',
        row = 0,
        col = vim.o.columns,
        width = math.min(width, vim.o.columns - 2),
        -- Leave room for the border, statusline and command line
        height = math.max(1, math.min(#lines, vim.o.lines - 4)),
        style = 'minimal',
        border = 'rounded',
        title = sheets[sheet].title,
        title_pos = 'center',
        focusable = false,
        zindex = 60, -- above Telescope (50)
    })
    vim.wo[win].wrap = false
    shown = sheet
end

local function close()
    if win and vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
    end
    win, shown = nil, nil
end

-- Floats belong to one tab page: in another tab, the key brings it over
local function is_open_here()
    return win ~= nil and vim.api.nvim_win_is_valid(win)
        and vim.api.nvim_win_get_tabpage(win) == vim.api.nvim_get_current_tabpage()
end

local function reopen()
    local sheet = shown
    close()
    open(sheet)
end

local group = vim.api.nvim_create_augroup('hints', { clear = true })

-- Keep it in the corner, and inside the screen, when the terminal resizes
vim.api.nvim_create_autocmd('VimResized', {
    group = group,
    callback = function()
        if is_open_here() then
            reopen()
        end
    end,
})

-- The leader keys depend on the file: list the new one's on moving to it
-- (not on entering a float such as Telescope's prompt)
vim.api.nvim_create_autocmd('BufEnter', {
    group = group,
    callback = function()
        if shown == 'leader' and is_open_here()
            and vim.api.nvim_win_get_config(0).relative == '' then
            reopen()
        end
    end,
})

local function toggle(sheet)
    local was_shown = is_open_here() and shown == sheet
    close()
    if not was_shown then
        open(sheet)
    end
end

return {
    caps = function() toggle('caps') end,
    leader = function() toggle('leader') end,
}
