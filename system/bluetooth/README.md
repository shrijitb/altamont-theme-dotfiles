# Bluetooth: input.conf change for third-party Xbox-mode pads

PXN (and similar) controllers in Xbox mode pair but do not bond (no stored link key). BlueZ's default
`ClassicBondedOnly=true` then rejects their HID channel ("hidp_add_connection() Rejected connection
from !bonded device"): the pad shows Connected but no input device appears.

Applied by hand (needs root), 2026-12-01:

    sudo sed -i 's/^#ClassicBondedOnly=true/ClassicBondedOnly=false/' /etc/bluetooth/input.conf
    sudo systemctl restart bluetooth

Trade-off: input connections are accepted from devices that are paired but not bonded. Unpaired
devices are still refused. Revert by restoring the `#ClassicBondedOnly=true` line.
A bluez update keeps the edited file (pacman writes input.conf.pacnew instead).
