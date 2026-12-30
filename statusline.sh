#!/bin/bash
# Claude Code Enhanced Status Line
# Model | Context | In/Out | Remaining | ETA | Compression | Burn Rate | Rate limits (5h/7d)

CLAUDE_DIR="$HOME/.claude"
STATE_DIR="$CLAUDE_DIR/.sl_state"   # セッション別の状態（並行セッションで混ざらないように分ける）

input=$(cat)

# PS1-derived prompt segment (converted from ~/.bashrc):
#   PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
#   \u -> $(whoami)  \h -> $(hostname -s)  \w -> current dir  (trailing "\$ " removed)
  ps1_user=$(whoami)
  ps1_host=$(hostname -s)
  ps1_cwd=$(echo "$input" | jq -r '.workspace.current_dir // empty')
  [ -z "$ps1_cwd" ] && ps1_cwd=$(pwd)
  ps1_line=$(printf '\033[01;32m%s@%s\033[00m:\033[01;34m%s\033[00m' "$ps1_user" "$ps1_host" "$ps1_cwd")

# Extract data
  model=$(echo "$input" | jq -r '.model.display_name // "Unknown"')
  total_input=$(echo "$input" | jq -r '.context_window.total_input_tokens // 0')
  total_output=$(echo "$input" | jq -r '.context_window.total_output_tokens // 0')
  context_size=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
  used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // 0')
  session_id=$(echo "$input" | jq -r '.session_id // "unknown"')

# 会話量は実トークン数を使う。used_percentage の分母は context_window_size と
# 一致しない（1M 表示でも約400kが分母）ため、掛け合わせると過大になる。
  current_used=$total_input
# 分母は「実トークン / 使用率」から逆算し、100k 単位に丸める
  context_size=$(awk -v u="$current_used" -v p="$used_pct" -v c="$context_size" \
  'BEGIN { if (u > 0 && p >= 5) { e = int(u * 100 / p / 100000 + 0.5) * 100000; if (e > 0 && e < c) c = e } printf "%d", c }')
remaining_tokens=$((context_size - current_used))
  [ "$remaining_tokens" -lt 0 ] && remaining_tokens=0
current_time=$(date +%s)

# Format number with k/M suffix
  fmt() {
      local n=$1
      if [ "$n" -ge 1000000 ] 2>/dev/null; then
      awk "BEGIN {printf \"%.1fM\", $n/1000000}"
      elif [ "$n" -ge 1000 ] 2>/dev/null; then
      awk "BEGIN {printf \"%.1fk\", $n/1000}"
      else
      echo "${n:-0}"
      fi
      }

# Session state: start time, last used tokens, compression count
      burn_rate_str="--"
      eta_str="--"
      br_val=0
      mkdir -p "$STATE_DIR"
      STATE_FILE="$STATE_DIR/${session_id//[^A-Za-z0-9_-]/_}"
      s_start=$current_time; last_used=0; compress_count=0
      [ -f "$STATE_FILE" ] && read -r s_start last_used compress_count < "$STATE_FILE"
      s_start=${s_start:-$current_time}; last_used=${last_used:-0}; compress_count=${compress_count:-0}

      if [ "$current_used" -gt 0 ] && [ "$current_used" -ne "$last_used" ]; then
# Detect context compression (used tokens drop >20% and >10k within same session)
  drop=$((last_used - current_used))
  if [ "$drop" -gt $((last_used / 5)) ] && [ "$drop" -gt 10000 ]; then
  compress_count=$((compress_count + 1))
  fi
  last_used=$current_used
      fi
      printf '%d %d %d\n' "$s_start" "$last_used" "$compress_count" > "$STATE_FILE"

# Calculate burn rate & ETA
elapsed=$((current_time - s_start))
  if [ "$elapsed" -gt 10 ] && [ "$current_used" -gt 0 ]; then
  br_val=$(awk "BEGIN {v=($current_used * 60.0) / $elapsed; printf \"%.0f\", v}")
  burn_rate_str="$(fmt "$br_val")/min"

  if [ "$br_val" -gt 0 ] 2>/dev/null; then
  eta_sec=$(awk "BEGIN {printf \"%.0f\", ($remaining_tokens * 60.0) / $br_val}")
  if [ "$eta_sec" -ge 3600 ] 2>/dev/null; then
  eta_str="$(awk "BEGIN {printf \"%.1f\", $eta_sec/3600}")h"
  elif [ "$eta_sec" -ge 60 ] 2>/dev/null; then
  eta_str="$(awk "BEGIN {printf \"%.0f\", $eta_sec/60}")min"
  else
  eta_str="${eta_sec}s"
  fi
  fi
  fi

# Rate limits（サブスク枠の使用率。渡されない場合は --）
  limit_str() {  # $1: five_hour|seven_day  $2: リセット時刻の表示形式
  local pct reset
  read -r pct reset < <(echo "$input" | jq -r --arg k "$1" '.rate_limits[$k] // {} | "\(.used_percentage // "-") \(.resets_at // "-")"')
  if [ "$pct" = "-" ] || [ -z "$pct" ]; then echo "--"; return; fi
  printf '%.0f%%' "$pct"
  [ "$reset" != "-" ] && printf ' (%sリセット)' "$(date -d "@${reset%.*}" +"$2")"
  }
  limit_5h=$(limit_str five_hour '%H:%M')
  limit_7d=$(limit_str seven_day '%m/%d %H:%M')

# Prune old state files occasionally
  [ $((RANDOM % 50)) -eq 0 ] && find "$STATE_DIR" -type f -mtime +90 -delete

# Build progress bar
  pct_int=$(awk "BEGIN {printf \"%.0f\", ${used_pct:-0}}" 2>/dev/null || echo "0")
filled=$((pct_int / 10))
  [ "$filled" -gt 10 ] && filled=10
empty=$((10 - filled))
  bar=""
  for ((i=0; i<filled; i++)); do bar+="█"; done
  for ((i=0; i<empty; i++)); do bar+="░"; done

# Performance zone indicator
  if [ "$pct_int" -ge 90 ]; then
  perf="🔴 Critical"
  elif [ "$pct_int" -ge 70 ]; then
  perf="🟠 Warning"
  elif [ "$pct_int" -ge 50 ]; then
  perf="🟡 Caution"
  else
  perf="🟢 Good"
  fi

# Output (3 lines)
# Line 1: PS1-derived prompt (user@host:cwd)
# Line 2: Session context status
# Line 3: Burn rate + Rate limits
  printf "%s\n🤖 %s │ 📊 %s/%s %s %d%% %s │ ⬇%s ⬆%s │ 💡残%s │ ⏳~%s │ 🔄%d回\n🔥 %s │ 🕐 5時間枠:%s │ 🗓 週枠:%s" \
    "$ps1_line" \
    "$model" \
    "$(fmt $current_used)" \
    "$(fmt $context_size)" \
    "$bar" \
    "$pct_int" \
    "$perf" \
    "$(fmt $total_input)" \
    "$(fmt $total_output)" \
    "$(fmt $remaining_tokens)" \
    "$eta_str" \
    "$compress_count" \
    "$burn_rate_str" \
    "$limit_5h" \
    "$limit_7d"
