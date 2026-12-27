#!/bin/sh
### BEGIN INIT INFO
# Provides:          imgproc
# Required-Start:    $remote_fs
# Default-Start:     2 5
# Default-Stop:      0 1 6
### END INIT INFO

APP=/opt/imgproc/current
LOG=/var/log/imgproc

start_one() {
    name=$1
    shift
    if [ -x "$APP/$name" ]; then
        "$APP/$name" "$@" >>"$LOG/$name.log" 2>&1 &
        echo $! > /run/$name.pid
    fi
}

watch_loop() {
    while true; do
        for n in imgprocd imgproc-ui imgproc-detect; do
            if [ -f /run/$n.pid ] && ! kill -0 "$(cat /run/$n.pid)" 2>/dev/null; then
                case $n in
                    imgprocd) start_one imgprocd ;;
                    imgproc-ui) QT_QPA_PLATFORM=offscreen start_one imgproc-ui ;;
                    imgproc-detect) start_one imgproc-detect ;;
                esac
            fi
        done
        sleep 2
    done
}

case "$1" in
start)
    mkdir -p "$LOG" /data/captures /run
    modprobe uio_pdrv_genirq of_id=generic-uio || true
    ifconfig eth0 10.0.0.10 netmask 255.255.255.0 up || true
    start_one imgprocd
    i=0
    while [ ! -S /run/imgprocd.sock ] && [ "$i" -lt 20 ]; do
        sleep 1
        i=$((i + 1))
    done
    QT_QPA_PLATFORM=offscreen start_one imgproc-ui
    start_one imgproc-detect
    watch_loop &
    ;;
stop)
    killall imgproc-detect imgproc-ui imgprocd 2>/dev/null || true
    ;;
*)
    echo "usage: $0 start|stop"
    exit 1
    ;;
esac
