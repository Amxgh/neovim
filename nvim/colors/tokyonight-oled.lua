-- TokyoNight retuned for OLED screens.
--
-- The editor background is pure black so unused pixels switch off. Popups,
-- floats and the statusline sit one small step above black so they stay
-- distinct, and text keeps TokyoNight's soft lavender instead of stark white:
-- strong contrast (about 13:1) without the glare.

local colors = require('tokyonight.colors')

-- Registering 'oled' as a full TokyoNight style (rather than patching 'night'
-- in on_colors) makes TokyoNight blend everything it derives from the
-- background — selections, diffs, diagnostic tints — against black.
colors.styles.oled = function()
    return vim.tbl_extend('force', colors.styles.night, {
        bg = '#000000',           -- editor: true black, pixels off
        bg_dark = '#101219',      -- popups, floats, statusline: one step up
        bg_dark1 = '#08090d',
        bg_highlight = '#181a25', -- cursor line
        comment = '#636da6',      -- night's #565f89 is too dim on black
    })
end

-- setup() keeps these options, so TokyoNight's lualine theme (core.lua) gets
-- the OLED colours too; load() alone would leave it on the default style.
require('tokyonight').setup({
    style = 'oled',
    styles = {
        sidebars = 'normal', -- sidebar-style windows share the black background
    },

    on_colors = function(c)
        c.border = '#a0a0a0'          -- split lines: light gray, dimmer than text
        c.bg_visual = '#1f2d51'       -- slightly stronger selection
        c.diff.change = '#141a27'     -- night's tint vanishes against black
        c.terminal.black = '#15161e'  -- keep :terminal "black" off the bg
    end,

    on_highlights = function(hl, c)
        hl.ColorColumn = { bg = c.bg_dark }

        -- Line numbers: a quiet grey-blue, dimmer than comments, so they're
        -- there when you look for them. The cursor line's number is a step
        -- brighter, not TokyoNight's bold orange.
        local line_nr = { fg = c.dark3 }       -- #545c7e, about 3:1 on black
        hl.LineNr = line_nr
        hl.LineNrAbove = line_nr
        hl.LineNrBelow = line_nr
        hl.CursorLineNr = { fg = c.dark5 }     -- #737aa2

        -- Home screen (lua/config/home.lua): text only, on black
        hl.HomeLogoFrom = { fg = c.blue }      -- the logo's gradient, left
        hl.HomeLogoTo = { fg = c.magenta }     -- to right
        hl.HomeTitle = { fg = c.blue, bold = true } -- small title, narrow windows
        hl.HomeIcon = { fg = c.blue }
        hl.HomeKey = { fg = c.magenta }
        hl.HomeText = { fg = c.fg_dark }
        hl.HomeDir = { fg = c.comment }
        hl.HomeFooter = { fg = c.dark3 }
        hl.HomeCursor = { blend = 100, nocombine = true } -- hides the cursor
    end,
})
require('tokyonight').load()
