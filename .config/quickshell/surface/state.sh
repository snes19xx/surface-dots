#!/bin/bash
# Surface state as key=value lines, no root needed

BAT=/sys/class/power_supply/BAT0
ACF=/opt/auto-cpufreq

[[ -x /usr/local/bin/surface-ctl ]] && echo "ctl=1" || echo "ctl=0"
echo "fans=$(cat /sys/firmware/acpi/platform_profile 2>/dev/null)"

# Pickle exists only while overridden
cpu=auto
[[ -f $ACF/override.pickle ]] && cpu=$(strings "$ACF/override.pickle" | grep -oE 'performance|powersave' | head -1)
echo "cpu=${cpu:-auto}"
turbo=auto
if [[ -f $ACF/turbo-override.pickle ]]; then
  case $(strings "$ACF/turbo-override.pickle" | grep -oE 'always|never' | head -1) in
    always) turbo=on ;;
    never)  turbo=off ;;
  esac
fi
echo "turbo=$turbo"

pl1=$(cat /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw 2>/dev/null)
case $pl1 in
  15000000) echo "power=low" ;;
  37000000) echo "power=full" ;;
  *)        echo "power=custom" ;;
esac

grep -q '^/dev/zram' /proc/swaps && echo "swap=on" || echo "swap=off"

echo "status=$(cat $BAT/status)"
echo "pct=$(cat $BAT/capacity)"
echo "stop=$(cat $BAT/charge_control_end_threshold 2>/dev/null || echo 100)"
awk -v now="$(cat $BAT/charge_now)" -v full="$(cat $BAT/charge_full)" \
    -v cur="$(cat $BAT/current_now)" -v volt="$(cat $BAT/voltage_now)" \
    -v stop="$(cat $BAT/charge_control_end_threshold 2>/dev/null || echo 100)" \
    -v st="$(cat $BAT/status)" 'BEGIN {
  printf "watts=%.1f\n", cur * volt / 1e12
  if (cur <= 0) { print "hours=-1"; exit }
  if (st == "Discharging") printf "hours=%.3f\n", now / cur
  else printf "hours=%.3f\n", (full * stop / 100 - now) / cur
}'

for z in /sys/class/thermal/thermal_zone*; do
  [[ $(cat "$z/type") == x86_pkg_temp ]] && echo "temp=$(( $(cat "$z/temp") / 1000 ))" && break
done
for h in /sys/class/hwmon/hwmon*; do
  [[ $(cat "$h/name") == dell_smm ]] && echo "fan=$(cat "$h/fan1_input")" && break
done
awk '/^MemTotal/ { t = $2 } /^MemAvailable/ { a = $2 } END { printf "mem=%.1f\n", (t - a) / 1048576 }' /proc/meminfo
