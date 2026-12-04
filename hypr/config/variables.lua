-- Hyprland default apps

TERMINAL     = "kitty"
FILE_MANAGER = "dolphin"
BROWSER      = "firefox"
EDITOR       = "gnome-text-editor --new-window"
CALCULATOR   = "gnome-calculator"

-- Monitors
-- Matched by EDID description, not port name (ports can change between boots/cables)
MONITOR1 = "desc:Micro-Star Int'l Co. Ltd. MAG 272Q X24"
MONITOR2 = "" -- future vertical monitor: set its desc: here (see monitors.lua)
MONITOR3 = ""
PRIMARY_MONITOR = MONITOR1

-- Workspaces
NUM_WPM = 3 -- Number of workspaces per monitor (Max 10)
