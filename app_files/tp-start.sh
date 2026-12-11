#!/system/bin/sh
# Start the TransitionPlayer server as a background daemon (survives the adb shell session).
# After starting, tap ANY app icon on the launcher once to capture the launcher's
# IApplicationThread handle (required once per boot / server start).
# Server log: /data/local/tmp/tp-server.log
CLASSPATH=$(pm path top.canyie.transitionplayer | cut -c9-)
if [ -z "$CLASSPATH" ]; then
    echo "err: top.canyie.transitionplayer is not installed" >&2
    exit 1
fi
setsid app_process -Djava.class.path="$CLASSPATH" /system/bin top.canyie.transitionplayer.Main server >/data/local/tmp/tp-server.log 2>&1 &
echo "server started"