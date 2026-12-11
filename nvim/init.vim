
" Space is the leader key (for <leader>f, <leader>gt...). It must be set
" before any <leader> mapping is made, so it comes first.
let mapleader = ' '
" Space on its own does nothing, rather than moving the cursor right
nnoremap <Space> <Nop>

" Disable netrw in favour of oil
let g:loaded_netrw = 1
let g:loaded_netrwPlugin = 1

" ============================================================
" PLUGINS
" ============================================================

" lazy.nvim installs itself and the plugins on first start
" (lua/config/plugins.lua). Plugins must load before Lua modules configure them.
lua require('config.plugins')

" ============================================================
" FILETYPE AND SYNTAX HIGHLIGHTING
" ============================================================

" Enable filetype detection and indentation
filetype plugin indent on

" Enable syntax highlighting for all languages
syntax enable

" Enable true-color terminal support
set termguicolors

" Dark background
set background=dark

" ============================================================
" EDITOR SETTINGS
" ============================================================

set autoindent
set smartindent
set expandtab
set tabstop=4
set shiftwidth=4
set softtabstop=4

" Line numbers: the cursor line shows its own number, the others how far
" away they are (for 5j, 3dk...). Colours are in colors/tokyonight-oled.lua.
set number
set relativenumber
" Brighten only the cursor line's number, not the whole line
set cursorline
set cursorlineopt=number

" No line numbers in terminals (such as the Python runner)
augroup terminal_numbers
    autocmd!
    autocmd TermOpen * setlocal nonumber norelativenumber
augroup END

" Command-line completion
set wildmenu
set wildmode=longest:full,full

" One status bar for the whole screen, so windows split one above the other
" are divided by a thin line in the split-line colour (c.border in the theme)
set laststatus=3

" ============================================================
" LUA CONFIGURATION
" ============================================================

lua require('config.core')()

" ============================================================
" COLORSCHEME
" ============================================================

" TokyoNight with a true-black background for OLED (colors/tokyonight-oled.lua)
colorscheme tokyonight-oled
