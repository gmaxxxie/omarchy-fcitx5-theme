#!/usr/bin/env bash
# fcitx5-classicui-theme.sh — 让 fcitx5 候选框主题跟随 Omarchy 当前主题
# 用法:
#   fcitx5-classicui-theme.sh [主题slug] [--quiet]
#   - 主题slug 省略时使用当前主题 (omarchy theme current)
#   - --quiet 时跳过桌面通知
# 幂等: 主题未变化时不会重启 fcitx5, 可安全被 hook / service / 定时器反复调用
set -euo pipefail

quiet=0
slug=""
for arg in "$@"; do
  case "$arg" in
    --quiet|-q) quiet=1 ;;
    -h|--help)
      echo "Usage: fcitx5-classicui-theme.sh [theme-slug] [--quiet]"
      exit 0 ;;
    *) slug="$arg" ;;
  esac
done

if [[ -z "$slug" || "$slug" == "current" ]]; then
  current="$(omarchy theme current 2>/dev/null || true)"
  slug="$(printf '%s' "$current" | tr '[:upper:] ' '[:lower:]-')"
fi
slug="$(printf '%s' "$slug" | tr '[:upper:] ' '[:lower:]-')"

theme_dir="$(omarchy theme dir "$slug" 2>/dev/null || true)"
if [[ -z "$theme_dir" || ! -f "$theme_dir/colors.toml" ]]; then
  echo "fcitx5-theme: theme '$slug' colors.toml not found" >&2
  exit 1
fi
colors="$theme_dir/colors.toml"

get() {
  sed -nE "s/^$1[[:space:]]*=[[:space:]]*[\"']?([^\"']*)[\"']?[[:space:]]*$/\1/p" "$colors" | head -1
}

mode="$(get mode)";   [[ -n "$mode" ]]   || mode=dark
bg="$(get background)"; [[ -n "$bg" ]]   || bg="#1e1e2e"
fg="$(get foreground)"; [[ -n "$fg" ]]   || fg="#cdd6f4"
accent="$(get accent)"; [[ -n "$accent" ]] || accent="#89b4fa"
sel="$(get selection)"; [[ -n "$sel" ]]  || sel="$(get muted)"
[[ -n "$sel" ]] || sel="#313244"
dark_bg="$(get darker_background)"; [[ -n "$dark_bg" ]] || dark_bg="$(get dark_background)"
[[ -n "$dark_bg" ]] || dark_bg="#11111b"

# 面板背景 / 普通候选文字：浅色主题用更浅的背景层；普通文字始终用主前景色
# （浅色主题的 dark_foreground 是偏淡的灰，直接拿来当文字会看不清）
if [[ "$mode" == "light" ]]; then
  panel_bg="$(get lighter_background)"; [[ -n "$panel_bg" ]] || panel_bg="$bg"
else
  panel_bg="$bg"
fi
panel_fg="$fg"

# 选中候选：白字 + 深色底（未选中是深字 + 浅底）。
# 按 accent 的感知亮度决定选中文字颜色：偏亮 -> 主题深底色，偏暗 -> 白色。
# 用白字时把 accent 压暗到感知亮度 ~85，保证白字对比度（约 6:1 以上）。
luma() {
  local h="${1#\#}"; h="${h:0:6}"
  local r=$((16#${h:0:2})) g=$((16#${h:2:2})) b=$((16#${h:4:2}))
  echo $(( (r * 299 + g * 587 + b * 114) / 1000 ))
}
scale_color() {  # $1=#rrggbb  $2=百分比
  local h="${1#\#}"
  local r=$((16#${h:0:2})) g=$((16#${h:2:2})) b=$((16#${h:4:2}))
  printf '#%02x%02x%02x' $((r * $2 / 100)) $((g * $2 / 100)) $((b * $2 / 100))
}
acc_luma="$(luma "$accent")"
if (( acc_luma >= 150 )); then
  hl_text="$dark_bg"
  hl_bg="$accent"
else
  hl_text="#ffffff"
  if (( acc_luma > 85 )); then
    hl_bg="$(scale_color "$accent" $(( 85 * 100 / acc_luma )))"
  else
    hl_bg="$accent"
  fi
fi
border="$sel"
menu_sep="$(get bright_foreground)"; [[ -n "$menu_sep" ]] || menu_sep="$border"

out="$HOME/.local/share/fcitx5/themes/omarchy-$slug"
mkdir -p "$out"

# 翻页 / 菜单图标：fcitx5 5.1.x 起官方 default 主题只发 .svg（更早的版本是 .png）。
# 按系统实际提供的那种扩展名引用和拷贝 —— 引用了不存在的文件时 fcitx5 既不回退
# 也不报错，只是静默不绘制（翻页箭头/菜单勾选会凭空消失）。
icon_dir="/usr/share/fcitx5/themes/default"
icon_ext="png"
for ext in svg png; do
  if [[ -f "$icon_dir/prev.$ext" ]]; then
    icon_ext="$ext"
    break
  fi
done

tmp="$out/.theme.conf.tmp"
cat > "$tmp" <<EOF
[Metadata]
Name=Omarchy $slug
Version=1
Author=Omarchy theme hook
Description=Generated from Omarchy theme: $slug
ScaleWithDPI=True

[InputPanel]
NormalColor=$panel_fg
HighlightCandidateColor=$hl_text
HighlightColor=$hl_text
HighlightBackgroundColor=$hl_bg
PageButtonAlignment=Last Candidate

[InputPanel/TextMargin]
Left=10
Right=10
Top=8
Bottom=8

[InputPanel/ContentMargin]
Left=0
Right=0
Top=0
Bottom=0

[InputPanel/Background]
Image=panel.svg

[InputPanel/Background/Margin]
Left=14
Right=14
Top=14
Bottom=14

[InputPanel/Highlight]
Image=highlight.svg

[InputPanel/Highlight/Margin]
Left=10
Right=10
Top=8
Bottom=8

[InputPanel/PrevPage]
Image=prev.$icon_ext

[InputPanel/PrevPage/ClickMargin]
Left=5
Right=5
Top=4
Bottom=4

[InputPanel/NextPage]
Image=next.$icon_ext

[InputPanel/NextPage/ClickMargin]
Left=5
Right=5
Top=4
Bottom=4

[Menu]
NormalColor=$panel_fg
HighlightCandidateColor=$hl_text

[Menu/Background]
Image=panel.svg

[Menu/Background/Margin]
Left=14
Right=14
Top=14
Bottom=14

[Menu/ContentMargin]
Left=0
Right=0
Top=0
Bottom=0

[Menu/CheckBox]
Image=radio.$icon_ext

[Menu/SubMenu]
Image=arrow.$icon_ext

[Menu/Highlight]
Image=highlight.svg

[Menu/Highlight/Margin]
Left=10
Right=10
Top=8
Bottom=8

[Menu/Separator]
Color=$border

[Menu/TextMargin]
Left=8
Right=8
Top=6
Bottom=6
EOF

changed=0
if [[ -f "$out/theme.conf" ]] && cmp -s "$tmp" "$out/theme.conf"; then
  rm -f "$tmp"
else
  mv "$tmp" "$out/theme.conf"
  changed=1
fi

# 圆角面板/高亮背景 (SVG 九宫格源图, 颜色取自当前主题, 每次重写以跟随配色)
cat > "$out/panel.svg" <<SVGEOF
<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48"><rect x="1" y="1" width="46" height="46" rx="12" fill="$panel_bg" stroke="$border" stroke-width="2"/></svg>
SVGEOF
cat > "$out/highlight.svg" <<SVGEOF
<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40"><rect width="40" height="40" rx="8" fill="$hl_bg"/></svg>
SVGEOF

# 翻页按钮等图标从默认主题复制（幂等）
for img in arrow next prev radio; do
  src="$icon_dir/$img.$icon_ext"
  if [[ -f "$src" && ! -f "$out/$img.$icon_ext" ]]; then
    cp "$src" "$out/"
  fi
done

# 写入 classicui 配置
conf="$HOME/.config/fcitx5/conf/classicui.conf"
mkdir -p "$(dirname "$conf")"

# 记录"接管前"的原始主题, 供卸载时还原 (只记录一次)
STATE_DIR="$HOME/.local/state/omarchy-fcitx5-theme"
STATE_FILE="$STATE_DIR/state"
if [[ ! -f "$STATE_FILE" ]]; then
  prev_theme=""
  if [[ -f "$conf" ]]; then
    prev_theme="$(sed -nE 's/^Theme=([^[:space:]]+)[[:space:]]*$/\1/p' "$conf" | head -1 || true)"
  fi
  case "$prev_theme" in
    omarchy-*) prev_theme="" ;;  # 接管前已是本扩展生成的主题, 无法得知更早的值
  esac
  mkdir -p "$STATE_DIR"
  printf 'prev_theme=%s\n' "$prev_theme" > "$STATE_FILE"
fi

if [[ -f "$conf" ]] && grep -q "^Theme=omarchy-$slug\$" "$conf"; then
  : # 已指向当前主题
elif [[ -f "$conf" ]] && grep -q "^Theme=" "$conf"; then
  sed -i "s|^Theme=.*|Theme=omarchy-$slug|" "$conf"
  changed=1
else
  printf 'Theme=omarchy-%s\n' "$slug" >> "$conf"
  changed=1
fi

# 仅在主题实际变化时重启 fcitx5（classicui 只在启动/重载时读主题）
#
# 注意：fcitx5 也可能是在 unit 之外被 D-Bus 激活启动的，此时它持有
# org.fcitx.Fcitx5。`systemctl --user restart` 会返回成功，但 unit 里的实例
# 一启动就因名字被占而退出，旧进程继续用旧主题 —— 看起来重启了其实没有。
# 所以先停 unit、杀掉残留实例、等它释放总线名，再启动 unit 让它接管。
# （与 /usr/bin/omarchy-restart-xcompose 同一思路。）
if [[ $changed == 1 ]]; then
  if systemctl --user stop omarchy-fcitx5.service 2>/dev/null; then
    pkill -x fcitx5 2>/dev/null || true
    for _ in $(seq 1 50); do
      pgrep -x fcitx5 >/dev/null 2>&1 || break
      sleep 0.1
    done
    systemctl --user reset-failed omarchy-fcitx5.service 2>/dev/null || true
    systemctl --user start omarchy-fcitx5.service 2>/dev/null \
      || fcitx5 -d 2>/dev/null || true
  else
    fcitx5-remote -r 2>/dev/null || true
  fi
  if [[ $quiet != 1 ]]; then
    notify-send "fcitx5 主题" "候选框已跟随主题: $slug" 2>/dev/null || true
  fi
fi

exit 0
