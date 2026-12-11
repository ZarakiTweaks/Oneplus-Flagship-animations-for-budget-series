#!/system/bin/sh
# TransitionPlayer client wrapper. Run from adb shell on the device:
#   sh tp.sh exec "setprop persist.sys.demo 1"
#   sh tp.sh run /data/local/tmp/payload.dex Payload main arg1 arg2
#   sh tp.sh status
#   sh tp.sh exit
# Command output is logged in the launcher process; watch it with `adb logcat -s TP`.
CLASSPATH=$(pm path top.canyie.transitionplayer | cut -c9-)
if [ -z "$CLASSPATH" ]; then
    echo "err: top.canyie.transitionplayer is not installed" >&2
    exit 1
fi
exec app_process -Djava.class.path="$CLASSPATH" /system/bin top.canyie.transitionplayer.Main client "$@"