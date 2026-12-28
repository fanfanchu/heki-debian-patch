#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'HELP'
Heki v1.2.2 · Debian amd64
  bash install.sh --check
  bash install.sh [--no-restart] [目标文件]
  bash install.sh --restore 备份文件 [目标文件]

--check 只下载并校验脚本，不执行补丁，也不检查已安装的 Heki。
默认目标为 /usr/local/heki/heki。应用补丁会关闭授权检查。
默认会备份、替换文件并重启 heki 服务。恢复备份时也会重启服务。
HELP
}

fail() {
  printf '错误：%s\n' "$*" >&2
  exit 1
}

main() {
  local rev='613bbc64d754402c78c32cb99359f0acd792832e'
  local digest='58e2771859e016d06d1ae75d87bcc41bb1e1e31423d7fef66ea613eecb8a06c4'
  local url="https://raw.githubusercontent.com/fanfanchu/heki-debian-patch/$rev/heki_debian_oneclick_patch.sh"
  local check=0 target='/usr/local/heki/heki' file cmd
  case "${1:-}" in
    -h|--help) usage; return 0 ;;
    --check) [[ $# == 1 ]] || fail '--check 需要单独使用'; check=1 ;;
    --restore)
      [[ $# == 2 || $# == 3 ]] && [[ -n "$2" && "$2" != -* ]] || fail '请指定备份路径和可选的目标路径'
      target=${3-$target} ;;
    --no-restart)
      [[ $# -le 2 ]] || fail '请只指定一个目标文件'
      target=${2-$target} ;;
    *) [[ $# -le 1 ]] || fail '参数过多，使用 --help 查看用法'
       target=${1-$target} ;;
  esac
  [[ -n "$target" && "$target" != -* ]] || fail '目标路径无效，使用 --help 查看用法'
  if (( ! check )); then
    [[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || fail '此补丁只适用于 Linux amd64'
    if (( EUID != 0 )); then
      command -v sudo >/dev/null || fail '请用 root 运行，或先安装 sudo'
    fi
  fi
  for cmd in curl sha256sum mktemp; do
    command -v "$cmd" >/dev/null || fail "缺少命令 $cmd"
  done

  tmp=$(mktemp -d /tmp/heki.XXXXXXXX) || fail '无法创建临时目录'
  trap 'rm -rf -- "$tmp"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  file="$tmp/heki_debian_oneclick_patch.sh"
  curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 \
    --max-time 90 --retry 2 --output "$file" "$url" || fail '下载未完成，已取消执行'
  printf '%s  %s\n' "$digest" "$file" | sha256sum -c - >/dev/null || fail 'SHA-256 不匹配，已取消执行'
  /bin/bash -n "$file" || fail '脚本语法检查失败'
  printf '脚本校验通过，SHA-256 为 %s\n' "$digest"
  if (( check )); then return 0; fi

  if [[ ${1:-} != --restore ]]; then
    printf '即将备份并修改 %s，关闭 Heki 授权检查。\n' "$target"
  fi
  if (( EUID == 0 )); then
    /bin/bash "$file" "$@"
  else
    sudo -- /bin/bash "$file" "$@"
  fi
  if [[ ${1:-} != --restore ]]; then
    printf '上方临时脚本将被清理。回滚时请用同一下载命令并追加 --restore 备份路径 目标路径。\n'
  fi
}

main "$@"
