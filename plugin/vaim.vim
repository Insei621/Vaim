" vaim.vim — commentaires en marge traités par Claude ou Codex
" Écris  §§ ton commentaire §§  dans le texte, puis <leader>a (marqueur sous
" le curseur) ou <leader>A (tous les marqueurs du fichier). La proposition
" s'ouvre en vimdiff dans un nouvel onglet :
"   :w ou <leader>y  → accepter      :q ou <leader>n  → refuser
" Avec g:vaim_auto = 1, elle est appliquée directement, sans diff (u annule).
" Une question (« pourquoi… ? ») ne modifie rien : la réponse remplace le
" marqueur sous la forme  §> réponse <§  (non retraitée).
" Les marqueurs sont colorés ; un §§ resté seul (non fermé) apparaît en rouge.
"
" Commandes : :Vaim  :VaimTout  :VaimBackend [claude|codex]  :VaimAuto  :VaimStop
" Options (dans ton vimrc, avant le chargement) :
"   let g:vaim_backend = 'claude'        " ou 'codex'
"   let g:vaim_auto = 0                  " 1 = appliquer sans ouvrir le diff
"   let g:vaim_on_save = 0               " 1 = traiter tous les marqueurs à chaque :w
"   let g:vaim_no_mappings = 0           " 1 = pas de <leader>a / <leader>A
"   let g:vaim_fermeture = 1             " 0 = taper §§ n'ajoute pas le §§ de fermeture
"   let g:vaim_cmd = {}                  " surcharger les commandes (voir s:Cmd)

if exists('g:loaded_vaim')
  finish
endif
if v:version < 802 || !has('job') || !has('timers')
  echohl WarningMsg
  echomsg 'vaim : il faut Vim >= 8.2 avec +job et +timers (ici : ' . v:version . ')'
  echohl None
  finish
endif
let g:loaded_vaim = 1

let g:vaim_backend = get(g:, 'vaim_backend', 'claude')
let g:vaim_on_save = get(g:, 'vaim_on_save', 0)
let g:vaim_auto = get(g:, 'vaim_auto', 0)
let s:open = '§§'
let s:close = '§§'
let s:pat = '\V§§\_.\{-}§§'
let s:job = v:null

" ---------------------------------------------------------------- backends
" Les clés d'API sont retirées de l'environnement : sinon la CLI les
" utiliserait à la place de ton abonnement (facturation à l'usage).
function! s:Cmd(outfile) abort
  let l:user = get(g:, 'vaim_cmd', {})
  if has_key(l:user, g:vaim_backend)
    return map(copy(l:user[g:vaim_backend]), {_, v -> substitute(v, '{out}', a:outfile, 'g')})
  endif
  if g:vaim_backend ==# 'codex'
    let [l:key, l:args] = ['OPENAI_API_KEY', ['codex', 'exec',
          \ '--skip-git-repo-check', '--sandbox', 'read-only',
          \ '--output-last-message', a:outfile, '-']]
  else
    " claude : aucun outil (il ne peut ni lire ni écrire tes fichiers), juste du texte
    let [l:key, l:args] = ['ANTHROPIC_API_KEY', ['claude', '-p',
          \ '--tools', '', '--no-session-persistence', '--output-format', 'json']]
  endif
  if has('win32')
    " Windows : claude/codex sont souvent des .cmd (npm), il faut passer par cmd.exe ;
    " set "VAR=" retire la clé d'API pour ce seul appel.
    let l:q = map(copy(l:args), {_, v -> v =~# '^[A-Za-z0-9_./:\\-]\+$' ? v : '"' . v . '"'})
    return 'cmd.exe /s /c "set "' . l:key . '=" && ' . join(l:q) . '"'
  endif
  return ['env', '-u', l:key] + l:args
endfunction

" ---------------------------------------------------------------- prompt
function! s:Prompt(lines, target) abort
  let l:numbered = map(copy(a:lines), {i, l -> printf('%d| %s', i + 1, l)})
  let l:p = []
  call add(l:p, 'You are editing a file for its author. The author left inline instructions')
  call add(l:p, 'delimited by "' . s:open . '" and "' . s:close . '". An instruction refers to the place')
  call add(l:p, 'where it is written (the surrounding sentence, paragraph, line or block).')
  if empty(a:target)
    call add(l:p, 'Handle EVERY instruction in the file.')
  else
    call add(l:p, printf('Handle ONLY the instruction at line %d: "%s".', a:target.lnum, a:target.text))
    call add(l:p, 'Leave every other ' . s:open . ' ... ' . s:close . ' marker exactly as it is.')
  endif
  call add(l:p, '')
  call add(l:p, 'For each handled instruction:')
  call add(l:p, '- If it asks for a change, apply it at that place and delete the marker.')
  call add(l:p, '- If it is a question that calls for no change, replace the marker with')
  call add(l:p, '  "§> <short answer> <§", written in the language of the instruction.')
  call add(l:p, '- Edit only what the instruction is about. Everything else stays byte-for-byte')
  call add(l:p, '  identical: indentation, spacing, line breaks, other markers.')
  call add(l:p, '')
  call add(l:p, 'Output the COMPLETE resulting file, from its first line to its last, and')
  call add(l:p, 'nothing else: no explanation, no markdown fences, no "N| " line prefixes.')
  call add(l:p, '')
  call add(l:p, printf('File: %s (filetype: %s). Lines are shown as "N| text":',
        \ empty(expand('%:t')) ? '[sans nom]' : expand('%:t'), empty(&filetype) ? 'text' : &filetype))
  call add(l:p, '<<<FILE')
  call extend(l:p, l:numbered)
  call add(l:p, 'FILE>>>')
  return l:p
endfunction

" ---------------------------------------------------------------- marqueurs
" Liste des marqueurs : [{'lnum', 'col', 'elnum', 'ecol', 'text'}] (octets, 1-based).
" Ouverture et fermeture étant identiques, on apparie les §§ deux à deux.
function! s:Markers() abort
  let l:all = join(getline(1, '$'), "\n")
  let l:res = []
  let l:start = 0
  while 1
    let [l:m, l:s, l:e] = matchstrpos(l:all, s:pat, l:start)
    if l:s < 0 | break | endif
    let l:lnum = byte2line(l:s + 1)
    let l:elnum = byte2line(l:e)
    call add(l:res, {'lnum': l:lnum, 'col': l:s + 2 - line2byte(l:lnum),
          \ 'elnum': l:elnum, 'ecol': l:e + 1 - line2byte(l:elnum),
          \ 'text': trim(substitute(l:m[4:-5], '\n', ' ', 'g'))})
    let l:start = l:e
  endwhile
  return l:res
endfunction

" Marqueur qui contient le curseur, sinon le dernier qui commence avant lui.
function! s:MarkerAtCursor() abort
  let [l:l, l:c] = [line('.'), col('.')]
  let l:best = {}
  for l:m in s:Markers()
    if [l:m.lnum, l:m.col] != [l:l, l:c] && (l:m.lnum > l:l || (l:m.lnum == l:l && l:m.col > l:c))
      break
    endif
    let l:best = l:m
  endfor
  return l:best
endfunction

function! s:HasMarkers() abort
  return search(s:pat, 'nw') > 0
endfunction

" ---------------------------------------------------------------- lancement
function! s:Run(all) abort
  if s:job isnot v:null && job_status(s:job) ==# 'run'
    echohl WarningMsg | echo 'Vaim : une demande est déjà en cours (:VaimStop pour l''annuler)' | echohl None
    return
  endif
  let l:target = {}
  if a:all
    if !s:HasMarkers()
      echo 'Vaim : aucun marqueur ' . s:open . ' … ' . s:close . ' dans ce fichier'
      return
    endif
  else
    let l:target = s:MarkerAtCursor()
    if empty(l:target)
      echo 'Vaim : pas de marqueur ' . s:open . ' … ' . s:close . ' sous le curseur ni au-dessus'
      return
    endif
  endif

  let l:lines = getline(1, '$')
  let l:tmp = tempname()
  let l:ctx = {'buf': bufnr('%'), 'orig': l:lines, 'tick': b:changedtick,
        \ 'in': l:tmp . '.in', 'out': l:tmp . '.out', 'err': l:tmp . '.err',
        \ 'last': l:tmp . '.last', 'backend': g:vaim_backend, 'start': reltime()}
  call writefile(s:Prompt(l:lines, l:target), l:ctx.in)
  call mkdir(l:tmp . '.d', 'p')

  let s:job = job_start(s:Cmd(l:ctx.last), {
        \ 'in_io': 'file', 'in_name': l:ctx.in,
        \ 'out_io': 'file', 'out_name': l:ctx.out,
        \ 'err_io': 'file', 'err_name': l:ctx.err,
        \ 'cwd': l:tmp . '.d',
        \ 'exit_cb': {j, code -> s:OnExit(l:ctx, code)}})
  if job_status(s:job) ==# 'fail'
    echohl ErrorMsg | echomsg 'Vaim : impossible de lancer ' . g:vaim_backend . ' (installé et dans le PATH ?)' | echohl None
    return
  endif
  call s:TickStart(l:ctx, printf('Vaim : %s réfléchit%s…', g:vaim_backend,
        \ a:all ? ' (tous les marqueurs)' : ' (ligne ' . l:target.lnum . ')'))
endfunction

" ---------------------------------------------------------------- décompte
" Affiche le temps écoulé dans la ligne de commande, mis à jour chaque seconde.
let s:tick = -1

function! s:Elapsed(start) abort
  let l:s = float2nr(reltimefloat(reltime(a:start)))
  return l:s < 60 ? l:s . 's' : printf('%d:%02d', l:s / 60, l:s % 60)
endfunction

function! s:TickStart(ctx, label) abort
  call s:TickStop()
  call s:TickShow(a:label, a:ctx.start)
  let s:tick = timer_start(1000, {-> s:TickShow(a:label, a:ctx.start)}, {'repeat': -1})
endfunction

" pas d'affichage pendant que tu tapes une commande (:…), pour ne pas l'écraser
function! s:TickShow(label, start) abort
  if mode() !=# 'c'
    echo a:label . ' ' . s:Elapsed(a:start)
  endif
endfunction

function! s:TickStop() abort
  if s:tick != -1
    call timer_stop(s:tick)
    let s:tick = -1
  endif
endfunction

function! s:OnExit(ctx, code) abort
  call s:TickStop()
  " codex écrit sa réponse finale dans .last ; claude sur la sortie standard (JSON)
  let l:src = filereadable(a:ctx.last) ? a:ctx.last : a:ctx.out
  let l:new = filereadable(l:src) ? readfile(l:src) : []
  " sortie JSON de claude -p : {"is_error": …, "result": "…"}
  if !empty(l:new) && l:new[0] =~# '^\s*{'
    try
      let l:j = json_decode(join(l:new, "\n"))
      if type(l:j) == v:t_dict && has_key(l:j, 'result')
        if get(l:j, 'is_error', v:false)
          echohl ErrorMsg | echomsg 'Vaim : ' . a:ctx.backend . ' : ' . l:j.result | echohl None
          return
        endif
        let l:new = split(l:j.result, "\n", 1)
      endif
    catch
    endtry
  endif
  if a:code != 0 || empty(l:new)
    let l:err = filereadable(a:ctx.err) ? readfile(a:ctx.err) : []
    echohl ErrorMsg
    echomsg printf('Vaim : échec de %s (code %d) — détail complet avec :messages', a:ctx.backend, a:code)
    for l:line in l:err[-15:]
      echomsg '  ' . l:line
    endfor
    echohl None
    return
  endif
  let l:new = s:Clean(l:new)
  if l:new ==# a:ctx.orig
    echo 'Vaim : aucune modification proposée'
    return
  endif
  if !bufexists(a:ctx.buf)
    return
  endif
  " application directe, sauf si le texte a été retouché entre-temps : dans ce
  " cas on repasse par le diff pour ne pas écraser ces retouches
  let l:same = bufloaded(a:ctx.buf) && getbufline(a:ctx.buf, 1, '$') ==# a:ctx.orig
  if g:vaim_auto && l:same && getbufvar(a:ctx.buf, '&modifiable')
    call s:Apply(a:ctx.buf, l:new)
    redraw
    echo printf('Vaim : modification appliquée en %.0fs (u pour annuler)',
          \ reltimefloat(reltime(a:ctx.start)))
    return
  endif
  call s:ShowDiff(a:ctx, l:new)
  echo printf('Vaim : proposition prête en %.0fs — :w accepter, :q refuser',
        \ reltimefloat(reltime(a:ctx.start)))
endfunction

" Retire des clôtures ``` ou des préfixes "N| " si le modèle en a laissé.
function! s:Clean(lines) abort
  let l:l = copy(a:lines)
  while !empty(l:l) && l:l[-1] =~# '^\s*$' | call remove(l:l, -1) | endwhile
  if len(l:l) >= 2 && l:l[0] =~# '^```' && l:l[-1] =~# '^```\s*$'
    let l:l = l:l[1:-2]
  endif
  if !empty(l:l) && len(filter(copy(l:l), {_, v -> v =~# '^\d\+| '})) == len(l:l)
    call map(l:l, {_, v -> substitute(v, '^\d\+| ', '', '')})
  endif
  return l:l
endfunction

" ---------------------------------------------------------------- application
" Remplace le contenu du tampon en un seul bloc d'annulation.
function! s:Apply(buf, new) abort
  if a:buf == bufnr('%')
    " coupure d'annulation : u ne doit pas emporter ta dernière frappe avec
    let &g:undolevels = &g:undolevels
  endif
  call setbufline(a:buf, 1, a:new)
  if len(a:new) < len(getbufline(a:buf, 1, '$'))
    call deletebufline(a:buf, len(a:new) + 1, '$')
  endif
endfunction

" ---------------------------------------------------------------- diff
function! s:ShowDiff(ctx, new) abort
  execute 'tab sbuffer' a:ctx.buf
  let t:vaim_tab = 1
  diffthis
  let l:ft = &filetype
  vertical rightbelow new
  setlocal buftype=acwrite bufhidden=wipe noswapfile
  execute 'silent file' fnameescape('vaim://' . a:ctx.backend . '/' . a:ctx.buf . '/' . localtime())
  call setline(1, a:new)
  let &l:filetype = l:ft
  setlocal nomodified
  diffthis
  let b:vaim = a:ctx
  let b:vaim_done = 0
  nnoremap <buffer> <silent> <leader>y :call <SID>Accept()<CR>
  nnoremap <buffer> <silent> <leader>n :call <SID>Reject()<CR>
  augroup vaim_diff
    autocmd! * <buffer>
    autocmd BufWriteCmd <buffer> call s:Accept()
    autocmd BufWipeout  <buffer> call timer_start(0, {-> s:CloseTab()})
  augroup END
  normal! gg]c
endfunction

function! s:Accept() abort
  let l:ctx = b:vaim
  let l:new = getline(1, '$')
  if getbufvar(l:ctx.buf, 'changedtick') != l:ctx.tick
    echohl WarningMsg
    let l:ok = confirm('Le fichier a changé pendant la requête. Remplacer quand même ?', "&Oui\n&Non", 2)
    echohl None
    if l:ok != 1 | return | endif
  endif
  call s:Apply(l:ctx.buf, l:new)
  setlocal nomodified
  let b:vaim_done = 1
  call s:Wipe(bufnr('%'))
  echo 'Vaim : modification appliquée (u pour annuler)'
endfunction

function! s:Reject() abort
  setlocal nomodified
  call s:Wipe(bufnr('%'))
  echo 'Vaim : proposition refusée'
endfunction

" différé : on ne peut pas effacer un tampon depuis son propre BufWriteCmd
function! s:Wipe(nr) abort
  call timer_start(0, {-> bufexists(a:nr) ? execute('bwipeout! ' . a:nr) : 0})
endfunction

function! s:CloseTab() abort
  for l:t in range(1, tabpagenr('$'))
    if gettabvar(l:t, 'vaim_tab', 0)
      execute 'tabnext' l:t
      diffoff!
      if tabpagenr('$') > 1 | tabclose | endif
      return
    endif
  endfor
endfunction

" ---------------------------------------------------------------- couleurs
" Marqueur fermé : VaimMarker. §§ isolé (oubli de fermeture) : VaimUnclosed.
" Réponse à une question : VaimAnswer. Recolorable dans ton vimrc, ex. :
"   highlight VaimMarker ctermfg=black ctermbg=yellow
highlight default link VaimMarker Todo
highlight default link VaimUnclosed Error
highlight default link VaimAnswer Comment

function! s:Highlight() abort
  if exists('w:vaim_hl') | return | endif
  let w:vaim_hl = [
        \ matchadd('VaimUnclosed', '\V§§', 10),
        \ matchadd('VaimMarker', s:pat, 11),
        \ matchadd('VaimAnswer', '\V§>\_.\{-}<§', 11)]
endfunction

augroup vaim_hl
  autocmd!
  autocmd VimEnter,WinNew,BufWinEnter * call s:Highlight()
augroup END
call s:Highlight()

" ---------------------------------------------------------------- interface
function! s:SetBackend(name) abort
  if empty(a:name)
    echo 'Vaim : backend actuel = ' . g:vaim_backend
  elseif index(['claude', 'codex'], a:name) >= 0 || has_key(get(g:, 'vaim_cmd', {}), a:name)
    let g:vaim_backend = a:name
    echo 'Vaim : backend = ' . a:name
  else
    echohl ErrorMsg | echomsg 'Vaim : backend inconnu ' . a:name | echohl None
  endif
endfunction

function! s:ToggleAuto() abort
  let g:vaim_auto = !g:vaim_auto
  echo 'Vaim : ' . (g:vaim_auto ? 'application directe' : 'proposition en diff')
endfunction

function! s:Stop() abort
  if s:job isnot v:null && job_status(s:job) ==# 'run'
    call s:TickStop()
    call job_stop(s:job)
    echo 'Vaim : requête annulée'
  endif
endfunction

command! Vaim call s:Run(0)
command! VaimTout call s:Run(1)
command! VaimStop call s:Stop()
command! VaimAuto call s:ToggleAuto()
command! -nargs=? -complete=customlist,s:Complete VaimBackend call s:SetBackend(<q-args>)
function! s:Complete(...) abort
  return ['claude', 'codex'] + keys(get(g:, 'vaim_cmd', {}))
endfunction

nnoremap <silent> <Plug>(vaim) :call <SID>Run(0)<CR>
nnoremap <silent> <Plug>(vaim-tout) :call <SID>Run(1)<CR>
if !get(g:, 'vaim_no_mappings', 0)
  nmap <leader>a <Plug>(vaim)
  nmap <leader>A <Plug>(vaim-tout)
endif

" ---------------------------------------------------------------- saisie de §§
" En insertion, taper §§ donne  §§ │ §§  (curseur au milieu). Taper § juste
" devant le §§ de fermeture le saute au lieu d'en ajouter un (taper §§ en
" entier marche aussi : le second § est ignoré).
" Comptage sur la ligne courante : un nombre impair de §§ avant le curseur
" signifie qu'on est à l'intérieur d'un marqueur.
function! s:Paragraphe() abort
  let l:avant = col('.') > 1 ? getline('.')[: col('.') - 2] : ''
  let l:apres = getline('.')[col('.') - 1 :]
  let l:dedans = count(l:avant, '§§') % 2
  if l:dedans && l:apres =~# '^ \?§§'
    return repeat("\<Right>", l:apres[0] ==# ' ' ? 3 : 2)
  endif
  " second § tapé par habitude juste après avoir sauté la fermeture : ignoré
  if !l:dedans && l:avant =~# '§§$'
    return ''
  endif
  if l:avant =~# '§$' && count(l:avant[: -3], '§§') % 2 == 0
    return "§  §§\<Left>\<Left>\<Left>"
  endif
  return '§'
endfunction
if get(g:, 'vaim_fermeture', 1)
  inoremap <expr> § <SID>Paragraphe()
endif

augroup vaim_save
  autocmd!
  autocmd BufWritePost * if g:vaim_on_save && &buftype ==# '' && s:HasMarkers() | call s:Run(1) | endif
augroup END
