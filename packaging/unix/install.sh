#!/bin/sh
# Tra installer / uninstaller for Linux and macOS.
#
# Default: install tra into ~/.local/bin and add that directory to the PATH
# block in the current shell's rc file. When this script sits next to a tra
# binary (as in the release tarball), that binary is installed; otherwise the
# latest release (or --version) is downloaded and verified.
set -eu

REPO="Qiuxile/Tra"
RELEASES_URL="https://github.com/${REPO}/releases"
PREFIX="${TRA_PREFIX:-}"
BIN_DIR="${TRA_BIN_DIR:-}"
VERSION="${TRA_VERSION:-latest}"
LOCAL_BIN="${TRA_BIN:-}"
NO_PATH=0
UNINSTALL=0
PURGE=0
VERIFY=1
DRY_RUN=0
SYSTEM=0
USE_SUDO=0
SUDO="${SUDO:-sudo}"
STAGED=""
TMP_DIR=""

die() {
	printf '错误: %s\n' "$*" >&2
	exit 1
}

info() {
	printf '%s\n' "$*"
}

warn() {
	printf '警告: %s\n' "$*" >&2
}

usage() {
	cat <<'EOF'
用法: install.sh [选项]

安装 Tra 到 Linux / macOS。默认安装到 ~/.local/bin，并把该目录加入
当前 shell 的 PATH 配置（~/.zshrc、~/.bashrc 或 ~/.profile）。

选项:
  --prefix DIR      安装到 DIR/bin（默认: ~/.local）
  --bin-dir DIR     直接安装到 DIR（默认: PREFIX/bin）
  --system          安装到 /usr/local/bin；必要时使用 sudo
  --version VER     下载指定版本（默认: latest，即最新 Release）
  --from FILE       安装本地二进制，不下载
  --no-path         不修改 shell 的 PATH 配置
  --no-verify       下载时跳过 SHA-256 校验（不推荐）
  --uninstall       卸载 tra，并移除安装脚本写入的 PATH 配置
                    （请使用与安装相同的 --prefix/--bin-dir/--system）
  --purge           与 --uninstall 一起使用，同时删除 Tra 配置/缓存
  --dry-run         只打印将要执行的操作
  -h, --help        显示帮助

示例:
  ./install.sh                              # 使用当前归档内的 tra
  ./install.sh --system                     # 安装到 /usr/local/bin
  ./install.sh --prefix "$HOME/.local"      # 用户级安装
  ./install.sh --uninstall                  # 卸载
  ./install.sh --uninstall --purge          # 卸载并删除配置/缓存

从网络安装:
  curl -fsSL https://github.com/Qiuxile/Tra/releases/latest/download/install.sh | sh

也可以把选项传给管道中的脚本:
  curl -fsSL .../install.sh | sh -s -- --system
EOF
}

cleanup() {
	if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
		rm -rf "$TMP_DIR"
	fi
	if [ -n "$STAGED" ] && [ -e "$STAGED" ]; then
		rm -f "$STAGED" 2>/dev/null || true
	fi
}
trap cleanup EXIT HUP INT TERM

while [ "$#" -gt 0 ]; do
	case "$1" in
	--prefix)
		[ "$#" -ge 2 ] || die "--prefix 需要一个目录"
		PREFIX=$2
		shift 2
		;;
	--prefix=*)
		PREFIX=${1#*=}
		shift
		;;
	--bin-dir)
		[ "$#" -ge 2 ] || die "--bin-dir 需要一个目录"
		BIN_DIR=$2
		shift 2
		;;
	--bin-dir=*)
		BIN_DIR=${1#*=}
		shift
		;;
	--system)
		SYSTEM=1
		shift
		;;
	--version)
		[ "$#" -ge 2 ] || die "--version 需要一个版本号"
		VERSION=$2
		shift 2
		;;
	--version=*)
		VERSION=${1#*=}
		shift
		;;
	--from)
		[ "$#" -ge 2 ] || die "--from 需要一个文件"
		LOCAL_BIN=$2
		shift 2
		;;
	--from=*)
		LOCAL_BIN=${1#*=}
		shift
		;;
	--no-path)
		NO_PATH=1
		shift
		;;
	--no-verify)
		VERIFY=0
		shift
		;;
	--uninstall)
		UNINSTALL=1
		shift
		;;
	--purge)
		PURGE=1
		shift
		;;
	--dry-run)
		DRY_RUN=1
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		die "未知参数: $1（--help 查看用法）"
		;;
	esac
done

[ -n "${HOME:-}" ] || die "HOME 未设置，无法确定安装目录"
if [ -z "$PREFIX" ]; then
	PREFIX="${HOME}/.local"
fi

if [ "$PURGE" -eq 1 ] && [ "$UNINSTALL" -eq 0 ]; then
	die "--purge 需要与 --uninstall 一起使用"
fi

if [ "$SYSTEM" -eq 1 ]; then
	PREFIX=/usr/local
	BIN_DIR=/usr/local/bin
fi
if [ -z "$BIN_DIR" ]; then
	BIN_DIR="${PREFIX}/bin"
fi

# Normalize a trailing slash so the PATH block does not contain //.
BIN_DIR=$(printf '%s\n' "$BIN_DIR" | sed 's:/*$::')
[ -n "$BIN_DIR" ] || die "安装目录不能为空"

TARGET="${BIN_DIR}/tra"

have() {
	command -v "$1" >/dev/null 2>&1
}

decide_sudo() {
	if [ "$SYSTEM" -eq 1 ] && [ "$(id -u)" -ne 0 ]; then
		if [ -w "$BIN_DIR" ] 2>/dev/null; then
			USE_SUDO=0
		elif [ ! -e "$BIN_DIR" ] && [ -w "$(dirname "$BIN_DIR")" ] 2>/dev/null; then
			USE_SUDO=0
		else
			USE_SUDO=1
		fi
	else
		USE_SUDO=0
	fi
}

run_root() {
	if [ "$USE_SUDO" -eq 1 ]; then
		have "$SUDO" || die "需要管理员权限，但找不到 ${SUDO} 命令"
		"$SUDO" "$@"
	else
		"$@"
	fi
}

download() {
	url=$1
	dest=$2
	if have curl; then
		curl -fL --retry 3 --connect-timeout 15 -o "$dest" "$url"
	elif have wget; then
		wget -q -O "$dest" "$url"
	else
		die "需要 curl 或 wget 才能下载"
	fi
}

sha256_file() {
	if have sha256sum; then
		sha256sum "$1" | awk '{print $1}'
	elif have shasum; then
		shasum -a 256 "$1" | awk '{print $1}'
	elif have openssl; then
		openssl dgst -sha256 "$1" | awk '{print $NF}'
	else
		die "需要 sha256sum、shasum 或 openssl 才能校验下载"
	fi
}

path_contains() {
	case ":${PATH}:" in
	*":$1:"*) return 0 ;;
	*) return 1 ;;
	esac
}

shell_rc_file() {
	if [ -n "${TRA_RC_FILE:-}" ]; then
		printf '%s\n' "$TRA_RC_FILE"
		return
	fi
	shell_name=$(basename "${SHELL:-sh}")
	case "$shell_name" in
	zsh)
		printf '%s\n' "${ZDOTDIR:-$HOME}/.zshrc"
		;;
	bash)
		if [ "$(uname -s 2>/dev/null || true)" = "Darwin" ]; then
			printf '%s\n' "$HOME/.bash_profile"
		else
			printf '%s\n' "$HOME/.bashrc"
		fi
		;;
	fish)
		printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish"
		;;
	*)
		printf '%s\n' "$HOME/.profile"
		;;
	esac
}

remove_path_block() {
	rc=$1
	[ -f "$rc" ] || return 0
	tmp="${rc}.tra.$$"
	if awk '
		/^# >>> tra installer >>>$/ { skip = 1; next }
		/^# <<< tra installer <<<$/ { skip = 0; next }
		skip != 1 { print }
	' "$rc" >"$tmp"; then
		# cat preserves the rc file's inode, mode and symlinks.
		cat "$tmp" >"$rc"
		rm -f "$tmp"
	else
		rm -f "$tmp"
		warn "无法清理 ${rc} 中的 PATH 配置"
	fi
}

write_path_block() {
	if [ "$NO_PATH" -eq 1 ]; then
		info "未修改 PATH。请手动把 ${BIN_DIR} 加入 PATH。"
		return
	fi
	if path_contains "$BIN_DIR"; then
		info "PATH 已包含 ${BIN_DIR}，无需修改。"
		return
	fi

	rc=$(shell_rc_file)
	shell_name=$(basename "${SHELL:-sh}")
	if [ "$DRY_RUN" -eq 1 ]; then
		info "将把 ${BIN_DIR} 加入 ${rc} 的 PATH 配置。"
		return
	fi

	rc_dir=$(dirname "$rc")
	[ -d "$rc_dir" ] || mkdir -p "$rc_dir" || die "无法创建 ${rc_dir}"
	[ -f "$rc" ] || : >"$rc"
	remove_path_block "$rc"

	{
		printf '\n# >>> tra installer >>>\n'
		if [ "$shell_name" = "fish" ]; then
			printf 'fish_add_path "%s"\n' "$BIN_DIR"
		else
			printf 'case ":$PATH:" in\n'
			printf '  *":%s:"*) ;;\n' "$BIN_DIR"
			printf '  *) export PATH="%s:$PATH" ;;\n' "$BIN_DIR"
			printf 'esac\n'
		fi
		printf '# <<< tra installer <<<\n'
	} >>"$rc"

	info "已把 ${BIN_DIR} 写入 ${rc} 的 PATH 配置。"
	info "重开终端，或执行: . \"${rc}\""
}

install_from_file() {
	src=$1
	[ -f "$src" ] || die "找不到要安装的文件: ${src}"
	if [ "$DRY_RUN" -eq 1 ]; then
		info "将安装 ${src} -> ${TARGET}"
		return
	fi

	run_root mkdir -p "$BIN_DIR" || die "无法创建安装目录 ${BIN_DIR}（可用 --system 或 --prefix）"
	STAGED="${BIN_DIR}/.tra.$$"
	run_root cp "$src" "$STAGED" || die "复制到 ${BIN_DIR} 失败"
	run_root chmod 0755 "$STAGED"
	run_root mv -f "$STAGED" "$TARGET"
	STAGED=""
	info "已安装: ${TARGET}"
}

install_downloaded() {
	os=$(uname -s 2>/dev/null || true)
	case "$os" in
	Linux) os=linux ;;
	Darwin) os=darwin ;;
	*) die "不支持的系统: ${os:-unknown}（此脚本用于 Linux/macOS）" ;;
	esac

	arch=$(uname -m 2>/dev/null || true)
	case "$arch" in
	x86_64 | amd64) arch=amd64 ;;
	arm64 | aarch64) arch=arm64 ;;
	*) die "不支持的架构: ${arch:-unknown}" ;;
	esac

	asset="tra-${os}-${arch}.tar.gz"
	case "$VERSION" in
	latest | "") dl_base="${RELEASES_URL}/latest/download" ;;
	v*) dl_base="${RELEASES_URL}/download/${VERSION}" ;;
	*) dl_base="${RELEASES_URL}/download/v${VERSION}" ;;
	esac

	if [ "$DRY_RUN" -eq 1 ]; then
		info "将下载 ${dl_base}/${asset}"
		info "安装到 ${TARGET}"
		return
	fi

	have tar || die "需要 tar 才能解压"
	TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/tra-install.XXXXXX") || die "无法创建临时目录"
	download "${dl_base}/${asset}" "${TMP_DIR}/${asset}" || die "下载失败: ${dl_base}/${asset}"

	if [ "$VERIFY" -eq 1 ]; then
		download "${dl_base}/checksums.txt" "${TMP_DIR}/checksums.txt" || die "下载 checksums.txt 失败"
		expected=$(awk -v name="$asset" '$2 == name { print $1; exit }' "${TMP_DIR}/checksums.txt")
		[ -n "$expected" ] || die "checksums.txt 中没有 ${asset}"
		actual=$(sha256_file "${TMP_DIR}/${asset}")
		if [ "$actual" != "$expected" ]; then
			die "SHA-256 校验失败: ${asset}"
		fi
		info "校验通过: ${asset}"
	fi

	tar -xzf "${TMP_DIR}/${asset}" -C "$TMP_DIR" || die "解压失败"
	[ -f "${TMP_DIR}/tra" ] || die "归档中没有 tra"
	install_from_file "${TMP_DIR}/tra"
}

uninstall_tra() {
	info "卸载 Tra..."

	if [ -e "$TARGET" ]; then
		if [ "$DRY_RUN" -eq 1 ]; then
			info "将删除 ${TARGET}"
		else
			run_root rm -f "$TARGET" || die "删除 ${TARGET} 失败"
			info "已删除 ${TARGET}"
		fi
	else
		info "未找到 ${TARGET}"
	fi

	rc=$(shell_rc_file)
	if [ -f "$rc" ]; then
		if [ "$DRY_RUN" -eq 1 ]; then
			info "将从 ${rc} 移除 PATH 配置"
		else
			remove_path_block "$rc"
			info "已从 ${rc} 移除 PATH 配置"
		fi
	fi

	if [ "$PURGE" -eq 1 ]; then
		case "$(uname -s 2>/dev/null || true)" in
		Darwin)
			config_dir="${HOME}/Library/Application Support/Tra"
			;;
		*)
			config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/Tra"
			;;
		esac
		if [ -d "$config_dir" ]; then
			if [ "$DRY_RUN" -eq 1 ]; then
				info "将删除 ${config_dir}"
			else
				rm -rf "$config_dir"
				info "已删除 ${config_dir}"
			fi
		else
			info "未找到配置目录 ${config_dir}"
		fi
	fi

	info "卸载完成。"
}

decide_sudo

if [ "$UNINSTALL" -eq 1 ]; then
	uninstall_tra
	exit 0
fi

# Prefer a tra binary sitting next to this script (release tarball layout).
SCRIPT_DIR=""
case "$0" in
*/*) SCRIPT_DIR=$(CDPATH= cd -P "$(dirname "$0")" 2>/dev/null && pwd) || SCRIPT_DIR="" ;;
*) SCRIPT_DIR=$(pwd) ;;
esac

if [ -n "$LOCAL_BIN" ]; then
	install_from_file "$LOCAL_BIN"
elif [ -f "$0" ] && [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/tra" ]; then
	install_from_file "${SCRIPT_DIR}/tra"
else
	install_downloaded
fi

write_path_block

if [ "$DRY_RUN" -eq 0 ]; then
	info "安装完成: ${TARGET}"
	if [ "$(uname -s 2>/dev/null || true)" = "Darwin" ]; then
		info "macOS 提示：若首次运行被 Gatekeeper 拦截，执行："
		info "  xattr -d com.apple.quarantine \"${TARGET}\""
	fi
	info "验证: \"${TARGET}\" -version"
fi
