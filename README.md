# Heki v1.2.2 · Debian amd64 补丁

适用于 Debian 上的 Heki v1.2.2 Linux x86_64 构建。默认修改 `/usr/local/heki/heki`。

> **运行前请确认用途。** 此补丁会关闭授权校验及心跳，修改用户上限、类型限制和版本等级。默认会以 root 权限备份并替换程序，然后重启 `heki` 服务。请先确认可以接受服务中断，保留一份未修改的备份。

## 一键运行

需要 Bash、curl、CA 证书、coreutils 和 Python 3。请使用 root 或可运行 sudo 的账户。默认的服务管理操作使用 systemd。

```bash
(s=$(curl -q -fsSL https://raw.githubusercontent.com/fanfanchu/heki-debian-patch/3a0efd969e62848abd1bcb9444f7ef1ccd93d511/install.sh) && bash -c "$s" heki )
```

**只下载并校验**，不执行补丁，无需 root 权限。

```bash
(s=$(curl -q -fsSL https://raw.githubusercontent.com/fanfanchu/heki-debian-patch/3a0efd969e62848abd1bcb9444f7ef1ccd93d511/install.sh) && bash -c "$s" heki --check)
```

两条命令都固定了入口脚本的提交版本。入口完整下载后才启动，它会从指定提交下载原脚本，验证 SHA-256 和 Bash 语法，退出时删除临时文件。`--check` 不会检查目标二进制文件是否兼容。实际应用补丁时，原脚本会检查 ELF 标记和指定位置的字节。

## 自定义路径与恢复

如需保留入口脚本，可在一个空目录中下载它。

```bash
curl -q -fsSL https://raw.githubusercontent.com/fanfanchu/heki-debian-patch/3a0efd969e62848abd1bcb9444f7ef1ccd93d511/install.sh -o install.sh
```

指定目标并跳过服务重启。请按实际情况替换路径。

```bash
bash install.sh --no-restart /usr/local/heki/heki
```

恢复时使用首次运行输出的 `backup` 路径，默认格式为 `/usr/local/heki/heki.bak.YYYYMMDDhhmmss`。例如，按下方提示粘贴备份的完整路径。

```bash
read -r -p '备份文件路径：' backup
bash install.sh --restore "$backup" /usr/local/heki/heki
```

- 原脚本打印的回滚命令可能指向已清理的临时文件。请使用上面的 `install.sh --restore` 方式恢复。
- 恢复操作会尝试重启 `heki`。原脚本会忽略部分 systemd 错误，请在操作后用 `systemctl status heki --no-pager` 确认状态。
- 请使用常规文件路径，避免符号链接。每次运行都可能生成新备份，后续备份中可能已经含有补丁。

## 校验信息

[原始补丁脚本](heki_debian_oneclick_patch.sh) 的 SHA-256 为

```text
58e2771859e016d06d1ae75d87bcc41bb1e1e31423d7fef66ea613eecb8a06c4
```
