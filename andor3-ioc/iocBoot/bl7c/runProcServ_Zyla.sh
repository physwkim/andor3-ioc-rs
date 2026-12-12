#!/bin/sh
# Starts the Zyla IOC under procServ, as the C IOC's runProcServ_Zyla.sh does.

# Install paths: this boot directory and the IOC binary.
BOOT_DIR=$(cd "$(dirname "$0")" && pwd)
IOC_BIN=$BOOT_DIR/../../../target/release/andor3-ioc

MY_UID=$(id -u)
# start_zyla is the C IOC's process name; both IOCs open the same camera.
IOC_PID=$(/usr/bin/pgrep -u "$MY_UID" -x "start_zyla|$(basename "$IOC_BIN")")

if [ -n "$IOC_PID" ]; then
    echo "Andor Zyla IOC is already running, won't start a new one, PID=$IOC_PID"
    exit 1
fi

TRIES=0
until /usr/bin/lsusb | grep -q Zyla; do
    TRIES=$((TRIES + 1))
    if [ "$TRIES" -eq 10 ]; then
        echo "Can not find Andor ZYLA usb device"
        exit 1
    fi
    echo "Andor Zyla USB device not found, retrying in 10 seconds"
    sleep 10
done

cd "$BOOT_DIR" || exit 1
export IOC_BIN
if /usr/bin/procServ -n "Zyla" --noautorestart -P 20099 --pidfile "$BOOT_DIR/pid.txt" "$BOOT_DIR/start_zyla"; then
    echo "Andor ZYLA IOC Started...!"
else
    exit 1
fi
