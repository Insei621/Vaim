# Vaïm — commentaires en marge traités par une IA, dans Vim

Écris `§§ ton commentaire §§` à l'endroit qui te gêne (texte ou code), tape `<leader>a` :
Claude (ou Codex) traite le commentaire et sa proposition s'ouvre en **vimdiff**.
`:w` accepte, `:q` refuse, `u` annule après coup.

Passe par les CLI officielles (`claude -p`, `codex exec`) : ça consomme ton abonnement,
pas des crédits d'API (les variables `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` sont retirées).

## Installation

Vim ≥ 8.2 (avec +job et +timers), avec `claude` connecté (`/login`) ou `codex login`.

```sh
git clone https://github.com/Insei621/VIAM ~/.vim/pack/vaim/start/vaim
```

## Utilisation

| Touche / commande | Effet |
|---|---|
| `<leader>a` / `:Vaim` | traite le marqueur sous le curseur (ou le plus proche au-dessus) |
| `<leader>A` / `:VaimTout` | traite tous les marqueurs du fichier |
| `:VaimBackend [claude\|codex]` | change de modèle |
| `:VaimStop` | annule la requête en cours |

`<leader>` = ta touche leader, `\` par défaut : on tape `\` puis `a` en mode normal
(pas `:a`). En AZERTY, `let mapleader = " "` dans le vimrc est plus confortable.

Dans l'onglet de diff : `:w` ou `<leader>y` accepte, `:q` ou `<leader>n` refuse.

Une question (`§§ pourquoi ce cast ? §§`) ne modifie rien : la réponse remplace le marqueur
sous la forme `§> réponse <§`.

Les marqueurs sont colorés ; un `§§` resté seul (oubli de fermeture) apparaît en rouge.
Pour changer les couleurs : `highlight VaimMarker ctermfg=black ctermbg=yellow`
(groupes `VaimMarker`, `VaimUnclosed`, `VaimAnswer`).

## Options

```vim
let g:vaim_backend = 'claude'   " ou 'codex'
let g:vaim_on_save = 1          " traiter tous les marqueurs à chaque :w
let g:vaim_no_mappings = 1      " puis tes propres touches :
nmap ²  <Plug>(vaim)
nmap g² <Plug>(vaim-tout)
```
