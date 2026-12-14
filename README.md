# Dotfiles
This repository contains dotfiles for nvim, fish, starship, ghostty, rex, and other dev programs.

## Usage
This repository takes advantage of [GNU Stow](https://www.gnu.org/software/stow/) for managing symlinks to the appropriate dotfile directory.
Install it and fish using homebrew or any other popular package manager.

```brew install stow fish```

Next, clone the repository into your home directory and run the install script:

```
git clone git@github.com:tonymajestro/dotfiles.git ~/.dotfiles
~/.dotfiles/install.sh
```

The script uses stow to symlink nvim, fish, starship, ghostty, and rex into your home directory, and writes
`ghostty/.config/ghostty/config.dev` so Ghostty starts fish from wherever it is installed on this machine.
It is safe to re-run.
