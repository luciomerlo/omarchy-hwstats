#!/bin/bash
# Prints one line every $1 seconds as key=value fields:
# cpu_pct cpu_ghz cpu_temp cpu_w igpu_state igpu_temp igpu_mhz igpu_w igpu_util
# dgpu_state dgpu_temp dgpu_mhz dgpu_w dgpu_util fan1 fan2 fan_max
# Independiente de la marca: todo sale de hwmon, RAPL y, si existe, nvidia-smi.
# Un sensor que no existe se informa como "-".
iv=${1:-2}
fanmax=${2:-${MAX_RPM:-}}

# ¿Es un número entero no negativo?
num() { case "$1" in ''|*[!0-9]*) return 1;; *) return 0;; esac; }

# Recorta un valor de nvidia-smi ("55.69", "N/A") a entero, o nada si no sirve.
nv_int() { local v=${1%%.*}; num "$v" && echo "$v"; }

# Primer hwmon cuyo driver se llame como alguno de los nombres dados.
hwmon_named() {
  local n h
  for n in "$@"; do
    for h in /sys/class/hwmon/hwmon*; do
      [ "$(cat "$h/name" 2>/dev/null)" = "$n" ] && { echo "$h"; return; }
    done
  done
}

# Tarjeta DRM (cardN) que corresponde a un dispositivo PCI.
card_for() {
  local c
  for c in /sys/class/drm/card[0-9]*; do
    [[ $(basename "$c") =~ ^card[0-9]+$ ]] || continue
    [ "$(readlink -f "$c/device" 2>/dev/null)" = "$(readlink -f "$1" 2>/dev/null)" ] && { echo "$c"; return; }
  done
}

# Temperatura de una GPU: el sensor principal del hwmon (edge/junction/GPU).
gpu_temp() {
  local g=$1 h f v best=
  for h in "$g"/hwmon/hwmon*; do
    [ -d "$h" ] || continue
    for f in "$h"/temp*_input; do
      [ -r "$f" ] || continue
      v=$(cat "$f" 2>/dev/null); num "$v" || continue; [ "$v" -gt 0 ] || continue
      case "$(cat "${f%_input}_label" 2>/dev/null)" in
        *edge*|*Edge*|*junction*|*Junction*|*GPU*|*Composite*) echo $((v/1000)); return;;
      esac
      [ -z "$best" ] && best=$((v/1000))
    done
  done
  echo "${best:--}"
}

# Consumo de una GPU en vatios (hwmon power1_average/input, en µW).
gpu_power() {
  local g=$1 f v
  for f in "$g"/hwmon/hwmon*/power1_average "$g"/hwmon/hwmon*/power1_input; do
    [ -r "$f" ] || continue
    v=$(cat "$f" 2>/dev/null); num "$v" || continue
    awk -v u="$v" 'BEGIN{printf "%.0f", u/1e6}'; return
  done
  echo -
}

# Reloj actual de una GPU en MHz.
gpu_clock() {
  local g=$1 card v
  if [ "$(cat "$g/vendor" 2>/dev/null)" = 0x1002 ]; then
    v=$(awk '/\*/{print $2; exit}' "$g/pp_dpm_sclk" 2>/dev/null); v=${v%Mhz}
    num "$v" && { echo "$v"; return; }
  fi
  card=$(card_for "$g")
  if [ -n "$card" ]; then
    v=$(cat "$card/gt_cur_freq_mhz" 2>/dev/null)
    [ -z "$v" ] && v=$(cat "$card/gt/gt0/rps_cur_freq_mhz" 2>/dev/null)
    num "$v" && { echo "$v"; return; }
  fi
  echo -
}

# Ocupación de una GPU en %: gpu_busy_percent (AMD) o aproximación por RC6 (Intel).
rc6_util() {
  local card=$1 p=$2 rc now pk="rc6_prev_$p" mk="ms_prev_$p"
  local pr=${!pk} pm=${!mk}
  rc=$(cat "$card/gt/gt0/rc6_residency_ms" 2>/dev/null)
  num "$rc" || { echo -; return; }
  now=$(date +%s%3N)
  printf -v "$pk" %s "$rc"; printf -v "$mk" %s "$now"
  if num "$pr" && [ "$now" -gt "${pm:-0}" ]; then
    # Ocupación ≈ lo que la GPU NO pasó en reposo profundo (RC6)
    awk -v d=$((rc-pr)) -v t=$((now-pm)) 'BEGIN{u=100*(1-d/t); if(u<0)u=0; if(u>100)u=100; printf "%.0f", u}'
  else
    echo -
  fi
}
gpu_util() {
  local g=$1 v
  v=$(cat "$g/gpu_busy_percent" 2>/dev/null)
  if num "$v"; then echo "$v"; return; fi
  rc6_util "$(card_for "$g")" "$2"
}

# --- CPU -------------------------------------------------------------------
# Temperatura: coretemp (Intel), k10temp/zenpower (AMD), cpu_thermal (ARM)...
ctemp=$(hwmon_named coretemp k10temp zenpower k8temp cpu_thermal)
cpu_temp() {
  local f v best=
  [ -n "$ctemp" ] || { echo -; return; }
  for f in "$ctemp"/temp*_input; do
    [ -r "$f" ] || continue
    v=$(cat "$f" 2>/dev/null); num "$v" || continue; [ "$v" -gt 0 ] || continue
    case "$(cat "${f%_input}_label" 2>/dev/null)" in
      *Package*|*Tctl*|*Tdie*|*Pkg*|*CPU*) echo $((v/1000)); return;;
    esac
    [ -z "$best" ] && best=$((v/1000))
  done
  echo "${best:--}"
}

# Potencia: RAPL de paquete (Intel y AMD) o amd_energy en su defecto.
rapl=
for d in /sys/class/powercap/*-rapl:*/; do
  [ "$(cat "$d/name" 2>/dev/null)" = package-0 ] && { rapl=${d%/}/energy_uj; break; }
done
amd_e=
if [ -z "$rapl" ]; then
  for h in /sys/class/hwmon/hwmon*; do
    [ "$(cat "$h/name" 2>/dev/null)" = amd_energy ] && { amd_e=$h/energy1_input; break; }
  done
fi
energy() {
  local e
  [ -n "$rapl" ] && e=$(cat "$rapl" 2>/dev/null)
  if [ -z "$e" ] && [ -n "$amd_e" ]; then e=$(cat "$amd_e" 2>/dev/null); fi
  echo "$e"
}

# --- GPUs ------------------------------------------------------------------
gpus=()
for c in /sys/class/drm/card[0-9]*; do
  [[ $(basename "$c") =~ ^card[0-9]+$ ]] || continue
  [ -e "$c/device/vendor" ] && gpus+=("$c/device")
done
# Integrada: i915, o una GPU con solo el carveout de VRAM de una APU.
is_integrated() {
  local g=$1 v
  [ "$(basename "$(readlink "$g/driver" 2>/dev/null)")" = i915 ] && return 0
  v=$(cat "$g/mem_info_vram_total" 2>/dev/null)
  num "$v" && [ "$v" -lt 1073741824 ] && return 0
  return 1
}
igpu=; dgpu=
if [ ${#gpus[@]} -eq 1 ]; then
  if is_integrated "${gpus[0]}"; then igpu=${gpus[0]}; else dgpu=${gpus[0]}; fi
elif [ ${#gpus[@]} -gt 1 ]; then
  # La que dibuja el panel interno suele ser la del firmware (boot_vga)
  for g in "${gpus[@]}"; do
    [ "$(cat "$g/boot_vga" 2>/dev/null)" = 1 ] && igpu=$g
  done
  if [ -z "$igpu" ] || ! is_integrated "$igpu"; then
    for g in "${gpus[@]}"; do
      is_integrated "$g" && { igpu=$g; break; }
    done
  fi
  [ -z "$igpu" ] && igpu=${gpus[0]}
  for g in "${gpus[@]}"; do
    [ "$g" != "$igpu" ] && [ -z "$dgpu" ] && dgpu=$g
  done
fi

# --- ventiladores ----------------------------------------------------------
fan_list() {
  local h f v
  for h in /sys/class/hwmon/hwmon*; do
    for f in "$h"/fan*_input; do
      [ -r "$f" ] || continue
      v=$(cat "$f" 2>/dev/null); num "$v" || continue
      echo "$v"
    done
  done
}
if [ -z "$fanmax" ]; then
  for h in /sys/class/hwmon/hwmon*; do
    nm=$(cat "$h/name" 2>/dev/null)
    for f in "$h"/fan*_max; do
      [ -r "$f" ] || continue
      v=$(cat "$f" 2>/dev/null); num "$v" || continue; [ "$v" -gt 0 ] || continue
      # legion_hwmon devuelve 10000 (su MAX_RPM de relleno) cuando el firmware no
      # expone un máximo real para el modo actual; lo tratamos como desconocido.
      [ "$nm" = legion_hwmon ] && [ "$v" = 10000 ] && continue
      if [ -z "$fanmax" ] || [ "$v" -gt "$fanmax" ]; then fanmax=$v; fi
    done
  done
fi
fanmax=${fanmax:--}

# --- muestreo --------------------------------------------------------------
read -r _ u n s i w x y z _ < /proc/stat; pt=$((u+n+s+i+w+x+y+z)); pi=$((i+w))
pe=$(energy); pn=$(date +%s%N)
# Primer muestreo de RC6 para que la primera línea ya traiga ocupación
[ -n "$igpu" ] && rc6_util "$(card_for "$igpu")" i >/dev/null
[ -n "$dgpu" ] && rc6_util "$(card_for "$dgpu")" d >/dev/null
while sleep "$iv"; do
  read -r _ u n s i w x y z _ < /proc/stat; t=$((u+n+s+i+w+x+y+z)); id=$((i+w))
  dt=$((t-pt)); cpu=$(( dt>0 ? (200*(dt-(id-pi))+dt)/(2*dt) : 0 )); pt=$t; pi=$id
  khz=$(sort -n /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null | tail -1)
  ghz=$(awk -v k="${khz:-0}" 'BEGIN{printf "%.1f", k/1e6}')
  tc=$(cpu_temp)
  e=$(energy); n2=$(date +%s%N); cw=-
  if num "$e" && num "$pe" && [ "$e" -ge "$pe" ] && [ "$n2" -gt "$pn" ]; then
    cw=$(awk -v d=$((e-pe)) -v t=$((n2-pn)) 'BEGIN{printf "%.0f", d*1000/t}')
  fi
  pe=$e; pn=$n2

  # iGPU
  ist=off; it=-; im=-; iw=-; iu=-
  if [ -n "$igpu" ]; then
    [ "$(cat "$igpu/power/runtime_status" 2>/dev/null)" = active ] && ist=on
    it=$(gpu_temp "$igpu")
    im=$(gpu_clock "$igpu")
    iw=$(gpu_power "$igpu")
    iu=$(gpu_util "$igpu" i)
  fi

  # dGPU
  gst=off; gt=-; gf=-; gw=-; gu=-
  if [ -n "$dgpu" ]; then
    [ "$(cat "$dgpu/power/runtime_status" 2>/dev/null)" = active ] && gst=on
    gt=$(gpu_temp "$dgpu")
    gf=$(gpu_clock "$dgpu")
    gw=$(gpu_power "$dgpu")
    gu=$(gpu_util "$dgpu" d)
    if [ "$(cat "$dgpu/vendor" 2>/dev/null)" = 0x10de ] && [ "$gst" = on ] && command -v nvidia-smi >/dev/null 2>&1; then
      IFS=', ' read -r nt nf nw nu < <(nvidia-smi -i 0 --query-gpu=temperature.gpu,clocks.gr,power.draw,utilization.gpu --format=csv,noheader,nounits 2>/dev/null)
      v=$(nv_int "$nt"); [ -n "$v" ] && gt=$v
      v=$(nv_int "$nf"); [ -n "$v" ] && gf=$v
      v=$(nv_int "$nw"); [ -n "$v" ] && gw=$v
      v=$(nv_int "$nu"); [ -n "$v" ] && gu=$v
    fi
  fi

  # ventiladores (todas las marcas los exponen por hwmon)
  fans=($(fan_list))
  f1=${fans[0]:--}; f2=${fans[1]:--}
  if [ ${#fans[@]} -gt 2 ]; then
    f2=$(printf '%s/' "${fans[@]:1}"); f2=${f2%/}
  fi

  echo "cpu_pct=$cpu cpu_ghz=$ghz cpu_temp=$tc cpu_w=$cw igpu_state=$ist igpu_temp=$it igpu_mhz=$im igpu_w=$iw igpu_util=$iu dgpu_state=$gst dgpu_temp=$gt dgpu_mhz=$gf dgpu_w=$gw dgpu_util=$gu fan1=$f1 fan2=$f2 fan_max=$fanmax"
done
