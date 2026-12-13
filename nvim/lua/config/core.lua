
return function()

    -- ========================================================
    -- MASON
    -- ========================================================

    require('mason').setup()

    -- Installs any of these that are missing, in the background on startup,
    -- so a new computer needs no :MasonInstall. Names are Mason package names.
    require('mason-tool-installer').setup({
        ensure_installed = {
            'clangd',              -- C and C++ (cpp.lua)
            'jdtls',               -- Java (java.lua)
            'lua-language-server', -- Lua (lua.lua)
            'basedpyright',        -- Python types and completion (python.lua)
            'ruff',                -- Python linting and formatting (python.lua)
            'checkmake',           -- Makefile linting (make.lua)
            'tree-sitter-cli',     -- builds Tree-sitter parsers (below)
            -- Markdown linting and fixing (markdown.lua). 0.17.2 is the
            -- last version that runs on Node 18; newer ones need Node 22.
            { 'markdownlint-cli2', version = '0.17.2' },
            'prettier',            -- wraps long Markdown lines (markdown.lua)
            -- Kept at the version this config was set up with: a newer major
            -- version can reject a project's existing checkstyle.xml
            { 'checkstyle', version = 'checkstyle-10.24.0' },
        },
    })

    require('neoscroll').setup()
    -- No smear on the home screen, where the cursor is hidden
    require('smear_cursor').setup({ filetypes_disabled = { 'home' } })

    -- ========================================================
    -- STATUSLINE (lualine)
    -- ========================================================

    -- The bar at the bottom starts with the mode (NORMAL, INSERT, VISUAL...)
    -- in a block that changes colour with it. The theme is TokyoNight's own,
    -- which follows the OLED colours in colors/tokyonight-oled.lua: lualine
    -- reloads it when the colorscheme loads, after this runs.
    require('lualine').setup({
        options = {
            theme = 'tokyonight',
            globalstatus = true, -- one bar for the whole screen (laststatus=3)
        },
        sections = {
            lualine_a = { 'mode' },
            lualine_b = { 'branch', 'diff', 'diagnostics' },
            lualine_c = { 'filename' },
            lualine_x = { 'filetype' },
            lualine_y = { 'progress' },
            lualine_z = { 'location' },
        },
        -- Oil shows the folder instead of an oil:// name; fugitive the branch
        extensions = { 'oil', 'fugitive' },
    })

    -- The bar shows the mode, so drop the -- INSERT -- below it
    vim.o.showmode = false

    -- ========================================================
    -- CAPS LOCK: FILE EXPLORER (oil) AND FUZZY FINDER (Telescope)
    -- ========================================================

    -- PowerToys remaps Caps Lock to F13, which Windows Terminal sends as
    -- ESC [ 25 ~ (it sends nothing at all for F21 to F24). Shift+F1 reaches
    -- Neovim as F13 too. Caps Lock leads every oil and Telescope key, and
    -- each key after it does only one thing:
    --
    --   Caps Caps                  open or close oil (Caps alone does too, once
    --                              'timeoutlen' passes with no second key)
    --   Caps f g b r h d / W       Telescope, anywhere
    --   Caps ?                     show or hide these keys (lua/config/hints.lua)
    --   Caps v s t p . R w c o `   oil actions, in oil only
    local caps = '<F13>'

    -- Oil shows a directory as an ordinary buffer: move with the usual motions,
    -- edit a name to rename, dd to delete, add a line to create a file (end
    -- it with / for a directory), then :w to apply the changes.

    -- Opens the folder of the current file, with the cursor on that file; in
    -- oil, closes it and goes back to the file
    local function toggle_oil()
        if vim.bo.filetype == 'oil' then
            require('oil').close()
        else
            require('oil').open()
        end
    end
    vim.keymap.set('n', caps, toggle_oil, { desc = 'Open or close the file explorer' })
    vim.keymap.set('n', caps .. caps, toggle_oil, { desc = 'Open or close the file explorer' })

    require('oil').setup({
        columns = { 'icon' },                  -- just an icon and the name
        view_options = {
            show_hidden = true, -- dotfiles too
            -- No ../ line: - goes up a folder
            is_always_hidden = function(name) return name == '..' end,
        },
        use_default_keymaps = false,
        keymaps = {
            -- Moving around needs no Caps Lock
            ['<CR>'] = 'actions.select',               -- open file or folder
            ['-'] = { 'actions.parent', mode = 'n' },  -- up one folder

            [caps .. 'v'] = { 'actions.select', opts = { vertical = true } },
            [caps .. 's'] = { 'actions.select', opts = { horizontal = true } },
            [caps .. 't'] = { 'actions.select', opts = { tab = true } },
            [caps .. 'p'] = 'actions.preview',
            [caps .. '.'] = { 'actions.toggle_hidden', mode = 'n' },
            [caps .. 'R'] = 'actions.refresh',
            [caps .. 'w'] = { 'actions.open_cwd', mode = 'n' }, -- working directory
            [caps .. 'c'] = { 'actions.cd', mode = 'n' },       -- make this the working directory
            [caps .. 'o'] = 'actions.open_external',
            -- A shell in place of oil, started in this folder. When the shell
            -- exits, oil comes back in the same window. Esc leaves terminal
            -- mode, as everywhere.
            [caps .. '`'] = {
                desc = 'Open a terminal in this folder',
                mode = 'n',
                callback = function()
                    local dir = require('oil').get_current_dir()
                    if not dir then
                        vim.notify('Not a local folder', vim.log.levels.WARN)
                        return
                    end
                    local win = vim.api.nvim_get_current_win()
                    local oil_buf = vim.api.nvim_get_current_buf()
                    vim.cmd('enew') -- oil's buffer stays loaded (bufhidden=hide)
                    local term_buf = vim.api.nvim_get_current_buf()
                    -- With -i, Neovim's own TermClose autocmd (it deletes a
                    -- plain shell's buffer after a clean exit, closing a
                    -- split) leaves this one alone, so on_exit handles it
                    vim.fn.jobstart({ vim.o.shell, '-i' }, {
                        term = true,
                        cwd = dir,
                        on_exit = function()
                            -- Put oil back before the terminal buffer goes, so
                            -- the window stays open even when it is a split
                            if vim.api.nvim_win_is_valid(win)
                                and vim.api.nvim_win_get_buf(win) == term_buf then
                                if vim.api.nvim_buf_is_valid(oil_buf) then
                                    vim.api.nvim_win_set_buf(win, oil_buf)
                                else
                                    vim.api.nvim_win_call(win, function() require('oil').open(dir) end)
                                end
                            end
                            vim.schedule(function()
                                if vim.api.nvim_buf_is_valid(term_buf) then
                                    vim.api.nvim_buf_delete(term_buf, { force = true })
                                end
                            end)
                        end,
                    })
                    vim.cmd('startinsert')
                end,
            },
        },
    })

    local telescope = require('telescope.builtin')

    require('telescope').setup({
        defaults = {
            -- Caps Lock closes Telescope, rather than typing <F13> into its prompt
            mappings = {
                i = { [caps] = 'close' },
                n = { [caps] = 'close' },
            },
        },
    })

    vim.keymap.set('n', caps .. 'f', telescope.find_files, { desc = 'Find files' })
    vim.keymap.set('n', caps .. 'g', telescope.live_grep, { desc = 'Search text in files' })
    vim.keymap.set('n', caps .. 'b', telescope.buffers, { desc = 'Find open buffers' })
    vim.keymap.set('n', caps .. 'r', telescope.oldfiles, { desc = 'Find recent files' })
    vim.keymap.set('n', caps .. 'h', telescope.help_tags, { desc = 'Search help' })
    vim.keymap.set('n', caps .. 'd', telescope.diagnostics, { desc = 'List diagnostics' })
    vim.keymap.set('n', caps .. '/', telescope.current_buffer_fuzzy_find,
        { desc = 'Search this buffer' })

    -- Windows files are under /mnt/c, outside the working directory, so Caps f
    -- never sees them. OneDrive holds the Windows Desktop and Documents. WSL
    -- reads Windows files slowly, so this searches that folder, not all of C:.
    local windows_files = '/mnt/c/Users/Admin/OneDrive'
    vim.keymap.set('n', caps .. 'W', function()
        if vim.fn.isdirectory(windows_files) == 0 then
            vim.notify(windows_files .. ' not found (set windows_files in core.lua)',
                vim.log.levels.WARN)
            return
        end
        telescope.find_files({ cwd = windows_files, prompt_title = 'Find Windows files' })
    end, { desc = 'Find Windows files (OneDrive)' })

    vim.keymap.set('n', caps .. '?', require('config.hints').caps,
        { desc = 'Show or hide the Caps key hints' })
    -- The same for the leader keys, listed from the mappings (hints.lua)
    vim.keymap.set('n', '<leader>?', require('config.hints').leader,
        { desc = 'Show or hide these hints' })

    -- ========================================================
    -- TREESITTER
    -- ========================================================

    local treesitter = require('nvim-treesitter')
    local available_parsers = require('nvim-treesitter.parsers')

    vim.api.nvim_create_autocmd('FileType', {
        callback = function(args)
            local filetype = vim.bo[args.buf].filetype
            local lang = vim.treesitter.language.get_lang(filetype)
            if not lang or not available_parsers[lang] then
                return
            end

            local function attach()
                if not vim.api.nvim_buf_is_valid(args.buf)
                    or vim.bo[args.buf].filetype ~= filetype then
                    return
                end

                local ok, err = pcall(vim.treesitter.start, args.buf, lang)
                if not ok then
                    vim.notify(err, vim.log.levels.ERROR)
                    return
                end
                -- Indentation is left to nvim's own per-language rules: they
                -- follow the surrounding code, while Tree-sitter's counts
                -- nesting levels and drifts on code not indented by 4s.
            end

            if vim.list_contains(treesitter.get_installed('parsers'), lang) then
                attach()
            else
                treesitter.install({ lang }):await(function(err, success)
                    if success then
                        vim.schedule(attach)
                    else
                        vim.schedule(function()
                            vim.notify(
                                'Could not install Tree-sitter parser for '
                                    .. lang .. ': ' .. (err or 'installation failed'),
                                vim.log.levels.WARN
                            )
                        end)
                    end
                end)
            end
        end,
    })

    -- ========================================================
    -- LSP CAPABILITIES
    -- ========================================================

    local capabilities =
        require('cmp_nvim_lsp').default_capabilities()

    local cmp = require('cmp')
    cmp.setup({
        mapping = cmp.mapping.preset.insert(),
        sources = cmp.config.sources({
            { name = 'nvim_lsp' },
        }, {
            { name = 'path' },
        }),
    })

    require('nvim-autopairs').setup()
    cmp.event:on('confirm_done',
        require('nvim-autopairs.completion.cmp').on_confirm_done())

    -- Completing a shell command name scans every directory on the slow WSL
    -- PATH and freezes Neovim. This copy of the cmdline source stays quiet
    -- wherever Neovim would complete one: after the ! in :!cmd, :r !cmd,
    -- :w !cmd and :'<,'>!cmd, and after :terminal. Arguments typed after the
    -- command still complete as file names.
    local cmdline_source = require('cmp_cmdline').new()
    function cmdline_source:is_available()
        local before_cursor = vim.fn.getcmdline():sub(1, vim.fn.getcmdpos() - 1)
        return vim.fn.getcompletiontype(before_cursor) ~= 'shellcmd'
    end
    cmp.register_source('cmdline_no_shell', cmdline_source)

    cmp.setup.cmdline(':', {
        mapping = cmp.mapping.preset.cmdline(),
        sources = cmp.config.sources({
            { name = 'path' },
        }, {
            { name = 'cmdline_no_shell', option = { ignore_cmds = { 'Man' } } },
        }),
        matching = { disallow_symbol_nonprefix_matching = false },
    })

    -- ========================================================
    -- AUTOMATIC LANGUAGE CONFIGURATION
    -- ========================================================

    local languages_dir =
        vim.fn.stdpath('config') .. '/lua/config/languages'

    local language_files =
        vim.fn.globpath(languages_dir, '*.lua', false, true)

    for _, file in ipairs(language_files) do
        local language = vim.fn.fnamemodify(file, ':t:r')

        require('config.languages.' .. language)(capabilities)
    end

    -- ========================================================
    -- DIAGNOSTICS
    -- ========================================================

    vim.diagnostic.config({
        virtual_text = {
            prefix = '●',
            spacing = 2,
        },

        signs = true,
        underline = true,
        update_in_insert = false,
        severity_sort = true,

        float = {
            border = 'rounded',
            source = true,
        },
    })

    -- ========================================================
    -- QUICK FIX
    -- ========================================================

    -- Apply the server's top suggested fix for the error under the cursor
    vim.keymap.set('n', '<leader>a', function()
        local picked = false
        vim.lsp.buf.code_action({
            context = { only = { 'quickfix' } },
            filter = function()
                if picked then
                    return false
                end
                picked = true
                return true
            end,
            apply = true,
        })
    end, { desc = 'Apply suggested fix' })

    -- ========================================================
    -- FORMAT
    -- ========================================================

    -- Format with the language server; without one, reindent the file using
    -- the language's indent rules. Java sets its own Space f (java.lua) that
    -- adds braces first, which takes precedence in Java buffers.
    vim.keymap.set('n', '<leader>f', function()
        if #vim.lsp.get_clients({ bufnr = 0, method = 'textDocument/formatting' }) > 0 then
            vim.lsp.buf.format()
        elseif vim.bo.indentexpr ~= '' or vim.bo.cindent then
            local view = vim.fn.winsaveview()
            vim.cmd('keepjumps normal! gg=G')
            vim.fn.winrestview(view)
        else
            vim.notify('No formatter for ' .. vim.bo.filetype .. ' files',
                vim.log.levels.WARN)
        end
    end, { desc = 'Format file' })

    -- ========================================================
    -- WINDOW NAVIGATION
    -- ========================================================

    -- Alt+h/j/k/l moves to the window left/below/above/right, like Ctrl-w
    -- h/j/k/l but in one press, and from Insert, Visual and terminal mode too
    -- (Ctrl-w in a terminal goes to the shell). As in :help terminal-input.
    local directions = { h = 'left', j = 'below', k = 'above', l = 'right' }
    for key, direction in pairs(directions) do
        vim.keymap.set({ 'n', 'i', 'v', 't' }, '<M-' .. key .. '>',
            [[<C-\><C-n><C-w>]] .. key,
            { desc = 'Go to the window ' .. direction })
    end

    -- ========================================================
    -- YANK HIGHLIGHT
    -- ========================================================

    -- Briefly flash the text that was just yanked (yy, yiw, y in Visual...),
    -- in the IncSearch colour, for 150 ms. See :help vim.hl.on_yank()
    vim.api.nvim_create_autocmd('TextYankPost', {
        group = vim.api.nvim_create_augroup('yank_highlight', { clear = true }),
        callback = function()
            vim.hl.on_yank({ timeout = 150 })
        end,
    })

    -- ========================================================
    -- TERMINAL
    -- ========================================================

    -- The mappings suggested in :help terminal-input

    -- Esc leaves terminal mode, instead of Ctrl-\ Ctrl-n. Programs running in
    -- the terminal no longer receive Esc (fzf, a vim inside it, Claude Code).
    vim.keymap.set('t', '<Esc>', [[<C-\><C-n>]], { desc = 'Leave terminal mode' })

    -- Ctrl-R pastes a register, as in Insert mode: Ctrl-R " pastes the last
    -- yank, Ctrl-R a pastes register a
    vim.keymap.set('t', '<C-r>', function()
        return [[<C-\><C-n>"]] .. vim.fn.getcharstr() .. 'pi'
    end, { expr = true, desc = 'Paste a register' })

    -- ========================================================
    -- CURSOR MOVEMENT
    -- ========================================================

    -- Held h/l speed and line wrapping (lua/config/cursor.lua)
    require('config.cursor')()

    -- ========================================================
    -- HOME SCREEN
    -- ========================================================

    -- What plain `nvim` opens to (lua/config/home.lua)
    require('config.home')()

    -- ========================================================
    -- PDF AS TEXT
    -- ========================================================

    -- PDFs store ff, fi, fl, ffi, ffl and st as single "ligature" characters
    -- (U+FB00 to U+FB06), which a terminal squeezes into one cell. Spelt out,
    -- they read normally and searching for "modified" finds them.
    local ligatures = {
        ['\u{FB00}'] = 'ff', ['\u{FB01}'] = 'fi', ['\u{FB02}'] = 'fl',
        ['\u{FB03}'] = 'ffi', ['\u{FB04}'] = 'ffl',
        ['\u{FB05}'] = 'st', ['\u{FB06}'] = 'st',
    }

    -- Open PDFs as read-only text (needs pdftotext from poppler)
    if vim.fn.executable('pdftotext') == 1 then
        vim.api.nvim_create_autocmd('BufReadCmd', {
            group = vim.api.nvim_create_augroup('pdf_as_text', { clear = true }),
            pattern = '*.pdf',
            callback = function(ev)
                local text = vim.fn.systemlist({ 'pdftotext', '-layout', ev.match, '-' })
                for i, line in ipairs(text) do
                    -- The UTF-8 bytes of U+FB00 to U+FB06
                    text[i] = line:gsub('\239\172[\128-\134]', ligatures)
                end
                vim.bo[ev.buf].buftype = 'nofile' -- :w can never write text over the PDF
                vim.bo[ev.buf].modifiable = true
                vim.api.nvim_buf_set_lines(ev.buf, 0, -1, false, text)
                vim.bo[ev.buf].modifiable = false
            end,
        })
    end

end
