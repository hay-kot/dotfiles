# Launchers (Hive Desktop, tmux popups, editors) run `zsh -lic 'cmd'` to pick up
# the environment this file sets. They never reach a prompt, so skip the line
# editor setup (plugins, completions, prompt, key bindings): it costs ~200ms
# before the command even starts.
if [[ -n $ZSH_EXECUTION_STRING ]]; then
  ZSH_COMMAND_ONLY=1
else
  ZSH_COMMAND_ONLY=0
fi

if (( ! ZSH_COMMAND_ONLY )); then
  # ==========================================================================
  # Auto Init Plugin Manager
  ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
  [ ! -d $ZINIT_HOME ] && mkdir -p "$(dirname $ZINIT_HOME)"
  [ ! -d $ZINIT_HOME/.git ] && git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
  source "${ZINIT_HOME}/zinit.zsh"

  fpath=(~/.zsh/completions $fpath)

  _zshrc_compinit() {
    autoload -Uz compinit
    # Rebuild the dump at most once a day; otherwise skip the security audit.
    local -a stale=(${ZDOTDIR:-$HOME}/.zcompdump(N.mh+24))
    if [[ ! -f ${ZDOTDIR:-$HOME}/.zcompdump ]] || (( $#stale )); then
      compinit
      # compinit leaves an up-to-date dump untouched; bump it so the age check passes.
      touch ${ZDOTDIR:-$HOME}/.zcompdump
      zcompile ${ZDOTDIR:-$HOME}/.zcompdump
    else
      compinit -C
    fi
  }

  # Turbo mode: load right after the first prompt draws. Order matters:
  # compinit before fzf-tab, fzf-tab before the plugins that wrap widgets,
  # syntax highlighting last. zicdreplay replays the compdef calls made before
  # compinit ran (mi and scaffold completions below).
  zinit wait lucid light-mode for \
      zsh-users/zsh-completions \
    atinit'_zshrc_compinit; zicdreplay -q' \
      Aloxaf/fzf-tab \
    atload'_zsh_autosuggest_start' \
      zsh-users/zsh-autosuggestions \
      zsh-users/zsh-syntax-highlighting

  # End ======================================================================

  # up / down arrow history-search
  bindkey '^[[A' history-search-backward
  bindkey '^[[B' history-search-forward
fi

# For zsh with zsh-autosuggestions
HISTSIZE=20000
HISTFILE=~/.zsh_history
SAVEHIST=$HISTSIZE
setopt appendhistory
setopt sharehistory
setopt hist_ignore_space    # prefix any command with a space to skip history
setopt hist_ignore_all_dups

# ---------------------------------------------------------------------------
# History Security: intercept commands before they're written to history.
# Returns 2 = keep in session memory only, not written to HISTFILE.
# ---------------------------------------------------------------------------
_zsh_history_secret_filter() {
  emulate -L zsh
  local cmd="${1%%$'\n'}"
  local -a patterns=(
    '(#i)*TOKEN=*'
    '(#i)*API_KEY=*'
    '(#i)*API_SECRET=*'
    '(#i)*SECRET_KEY=*'
    '(#i)*_SECRET=*'
    '(#i)*PASSWORD=*'
    '(#i)*PASSWD=*'
    '(#i)*_PASS=*'
    '(#i)*AWS_SECRET_ACCESS_KEY=*'
    '(#i)*PRIVATE_KEY=*'
    '(#i)*Authorization:*'
    '(#i)*Bearer *'
    '(#i)* --password *'
    '(#i)*ghp_*'       # GitHub personal access tokens
    '(#i)*glpat-*'     # GitLab personal access tokens
  )
  for pat in "${patterns[@]}"; do
    if [[ "$cmd" == ${~pat} ]]; then
      return 2
    fi
  done
  return 0
}
autoload -Uz add-zsh-hook
add-zsh-hook zshaddhistory _zsh_history_secret_filter

# Dedupe PATH entries across all prepends/appends below
typeset -U path PATH

# Completion styling
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' menu no
zstyle ':completion:*:*:make:*' tag-order 'targets'
# zsh 5.9's _ssh_hosts returns once /etc/hosts or known_hosts match, before it
# reads ~/.ssh/config, so Host aliases (incl. the mmdot homelab Include) never
# show. Feed them in through the hosts style, and offer hosts before the ~130
# macOS system accounts that the login-name tag lists.
zstyle -e ':completion:*:*:(ssh|scp|sftp|rsync):*' hosts \
  'reply=(${${=${${(M)${(f)"$(cat ~/.ssh/config ~/.mmdot/homelab_ssh_config ~/.orbstack/ssh/config 2>/dev/null)"}:#[Hh]ost *}#[Hh]ost }}:#*[*?]*})'
zstyle ':completion:*:*:(ssh|scp|sftp|rsync):*' tag-order hosts users
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'ls --color $realpath'

# Load environment variables from ~/.env.local if the file exists
if [[ -f "$HOME/.shell.env" ]]; then
    set -a
    source "$HOME/.shell.env"
    set +a
fi

# Set $DOTFILES_DIR to ~/.dotfiles if not already set
if [[ -z "$DOTFILES_DIR" ]]; then
    export DOTFILES_DIR="$HOME/.dotfiles"
fi

export PATH=$PATH:$DOTFILES_DIR/bin

AM_MAC=0

is_mac() {
    if [[ $OSTYPE == 'darwin'* ]]; then
        AM_MAC=1
    fi
}

is_mac

edf() {
    nvim --cmd "cd $DOTFILES_DIR"
}

mac_config() {
    export EDITOR=nvim
    export XDG_CONFIG_HOME="$HOME/.config"
    export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/opt/homebrew/opt/libpq/bin:$PATH"

    # pnpm
    export PNPM_HOME="$HOME/Library/pnpm"
    case ":$PATH:" in
      *":$PNPM_HOME:"*) ;;
      *) export PATH="$PNPM_HOME:$PATH" ;;
    esac

    _zshrc_mise_bin=/opt/homebrew/bin/mise
    alias lzd=lazydocker
    alias lg=lazygit
    alias mockmail="mailpit --smtp-auth-accept-any --smtp-auth-allow-insecure"

    mize() {
      mise list | fzf | awk '{print $1 "@" $2}' | xargs mise use
    }
}

## MAC OS
if (( AM_MAC > 0)); then;
    mac_config;
else
    # Linux: mise activate does not expose brew host packages; prefix needed
    export PATH="/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:$PATH"
    if command -v mise >/dev/null 2>&1; then
        _zshrc_mise_bin=${commands[mise]}
    elif [[ -x "$HOME/.local/bin/mise" ]]; then
        _zshrc_mise_bin=$HOME/.local/bin/mise
    fi
fi

# Shims pick per-project versions each time a tool runs, so tools work before
# `mise activate` runs (it is deferred below) and in command-only shells.
path=("${XDG_DATA_HOME:-$HOME/.local/share}/mise/shims" $path)

alias activate="source ./.venv/bin/activate"

export PATH="$PATH:$HOME/.local/bin"
export RIPGREP_CONFIG_PATH="${XDG_CONFIG_HOME:-$HOME/.config}/ripgrep/rg.conf"

# Theme https://github.com/folke/tokyonight.nvim/blob/main/extras/fzf/tokyonight_night.sh
export FZF_DEFAULT_OPTS="\
  --highlight-line \
  --info=inline-right \
  --ansi \
  --layout=reverse \
  --border=none \
  --color=bg+:#283457 \
  --color=bg:#16161e \
  --color=border:#27a1b9 \
  --color=fg:#c0caf5 \
  --color=gutter:#16161e \
  --color=header:#ff9e64 \
  --color=hl+:#2ac3de \
  --color=hl:#2ac3de \
  --color=info:#545c7e \
  --color=marker:#ff007c \
  --color=pointer:#ff007c \
  --color=prompt:#2ac3de \
  --color=query:#c0caf5:regular \
  --color=scrollbar:#27a1b9 \
  --color=separator:#ff9e64 \
  --color=spinner:#ff007c \
"

# Shortcut to making exicutable.
alias plusx="chmod +x"
# converge this machine — idempotent, safe anywhere, all machine classes
alias dotsync='mise -C "${DOTFILES_DIR:-$HOME/.dotfiles}" run sync'
# upgrade everything this machine declares (replaces the old `app upgrade`)
alias dotup='mise -C "${DOTFILES_DIR:-$HOME/.dotfiles}" run upgrade'
alias vim="nvim"
alias v="nvim"
alias rl="source ~/.zshrc"

if (( $+commands[bat] )); then
    alias cat="bat"
elif (( $+commands[batcat] )); then
    alias cat="batcat"
fi

if (( $+commands[eza] )); then
    export EZA_CONFIG_DIR=$XDG_CONFIG_HOME/eza/
    alias l='eza --no-git --all'
    alias ls="eza --no-git --long --header --git --icons --all --group-directories-first"
    alias tree="eza --no-git --tree --level=3"
else
    alias ls='ls -lah'
    alias l="ls -lah"
fi

alias myip="wget -qO- https://wtfismyip.com/text"
alias x="exit"

###############################################################################
#                         Alias Functions                                     #
###############################################################################

repos() {
    # Navigate to repos director and open target directory is specified
    if [ -z "$1" ]; then
        cd "`gofind find repos`"
        return
    fi

    cd ~/code/repos/$1
}

notebooks() {
    cd "`gofind find notebooks`"
}

obs() {
    local vault_path=$(gofind find notebooks)
    open "obsidian://open?path=${vault_path}"
}


# Make and CD into directory
mkcd() {
    if [ ! -n "$1" ]; then
        echo "Enter a directory name"
        elif [ -d $1 ]; then
        echo "\`$1' already exists"
    else
        mkdir $1 && cd $1
    fi
}

killport() {
    kill $(lsof -t -i:$1)
}

# fh - search in your command history and execute selected command
fh() {
    eval $( ([ -n "$ZSH_NAME" ] && fc -l 1 || history) | fzf +s --tac | sed 's/ *[0-9]* *//')
}

alias cz="cd \$(fd --type directory | fzf)"

if [[ -s $DOTFILES_DIR/secrets/.env.local ]]; then
    set -a
    source $DOTFILES_DIR/secrets/.env.local
    set +a
fi

alias rgnb="rg -- "

# binz - select a script from $DOTFILES_DIR/bin and insert it at the prompt.
_binz_insert_widget() {
    emulate -L zsh

    local token prefix selected
    token="${LBUFFER##*[[:space:]]}"
    prefix="${LBUFFER[1,$(( ${#LBUFFER} - ${#token} ))]}"

    selected="$(binz "$token")" || return
    [[ -z "$selected" ]] && return

    LBUFFER="${prefix}${selected} "
    zle reset-prompt
}
zle -N binz _binz_insert_widget
bindkey -M emacs '^Xb' binz
bindkey -M emacs '^X^B' binz
bindkey -M viins '^Xb' binz
bindkey -M viins '^X^B' binz

# Difftastic
export DFT_BACKGROUND=dark
export DFT_DISPLAY=inline

# Tokyo Night theme colors for gum
export GUM_SPIN_SPINNER_FOREGROUND="#7aa2f7"  # Tokyo Night blue
export GUM_SPIN_TITLE_FOREGROUND="#c0caf5"    # Tokyo Night foreground
export GUM_CHOOSE_CURSOR_FOREGROUND="#7aa2f7" # Tokyo Night blue
export GUM_CHOOSE_ITEM_FOREGROUND="#c0caf5"   # Tokyo Night foreground
export GUM_CHOOSE_SELECTED_FOREGROUND="#16161e" # Tokyo Night dark
export GUM_CHOOSE_SELECTED_BACKGROUND="#7aa2f7" # Tokyo Night blue
export GUM_INPUT_CURSOR_FOREGROUND="#7aa2f7"  # Tokyo Night blue
export GUM_INPUT_PROMPT_FOREGROUND="#c0caf5"  # Tokyo Night foreground
export GUM_FILTER_INDICATOR_FOREGROUND="#7aa2f7" # Tokyo Night blue
export GUM_FILTER_MATCH_FOREGROUND="#f7768e"  # Tokyo Night red
export GUM_CONFIRM_PROMPT_FOREGROUND="#c0caf5" # Tokyo Night foreground
export GUM_CONFIRM_SELECTED_FOREGROUND="#9ece6a" # Tokyo Night green
export GUM_CONFIRM_UNSELECTED_FOREGROUND="#545c7e" # Tokyo Night comment

alias k="kubectl"

unalias hv 2>/dev/null
hv() {
    if [[ -f "$HOME/.shell.env" ]]; then
        set -a
        source "$HOME/.shell.env"
        set +a
    fi

    tmux set-environment -g HIVE_DEFAULT_AGENT "${HIVE_DEFAULT_AGENT:-claude}"
    tmux new-session -As hive "HIVE_DEFAULT_AGENT=${HIVE_DEFAULT_AGENT:-claude} hive"
}


k9z() {
  local context namespace cmd

  # Select context
  context=$(kubectl config get-contexts -o name | fzf --prompt="Select context: ")
  [[ -z "$context" ]] && return 1

  # Select namespace (default if empty)
  namespace=$(kubectl get ns --context "$context" -o jsonpath='{.items[*].metadata.name}' \
    | tr ' ' '\n' | fzf --prompt="Select namespace (default if empty): ")
  [[ -z "$namespace" ]] && namespace="default"

  # Build final command
  cmd="k9s --context \"$context\" --namespace \"$namespace\""

  # Add to history (zsh way)
  print -s "$cmd"

  # Run it
  echo "$cmd"
  eval "$cmd"
}

if (( ! ZSH_COMMAND_ONLY )); then
    # Cache the init script instead of running `starship init` in every shell.
    # The resolved binary path is the cache key: a Homebrew upgrade moves it
    # to a new Cellar directory.
    _zshrc_starship_bin=${commands[starship]:A}
    if [[ -n $_zshrc_starship_bin ]]; then
        _zshrc_starship_init=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/starship-init.zsh
        _zshrc_starship_stamp=
        [[ -r $_zshrc_starship_init ]] && read -r _zshrc_starship_stamp < $_zshrc_starship_init
        if [[ $_zshrc_starship_stamp != "# $_zshrc_starship_bin" ]]; then
            mkdir -p ${_zshrc_starship_init:h}
            { print -r -- "# $_zshrc_starship_bin"; $_zshrc_starship_bin init zsh } >| $_zshrc_starship_init
        fi
        source $_zshrc_starship_init
    fi
    unset _zshrc_starship_bin _zshrc_starship_init _zshrc_starship_stamp

    # Key bindings only (Ctrl-R, Ctrl-T, Alt-C). `fzf --zsh` would also bind
    # Tab to fzf's own completion, which fights fzf-tab.
    if (( $+commands[fzf] )); then
        _zshrc_fzf_bindings=${commands[fzf]:A:h:h}/shell/key-bindings.zsh
        [[ -r $_zshrc_fzf_bindings ]] && source $_zshrc_fzf_bindings
        unset _zshrc_fzf_bindings
    fi

    # `mise activate` costs ~100ms in a project (its first hook-env), so run it
    # after the first prompt. It also must come after everything that edits PATH.
    if [[ -n $_zshrc_mise_bin ]]; then
        zinit wait lucid light-mode id-as'mise-activate' \
            atload'eval "$($_zshrc_mise_bin activate zsh)"' \
            for zdharma-continuum/null
    fi

    # Custom Completions. compinit is deferred, so queue compdef calls for the
    # zicdreplay that runs after it.
    (( $+functions[compdef] )) || compdef() { zicompdef "$@" }
    PROG="scaffold" source $DOTFILES_DIR/files/urfave_completions.zsh

    # `mi` resolves to the mise shim, ~70ms per call, so cache its completion
    # and regenerate it when mise installs a new version.
    _zshrc_comp_cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh/completions
    fpath=($_zshrc_comp_cache $fpath)
    _zshrc_mi_installs=${XDG_DATA_HOME:-$HOME/.local/share}/mise/installs/github-hay-kot-mi
    if (( $+commands[mi] )) && [[ ! -s $_zshrc_comp_cache/_mi || $_zshrc_mi_installs -nt $_zshrc_comp_cache/_mi ]]; then
        mkdir -p $_zshrc_comp_cache
        mi completion zsh >| $_zshrc_comp_cache/_mi
        # compinit -C only sees completion files listed in the dump.
        rm -f ${ZDOTDIR:-$HOME}/.zcompdump
    fi
    unset _zshrc_comp_cache _zshrc_mi_installs
fi

# Load system local zshconfig if exists
[[ -f "$HOME/.zshrc.system" ]] && source "$HOME/.zshrc.system"
export SOPS_AGE_KEY_FILE=~/.age/key.txt
