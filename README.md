# Dotfiles

Personal config files. `apply.sh` creates the symlinks below — edit here, it's live.

## Linked configs

- hyprland (~/.config/hypr → config/hyprland/)
- waybar (~/.config/waybar → config/waybar/)
- mpv (~/.config/mpv → config/mpv/)
- kitty (~/.config/kitty → config/kitty/)
- rofi (~/.config/rofi → config/rofi/)
- dunst (~/.config/dunst → config/dunst/)
- environment.d (~/.config/environment.d → config/environment.d/)
- zsh (~/.zshrc, ~/.zprofile, ~/.zshenv → config/zsh/)
- gnupg (~/.gnupg/gpg-agent.conf → config/gnupg/gpg-agent.conf)
- git (~/.gitconfig → config/gitconfig)
- btop (~/.config/btop/btop.conf → config/btop/btop.conf)
- htop (~/.config/htop/htoprc → config/htop/htoprc)

## In the repo, not linked

- nvim — old kickstart tree (Nov 2023); not linked and no ~/.config/nvim on the system
- alacritty — alacritty is not installed
- paru, zellij — plain copies of the live ~/.config files, not managed by apply.sh; neither binary is installed
- waybar weather binary and utils/weather/main — unreferenced leftovers; the waybar weather module calls weather.py
- mpv watch_later/ — runtime state, gitignored

## Legacy

Not used anymore, kept in legacy/.

- i3-gaps + i3blocks
- termite
- dunst config
- firefox user.js
- grub
- wofi
- zsh config
- xorg (Xresources, xinitrc, xorg.conf.d)
