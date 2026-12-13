-- ============================================================
-- MAKEFILES (CHECKMAKE)
-- ============================================================

-- checkmake warns about duplicate targets, missing .PHONY lines, no all,
-- clean or test target, and recipes over 5 lines. It reads the file from
-- disk, so it runs on opening and saving, as Checkstyle does in Java. A
-- checkmake.ini beside the Makefile (or in a folder above) changes the rules.
-- It has no fixes to apply, so Space f still reindents (core.lua).
return function()
    local lint = require('lint')

    -- nvim-lint's --format is quoted and ends in \n for a shell; run without
    -- one, checkmake printed both into every message. It ends lines itself.
    lint.linters.checkmake.args = {
        '--format={{.LineNumber}}:{{.Rule}}:{{.Violation}}',
    }

    local function run_checkmake(buf)
        local file = vim.api.nvim_buf_get_name(buf)
        if vim.fn.filereadable(file) == 0 then
            return -- not saved yet
        end
        vim.api.nvim_buf_call(buf, function()
            lint.try_lint('checkmake', {
                cwd = vim.fs.root(buf, 'checkmake.ini') or vim.fs.dirname(file),
            })
        end)
    end

    local group = vim.api.nvim_create_augroup('checkmake', { clear = true })
    vim.api.nvim_create_autocmd('FileType', {
        group = group,
        pattern = 'make',
        callback = function(args)
            if vim.bo[args.buf].buftype ~= '' then
                return
            end
            vim.api.nvim_clear_autocmds({ group = group, buffer = args.buf })
            vim.api.nvim_create_autocmd('BufWritePost', {
                group = group,
                buffer = args.buf,
                callback = function() run_checkmake(args.buf) end,
            })
            run_checkmake(args.buf)
        end,
    })
end
