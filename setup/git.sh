#!/bin/bash

set -e

# -------------------------------------
# Git Identity

echo "git: setting user.name"
git config --global user.name Hayden

echo "git: setting user.email"
git config --global user.email 64056131+hay-kot@users.noreply.github.com

# -------------------------------------
# Git Commit Signing

SIGNING_KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIItPXIuTYpgamCjUnv40GA4Oo5Aji5x86pGwm9tuH33T"
ALLOWED_SIGNERS_FILE="$HOME/.config/git/allowed_signers"

# Configure SSH commit signing. The allowed signers file lets local Git verify
# signatures made by this key.
echo "git: configure ssh commit signing"
mkdir -p "$(dirname "$ALLOWED_SIGNERS_FILE")"
printf '64056131+hay-kot@users.noreply.github.com %s\n' "$SIGNING_KEY" >"$ALLOWED_SIGNERS_FILE"
git config --global gpg.format ssh
git config --global user.signingkey "$SIGNING_KEY"
git config --global gpg.ssh.allowedSignersFile "$ALLOWED_SIGNERS_FILE"
if [ "$(uname)" = "Darwin" ]; then
  git config --global commit.gpgsign true
  git config --global gpg.ssh.program "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
else
  # Linux: no 1Password signer — signing off, stale mac signer cleared
  git config --global commit.gpgsign false
  git config --global --unset gpg.ssh.program 2>/dev/null || true
fi

# -------------------------------------
# Git Global Ignore File

echo "git: copy global git ignore"
cp ./files/global.gitignore "$HOME/.gitignore_global"

echo "git: setting core.excludesFile to $HOME/.gitignore_global"
git config --global core.excludesFile "$HOME/.gitignore_global"

# -------------------------------------
# Git Config
#
echo "git: set default branch to main"
git config --global init.defaultBranch main

echo "git: enable rerere"
git config --global rerere.enabled true

# divergence is always an explicit human decision, never an implicit merge
echo "git: set pull.ff only"
git config --global pull.ff only

echo "git: set default editor"
git config --global core.editor nvim

# -------------------------------------
# Git Performance
#
echo "git: enable feature.manyFiles (index v4 + untracked cache)"
git config --global feature.manyFiles true

echo "git: enable fetch.writeCommitGraph"
git config --global fetch.writeCommitGraph true

# -------------------------------------
# Git Aliases
#

# Function to set a Git configuration value globally
set_git_alias() {
  local key="$1"
  local value="$2"
  git config --global "$key" "$value"
  echo "git: set alias $key -> $value"
}

# Define Git aliases as a plain array (no associative array to avoid issues with special characters)
aliases=(
  "alias.aliases=!git config --list | grep 'alias\\.' | sed 's/alias\\.\\([^=]*\\)=\\(.*\\)/\\1\\ \t => \\2/' | sort"
  "alias.st=status"
  "alias.gone=!git fetch -p && git branch -vv | grep 'origin/.*: gone]' | awk '{print \$1}' | xargs -r git branch -D"
  # Aliases run in sh, so the main branch comes from origin/HEAD, not a shell function.
  "alias.main-branch=!b=\$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null) && echo \"\${b#origin/}\" || echo main"
  "alias.gmm=!m=\$(git main-branch) && git checkout \"\$m\" && git pull && git checkout - && git merge \"\$m\""
  "alias.grm=!m=\$(git main-branch) && git checkout \"\$m\" && git pull && git checkout - && git rebase \"\$m\""
)

# Loop through the aliases and set them
for alias in "${aliases[@]}"; do
  key=$(echo "$alias" | cut -d'=' -f1)
  value=$(echo "$alias" | cut -d'=' -f2-)
  set_git_alias "$key" "$value"
done
