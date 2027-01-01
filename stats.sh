#!/bin/sh
# Prints key=value lines for the MSI Control widget. Read-only; needs no root.
EC=/sys/devices/platform/msi-ec
r() { cat "$1" 2>/dev/null; }
if [ -d "$EC" ]; then
  echo "shift=$(r $EC/shift_mode)"; echo "fan=$(r $EC/fan_mode)"; echo "boost=$(r $EC/cooler_boost)"
  echo "cpu_t=$(r $EC/cpu/realtime_temperature)"; echo "cpu_f=$(r $EC/cpu/realtime_fan_speed)"
  echo "gpu_t=$(r $EC/gpu/realtime_temperature)"; echo "gpu_f=$(r $EC/gpu/realtime_fan_speed)"
else
  echo "missing=1"
fi
# RAPL energy is root-only; the helper samples it over 0.5 s and prints cpu_uw=.
cpu_power() {
  [ -x /usr/local/bin/msi-ec-control ] && sudo -n /usr/local/bin/msi-ec-control cpu-power 2>/dev/null | grep -E '^cpu_uw=[0-9]+$'
}
# nvidia-smi powers a sleeping NVIDIA GPU up, and this runs every 5 seconds, so
# it would never sleep. Read the driver's runtime status instead (no wake-up).
nvidia_asleep() {
  for d in /sys/bus/pci/drivers/nvidia/0000:*; do
    [ "$(r "$d/power/runtime_status")" = suspended ] && return 0
  done
  return 1
}
power_only() {
  cpu_power
  if nvidia_asleep; then echo "gpu_w=0"; echo "gpu_off=1"; return; fi
  command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu=power.draw,enforced.power.limit --format=csv,noheader,nounits 2>/dev/null \
    | head -1 | awk -F', *' '{print "gpu_w="$1; print "gpu_limit="$2}'
}
# Fast mode for the bar label: profile + power only
if [ "${1:-}" = power ]; then power_only; exit 0; fi
# CPU usage over 0.3 s
set -- $(head -1 /proc/stat); shift; t1=0; for v; do t1=$((t1+v)); done; i1=$(( $4 + $5 ))
sleep 0.3
set -- $(head -1 /proc/stat); shift; t2=0; for v; do t2=$((t2+v)); done; i2=$(( $4 + $5 ))
dt=$((t2-t1)); [ $dt -gt 0 ] && echo "cpu_pct=$(( (100*(dt-(i2-i1)))/dt ))"
echo "threads=$(nproc)"; echo "cores=$(lscpu -p=core 2>/dev/null | grep -v '^#' | sort -u | wc -l)"
echo "load=$(cut -d' ' -f1 /proc/loadavg)"
# CPU package power (RAPL, includes the integrated GPU)
cpu_power
# Fan RPM from msi-wmi-platform (fan1 = CPU, fan2 = GPU)
for h in /sys/class/hwmon/hwmon*; do
  [ "$(r $h/name)" = msi_wmi_platform ] && { echo "cpu_rpm=$(r $h/fan1_input)"; echo "gpu_rpm=$(r $h/fan2_input)"; }
done
# NVIDIA GPU (left asleep when it is)
if nvidia_asleep; then
  echo "gpu_w=0"; echo "gpu_pct=0"; echo "gpu_load=0"; echo "gpu_clk=0"; echo "gpu_off=1"
elif command -v nvidia-smi >/dev/null; then
  nvidia-smi --query-gpu=utilization.gpu,power.draw,clocks.gr,memory.used,memory.total,enforced.power.limit,clocks.max.gr,name --format=csv,noheader,nounits 2>/dev/null \
    | head -1 | awk -F', *' '{print "gpu_pct="$1; print "gpu_w="$2; print "gpu_clk="$3; print "vram_used="$4; print "vram_total="$5; print "gpu_limit="$6; if ($7+0 > 0) print "gpu_load=" int($1*$3/$7 + 0.5); else print "gpu_load=" $1; n=$8; sub(/^NVIDIA (GeForce )?/,"",n); sub(/ Laptop GPU$/,"",n); print "gpu_name=" n}'
fi
# AMD integrated GPU (drives the internal display)
for c in /sys/class/drm/card[0-9]*; do
  [ "$(basename "$(readlink $c/device/driver 2>/dev/null)")" = amdgpu ] || continue
  d=$c/device
  echo "igpu_pct=$(r $d/gpu_busy_percent)"
  echo "igpu_vram_used=$(r $d/mem_info_vram_used)"; echo "igpu_vram_total=$(r $d/mem_info_vram_total)"
  for h in $d/hwmon/hwmon*; do
    echo "igpu_t=$(( $(r $h/temp1_input || echo 0) / 1000 ))"
    echo "igpu_clk=$(( $(r $h/freq1_input || echo 0) / 1000000 ))"
  done
  break
done
# Memory and swap (kB)
awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} /^SwapTotal:/{st=$2} /^SwapFree:/{sf=$2}
     END{print "mem_used="t-a; print "mem_total="t; print "swap_used="st-sf; print "swap_total="st}' /proc/meminfo
# Disk / (bytes)
df -B1 --output=used,size / 2>/dev/null | tail -1 | awk '{print "disk_used="$1; print "disk_total="$2}'
# Battery
for b in /sys/class/power_supply/BAT*; do
  [ -d "$b" ] || continue
  echo "bat_pct=$(r $b/capacity)"; echo "bat_status=$(r $b/status)"
  c=$(r $b/current_now); v=$(r $b/voltage_now)
  [ -n "$c" ] && [ -n "$v" ] && echo "bat_mw=$(( c / 1000 * (v / 1000) / 1000 ))"
  break
done
# Top 3 processes by current CPU (second top sample is live): name|cpu|mem
top -b -n 2 -d 0.3 -o %CPU -w 256 2>/dev/null | awk '
  /^top -/ { blk++; next }
  blk == 2 && $1 ~ /^[0-9]+$/ && $12 != "top" { print "proc=" $12 "|" $9 "|" $10; if (++n == 3) exit }'
