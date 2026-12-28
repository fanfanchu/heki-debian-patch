#!/usr/bin/env bash
set -euo pipefail

# Debian one-click local fixture patcher for heki v1.2.2 linux/amd64.
# Usage:
#   sudo ./heki_debian_oneclick_patch.sh [target_binary]
#   sudo ./heki_debian_oneclick_patch.sh --restore /path/to/backup [/usr/local/heki/heki]

TARGET="/usr/local/heki/heki"
BASE_VADDR="0x400000"
SERVICE_NAME="heki"
RESTART_SERVICE=1

if [[ "${1:-}" == "--no-restart" ]]; then
  RESTART_SERVICE=0
  shift
fi

if [[ "${1:-}" == "--restore" ]]; then
  BACKUP="${2:-}"
  TARGET="${3:-/usr/local/heki/heki}"
  if [[ -z "${BACKUP}" || ! -f "${BACKUP}" ]]; then
    echo "[!] backup file not found: ${BACKUP:-<empty>}"
    exit 1
  fi
  if [[ ${EUID} -ne 0 ]]; then
    echo "[!] run as root: sudo $0 --restore ${BACKUP} ${TARGET}"
    exit 1
  fi
  echo "[*] stopping ${SERVICE_NAME}..."
  systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
  cp -a "${BACKUP}" "${TARGET}"
  chmod 755 "${TARGET}"
  echo "[*] restored ${TARGET} from ${BACKUP}"
  systemctl daemon-reload 2>/dev/null || true
  systemctl restart "${SERVICE_NAME}" 2>/dev/null || true
  systemctl status "${SERVICE_NAME}" --no-pager 2>/dev/null || true
  exit 0
fi

if [[ $# -gt 0 ]]; then
  TARGET="$1"
fi

if [[ ${EUID} -ne 0 ]]; then
  echo "[!] run as root: sudo $0 ${TARGET}"
  exit 1
fi

if [[ ! -f "${TARGET}" ]]; then
  echo "[!] target not found: ${TARGET}"
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "[!] python3 is required: apt-get update && apt-get install -y python3"
  exit 1
fi

BACKUP="${TARGET}.bak.$(date +%Y%m%d%H%M%S)"
PATCHED_TMP="${TARGET}.patched.$$"

cat <<INFO
[*] target:  ${TARGET}
[*] backup:  ${BACKUP}
[*] tmp:     ${PATCHED_TMP}
INFO

cp -a "${TARGET}" "${BACKUP}"
cp -a "${TARGET}" "${PATCHED_TMP}"

python3 - "${PATCHED_TMP}" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
base = 0x400000

def hx(s: str) -> bytes:
    return bytes.fromhex(s.replace(" ", ""))

# v1.2.2 linux/amd64 patch table.
# All patches are guarded by original-byte prefixes to avoid corrupting an unsupported build.
PATCHES = [
    # heki/license.(*Manager).Verify: return nil error
    ("license.Verify", 0x0e94320, hx("4c8da424e8feffff4d3b6610"), hx("31c031dbc3")),

    # heki/license.(*Manager).onlineVerify: return nil error
    ("license.onlineVerify", 0x0e99ae0, hx("4c8da424a8fcffff4d3b6610"), hx("31c031dbc3")),

    # heki/license.(*Manager).StartHeartbeat: no-op
    ("license.StartHeartbeat", 0x0e94c60, hx("493b6610765f554889e5"), hx("c3")),

    # heki/license.(*Manager).GetMaxUsers: return 2147483647
    ("license.GetMaxUsers", 0x0e95100, hx("493b66100f86be000000"), hx("b8ffffff7fc3")),

    # heki/license.(*Manager).IsTypeAllowed: return true
    ("license.IsTypeAllowed", 0x0e95fe0, hx("4c8d6424d84d3b6610"), hx("b001c3")),

    # runtime / refresh guards: return nil error
    ("license.RevalidateOnlineRuntime", 0x0e95220, hx("4c8d6424d84d3b6610"), hx("31c031dbc3")),
    ("license.RefreshOnlineIfStale", 0x0e957a0, hx("4c8d6424a04d3b6610"), hx("31c031dbc3")),
    ("license.RevalidateOfflineRuntime", 0x0e9d340, hx("4c8da42488feffff4d3b6610"), hx("31c031dbc3")),
    ("license.RevalidateOfflineProtocolRuntime", 0x0e9db20, hx("4c8da42458fdffff4d3b6610"), hx("31c031dbc3")),

    # heki/license.(*Manager).GetTier: return static string "enterprise"
    # movabs rax, 0x25da1f0 ; mov ebx, 10 ; ret
    ("license.GetTier", 0x0e962a0, hx("493b66100f86dd000000"), hx("48b8f0a15d0200000000bb0a000000c3")),
]

data = bytearray(path.read_bytes())

if data[:4] != b"\x7fELF":
    raise SystemExit(f"[!] not an ELF binary: {path}")

changed = 0
for name, vaddr, expected, patch in PATCHES:
    off = vaddr - base
    if off < 0 or off + len(expected) > len(data):
        raise SystemExit(f"[!] {name}: offset out of range vaddr=0x{vaddr:x} off=0x{off:x}")

    current = bytes(data[off:off+len(expected)])
    already = bytes(data[off:off+len(patch)]) == patch

    if already:
        print(f"[=] {name}: already patched at vaddr=0x{vaddr:x}")
        continue

    if current != expected:
        print(f"[!] {name}: original bytes mismatch at vaddr=0x{vaddr:x}")
        print(f"    expected: {expected.hex()}")
        print(f"    current:  {current.hex()}")
        raise SystemExit("[!] unsupported binary/version; backup left untouched")

    data[off:off+len(patch)] = patch
    changed += 1
    print(f"[+] {name}: patched vaddr=0x{vaddr:x} off=0x{off:x} bytes={patch.hex()}")

path.write_bytes(data)
print(f"[*] patch complete, changed={changed}")
PY

chmod 755 "${PATCHED_TMP}"

if [[ ${RESTART_SERVICE} -eq 1 ]]; then
  echo "[*] stopping ${SERVICE_NAME}..."
  systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
fi

mv -f "${PATCHED_TMP}" "${TARGET}"
chmod 755 "${TARGET}"

if [[ ${RESTART_SERVICE} -eq 1 ]]; then
  echo "[*] reloading/restarting ${SERVICE_NAME}..."
  systemctl daemon-reload 2>/dev/null || true
  systemctl restart "${SERVICE_NAME}" 2>/dev/null || true
  systemctl status "${SERVICE_NAME}" --no-pager 2>/dev/null || true
else
  echo "[*] patched without restarting service"
fi

cat <<DONE

[+] done
    target: ${TARGET}
    backup: ${BACKUP}

[rollback]
    sudo $0 --restore ${BACKUP} ${TARGET}
DONE
