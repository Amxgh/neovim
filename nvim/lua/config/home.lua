-- ============================================================
-- HOME SCREEN
-- ============================================================

-- What `nvim` opens to with no file: a few keys and the recent files,
-- centred on pure black. Line numbers, the ~ lines, the statusline, the
-- ruler and the cursor are all off while it's up, so the only lit pixels
-- are the text, in dim colours (Home* in colors/tokyonight-oled.lua).
-- :Home brings it back.

local MAX_RECENT = 5
local MENU_WIDTH = 48

-- Half-block letters: each character cell holds two square "pixels", so the
-- strokes are an even 2 pixels thick with softly rounded corners. Coloured
-- with a left-to-right gradient (HomeLogoFrom to HomeLogoTo).
local logo = {
    '                                          ██                ',
    '                                                            ',
    '███████▄  ▄██████▄  ▄██████▄  ██      ██  ██  █████████████▄',
    '██    ██  ██    ██  ██    ██   ██    ██   ██  ██    ██    ██',
    '██    ██  ████████  ██    ██    ██  ██    ██  ██    ██    ██',
    '██    ██  ██        ██    ██     ████     ██  ██    ██    ██',
    '██    ██  ▀██████▀  ▀██████▀      ██      ██  ██    ██    ██',
}
local LOGO_WIDTH = vim.fn.strdisplaywidth(logo[1])

local function telescope(picker)
    return function() require('telescope.builtin')[picker]() end
end

-- Codicons from the Nerd Font
local actions = {
    { 'f', '\u{ea7b}', 'Find file', telescope('find_files') },
    { 'r', '\u{ea82}', 'Recent files', telescope('oldfiles') },
    { 'g', '\u{ea6d}', 'Search text', telescope('live_grep') },
    { 'e', '\u{ea83}', 'File explorer', function() require('oil').open() end },
    { 'n', '\u{ea7f}', 'New file', function() vim.cmd.enew() end },
    { 'q', '\u{ea76}', 'Quit', function() vim.cmd.quit() end },
}
local FILE_ICON = '\u{ea7b}'

-- Switched off in the home screen's window, and put back as it leaves
local window_options = {
    number = false,
    relativenumber = false,
    cursorline = false,
    cursorcolumn = false,
    signcolumn = 'no',
    foldcolumn = '0',
    colorcolumn = '',
    list = false,
    spell = false,
    wrap = false,
    fillchars = 'eob: ', -- no ~ below the text
}

local group = vim.api.nvim_create_augroup('home', { clear = true })
local ns = vim.api.nvim_create_namespace('home')
local buf    -- the home buffer, while it's open
local shown = {} -- the recent files on screen, for the number keys
local render

-- ------------------------------------------------------------
-- Recent files
-- ------------------------------------------------------------

-- Help pages, plugin files, git messages and temporary files aren't worth
-- listing
local skip = { vim.env.VIMRUNTIME, vim.fn.stdpath('data'), '/tmp/' }
local exists = {}   -- path -> true or false, once checked
local checking = {}

local function wanted(path)
    if path:sub(1, 1) ~= '/' or path:find('/.git/', 1, true) or exists[path] == false then
        return false
    end
    for _, prefix in ipairs(skip) do
        if vim.startswith(path, prefix) then
            return false
        end
    end
    return true
end

-- Most recent files are on /mnt/c, where checking that one still exists
-- takes a few ms. So the list shows straight away and is checked in the
-- background: a file that's gone drops out and the next one moves up.
local function recent_files()
    local files = {}
    for _, path in ipairs(vim.v.oldfiles) do
        if #files == MAX_RECENT then
            break
        end
        if wanted(path) then
            table.insert(files, path)
            if exists[path] == nil and not checking[path] then
                checking[path] = true
                vim.uv.fs_stat(path, function(_, stat)
                    vim.schedule(function()
                        checking[path] = nil
                        exists[path] = stat ~= nil and stat.type == 'file'
                        if not exists[path] then
                            render()
                        end
                    end)
                end)
            end
        end
    end
    return files
end

-- ------------------------------------------------------------
-- Drawing
-- ------------------------------------------------------------

local width_of = vim.fn.strdisplaywidth

-- One highlight group per logo column, blending HomeLogoFrom into
-- HomeLogoTo. Set on every draw, so they follow a colorscheme reload.
local function logo_colours()
    local from = vim.api.nvim_get_hl(0, { name = 'HomeLogoFrom', link = false }).fg
    local to = vim.api.nvim_get_hl(0, { name = 'HomeLogoTo', link = false }).fg
    for col = 1, LOGO_WIDTH do
        local hl = { link = 'HomeTitle' }
        if from and to then
            local t = (col - 1) / (LOGO_WIDTH - 1)
            local fg = 0
            for _, shift in ipairs({ 16, 8, 0 }) do
                local a = bit.band(bit.rshift(from, shift), 0xff)
                local b = bit.band(bit.rshift(to, shift), 0xff)
                fg = fg + bit.lshift(math.floor(a + (b - a) * t + 0.5), shift)
            end
            hl = { fg = fg }
        end
        vim.api.nvim_set_hl(0, 'HomeLogo' .. col, hl)
    end
end

-- A menu row: icon and label on the left, key on the right
local function menu_row(width, icon, icon_hl, label, detail, key)
    local left = width_of(icon) + 2 + width_of(label)
    local room = width - left - 2 - width_of(key)
    detail = detail or ''
    -- A long folder loses its start, so the file name always fits
    if width_of(detail) > room then
        detail = room > 3
            and '  …' .. vim.fn.strcharpart(detail, vim.fn.strchars(detail) - (room - 3))
            or ''
    end
    local gap = string.rep(' ', math.max(1, width - left - width_of(detail) - width_of(key)))
    return { { icon, icon_hl }, { '  ' .. label, 'HomeText' }, { detail, 'HomeDir' },
        { gap }, { key, 'HomeKey' } }
end

render = function()
    if not (buf and vim.api.nvim_buf_is_valid(buf)) then
        return
    end
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        return
    end
    local win_width = vim.api.nvim_win_get_width(win)
    local win_height = vim.api.nvim_win_get_height(win)

    shown = recent_files()
    local menu_width = math.min(MENU_WIDTH, win_width - 2)

    -- Drop the recent files, then the big logo, when the window is short
    local logo_rows = #logo + 2
    local menu_rows = #actions + 2
    local recent_rows = #shown > 0 and #shown + 1 or 0
    local big = win_width >= LOGO_WIDTH + 4 and win_height >= logo_rows + menu_rows
    if (big and logo_rows or 2) + menu_rows + recent_rows > win_height then
        shown, recent_rows = {}, 0
    end

    -- Each row is a list of { text, highlight } pieces, centred as a whole
    local rows = {}
    local first_key -- the row the cursor parks on
    local function add(pieces)
        table.insert(rows, pieces or {})
    end

    if big then
        logo_colours()
        for _, line in ipairs(logo) do
            local pieces, col = {}, 0
            for char in line:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
                col = col + 1
                table.insert(pieces, { char, char ~= ' ' and 'HomeLogo' .. col or nil })
            end
            add(pieces)
        end
        add()
    else
        add({ { 'n e o v i m', 'HomeTitle' } })
    end
    add()

    for _, action in ipairs(actions) do
        add(menu_row(menu_width, action[2], 'HomeIcon', action[3], nil, action[1]))
        first_key = first_key or #rows
    end

    if #shown > 0 then
        add()
    end
    for i, path in ipairs(shown) do
        add(menu_row(menu_width, FILE_ICON, 'HomeDir', vim.fn.fnamemodify(path, ':t'),
            '  ' .. vim.fn.fnamemodify(path, ':~:h'), tostring(i)))
    end

    -- Version, and startup time once lazy.nvim has measured it
    local v = vim.version()
    local footer = string.format('v%d.%d.%d', v.major, v.minor, v.patch)
    local ok, lazy = pcall(require, 'lazy')
    local ms = ok and lazy.stats().startuptime or 0
    if ms > 0 then
        footer = footer .. string.format('  ·  %d ms', math.floor(ms + 0.5))
    end
    add()
    add({ { footer, 'HomeFooter' } })

    local top = math.max(0, math.floor((win_height - #rows) / 2))
    local lines, marks = {}, {}
    local cursor_col = 0
    for _ = 1, top do
        table.insert(lines, '')
    end
    for i, row in ipairs(rows) do
        local text = ''
        for _, piece in ipairs(row) do
            text = text .. piece[1]
        end
        local left = math.max(0, math.floor((win_width - width_of(text)) / 2))
        if i == first_key then
            cursor_col = left
        end
        local col = left
        for _, piece in ipairs(row) do
            if piece[2] then
                table.insert(marks, { #lines, col, col + #piece[1], piece[2] })
            end
            col = col + #piece[1]
        end
        table.insert(lines, text == '' and '' or string.rep(' ', left) .. text)
    end

    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, mark in ipairs(marks) do
        vim.api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2],
            { end_col = mark[3], hl_group = mark[4] })
    end

    -- The cursor is hidden; park it on the first menu row
    vim.api.nvim_win_set_cursor(win, { top + first_key, cursor_col })
end

-- ------------------------------------------------------------
-- Statusline, ruler and cursor
-- ------------------------------------------------------------

local saved -- their settings, while the home screen has them off

local function update_ui()
    -- Leave things as they are under a float, such as Telescope's prompt
    if vim.api.nvim_win_get_config(0).relative ~= '' then
        return
    end
    local here = buf ~= nil and vim.api.nvim_get_current_buf() == buf
    if here and not saved then
        saved = { laststatus = vim.o.laststatus, ruler = vim.o.ruler, guicursor = vim.o.guicursor }
        vim.o.laststatus = 0
        vim.o.ruler = false
        -- HomeCursor has blend=100, which makes Nvim hide the cursor
        vim.o.guicursor = saved.guicursor .. ',n:block-HomeCursor'
    elseif not here and saved then
        vim.o.laststatus = saved.laststatus
        vim.o.ruler = saved.ruler
        vim.o.guicursor = saved.guicursor
        saved = nil
    end
end

-- ------------------------------------------------------------
-- Opening it
-- ------------------------------------------------------------

-- The empty buffer Nvim starts with
local function is_empty(b)
    return vim.api.nvim_buf_get_name(b) == ''
        and vim.bo[b].buftype == ''
        and not vim.bo[b].modified
        and vim.api.nvim_buf_line_count(b) == 1
        and vim.api.nvim_buf_get_lines(b, 0, 1, false)[1] == ''
end

local function open()
    local old = vim.api.nvim_get_current_buf()
    buf = vim.api.nvim_create_buf(false, true) -- unlisted, no file, no swap
    vim.bo[buf].bufhidden = 'wipe'
    vim.api.nvim_win_set_buf(0, buf)
    vim.bo[buf].filetype = 'home'
    for option, value in pairs(window_options) do
        vim.wo[0][0][option] = value
    end
    if is_empty(old) then
        pcall(vim.api.nvim_buf_delete, old, {})
    end

    local function map(key, fn)
        vim.keymap.set('n', key, fn, { buffer = buf, nowait = true, silent = true })
    end
    for _, action in ipairs(actions) do
        map(action[1], action[4])
    end
    for i = 1, MAX_RECENT do
        map(tostring(i), function()
            if shown[i] then
                vim.cmd.edit(vim.fn.fnameescape(shown[i]))
            end
        end)
    end
    -- i starts typing in a new file, as it would in an empty buffer
    map('i', function()
        vim.cmd.enew()
        vim.cmd.startinsert()
    end)

    -- Local window options carry over to the next buffer shown in the
    -- window, so give the window its usual ones back as this one leaves
    vim.api.nvim_create_autocmd('BufWinLeave', {
        group = group,
        buffer = buf,
        callback = function()
            if vim.api.nvim_win_get_buf(0) == buf then
                for option in pairs(window_options) do
                    vim.wo[0][0][option] = vim.go[option]
                end
            end
        end,
    })

    render()
    update_ui()
end

return function()
    vim.api.nvim_create_autocmd('VimEnter', {
        group = group,
        once = true,
        callback = function()
            if vim.fn.argc() == 0 and is_empty(0) and #vim.api.nvim_list_uis() > 0 then
                open()
            end
        end,
    })

    vim.api.nvim_create_autocmd('BufEnter', { group = group, callback = function() update_ui() end })
    vim.api.nvim_create_autocmd({ 'VimResized', 'WinResized' },
        { group = group, callback = function() render() end })
    -- Redraw with the startup time once lazy.nvim has it
    vim.api.nvim_create_autocmd('User', {
        group = group,
        pattern = 'LazyVimStarted',
        callback = function() render() end,
    })

    vim.api.nvim_create_user_command('Home', function() open() end,
        { desc = 'Show the home screen' })
end
