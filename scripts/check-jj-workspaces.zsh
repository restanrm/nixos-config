#!/usr/bin/env zsh
setopt err_exit pipe_fail no_unset
cd -- "${0:A:h:h}"
git rev-parse --is-inside-work-tree >/dev/null

init=$(nix eval --impure --raw --expr '
  (import ./modules/home/zsh.nix {
    lib.optionalString = enabled: text: if enabled then text else "";
    pkgs = {};
    config = {};
  }).programs.zsh.initContent
')
eval "$init"

sandbox=$(mktemp -d "$PWD/.work-test.XXXXXX")
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/home/.config"
export JJ_USER='Workspace test' JJ_EMAIL='test@example.invalid'
mkdir -p "$HOME" "$sandbox/local repo"
main="$sandbox/local repo"

cd "$main"
jj git init
jj workspace rename primary
print tracked > tracked.txt
jj commit -m initial
if endwork <<< o; then exit 1; fi

work local-task
[[ "$PWD" == "$HOME/.wt/$USERNAME/local repo/local-task" ]]
endwork <<< o
[[ "$PWD" == "$main" ]]

jj git remote add origin https://example.invalid/team/work-repo.git
jj bookmark create already-used
if work already-used || work '../escape'; then exit 1; fi
[[ ! -e "$HOME/.wt/team/work-repo/already-used" ]]
mkdir subdir
cd subdir
work feature
feature="$HOME/.wt/team/work-repo/feature"
[[ "$PWD" == "$feature" && -f tracked.txt ]]
[[ "$(jj log --no-graph -r 'feature & @' -T description)" == feature ]]

jj git remote set-url origin git@example.invalid:team/work-repo.git
work other
other="$HOME/.wt/team/work-repo/other"
[[ "$PWD" == "$other" ]]
cd "$HOME"
if FZF_DEFAULT_OPTS='--filter=not-a-workspace' work; then exit 1; fi
[[ "$PWD" == "$HOME" ]]
FZF_DEFAULT_OPTS='--filter=work-repo/feature' work
[[ "$PWD" == "$feature" ]]

mkdir subdir
cd subdir
if endwork <<< n; then exit 1; fi
[[ "$PWD" == "$feature/subdir" ]]
print saved > ../draft.txt
endwork <<< o
[[ "$PWD" == "$main" && ! -e "$feature" && -d "$other" ]]
[[ "$(jj file show -r feature draft.txt)" == saved ]]
print 'PASS: Jujutsu workspace creation, selection and removal'
