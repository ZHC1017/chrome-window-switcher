#!/bin/zsh
set -euo pipefail
umask 077

package_dir=${0:A:h}
bundle_name='Chrome Window Switcher Helper.app'
source_app="$package_dir/$bundle_name"
support_dir="$HOME/Library/Application Support"
install_dir="$support_dir/Chrome Window Switcher"
host_dir="$support_dir/Google/Chrome/NativeMessagingHosts"
host_name='local.chrome_window_switcher'
extension_id='mlmjnkiaeialmoiomglnnjolemphohme'
destination_app="$install_dir/$bundle_name"
executable="$destination_app/Contents/MacOS/ChromeWindowSwitcherHelper"

if [[ ! -x "$source_app/Contents/MacOS/ChromeWindowSwitcherHelper" ]]; then
    print -u2 '找不到助手。请解压整个安装包，并从解压后的文件夹重新运行。'
    exit 1
fi

/usr/bin/codesign --verify --strict "$source_app"
/bin/mkdir -p "$install_dir" "$host_dir"
/usr/bin/ditto "$source_app" "$destination_app"
/usr/bin/codesign --verify --strict "$destination_app"

config=$(/usr/bin/mktemp "$host_dir/.window-switcher.XXXXXXXX")
trap '/bin/rm -f -- "$config"' EXIT
/usr/bin/plutil -create xml1 "$config"
/usr/bin/plutil -insert name -string "$host_name" "$config"
/usr/bin/plutil -insert description -string 'Chrome Window Switcher Helper' "$config"
/usr/bin/plutil -insert path -string "$executable" "$config"
/usr/bin/plutil -insert type -string stdio "$config"
/usr/bin/plutil -insert allowed_origins -xml "<array><string>chrome-extension://$extension_id/</string></array>" "$config"
/usr/bin/plutil -convert json "$config"
/bin/mv -f -- "$config" "$host_dir/$host_name.json"

print '助手已安装。打开 Chrome 的「窗口切换器」即可使用。'
