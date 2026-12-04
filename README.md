# Vaïm — commentaires en marge traités par une IA, dans Vim

Écris `§§ ton commentaire §§` à l'endroit qui te gêne (texte ou code), tape `<leader>a` :
Claude (ou Codex) traite le commentaire et sa proposition s'ouvre en **vimdiff**.
`:w` accepte, `:q` refuse, `u` annule après coup.

Passe par les CLI officielles (`claude -p`, `codex exec`) : ça consomme ton abonnement,
pas des crédits d'API (les variables `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` sont retirées).

## Installation

Vim ≥ 8.2 (avec +job et +timers), et la CLI `claude` connectée (`/login`) ou `codex login`
**dans le même système que Vim** : un Vim de WSL ne peut pas utiliser le Claude installé
sous Windows, et inversement.

**Linux / WSL**

```sh
git clone https://github.com/Insei621/VIAM ~/.vim/pack/vaim/start/vaim
```

**Windows (PowerShell)**

```powershell
winget install vim.vim
git clone https://github.com/Insei621/VIAM "$HOME\vimfiles\pack\vaim\start\vaim"
```

Le vimrc est alors `$HOME\_vimrc`. Vérifie que `claude -p "dis ok"` répond dans PowerShell.

Mise à jour : `git pull` dans le dossier du plugin.

## Utilisation

| Touche / commande | Effet |
|---|---|
| `<leader>a` / `:Vaim` | traite le marqueur sous le curseur (ou le plus proche au-dessus) |
| `<leader>A` / `:VaimTout` | traite tous les marqueurs du fichier |
| `:VaimBackend [claude\|codex]` | change de modèle |
| `:VaimAuto` | bascule entre diff et application directe |
| `:VaimStop` | annule la requête en cours |

`<leader>` = ta touche leader, `\` par défaut : on tape `\` puis `a` en mode normal
(pas `:a`).

### Clavier AZERTY : utiliser `²`

En AZERTY, `\` demande AltGr+8, et certains terminaux (Windows Terminal, console WSL)
ne le transmettent pas à Vim. La touche `²` (en haut à gauche) est libre dans Vim :

```vim
" dans ~/.vimrc (ou $HOME\_vimrc sous Windows)
let g:vaim_no_mappings = 1
nmap ²  <Plug>(vaim)
nmap g² <Plug>(vaim-tout)
```

Avec `let g:vaim_auto = 1`, la modification est appliquée directement dans le fichier,
sans diff (`u` annule, `:w` enregistre). Si tu as retouché le texte pendant la requête,
le diff s'ouvre quand même pour ne rien écraser.

Dans l'onglet de diff : `:w` ou `<leader>y` accepte, `:q` ou `<leader>n` refuse.

Une question (`§§ pourquoi ce cast ? §§`) ne modifie rien : la réponse remplace le marqueur
sous la forme `§> réponse <§`.

En insertion, taper `§§` donne `§§ │ §§` (curseur au milieu) ; un `§` tapé devant la
fermeture la saute (taper `§§` en entier marche aussi). Désactivable avec
`let g:vaim_fermeture = 0`.

Les marqueurs sont colorés ; un `§§` resté seul (oubli de fermeture) apparaît en rouge.
Pour changer les couleurs : `highlight VaimMarker ctermfg=black ctermbg=yellow`
(groupes `VaimMarker`, `VaimUnclosed`, `VaimAnswer`).

## Options

```vim
let g:vaim_backend = 'claude'   " ou 'codex'
let g:vaim_auto = 1             " appliquer sans ouvrir le diff (u annule)
let g:vaim_on_save = 1          " traiter tous les marqueurs à chaque :w
let g:vaim_no_mappings = 1      " pas de raccourcis par défaut (voir AZERTY ci-dessus)
let g:vaim_fermeture = 0        " taper §§ n'ajoute pas le §§ de fermeture
```

## En cas d'échec

`:messages` affiche l'erreur complète de la CLI. Causes fréquentes :
- `claude` trouvé mais cassé sous WSL (« reinstall without --ignore-scripts ») : c'est
  le Claude de Windows, vu à travers le PATH. Installe Claude dans WSL.
- Pas de réseau dans WSL derrière un VPN : voir `networkingMode=mirrored` dans `.wslconfig`.
