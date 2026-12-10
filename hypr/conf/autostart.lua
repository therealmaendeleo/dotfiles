hl.on("hyprland.start", function()
    hl.exec_cmd("~/.local/bin/switch-theme.sh auto")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("swaync")
    hl.exec_cmd("~/.local/bin/battery-notifier.sh")

    -- Настройка микрофона и запуск OSD без сложных кавычек
    hl.exec_cmd("amixer -c 1 sset 'Mic Boost' 0%")
    hl.exec_cmd("amixer -c 1 sset Capture 50%")
    hl.exec_cmd("sleep 2 && pactl set-default-source rnnoise_source")
    hl.exec_cmd("sleep 2 && pactl set-source-volume alsa_input.pci-0000_03_00.6.analog-stereo 50%")
    hl.exec_cmd("sleep 3 && swayosd-server")
end)

