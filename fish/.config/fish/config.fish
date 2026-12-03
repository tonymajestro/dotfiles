if status is-interactive
    set -g fish_greeting # no welcome message
    if test (uname) = Darwin
        set -x PATH /opt/homebrew/bin $PATH
    end

    set -l dev_dir $HOME/.config/fish/dev
    if test -d "$dev_dir"
      for file in $dev_dir/**/*.fish
        source $file
      end
    end

    fish_config theme choose CatppuccinMacchiato

    fzf --fish | source
    zoxide init fish | source
    starship init fish | source
end

# Added by AIM CLI
set -gx PATH "$HOME/.aim/mcp-servers" $PATH
