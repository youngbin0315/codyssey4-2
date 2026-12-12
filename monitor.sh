#!/usr/bin/env bash
export LC_ALL=C
pid=$1
while kill -0 "$pid" 2>/dev/null; do
  date -Is
  worker=$(pgrep -P "$pid" -x agent-leak-app | head -1)
  worker=${worker:-$pid}
  ps -p "$worker" -o pid,ppid,comm,etime,pcpu,pmem,rss,stat
  ps -L -p "$worker" -o pid,lwp,stat,pcpu,rss,wchan:24,comm
  top -b -d .1 -n 11 -p "$worker" | awk -v p="$worker" '$1==p && n++ && $9>peak {peak=$9; line=$0} END {if(line) print "top peak (PID USER PR NI VIRT RES SHR S %CPU %MEM TIME+ COMMAND):",line}'
done
