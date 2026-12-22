#!/bin/bash
# Prints one line every $1 seconds as key=value fields:
# cpu_pct cpu_ghz cpu_temp cpu_w igpu_state igpu_temp igpu_mhz
# dgpu_state dgpu_temp dgpu_mhz dgpu_w dgpu_util fan1 fan2 fan_max
iv=${1:-2}
fanmax=${2:-${MAX_RPM:-}}
gpu=$(grep -l 0x10de /sys/bus/pci/devices/*/vendor 2>/dev/null | head -1 | xargs -r dirname)
igpu=$(grep -lE '0x(8086|1002)' /sys/bus/pci/devices/*/vendor 2>/dev/null | while read -r v; do d=$(dirname "$v"); case $(cat "$d/class") in 0x03*) echo "$d"; break;; esac; done)
lhw=$(grep -l legion_hwmon /sys/class/hwmon/hwmon*/name 2>/dev/null | head -1 | xargs -r dirname)
if [ -z "$fanmax" ]; then
  fanmax=$(cat "$lhw/fan1_max" 2>/dev/null || echo -)
  # legion_hwmon devuelve 10000 (su MAX_RPM de relleno) cuando el firmware no
  # expone un máximo real para el modo actual; también descartamos lecturas
  # vacías, no numéricas o en cero. "-" = desconocido.
  case "$fanmax" in ''|*[!0-9]*|0|10000) fanmax=- ;; esac
fi
ctemp=$(grep -l coretemp /sys/class/hwmon/hwmon*/name 2>/dev/null | head -1 | xargs -r dirname)
read -r _ u n s i w x y z _ < /proc/stat; pt=$((u+n+s+i+w+x+y+z)); pi=$((i+w))
EJ=/sys/class/powercap/intel-rapl:0/energy_uj; pe=$(cat $EJ 2>/dev/null); pn=$(date +%s%N)
while sleep "$iv"; do
  read -r _ u n s i w x y z _ < /proc/stat; t=$((u+n+s+i+w+x+y+z)); id=$((i+w))
  dt=$((t-pt)); cpu=$(( dt>0 ? (200*(dt-(id-pi))+dt)/(2*dt) : 0 )); pt=$t; pi=$id
  khz=$(sort -n /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null | tail -1)
  ghz=$(awk -v k="${khz:-0}" 'BEGIN{printf "%.1f", k/1e6}')
  tc=-; [ -n "$ctemp" ] && tc=$(( $(cat "$ctemp/temp1_input") / 1000 ))
  e=$(cat $EJ 2>/dev/null); n=$(date +%s%N); cw=-
  [ -n "$e" ] && [ -n "$pe" ] && [ "$e" -ge "$pe" ] && cw=$(awk -v d=$((e-pe)) -v t=$((n-pn)) 'BEGIN{printf "%.0f", d*1000/t}'); pe=$e; pn=$n
  gst=off; gt=-; gf=-; gw=-; gu=-
  if [ -n "$gpu" ] && [ "$(cat "$gpu/power/runtime_status")" = active ]; then
    IFS=', ' read -r gt gf gw gu < <(nvidia-smi --query-gpu=temperature.gpu,clocks.gr,power.draw,utilization.gpu --format=csv,noheader,nounits 2>/dev/null)
    [ -n "$gw" ] && gw=$(printf "%.0f" "$gw")
    [ -n "$gt" ] && gt=$(printf "%.0f" "$gt")
    gst=on
    if [ -z "$gt" ]; then   # nvidia-smi no responde: usar el sensor del firmware
      lt=$(cat "$lhw/temp2_input" 2>/dev/null); [ "${lt:-0}" -gt 0 ] && gt=$((lt/1000))
    fi
  fi
  ist=off; it=-; im=-
  if [ -n "$igpu" ]; then
    [ "$(cat "$igpu/power/runtime_status")" = active ] && ist=on
    v=$(cat "$igpu"/hwmon/hwmon*/temp1_input 2>/dev/null | head -1); [ -n "$v" ] && it=$((v/1000))
    f=$(cat /sys/class/drm/card*/gt_cur_freq_mhz 2>/dev/null | head -1); [ -n "$f" ] && im=$f
  fi
  f1=$(cat "$lhw/fan1_input" 2>/dev/null || echo -)
  f2=$(cat "$lhw/fan2_input" 2>/dev/null || echo -)
  echo "cpu_pct=$cpu cpu_ghz=$ghz cpu_temp=$tc cpu_w=$cw igpu_state=$ist igpu_temp=$it igpu_mhz=$im dgpu_state=$gst dgpu_temp=$gt dgpu_mhz=$gf dgpu_w=$gw dgpu_util=$gu fan1=$f1 fan2=$f2 fan_max=$fanmax"
done
