#!/bin/bash
###
#  KITTY CONFIGURATION FILE 2 of 4
#  https://github.com/snes19xx
####

# Paths
THEME_DIR="$HOME/.config/kitty/themes"
TARGET_FILE="$HOME/.local/state/theme/kitty_theme.conf"

# Theme Files
DARK_THEME="notebook_dark.conf"
LIGHT_THEME="notebook_light.conf"

# Check if the target file exists, if not create it
if [ ! -f "$TARGET_FILE" ]; then
    mkdir -p "$(dirname "$TARGET_FILE")"
    touch "$TARGET_FILE"
fi

if [ "$(readlink "$TARGET_FILE")" == "$THEME_DIR/$LIGHT_THEME" ]; then
    CURRENT_MODE="light"
else
    CURRENT_MODE="dark"
fi

if [ "$CURRENT_MODE" == "dark" ]; then
    echo "Switching to Light Mode..."
    ln -sf "$THEME_DIR/$LIGHT_THEME" "$TARGET_FILE"
    NEW_MODE="light"
else
    echo "Switching to Dark Mode..."
    ln -sf "$THEME_DIR/$DARK_THEME" "$TARGET_FILE"
    NEW_MODE="dark"
fi

sed -i --follow-symlinks "s/^palette = \".*\"/palette = \"notebook_$NEW_MODE\"/" "$HOME/.config/starship.toml"

# Reload Kitty instances
kill -SIGUSR1 $(pidof kitty)