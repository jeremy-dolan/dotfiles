" coloring
if has('termguicolors') && ($COLORTERM ==# 'truecolor')
  set termguicolors  "use gui colors (i.e., 24-bit) in terminal
endif
syntax on         "see :help highlight for info on tweaking coloration
colorscheme koehler

set hlsearch      "highlight (all) matching search results (in all windows)
set incsearch     "find search patterns as they are typed
set maxmempattern=15000 "handle base64 data better with syntax highlighting

" status bar
set ruler         "show line and col of cursor on satus bar
set showcmd       "show cmds (and dimensions of v selects) live on status bar

" mouse settings
set mouse=a       "TUI mouse support: text select, scroll wheel, window resize..

" display unprintable characters
set list
set listchars=
set listchars+=tab:»\          " marker, with ' ' for fill
set listchars+=trail:·         " trailing spaces
set listchars+=nbsp:␣          " nonbreaking space
hi SpecialKey ctermfg=DarkGray guifg=#505050  "subtle tab, trail, and nbsp
set listchars+=extends:>       " text continues beyond right edge
set listchars+=precedes:<      " text continues beyond left edge (highlight NonText)

" auto formatting
set nojoinspaces  "don't insert two spaces after a sentence with join(J)/format(gq)
set formatoptions+=j "remove comment leaders when joining lines

" indentation
set autoindent    "match previous line's indentation
set smartindent   "increase indent after a line starting with 'cinwords', or
                  "ending with '{'. Decrease indent when typing }, etc
inoremap # X#|  "override smartindent's unindenting of # comments
set expandtab     "use spaces to fill the appropriate amount of space for a tab
set tabstop=4     "display existing real tabs as 4 wide
set softtabstop=4 "tab/backspace operate with 4-column indentation steps
set shiftwidth=4  "for << and >> commands, ^T and ^D in insert mode

" navigation mappings - recenter screen on cursor after cursor jumps
inoremap <PageUp>   <C-o><C-u><C-o>zz
inoremap <PageDown> <C-o><C-d><C-o>zz
nnoremap <PageUp>   <C-u>zz
nnoremap <PageDown> <C-d>zz
"nnoremap { {zz
"nnoremap } }zz

"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
" Tell Vim to expect xterm-style modified cursor-key sequences from the Terminal
" The * means “modifier number goes here”, e.g. 3 = Alt/Meta.
execute "set <xUp>=\e[1;*A"
execute "set <xDown>=\e[1;*B"
execute "set <xRight>=\e[1;*C"
execute "set <xLeft>=\e[1;*D"

" Shift+Arrows: select text
nnoremap <S-Left>  v<Left>
nnoremap <S-Right> v<Right>
nnoremap <S-Up>    v<Up>
nnoremap <S-Down>  v<Down>
inoremap <S-Left>  <C-o>v<Left>
inoremap <S-Right> <C-o>v<Right>
inoremap <S-Up>    <C-o>v<Up>
inoremap <S-Down>  <C-o>v<Down>
" override default word/page jump behavior when already in visual mode
vnoremap <S-Left>  <Left>
vnoremap <S-Right> <Right>
vnoremap <S-Up>    <Up>
vnoremap <S-Down>  <Down>

" Option-Left/Right: move cursor by word in insert, normal, command-line, and visual modes
inoremap <M-Left>  <C-Left>
inoremap <M-Right> <C-Right>
nnoremap <M-Left>  <C-Left>
nnoremap <M-Right> <C-Right>
cnoremap <M-Left>  <C-Left>
cnoremap <M-Right> <C-Right>
xnoremap <M-Left>  <C-Left>
xnoremap <M-Right> <C-Right>

" Shift-Option-Left/Right: select by word
nnoremap <S-M-Left>  vb
nnoremap <S-M-Right> ve
vnoremap <S-M-Left>  b
vnoremap <S-M-Right> e
inoremap <S-M-Left>  <C-o>vb
inoremap <S-M-Right> <C-o>ve

" Option-Up/Down: move lines (like VSCode) -- current in insert/normal modes, selection in visual
inoremap <M-Up> <C-o>:m .-2<CR><C-o>==
inoremap <M-Down> <C-o>:m .+1<CR><C-o>==
nnoremap <M-Up> :m .-2<CR>==
nnoremap <M-Down> :m .+1<CR>==
xnoremap <M-Up> :m '<-2<CR>gv=gv
xnoremap <M-Down> :m '>+1<CR>gv=gv

" Shift-Option-Up/Down: copy lines -- current or selected block
inoremap <S-M-Up> <C-o>:t .-1<CR>
inoremap <S-M-Down> <C-o>:t .<CR><C-o>
nnoremap <S-M-Up> :t .-1<CR>==
nnoremap <S-M-Down> :t .<CR>==
xnoremap <S-M-Up> :t '<-1<CR>gv
xnoremap <S-M-Down> :t '><CR>gv

" Command-Up / Command-Down: scroll Vim buffer one line
nnoremap <Esc>[1;9A <C-y>
nnoremap <Esc>[1;9B <C-e>
inoremap <Esc>[1;9A <C-o><C-y>
inoremap <Esc>[1;9B <C-o><C-e>
"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""


" macOS clipboard integration - prepend 'unnnamed' to the clipboard list,
" making * the default clipboard register. (vs."*yy/"*pp)
set clipboard^=unnamed


" Hook for text yank: Send unnamed-register yanks over OSC 52
" Allows yanking on remote hosts to copy directly to macOS paste buffer
" plugin lives in: .vim/plugin/oscyank.vim
if !empty($SSH_CONNECTION)
augroup OSCYankAuto
  autocmd!
  autocmd TextYankPost *
        \ if v:event.operator is# 'y' && v:event.regname is# '' |
        \   call OSCYank(join(v:event.regcontents, "\n")) |
        \ endif
augroup END
endif


" check first 5 lines for modelines (:help modeline)
"disabled now. h/t Mythos, herald of the cybersecurity apocolypse
"set modelines=5 

autocmd FileType gitcommit setlocal textwidth=72 colorcolumn=51,73 formatoptions+=t
autocmd FileType gitcommit setlocal spell spellcapcheck=


" Don't negotiate modifyOtherKeys
" Vim sends t_TI=^[[>4;2m on startup to enable modifyOtherKeys level 2
" in iTerm this flips Option into 8-bit Meta (Option+key -> á / ÿ)
" Null out t_TI (and t_TE which resets it on exit) to keep Option as iTerm's Esc+
let &t_TI = ""
let &t_TE = ""
" let option+backspace delete back a word
inoremap <Esc><Del> <C-w>
inoremap <Esc><BS>  <C-w>
