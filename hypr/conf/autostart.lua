hl.on("hyprland.start", function()
    -- hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    -- hl.exec_cmd("/usr/lib/polkit-kde-agent-1")
    hl.exec_cmd("~/.local/bin/switch-theme.sh auto")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("swaync")
    hl.exec_cmd("swayosd-server")
    hl.exec_cmd("~/.local/bin/battery-notifier.sh")

    -- Настройка и фиксация чистого звука при каждом старте
    hl.exec_cmd("bash -c 'sleep 2 && amixer -c 1 sset \"Mic Boost\" 0% && amixer -c 1 sset Capture 55% && pactl set-default-source rnnoise_source && pactl set-source-volume alsa_input.pci-0000_03_00.6.analog-stereo 70% && pactl set-source-volume rnnoise_source 100%'")
end)

