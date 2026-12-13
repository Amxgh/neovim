-- Mixes two 0xRRGGBB colours, taking `amount` of the first
local function mix(color, base, amount)
    local result = 0
    for _, place in ipairs({ 0x10000, 0x100, 1 }) do
        local a = math.floor(color / place) % 256
        local b = math.floor(base / place) % 256
        result = result + math.floor(a * amount + b * (1 - amount) + 0.5) * place
    end
    return result
end

-- Gives each heading a full-width bar tinted with its colour, and bold text.
-- Markview tints by blending towards the background, which comes out black
-- on this theme, so the bars are mixed here instead.
local function heading_bars()
    local bg = vim.api.nvim_get_hl(0, { name = 'Normal' }).bg or 0
    for level = 1, 6 do
        local fg = vim.api.nvim_get_hl(0, { name = 'MarkviewPalette' .. level }).fg
        if fg then
            vim.api.nvim_set_hl(0, 'MarkviewHeading' .. level, {
                fg = fg, bg = mix(fg, bg, 0.25), bold = true,
            })
        end
    end
end

-- The columns a window has for text, after the sign and number columns
local function text_width(win)
    return vim.api.nvim_win_get_width(win) - vim.fn.getwininfo(win)[1].textoff
end

-- Redraws a buffer, if Markview is showing it rendered
local function rerender(buffer)
    local state = require('markview.state')
    local buffer_state = state.get_buffer_state(buffer, false)
    if vim.api.nvim_buf_is_valid(buffer) and state.buf_attached(buffer)
        and buffer_state and buffer_state.enable
        and buffer ~= state.get_splitview_source() then
        require('markview').render(buffer)
    end
end

-- Whether any of the given rows takes more than one screen line in a window
-- that shows the buffer and wraps. A table at the end of the file has its
-- bottom border on the row after the last, which isn't shown.
local function any_row_wraps(buffer, rows)
    local last_row = vim.api.nvim_buf_line_count(buffer) - 1
    for _, win in ipairs(vim.fn.win_findbuf(buffer)) do
        if vim.wo[win].wrap then
            for row in pairs(rows) do
                local height = row <= last_row and vim.api.nvim_win_text_height(
                    win, { start_row = row, end_row = row })
                if height and height.all - height.fill > 1 then
                    return true
                end
            end
        end
    end
    return false
end

-- Markview only draws table borders when 'wrap' is off, so with markdown
-- wrapping (set below) tables came out as raw | pipes and |---| rows. That
-- is because Neovim wraps a line by its whole text, hidden markup included,
-- so a table can wrap even when what is drawn fits. Here each table is drawn
-- with 'wrap' briefly off. Once Markview has drawn everything, a table with
-- a row that wraps goes back to how Markview draws it with 'wrap' on.
local function draw_tables_while_wrapping()
    local markdown = require('markview.renderers.markdown')
    local renderer = require('markview.renderer')
    local draw_table, render = markdown.table, renderer.render

    -- The tables given borders in the render under way: each table's
    -- extmarks and the rows they are on
    local bordered = {}

    -- The width for text each window had when its tables were last checked
    local checked_width = {}

    markdown.table = function(buffer, item)
        local win = require('markview.utils').buf_getwin(buffer)
        if type(win) ~= 'number' or not vim.wo[win].wrap then
            return draw_table(buffer, item)
        end

        -- The table's extmarks are the new ones on its rows and on the lines
        -- either side, which hold its top and bottom borders
        local from = { math.max(item.range.row_start - 1, 0), 0 }
        local to = { item.range.row_end + 1, -1 }
        local existing = {}
        for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(
            buffer, markdown.ns, from, to, {})) do
            existing[mark[1]] = true
        end

        local ok, err
        vim.api.nvim_win_call(win, function()
            -- Turning 'wrap' off scrolls a long line at the top of the
            -- window back to its start, so the view is put back after.
            -- noautocmd, as Markview redraws the buffer when 'wrap' changes.
            local view = vim.fn.winsaveview()
            vim.cmd('noautocmd setlocal nowrap')
            ok, err = pcall(draw_table, buffer, item)
            vim.cmd('noautocmd setlocal wrap')
            vim.fn.winrestview(view)
        end)
        if not ok then
            error(err, 0)
        end

        local drawn = { item = item, marks = {}, rows = {} }
        for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(
            buffer, markdown.ns, from, to, {})) do
            if not existing[mark[1]] then
                table.insert(drawn.marks, mark[1])
                drawn.rows[mark[2]] = true
            end
        end
        table.insert(bordered, drawn)
    end

    -- Rows are measured after the whole render, as other parts of a row,
    -- such as `code`, are drawn separately and add to its width
    renderer.render = function(buffer, ...)
        bordered = {}
        render(buffer, ...)
        for _, drawn in ipairs(bordered) do
            if any_row_wraps(buffer, drawn.rows) then
                for _, mark in ipairs(drawn.marks) do
                    vim.api.nvim_buf_del_extmark(buffer, markdown.ns, mark)
                end
                draw_table(buffer, drawn.item)
            end
        end
        if #bordered > 0 then
            for _, win in ipairs(vim.fn.win_findbuf(buffer)) do
                checked_width[win] = text_width(win)
            end
        end
        bordered = {}
    end

    -- Check a window's tables again when its width for text changes: when
    -- it is resized, or a sign column appears for Markview's heading icons.
    -- Neovim only widens the sign column when it next redraws the screen,
    -- after the tables were measured, so this looks once each redraw ends.
    vim.api.nvim_set_decoration_provider(
        vim.api.nvim_create_namespace('markdown_tables'), {
            on_end = function()
                for win, width in pairs(checked_width) do
                    if not vim.api.nvim_win_is_valid(win) then
                        checked_width[win] = nil
                    elseif text_width(win) ~= width then
                        checked_width[win] = nil
                        local buffer = vim.api.nvim_win_get_buf(win)
                        vim.schedule(function() rerender(buffer) end)
                    end
                end
            end,
        })
end

-- Text indented four or more spaces (outside a list) is a code block in
-- Markdown, and with 'wrap' on Markview labels it "Indented" at the right
-- edge of its first line, drawn over any text that reaches that far. Here
-- the label makes way for the text instead: it stays at the right edge if
-- the line is short enough, and otherwise sits after the end of the line,
-- cut short or left out when there's no room.
local function keep_code_labels_off_text()
    local markdown = require('markview.renderers.markdown')
    local draw = markdown.indented_code_block

    markdown.indented_code_block = function(buffer, item)
        local row = item.range.row_start
        local existing = {}
        for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(
            buffer, markdown.ns, { row, 0 }, { row, -1 }, {})) do
            existing[mark[1]] = true
        end

        draw(buffer, item)

        for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(
            buffer, markdown.ns, { row, 0 }, { row, -1 }, { details = true })) do
            local id, col, details = mark[1], mark[3], mark[4]
            if not existing[id] and details.virt_text_pos == 'right_align' then
                vim.api.nvim_buf_set_extmark(buffer, markdown.ns, row, col, {
                    id = id,
                    virt_text = details.virt_text,
                    virt_text_pos = 'eol_right_align',
                    sign_text = details.sign_text,
                    sign_hl_group = details.sign_hl_group,
                    invalidate = true,
                    undo_restore = false,
                })
            end
        end
    end
end

-- ============================================================
-- LINTING AND FIXING (MARKDOWNLINT)
-- ============================================================

-- The files markdownlint-cli2 takes its rules from
local markdownlint_configs = {
    '.markdownlint-cli2.jsonc', '.markdownlint-cli2.yaml',
    '.markdownlint-cli2.cjs', '.markdownlint-cli2.mjs',
    '.markdownlint.jsonc', '.markdownlint.json',
    '.markdownlint.yaml', '.markdownlint.yml',
    '.markdownlint.cjs', '.markdownlint.mjs',
}

-- markdownlint-cli2 reads its rules from the folder it runs in: the nearest
-- one with a config, else the file's own folder
local function markdownlint_cwd(buf)
    local file = vim.api.nvim_buf_get_name(buf)
    return vim.fs.root(buf, markdownlint_configs)
        or (file ~= '' and vim.fs.dirname(file))
        or vim.fn.getcwd()
end

-- Lints the buffer's text (not the saved file), so it can run as you edit
local function run_markdownlint(buf)
    vim.api.nvim_buf_call(buf, function()
        require('lint').try_lint('markdownlint-cli2', { cwd = markdownlint_cwd(buf) })
    end)
end

-- Turns the buffer's lines from `before` into `after` by changing only the
-- lines that differ, so the cursor and marks stay where they were
local function apply_changes(buf, before, after)
    local hunks = vim.text.diff(
        table.concat(before, '\n') .. '\n',
        table.concat(after, '\n') .. '\n',
        { result_type = 'indices' }
    )
    -- From the end backwards, so the line numbers of earlier hunks hold
    for i = #hunks, 1, -1 do
        local start_a, count_a, start_b, count_b = unpack(hunks[i])
        local lines = vim.list_slice(after, start_b, start_b + count_b - 1)
        -- A hunk that only adds lines adds them after line start_a
        local first = count_a == 0 and start_a or start_a - 1
        vim.api.nvim_buf_set_lines(buf, first, first + count_a, true, lines)
    end
end

-- Rewraps paragraphs, list items and quotes to 80 columns, the limit
-- markdownlint's MD013 checks, which markdownlint can't fix itself. Prettier
-- also lines up tables and uses - for bullets. A project's own Prettier
-- config, if it has one, replaces these settings. Calls on_done(lines).
local function prettier_wrap(buf, lines, on_done)
    local file = vim.api.nvim_buf_get_name(buf)
    if file == '' then
        file = markdownlint_cwd(buf) .. '/untitled.md' -- for finding its config
    end
    vim.system({
        'prettier', '--stdin-filepath', file,
        '--prose-wrap', 'always',
        '--embedded-language-formatting', 'off', -- leave code blocks alone
        '--config-precedence', 'prefer-file',
    }, { stdin = table.concat(lines, '\n') .. '\n' }, vim.schedule_wrap(function(result)
        if result.code ~= 0 then
            vim.notify('Prettier failed:\n' .. result.stderr, vim.log.levels.ERROR)
            return
        end
        on_done(vim.split((result.stdout:gsub('\n$', '')), '\n', { plain = true }))
    end))
end

-- Fixes what markdownlint can: blank lines around headings and lists,
-- trailing spaces, list markers... It only fixes files, so it fixes a copy.
-- Calls on_done(lines).
local function markdownlint_fix(buf, lines, on_done)
    local copy = vim.fn.tempname() .. '.md'
    vim.fn.writefile(lines, copy)

    -- The : makes markdownlint-cli2 read the path as it is, not as a glob
    vim.system({ 'markdownlint-cli2', '--fix', ':' .. copy },
        { cwd = markdownlint_cwd(buf) },
        vim.schedule_wrap(function(result)
            local fixed = vim.fn.filereadable(copy) == 1 and vim.fn.readfile(copy)
            vim.fn.delete(copy)
            -- Exit code 1 means some problems need fixing by hand; 2 or
            -- more, that markdownlint-cli2 itself failed
            if result.code > 1 or not fixed then
                vim.notify('markdownlint-cli2 failed:\n' .. result.stderr,
                    vim.log.levels.ERROR)
                return
            end
            on_done(fixed)
        end))
end

-- Space f: Prettier wraps long lines, then markdownlint fixes what it can of
-- the rest. The differences come back as edits: as with Space f in other
-- languages, u undoes them and the file is left unsaved.
local function fix_markdown(buf)
    for _, cmd in ipairs({ 'prettier', 'markdownlint-cli2' }) do
        if vim.fn.executable(cmd) == 0 then
            vim.notify(cmd .. ' not found (see :Mason)', vim.log.levels.WARN)
            return
        end
    end
    local before = vim.api.nvim_buf_get_lines(buf, 0, -1, true)
    local tick = vim.api.nvim_buf_get_changedtick(buf)

    prettier_wrap(buf, before, function(wrapped)
        markdownlint_fix(buf, wrapped, function(fixed)
            -- Skip it if the buffer was closed or edited while they ran
            if vim.api.nvim_buf_is_valid(buf)
                and vim.api.nvim_buf_get_changedtick(buf) == tick then
                apply_changes(buf, before, fixed)
            end
        end)
    end)
end

return function()
    draw_tables_while_wrapping()
    keep_code_labels_off_text()

    require('markview').setup({
        preview = {
            -- Stay rendered while moving around and typing; only the line
            -- the cursor is on shows its raw markdown. 'no' (after an
            -- operator such as d) keeps that line raw until the motion.
            modes = { 'n', 'no', 'c', 'i' },
            hybrid_modes = { 'n', 'no', 'i' },
            linewise_hybrid_mode = true,
        },
        -- Markview's own indents for wrapped lines land mid-word, so nvim's
        -- breakindent (set below) indents them. That works from the real
        -- indentation, so list items keep it rather than Markview's padding.
        markdown = {
            block_quotes = { wrap = false },
            list_items = {
                wrap = false,
                marker_minus = { add_padding = false },
                marker_plus = { add_padding = false },
                marker_star = { add_padding = false },
                marker_dot = { add_padding = false },
                marker_parenthesis = { add_padding = false },
            },
        },
    })

    -- Markview resets its colours on startup and on every colorscheme
    -- change, so redo the bars just after it
    vim.api.nvim_create_autocmd({ 'VimEnter', 'ColorScheme' }, {
        callback = function()
            vim.schedule(heading_bars)
        end,
    })

    vim.api.nvim_create_autocmd('FileType', {
        pattern = 'markdown',
        callback = function(args)
            -- Wrap long lines between words, not mid-word, and line wrapped
            -- list items up with the text after their bullet
            vim.opt_local.linebreak = true
            vim.opt_local.breakindent = true
            vim.opt_local.breakindentopt = 'list:-1'

            vim.keymap.set('n', '<leader>mp', '<Cmd>Markview toggle<CR>', {
                buffer = args.buf,
                desc = 'Toggle Markdown inline preview',
            })
            vim.keymap.set('n', '<leader>ms', '<Cmd>Markview splitToggle<CR>', {
                buffer = args.buf,
                desc = 'Toggle Markdown split preview',
            })
        end,
    })

    -- markdownlint warnings show like any language's (Caps d lists them):
    -- on opening the file, on leaving Insert mode and after Normal-mode
    -- edits. Space f wraps long lines and fixes what it can, as Space f
    -- formats in other languages.
    local lint_group = vim.api.nvim_create_augroup('markdownlint', { clear = true })
    vim.api.nvim_create_autocmd('FileType', {
        group = lint_group,
        pattern = 'markdown',
        callback = function(args)
            -- Not in previews, such as Markview's split view
            if vim.bo[args.buf].buftype ~= '' then
                return
            end
            vim.api.nvim_clear_autocmds({ group = lint_group, buffer = args.buf })
            vim.api.nvim_create_autocmd({ 'InsertLeave', 'TextChanged' }, {
                group = lint_group,
                buffer = args.buf,
                callback = function() run_markdownlint(args.buf) end,
            })
            run_markdownlint(args.buf)

            vim.keymap.set('n', '<leader>f', function() fix_markdown(args.buf) end, {
                buffer = args.buf,
                desc = 'Wrap and fix Markdown (Prettier, markdownlint)',
            })
        end,
    })
end
