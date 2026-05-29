module main

import os

// native_open_file 打开系统文件选择对话框，返回 POSIX 路径；取消或失败返回空字符串。
pub fn native_open_file() string {
	return pick_file('打开 CSV 文件', false)
}

// native_save_file 打开系统另存为对话框。
pub fn native_save_file() string {
	return pick_file('保存 CSV 文件', true)
}

fn pick_file(prompt string, save bool) string {
	os_name := os.user_os()
	match os_name {
		'macos' {
			if save {
				script := 'try\nset p to choose file name with prompt "${prompt}" default name "export.csv"\nPOSIX path of p\non error\nreturn ""\nend try'
				res := os.execute("osascript -e '${script}'")
				if res.exit_code == 0 {
					return res.output.trim_space()
				}
			} else {
				script := 'try\nset f to choose file with prompt "${prompt}" of type {"csv", "public.comma-separated-values-text", "txt", "public.plain-text"}\nPOSIX path of f\non error\nreturn ""\nend try'
				res := os.execute("osascript -e '${script}'")
				if res.exit_code == 0 {
					return res.output.trim_space()
				}
			}
		}
		'linux' {
			if save {
				res := os.execute('zenity --file-selection --save --confirm-overwrite --file-filter="CSV | *.csv" --title="${prompt}"')
				if res.exit_code == 0 {
					mut p := res.output.trim_space()
					if p != '' && !p.ends_with('.csv') {
						p += '.csv'
					}
					return p
				}
			} else {
				res := os.execute('zenity --file-selection --file-filter="CSV | *.csv" --file-filter="文本 | *.txt" --title="${prompt}"')
				if res.exit_code == 0 {
					return res.output.trim_space()
				}
			}
		}
		else {}
	}
	return ''
}
