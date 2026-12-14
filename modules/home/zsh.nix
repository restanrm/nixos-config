{
  lib,
  pkgs,
  config,
  context ? {
    work = false;
    hostType = "desktop";
  },
  ...
}: let
  useContainerPdftk = (context.desktop or "hyprland") == "hyprland";
in {
  imports =
    [
      ./zsh/common.nix
    ]
    ++ (
      if context.work
      then [./zsh/work.nix]
      else [./zsh/personal.nix]
    );

  # Additional shared configurations
  programs.zsh = {
    sessionVariables = {
      BELL_ADDRESS = "https://bell.restanrm.fr";
    };

    initContent = ''
      # Setup PATH with all custom directories at runtime

      export PATH=$PATH:~/.nix-profile/bin
      export PATH=$PATH:~/.arkade/bin
      export PATH=$PATH:~/.krew/bin
      export PATH=$PATH:~/.cargo/bin
      export PATH=$PATH:~/.local/bin
      export PATH=$PATH:~/.local/share/pi-node/current/bin

      # Shared shell functions

      # Archive utility
      archive() {
          local success
          local remove_source=0
          if [ $# -eq 0 ]; then
        echo "USAGE : archive [options] files..."
        echo ""
        echo "\t-r,--remove\tremove source file"
        echo ""
          fi
          if [ "$1" = "-r" ] || [ "$1" = "--remove" ]; then
        remove_source=1
        shift
          fi
          while (( $# > 0 ))
          do
        tar cjvf "$1".tar.bz2 "$1"
        success=$?
        if [ $remove_source -eq 1 ] && [ $success -eq 0 ]; then
            rm -rf "$1"
        fi
        if [ $success -ne 0 ]; then
            echo "Erreur lors de l'opération d'archivage sur le fichier : $1"
            break
        fi
        shift
          done
      }

      # PDF utilities
      ${lib.optionalString useContainerPdftk ''
        function pdftk() {
          docker run --rm -it -v $PWD:/data --workdir /data restanrm/docker-pdftk pdftk $@
        }
      ''}
      pdfsplit() {
        gs -sDEVICE=pdfwrite -q -dNOPAUSE -dBATCH -sOutputFile="$4" -dFirstPage="$2" -dLastPage="$3" "$1"
      }

      pdfjoin() {
        gs -sDEVICE=pdfwrite -q -dNOPAUSE -sOutputFile="$1" -dBATCH $argv[2,$#]
      }

      # Kubernetes exec helper
      kex() {
        pod=$(kubectl get pod -o wide | grep Running | fzf --exit-0 --select-1 | awk '{print $1}')
        echo "kubectl exec -it ''${pod} -- $@"
        kubectl exec -it ''${pod} -- $@
      }

      # Jujutsu workspace management
      _work_main_root() {
        local roots root
        roots=$(jj workspace list -T 'root ++ "\n"') || return
        for root in "''${(@f)roots}"; do
          # Linked workspaces have a .jj/repo pointer, not a directory.
          if [[ -d "$root/.jj/repo" ]]; then
            print -r -- "$root"
            return
          fi
        done
        print -ru2 -- 'Espace de travail principal introuvable.'
        return 1
      }

      work() {
        emulate -L zsh
        local base="$HOME/.wt" name="''${1-}" main remotes line remote_path namespace repo dir bookmarks
        local -a choices
        base="''${base:A}"

        if (( $# == 0 )); then
          for dir in "$base"/*/*/*(/DN); do
            if [[ "''${dir:A}" == "$dir" && -f "$dir/.jj/repo" ]]; then
              choices+=("''${dir#"$base/"}")
            fi
          done
          if (( ! $#choices )); then
            print -ru2 -- "Aucun espace de travail Jujutsu dans $base."
            return 1
          fi
          dir=$(print -rl -- "''${choices[@]}" | fzf --no-multi --select-1 --exit-0) || return
          (( ''${choices[(Ie)$dir]} )) || return 1
          builtin cd -- "$base/$dir"
          return
        fi

        if (( $# != 1 )) || [[ -z "$name" || "$name" == */* || "$name" == -* ]] ||
            ! git check-ref-format "refs/heads/$name"; then
          print -ru2 -- 'Usage : work [nom-valide-sans-slash]'
          return 2
        fi
        main=$(_work_main_root) || return
        namespace="$USERNAME"
        repo="''${main:t}"
        remotes=$(jj git remote list) || return
        for line in "''${(@f)remotes}"; do
          [[ "$line" == 'origin '* ]] || continue
          line="''${line#origin }"
          case "$line" in
            (file://*) ;;
            (*://*/*) remote_path="''${line#*://}"; remote_path="''${remote_path#*/}" ;;
            (*:*) [[ "''${line%%:*}" == */* ]] || remote_path="''${line#*:}" ;;
          esac
          break
        done
        remote_path="''${remote_path%/}"
        if [[ "$remote_path" == */* ]]; then
          repo="''${remote_path:t}"
          repo="''${repo%.git}"
          namespace="''${remote_path:h:t}"
        fi
        if [[ -z "$namespace" || -z "$repo" || "$namespace" == (.|..) || "$repo" == (.|..) ||
              "$namespace/$repo" == *$'\n'* ]]; then
          print -ru2 -- 'Impossible de déterminer le propriétaire ou le nom du dépôt.'
          return 1
        fi
        dir="$base/$namespace/$repo/$name"
        if [[ -e "$dir" || "''${dir:A}" != "$dir" ]]; then
          print -ru2 -- "Destination déjà utilisée ou non sûre : $dir"
          return 1
        fi
        bookmarks=$(jj bookmark list --ignore-working-copy -T 'if(!remote, name ++ "\n")') || return
        if grep -Fxq -- "$name" <<< "$bookmarks"; then
          print -ru2 -- "Le bookmark $name existe déjà."
          return 1
        fi

        mkdir -p -- "''${dir:h}" || return
        jj workspace add -m "$name" -- "$dir" || return
        # Target the new workspace so @ is its working-copy commit.
        if ! jj -R "$dir" bookmark create -- "$name"; then
          print -ru2 -- "Espace créé dans $dir, mais le bookmark n’a pas été créé."
          return 1
        fi
        builtin cd -- "$dir"
      }

      endwork() {
        emulate -L zsh
        local base="$HOME/.wt" root name registered main confirm
        if (( $# )); then
          print -ru2 -- 'Usage : endwork'
          return 2
        fi
        root=$(jj workspace root) || return
        root="''${root:A}"
        base="''${base:A}"
        if [[ "''${root:h:h:h}" != "$base" || ! -f "$root/.jj/repo" ]]; then
          print -ru2 -- "Cet espace de travail n’est pas géré dans $base."
          return 1
        fi
        name="''${root:t}"
        registered=$(jj workspace root --name="$name") || return
        [[ "''${registered:A}" == "$root" ]] || return 1
        main=$(_work_main_root) || return

        read -r "confirm?Supprimer $root et ses fichiers ignorés ? [o/N] " || return
        [[ "$confirm" == [oO] ]] || return 1
        jj -R "$main" workspace remove -- "$name" || return
        builtin cd -- "$main"
      }

      # Simple utilities
      setenv() { typeset -x "''${1}''${1:+=}''${(@)argv[2,$#]}" }
      freload() { while (( $# )); do; unfunction $1; autoload -U $1; shift; done }
      function calc() { awk "BEGIN { print $@ }" }
      cwc() { sed -e '/^\s*#/d' -e '/^\s*$/d' $* }
      sublocate() { locate $* | sed -n "/^''${PWD//\//\\/}/p"; }
      function f() {
        q="*$1*"
        find . -iname $q
      }

      # Helper functions for development workflow

      # Reload zsh configuration without logging out
      function zreload() {
        echo "🔄 Reloading zsh configuration..."
        exec zsh
      }

      # Rebuild NixOS and reload zsh
      function rebuild() {
        echo "🔨 Rebuilding NixOS configuration..."
        # Use the installed client rather than re-execing the candidate version.
        sudo /run/current-system/sw/bin/nixos-rebuild switch --no-reexec --flake /home/nrm/nixos#${context.flakeHost or "hp-ara"} "$@" && {
          echo "✅ Rebuild successful!"
          echo "🔄 Reloading zsh..."
          sleep 1
          exec zsh
        } || echo "❌ Rebuild failed"
      }
    '';
  };

  # Additional packages needed for shell functions
  home.packages = with pkgs;
    [fd ripgrep git ghostscript] ++ lib.optional useContainerPdftk docker;
}
