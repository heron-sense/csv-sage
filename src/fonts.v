module main

import os

// cjk_font_path 返回支持中文的系统字体路径，供 gg 渲染菜单与状态栏。
pub fn cjk_font_path() string {
	env := os.getenv('CSV_EDITOR_FONT')
	if env != '' && os.is_file(env) {
		return env
	}

	$if macos {
		candidates := [
			'/System/Library/Fonts/Supplemental/Arial Unicode.ttf',
			'/Library/Fonts/Arial Unicode.ttf',
			'/System/Library/Fonts/Hiragino Sans GB.ttc',
			'/System/Library/Fonts/STHeiti Medium.ttc',
		]
		for path in candidates {
			if os.is_file(path) {
				return path
			}
		}
	}
	$if windows {
		candidates := [
			'C:\\Windows\\Fonts\\msyh.ttc',
			'C:\\Windows\\Fonts\\msyhbd.ttc',
			'C:\\Windows\\Fonts\\simhei.ttf',
			'C:\\Windows\\Fonts\\simsun.ttc',
		]
		for path in candidates {
			if os.is_file(path) {
				return path
			}
		}
	}
	$if linux {
		candidates := [
			'/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
			'/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc',
			'/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc',
			'/usr/share/fonts/google-noto-cjk/NotoSansCJK-Regular.ttc',
			'/usr/share/fonts/truetype/wqy/wqy-microhei.ttc',
		]
		for path in candidates {
			if os.is_file(path) {
				return path
			}
		}
	}
	return ''
}
